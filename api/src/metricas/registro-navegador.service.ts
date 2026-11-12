import { Injectable, Logger } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

const HORA_MS = 3_600_000;
const DIA_MS = 24 * HORA_MS;

/** O que o navegador pode relatar. Qualquer outro tipo é descartado. */
export const TIPOS_NAVEGADOR = {
  tela: 'Tela quebrou',
  erro_js: 'Erro de JavaScript',
  promessa: 'Promessa sem tratamento',
  rede: 'Chamada que não chegou',
  servico_externo: 'Serviço externo com erro',
  recurso: 'Arquivo da página não carregou',
  carregamento: 'Componente não carregou',
} as const;

export type TipoNavegador = keyof typeof TIPOS_NAVEGADOR;

/** Uma requisição traz no máximo isto; o resto é descartado. */
export const MAXIMO_POR_ENVIO = 20;
/** Por IP, por minuto. Uma tela em laço de erro não enche a tabela. */
export const MAXIMO_POR_MINUTO = 60;

export interface EventoNavegador {
  tipo: TipoNavegador;
  mensagem: string;
  detalhe: string | null;
  url: string | null;
  metodo: string | null;
  status: number | null;
  tela: string | null;
  pagina: string | null;
  versao: string | null;
  ocorrencias: number;
  ocorridoEm: Date;
}

export interface OrigemNavegador {
  usuarioId: number | null;
  ip: string | null;
  userAgent: string | null;
}

export interface EstadoRegistroNavegador {
  ativo: boolean;
  politica: string;
  retencaoDias: number;
  gravadosDesdeInicio: number;
  descartadosDesdeInicio: number;
  falhasDesdeInicio: number;
  ultimaGravacao: string | null;
  ultimoErro: string | null;
}

function texto(valor: unknown, maximo: number): string | null {
  if (typeof valor !== 'string') return null;
  const limpo = valor.trim();
  return limpo ? limpo.slice(0, maximo) : null;
}

