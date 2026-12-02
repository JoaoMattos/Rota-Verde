import { BadRequestException, Injectable } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import { ordenarParadas, type TipoDeParada } from './ordenar-paradas';

/** O fuso em que "hoje" é contado: o da operação, não o do servidor. */
export const FUSO_DA_ROTA = 'America/Sao_Paulo';

const DIA = /^\d{4}-\d{2}-\d{2}$/;

/** "AAAA-MM-DD" de hoje em America/Sao_Paulo, qualquer que seja o fuso do servidor. */
export function hojeNoFusoDaRota(agora: Date = new Date()): string {
  // en-CA formata como AAAA-MM-DD.
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: FUSO_DA_ROTA,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(agora);
}

/** "HH:MM" dos componentes UTC — ver o bloco sobre horário em `minhaRota`. */
function horaUtc(valor: Date | null | undefined): string | null {
  if (!(valor instanceof Date) || Number.isNaN(valor.getTime())) return null;
  return valor.toISOString().slice(11, 16);
}

function diaUtc(valor: Date | null | undefined): string | null {
  if (!(valor instanceof Date) || Number.isNaN(valor.getTime())) return null;
  return valor.toISOString().slice(0, 10);
}

const CONTATO = {
  id: true,
  nomeCompleto: true,
  telefone: true,
  email: true,
  endereco: true,
  numero: true,
  cidade: true,
  estado: true,
  latitude: true,
  longitude: true,
  empresa: {
    select: { razaoSocial: true, nomeFantasia: true, telefone: true, email: true },
  },
} as const;

export interface Pessoa {
  id: number;
  nomeCompleto: string;
  telefone: string | null;
  email: string;
  endereco: string | null;
  numero: string | null;
  cidade: string | null;
  estado: string | null;
  latitude: number | null;
  longitude: number | null;
  empresa: {
    razaoSocial: string;
    nomeFantasia: string | null;
    telefone: string | null;
    email: string | null;
  } | null;
}

/** O contato da outra empresa da coleta, como a parada o mostra. */
export interface ContatoDaParada {
  papel: 'vendedor' | 'comprador';
  nome: string;
  empresa: string | null;
  telefone: string | null;
  email: string | null;
}

function contatoDe(
  pessoa: Pessoa | null,
  papel: 'vendedor' | 'comprador',
): ContatoDaParada | null {
  if (!pessoa) return null;
  const empresa = pessoa.empresa;
  return {
    papel,
    nome: pessoa.nomeCompleto,
    empresa: empresa ? empresa.nomeFantasia || empresa.razaoSocial : null,
    telefone: pessoa.telefone || empresa?.telefone || null,
    email: pessoa.email || empresa?.email || null,
  };
}

function enderecoDe(pessoa: Pessoa | null): string | null {
  if (!pessoa?.endereco) return null;
  const rua = pessoa.numero ? `${pessoa.endereco}, ${pessoa.numero}` : pessoa.endereco;
  const lugar = [pessoa.cidade, pessoa.estado].filter(Boolean).join('/');
  return lugar ? `${rua} — ${lugar}` : rua;
}

/**
 * "A Minha Rota" (RF32; TCC, Quadro 3: "Coletas agendadas para o dia, em
 * sequência, com o contato de cada empresa").
 *
 * Antes a tela listava TODAS as coletas agendadas da plataforma, sem dono e
 * sem dia. Aqui só entram as paradas de quem pergunta:
 *
 *   transportadora  as coletas cujo frete ela aceitou: retirada na origem
 *                   (contato do vendedor) e entrega no destino (contato do
 *                   comprador)
 *   comprador       compra em `retirada` (transporte próprio): a parada na
 *                   origem, com o contato do vendedor
 *   vendedor        venda em `entrega_gerador`: a parada no destino, com o
 *                   contato do comprador
 *
 * Só coletas agendadas ou em trânsito — concluída, cancelada ou ainda em
 * negociação não é parada de ninguém. O contato só aparece para quem
 * participa da coleta, porque a consulta só devolve coletas do próprio
 * usuário.
 */
@Injectable()
export class RotaService {
  constructor(private readonly prisma: PrismaService) {}

