import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { RegistroRequisicoesService } from '../metricas/registro-requisicoes.service';
import {
  RegistroNavegadorService,
  TIPOS_NAVEGADOR,
} from '../metricas/registro-navegador.service';
import { montarCsv } from './csv';
import { contarPorFaixa, ultimasHoras } from './periodo';

export interface FiltroLogsNavegador {
  tipo?: string;
  /** Trecho da mensagem ou do endereço. */
  texto?: string;
  tela?: string;
  usuarioId?: number;
  desde?: string;
  ate?: string;
  pagina?: number;
  tamanho?: number;
}

export interface FiltroLogsApi {
  metodo?: string;
  /** `2xx`, `4xx`, `5xx` ou um código exato (`404`). */
  status?: string;
  rota?: string;
  usuarioId?: number;
  entidade?: string;
  entidadeId?: number;
  desde?: string;
  ate?: string;
  pagina?: number;
  tamanho?: number;
}

export const LIMITE_EXPORTACAO_LOGS = 20_000;

const METODOS = ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'];

/** Converte o filtro de situação em intervalo de códigos. `erro` = 4xx e 5xx. */
export function filtroDeStatus(status?: string): Prisma.IntFilter | number | undefined {
  if (!status) return undefined;
  if (status.toLowerCase() === 'erro') return { gte: 400 };
  const classe = /^([1-5])xx$/i.exec(status);
  if (classe) {
    const base = Number(classe[1]) * 100;
    return { gte: base, lt: base + 100 };
  }
  return /^\d{3}$/.test(status) ? Number(status) : undefined;
}

/**
 * LOGS DA API — leitura de `log_requisicao`.
 *
 * Toda consulta trata a tabela como OPCIONAL: se a migração ainda não rodou,
 * a resposta diz isso (`disponivel: false`) em vez de virar erro 500, e a
 * tela mostra o passo que falta.
 */