/** Endereço sem query string nem fragmento: token e filtro não vão para o log. */
function endereco(valor: unknown): string | null {
  const bruto = texto(valor, 2000);
  if (!bruto) return null;
  return bruto.split(/[?#]/)[0].slice(0, 500) || null;
}

function inteiro(valor: unknown, minimo: number, maximo: number): number | null {
  const n = Number(valor);
  return Number.isInteger(n) && n >= minimo && n <= maximo ? n : null;
}

/** O Prisma diz que a tabela não existe com o código P2021. */
function tabelaInexistente(erro: unknown): boolean {
  const e = erro as { code?: string; message?: string };
  return (
    e?.code === 'P2021' ||
    /log_navegador.*(doesn't exist|does not exist|não existe)/i.test(
      e?.message ?? '',
    )
  );
}

/**
 * Grava em `log_navegador` o que dá errado DENTRO do navegador: tela que
 * quebra, erro de JavaScript, chamada que não chega à API, serviço de fora
 * (ViaCEP, AwesomeAPI) que responde erro, arquivo que não carrega.
 *
 * Nada disso passa pelo servidor por conta própria — `log_requisicao` só vê
 * o que chega à API. Foi assim que um CEP inexistente deixou a tela de
 * cadastro em branco em 24/10/2026 sem deixar rastro nenhum no painel.
 *
 * A rota que alimenta este serviço é PÚBLICA (o erro pode acontecer antes do
 * login), então tudo o que chega é tratado como lixo até prova em contrário:
 * tipo fora da lista é descartado, todo texto é cortado, endereço perde a
 * query string, e cada IP tem cota por minuto.
 *
 * As mesmas garantias do registro de chamadas: nunca lança, nunca atrasa
 * ninguém, e sem a tabela se desliga por 10 minutos.
 */
@Injectable()
export class RegistroNavegadorService {
  private readonly logger = new Logger(RegistroNavegadorService.name);

  /** Mesma retenção do registro de chamadas. */
  readonly retencaoDias = (() => {
    const n = Number(process.env.LOG_REQUISICOES_RETENCAO_DIAS);
    return Number.isInteger(n) && n >= 1 && n <= 3650 ? n : 90;
  })();

  private desligadoAte = 0;
  private ultimaLimpeza = 0;
  private gravados = 0;
  private descartados = 0;
  private falhas = 0;
  private ultimaGravacao: Date | null = null;
  private ultimoErro: string | null = null;
  private readonly cotas = new Map<string, { inicio: number; usados: number }>();

  constructor(private readonly prisma: PrismaService) {}

  /**
   * Converte um item do corpo em evento, ou `null` se não servir. O relógio
   * do aparelho pode estar errado: fora de 7 dias para trás (ou no futuro),
   * vale a hora do servidor.
   */
  normalizar(bruto: unknown, agora: Date = new Date()): EventoNavegador | null {
    if (!bruto || typeof bruto !== 'object') return null;
    const b = bruto as Record<string, unknown>;
    const tipo = typeof b.tipo === 'string' ? b.tipo : '';
    if (!Object.prototype.hasOwnProperty.call(TIPOS_NAVEGADOR, tipo)) return null;
    const mensagem = texto(b.mensagem, 500);
    if (!mensagem) return null;

    const quando = typeof b.ocorridoEm === 'string' ? new Date(b.ocorridoEm) : null;
    const valido =
      quando &&
      !Number.isNaN(quando.getTime()) &&
      quando.getTime() <= agora.getTime() + 60_000 &&
      quando.getTime() >= agora.getTime() - 7 * DIA_MS;

    const metodo = texto(b.metodo, 10);
    return {
      tipo: tipo as TipoNavegador,
      mensagem,
      detalhe: texto(b.detalhe, 4000),
      url: endereco(b.url),
      metodo: metodo ? metodo.toUpperCase() : null,
      status: inteiro(b.status, 0, 999),
      tela: texto(b.tela, 100),
      pagina: endereco(b.pagina)?.slice(0, 300) ?? null,
      versao: texto(b.versao, 30),
      ocorrencias: inteiro(b.ocorrencias, 1, 10_000) ?? 1,
      ocorridoEm: valido ? (quando as Date) : agora,
    };
  }

  /** Quantos eventos este IP ainda pode gravar neste minuto (e já os desconta). */
  reservarCota(ip: string | null, pedidos: number, agora: number = Date.now()): number {
    const chave = ip || 'sem-ip';
    let cota = this.cotas.get(chave);
    if (!cota || agora - cota.inicio >= 60_000) {
      cota = { inicio: agora, usados: 0 };
      this.cotas.set(chave, cota);
    }
    const liberados = Math.max(0, Math.min(pedidos, MAXIMO_POR_MINUTO - cota.usados));
    cota.usados += liberados;

    if (this.cotas.size > 5000) {
      for (const [k, c] of this.cotas) {
        if (agora - c.inicio >= 60_000) this.cotas.delete(k);
      }
    }
    return liberados;
  }

  /**
   * Recebe o corpo cru da rota pública. Devolve quantos eventos foram
   * gravados; nunca lança.
   */
  async receber(corpo: unknown, origem: OrigemNavegador): Promise<number> {
    const lista = (corpo as { eventos?: unknown })?.eventos;
    if (!Array.isArray(lista) || lista.length === 0) return 0;

    const agora = new Date();
    const eventos = lista
      .slice(0, MAXIMO_POR_ENVIO)
      .map((e) => this.normalizar(e, agora))
      .filter((e): e is EventoNavegador => e !== null);
    const liberados = this.reservarCota(origem.ip, eventos.length, agora.getTime());
    this.descartados += lista.length - liberados;
    if (liberados === 0) return 0;

    return this.gravar(eventos.slice(0, liberados), origem);
  }

  private async gravar(eventos: EventoNavegador[], origem: OrigemNavegador) {
    if (Date.now() < this.desligadoAte) {
      this.descartados += eventos.length;
      return 0;
    }
    try {
      await this.prisma.logNavegador.createMany({
        data: eventos.map((e) => ({
          ...e,
          usuarioId: origem.usuarioId,
          ipAddress: origem.ip ? origem.ip.slice(0, 45) : null,
          userAgent: origem.userAgent ? origem.userAgent.slice(0, 500) : null,
        })),
      });
      this.gravados += eventos.length;
      this.ultimaGravacao = new Date();
      this.ultimoErro = null;
      await this.limparAntigos();
      return eventos.length;
    } catch (erro) {
      this.falhas += 1;
      this.descartados += eventos.length;
      if (tabelaInexistente(erro)) {
        this.ultimoErro =
          'A tabela log_navegador não existe no banco. Rode backend/db/migration-log-navegador.sql.';
        this.desligadoAte = Date.now() + 10 * 60_000;
      } else {
        this.ultimoErro = (erro as Error)?.message?.slice(0, 300) ?? String(erro);
        this.desligadoAte = Date.now() + 60_000;
      }
      this.logger.warn(`Registro do navegador desligado: ${this.ultimoErro}`);
      return 0;
    }
  }

  estado(): EstadoRegistroNavegador {
    return {
      ativo: Date.now() >= this.desligadoAte,
      politica:
        'Telas que quebram, erros de JavaScript, chamadas que não chegam à API, serviços externos (CEP, mapa) que respondem erro e arquivos da página que não carregam. ' +
        `Cada navegador manda no máximo ${MAXIMO_POR_MINUTO} por minuto; o mesmo erro repetido vira um registro com a contagem.`,
      retencaoDias: this.retencaoDias,
      gravadosDesdeInicio: this.gravados,
      descartadosDesdeInicio: this.descartados,
      falhasDesdeInicio: this.falhas,
      ultimaGravacao: this.ultimaGravacao?.toISOString() ?? null,
      ultimoErro: this.ultimoErro,
    };
  }

  /** No máximo uma vez por hora, apaga o que passou da retenção. */
  private async limparAntigos(): Promise<void> {
    const agora = Date.now();
    if (agora - this.ultimaLimpeza < HORA_MS) return;
    this.ultimaLimpeza = agora;
    try {
      await this.prisma.logNavegador.deleteMany({
        where: { criadoEm: { lt: new Date(agora - this.retencaoDias * DIA_MS) } },
      });
    } catch (erro) {
      this.logger.warn(`Limpeza de log_navegador falhou: ${(erro as Error)?.message}`);
    }
  }
}