  async minhaRota(userId: number, diaPedido?: string, agora: Date = new Date()) {
    const dia = (diaPedido ?? '').trim() || hojeNoFusoDaRota(agora);
    const inicio = new Date(`${dia}T00:00:00.000Z`);
    if (!DIA.test(dia) || Number.isNaN(inicio.getTime()) || diaUtc(inicio) !== dia) {
      throw new BadRequestException('Informe o dia no formato AAAA-MM-DD.');
    }
    const fim = new Date(inicio.getTime() + 24 * 60 * 60 * 1000);

    // SOBRE O HORÁRIO. O dia e a hora da janela (`disponibilidade.dia`, DATE,
    // e `hora_inicio`/`hora_fim`, TIME) são gravados como o vendedor digitou,
    // sem fuso — o Prisma os devolve como se fossem UTC. Por isso o dia e a
    // hora da parada saem dos componentes UTC desses campos, e o dia pedido é
    // comparado como texto: converter para America/Sao_Paulo aqui atrasaria
    // tudo em três horas e jogaria a janela das 01:00 no dia anterior.
    // `agendadaPara` é montado da mesma janela e só serve de reserva para a
    // coleta antiga sem janela reservada.
    const coletas = await this.prisma.coleta.findMany({
      where: {
        ativo: true,
        status: { in: ['agendada', 'em_transito'] },
        OR: [
          { transportadoraId: userId },
          { compradorId: userId, tipoLogistica: 'retirada' },
          { geradorId: userId, tipoLogistica: 'entrega_gerador' },
        ],
        AND: [
          {
            OR: [
              { disponibilidades: { some: { reservado: true, dia: inicio } } },
              { agendadaPara: { gte: inicio, lt: fim } },
            ],
          },
        ],
      },
      // A prova de recebimento não entra na rota do dia.
      omit: { fotos: true },
      include: {
        materiais: { select: { descricao: true } },
        disponibilidades: {
          where: { reservado: true },
          select: { dia: true, horaInicio: true, horaFim: true, reservadoPor: true },
        },
        gerador: { select: CONTATO },
        comprador: { select: CONTATO },
      },
      orderBy: { id: 'asc' },
    });

    const paradas: Array<{
      chave: string;
      coletaId: number;
      tipo: TipoDeParada;
      papel: 'transportadora' | 'comprador' | 'vendedor';
      tipoLogistica: string | null;
      status: string;
      endereco: string | null;
      latitude: number | null;
      longitude: number | null;
      horaInicio: string;
      janela: { horaInicio: string | null; horaFim: string | null };
      materiais: string[];
      quantidadeEstimada: string | null;
      contato: ContatoDaParada | null;
    }> = [];

    for (const coleta of coletas) {
      const janela =
        coleta.disponibilidades.find((d) => d.reservadoPor === coleta.compradorId) ??
        coleta.disponibilidades[0] ??
        null;
      const diaDaColeta = janela ? diaUtc(janela.dia) : diaUtc(coleta.agendadaPara);
      if (diaDaColeta !== dia) continue;

      const horaInicio = janela ? horaUtc(janela.horaInicio) : horaUtc(coleta.agendadaPara);
      const horaFim = janela ? horaUtc(janela.horaFim) : null;

      const comum = {
        coletaId: coleta.id,
        tipoLogistica: coleta.tipoLogistica,
        status: coleta.status,
        horaInicio: horaInicio ?? '',
        janela: { horaInicio, horaFim },
        materiais: coleta.materiais.map((m) => m.descricao),
        quantidadeEstimada: coleta.quantidadeEstimada,
      };

      const comprador = coleta.comprador as Pessoa | null;
      const vendedor = coleta.gerador as Pessoa | null;

      // Origem: o endereço do anúncio. Destino: o da coleta, se um dia for
      // gravado, e senão o do comprador — hoje nenhuma etapa grava
      // `endereco_destino`, e é para o endereço dele que o material vai.
      const origem = {
        endereco: coleta.enderecoOrigem,
        latitude: coleta.latOrigem,
        longitude: coleta.lngOrigem,
      };
      const destino = coleta.enderecoDestino
        ? {
            endereco: coleta.enderecoDestino,
            latitude: coleta.latDestino,
            longitude: coleta.lngDestino,
          }
        : {
            endereco: enderecoDe(comprador),
            latitude: comprador?.latitude ?? null,
            longitude: comprador?.longitude ?? null,
          };

      const parada = (
        tipo: TipoDeParada,
        papel: 'transportadora' | 'comprador' | 'vendedor',
        lugar: typeof origem,
        contato: ContatoDaParada | null,
      ) =>
        paradas.push({
          chave: `coleta-${coleta.id}-${tipo}`,
          tipo,
          papel,
          ...comum,
          ...lugar,
          contato,
        });

      if (coleta.transportadoraId === userId) {
        parada('retirada', 'transportadora', origem, contatoDe(vendedor, 'vendedor'));
        parada('entrega', 'transportadora', destino, contatoDe(comprador, 'comprador'));
      } else if (coleta.compradorId === userId && coleta.tipoLogistica === 'retirada') {
        parada('retirada', 'comprador', origem, contatoDe(vendedor, 'vendedor'));
      } else if (
        coleta.geradorId === userId &&
        coleta.tipoLogistica === 'entrega_gerador'
      ) {
        parada('entrega', 'vendedor', destino, contatoDe(comprador, 'comprador'));
      }
    }

    const ordenadas = ordenarParadas(paradas).map(({ horaInicio: _h, ...p }) => ({
      ordem: p.ordem,
      ...p,
    }));

    return {
      dia,
      fusoHorario: FUSO_DA_ROTA,
      total: ordenadas.length,
      paradas: ordenadas,
    };
  }
}