@Injectable()
export class AdminLogsService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly registro: RegistroRequisicoesService,
    private readonly registroNavegador: RegistroNavegadorService,
  ) {}

  montarFiltro(f: FiltroLogsApi, agora: Date = new Date()): Prisma.LogRequisicaoWhereInput {
    const desde = f.desde ? new Date(f.desde) : new Date(agora.getTime() - 24 * 3_600_000);
    const ate = f.ate ? new Date(f.ate) : agora;
    const where: Prisma.LogRequisicaoWhereInput = { criadoEm: { gte: desde, lte: ate } };

    const metodo = f.metodo?.toUpperCase();
    if (metodo && METODOS.includes(metodo)) where.metodo = metodo;
    const status = filtroDeStatus(f.status);
    if (status !== undefined) where.status = status;
    if (f.rota) where.caminho = { contains: f.rota };
    if (f.usuarioId) where.usuarioId = f.usuarioId;
    if (f.entidade) where.entidade = f.entidade;
    if (f.entidadeId) where.entidadeId = f.entidadeId;
    return where;
  }

  async listar(f: FiltroLogsApi, agora: Date = new Date()) {
    const pagina = f.pagina ?? 1;
    const tamanho = f.tamanho ?? 50;
    const where = this.montarFiltro(f, agora);

    try {
      const [total, linhas] = await Promise.all([
        this.prisma.logRequisicao.count({ where }),
        this.prisma.logRequisicao.findMany({
          where,
          orderBy: { criadoEm: 'desc' },
          skip: (pagina - 1) * tamanho,
          take: tamanho,
        }),
      ]);
      const nomes = await this.nomes(linhas.map((l) => l.usuarioId));
      return {
        disponivel: true,
        motivo: null,
        registro: this.registro.estado(),
        pagina,
        tamanho,
        total,
        itens: linhas.map((l) => ({
          id: l.id,
          em: l.criadoEm.toISOString(),
          metodo: l.metodo,
          rota: l.rota,
          caminho: l.caminho,
          status: l.status,
          duracaoMs: l.duracaoMs,
          entidade: l.entidade,
          entidadeId: l.entidadeId,
          erro: l.erro,
          ip: l.ipAddress,
          navegador: l.userAgent,
          usuario: l.usuarioId
            ? { id: l.usuarioId, nome: nomes.get(l.usuarioId) ?? `conta #${l.usuarioId} (removida)` }
            : null,
        })),
      };
    } catch {
      return {
        disponivel: false,
        motivo:
          'A tabela log_requisicao ainda não existe no banco. Rode backend/db/migration-log-requisicao.sql no phpMyAdmin.',
        registro: this.registro.estado(),
        pagina,
        tamanho,
        total: 0,
        itens: [],
      };
    }
  }

  /** Cabeçalho da tela: volume por hora, erros e as rotas que mais falham. */
  async resumo(agora: Date = new Date()) {
    const horas = ultimasHoras(24, agora);
    const desde = horas[0].inicio;
    try {
      const [linhas, porRota] = await Promise.all([
        this.prisma.logRequisicao.findMany({
          where: { criadoEm: { gte: desde } },
          select: { criadoEm: true, status: true },
          take: 100_000,
        }),
        this.prisma.logRequisicao.groupBy({
          by: ['metodo', 'rota'],
          where: { criadoEm: { gte: desde }, status: { gte: 400 } },
          _count: { _all: true },
          orderBy: { _count: { id: 'desc' } },
          take: 8,
        }),
      ]);
      const erros = linhas.filter((l) => l.status >= 400);
      return {
        disponivel: true,
        horas: horas.map((h) => h.inicio.toISOString()),
        porHora: contarPorFaixa(linhas.map((l) => l.criadoEm), horas),
        errosPorHora: contarPorFaixa(erros.map((l) => l.criadoEm), horas),
        totais: {
          registradas: linhas.length,
          erros4xx: erros.filter((l) => l.status < 500).length,
          erros5xx: erros.filter((l) => l.status >= 500).length,
        },
        rotasComMaisErros: porRota.map((r) => ({
          rota: `${r.metodo} ${r.rota}`,
          erros: r._count._all,
        })),
        registro: this.registro.estado(),
      };
    } catch {
      return {
        disponivel: false,
        horas: horas.map((h) => h.inicio.toISOString()),
        porHora: horas.map(() => 0),
        errosPorHora: horas.map(() => 0),
        totais: { registradas: 0, erros4xx: 0, erros5xx: 0 },
        rotasComMaisErros: [],
        registro: this.registro.estado(),
      };
    }
  }

  async exportar(f: FiltroLogsApi, agora: Date = new Date()) {
    const linhas = await this.prisma.logRequisicao.findMany({
      where: this.montarFiltro(f, agora),
      orderBy: { criadoEm: 'desc' },
      take: LIMITE_EXPORTACAO_LOGS,
    });
    const csv = montarCsv(
      ['id', 'quando', 'metodo', 'caminho', 'status', 'duracao_ms', 'usuario_id', 'entidade', 'entidade_id', 'erro', 'ip', 'navegador'],
      linhas.map((l) => [
        l.id,
        l.criadoEm,
        l.metodo,
        l.caminho,
        l.status,
        l.duracaoMs,
        l.usuarioId,
        l.entidade ?? '',
        l.entidadeId,
        l.erro ?? '',
        l.ipAddress ?? '',
        l.userAgent ?? '',
      ]),
    );
    return { csv, linhas: linhas.length, truncado: linhas.length >= LIMITE_EXPORTACAO_LOGS };
  }

  // ------------------------------------------------------------------
  // Erros do navegador (log_navegador)
  //
  // O período vale pela hora em que o SERVIDOR recebeu (criado_em, que tem
  // índice); a hora mostrada é a do aparelho, que o serviço já corrigiu se
  // vinha absurda.
  // ------------------------------------------------------------------

  montarFiltroNavegador(
    f: FiltroLogsNavegador,
    agora: Date = new Date(),
    comTipo = true,
  ): Prisma.LogNavegadorWhereInput {
    const desde = f.desde ? new Date(f.desde) : new Date(agora.getTime() - 24 * 3_600_000);
    const ate = f.ate ? new Date(f.ate) : agora;
    const where: Prisma.LogNavegadorWhereInput = { criadoEm: { gte: desde, lte: ate } };
    if (comTipo && f.tipo && Object.prototype.hasOwnProperty.call(TIPOS_NAVEGADOR, f.tipo)) {
      where.tipo = f.tipo;
    }
    if (f.texto) where.OR = [{ mensagem: { contains: f.texto } }, { url: { contains: f.texto } }];
    if (f.tela) where.tela = { contains: f.tela };
    if (f.usuarioId) where.usuarioId = f.usuarioId;
    return where;
  }

  async listarNavegador(f: FiltroLogsNavegador, agora: Date = new Date()) {
    const pagina = f.pagina ?? 1;
    const tamanho = f.tamanho ?? 50;
    const where = this.montarFiltroNavegador(f, agora);

    try {
      // A contagem por tipo ignora o filtro de tipo: é ela que mostra, nas
      // fichas, quanto há de cada um para clicar.
      const [total, linhas, porTipo] = await Promise.all([
        this.prisma.logNavegador.count({ where }),
        this.prisma.logNavegador.findMany({
          where,
          orderBy: { criadoEm: 'desc' },
          skip: (pagina - 1) * tamanho,
          take: tamanho,
        }),
        this.prisma.logNavegador.groupBy({
          by: ['tipo'],
          where: this.montarFiltroNavegador(f, agora, false),
          _count: { _all: true },
          _sum: { ocorrencias: true },
        }),
      ]);
      const nomes = await this.nomes(linhas.map((l) => l.usuarioId));
      return {
        disponivel: true,
        motivo: null,
        registro: this.registroNavegador.estado(),
        tipos: TIPOS_NAVEGADOR,
        porTipo: Object.fromEntries(
          porTipo.map((t) => [t.tipo, { registros: t._count._all, ocorrencias: t._sum.ocorrencias ?? 0 }]),
        ),
        pagina,
        tamanho,
        total,
        itens: linhas.map((l) => ({
          id: l.id,
          em: l.ocorridoEm.toISOString(),
          recebidoEm: l.criadoEm.toISOString(),
          tipo: l.tipo,
          mensagem: l.mensagem,
          detalhe: l.detalhe,
          url: l.url,
          metodo: l.metodo,
          status: l.status,
          tela: l.tela,
          pagina: l.pagina,
          versao: l.versao,
          ocorrencias: l.ocorrencias,
          ip: l.ipAddress,
          navegador: l.userAgent,
          usuario: l.usuarioId
            ? { id: l.usuarioId, nome: nomes.get(l.usuarioId) ?? `conta #${l.usuarioId} (removida)` }
            : null,
        })),
      };
    } catch {
      return {
        disponivel: false,
        motivo:
          'A tabela log_navegador ainda não existe no banco. Rode backend/db/migration-log-navegador.sql no phpMyAdmin.',
        registro: this.registroNavegador.estado(),
        tipos: TIPOS_NAVEGADOR,
        porTipo: {},
        pagina,
        tamanho,
        total: 0,
        itens: [],
      };
    }
  }

  async exportarNavegador(f: FiltroLogsNavegador, agora: Date = new Date()) {
    const linhas = await this.prisma.logNavegador.findMany({
      where: this.montarFiltroNavegador(f, agora),
      orderBy: { criadoEm: 'desc' },
      take: LIMITE_EXPORTACAO_LOGS,
    });
    const csv = montarCsv(
      ['id', 'quando', 'recebido', 'tipo', 'mensagem', 'endereco', 'metodo', 'status', 'tela', 'pagina', 'versao', 'ocorrencias', 'usuario_id', 'ip', 'navegador', 'detalhe'],
      linhas.map((l) => [
        l.id,
        l.ocorridoEm,
        l.criadoEm,
        l.tipo,
        l.mensagem,
        l.url ?? '',
        l.metodo ?? '',
        l.status,
        l.tela ?? '',
        l.pagina ?? '',
        l.versao ?? '',
        l.ocorrencias,
        l.usuarioId,
        l.ipAddress ?? '',
        l.userAgent ?? '',
        l.detalhe ?? '',
      ]),
    );
    return { csv, linhas: linhas.length, truncado: linhas.length >= LIMITE_EXPORTACAO_LOGS };
  }

  private async nomes(ids: (number | null)[]) {
    const unicos = [...new Set(ids.filter((x): x is number => !!x))];
    if (unicos.length === 0) return new Map<number, string>();
    const pessoas = await this.prisma.usuario.findMany({
      where: { id: { in: unicos } },
      select: { id: true, nomeCompleto: true },
    });
    return new Map(pessoas.map((p) => [p.id, p.nomeCompleto]));
  }
}
