import { Injectable, Logger } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

/** Chamada mais lenta que isto é gravada mesmo sendo um GET bem-sucedido. */
export const LIMITE_LENTA_MS = 2000;
const HORA_MS = 3_600_000;

export interface EntradaRequisicao {
  metodo: string;
  rota: string;
  caminho: string;
  status: number;
  duracaoMs: number;
  usuarioId: number | null;
  entidade: string | null;
  entidadeId: number | null;
  erro: string | null;
  ip: string | null;
  userAgent: string | null;
}

export interface EstadoRegistro {
  ativo: boolean;
  politica: string;
  gravarTodas: boolean;
  retencaoDias: number;
  gravadasDesdeInicio: number;
  falhasDesdeInicio: number;
  ultimaGravacao: string | null;
  ultimoErro: string | null;
}

function lerInteiro(
  valor: string | undefined,
  padrao: number,
  minimo: number,
  maximo: number,
): number {
  const n = Number(valor);
  return Number.isInteger(n) && n >= minimo && n <= maximo ? n : padrao;
}

/** O Prisma diz que a tabela não existe com o código P2021. */
function tabelaInexistente(erro: unknown): boolean {
  const e = erro as { code?: string; message?: string };
  return (
    e?.code === 'P2021' ||
    /log_requisicao.*(doesn't exist|does not exist|não existe)/i.test(
      e?.message ?? '',
    )
  );
}

/**
 * Grava as chamadas à API em `log_requisicao` (tela "Logs" do painel e
 * rastreabilidade de pedidos).
 *
 * TRÊS GARANTIAS, e é por elas que este serviço existe separado do
 * middleware:
 *
 *   1. NUNCA atrasa a resposta. A gravação acontece depois que a resposta
 *      já saiu (evento `finish`) e não é aguardada por ninguém.
 *   2. NUNCA derruba nada. Banco fora ou tabela inexistente viram um aviso
 *      no log do servidor e um estado que a tela mostra; a API segue.
 *   3. NÃO insiste no erro. Sem a tabela (migração não rodada), o registro
 *      se desliga por 10 minutos em vez de tentar um INSERT por requisição.
 *
 * O QUE grava está em `deveGravar` — e o porquê, no cabeçalho da migração.
 */
@Injectable()
export class RegistroRequisicoesService {
  private readonly logger = new Logger(RegistroRequisicoesService.name);

  readonly retencaoDias = lerInteiro(
    process.env.LOG_REQUISICOES_RETENCAO_DIAS,
    90,
    1,
    3650,
  );
  readonly gravarTodas = process.env.LOG_REQUISICOES_TODAS === 'true';

  private desligadoAte = 0;
  private ultimaLimpeza = 0;
  private gravadas = 0;
  private falhas = 0;
  private ultimaGravacao: Date | null = null;
  private ultimoErro: string | null = null;

  constructor(private readonly prisma: PrismaService) {}

  /**
   * Toda chamada que muda algo, todo erro e toda chamada lenta. GET
   * bem-sucedido só com `LOG_REQUISICOES_TODAS=true`. O próprio painel
   * consultando a si mesmo (GET /admin) nunca: ele se repete a cada 10 s.
   */
  deveGravar(metodo: string, rota: string, status: number, duracaoMs: number) {
    const m = metodo.toUpperCase();
    if (m === 'OPTIONS' || m === 'HEAD') return false;
    if (m === 'GET' && status < 400 && rota.startsWith('/api/admin')) {
      return false;
    }
    if (m !== 'GET') return true;
    if (status >= 400) return true;
    if (duracaoMs >= LIMITE_LENTA_MS) return true;
    return this.gravarTodas;
  }

  async registrar(entrada: EntradaRequisicao): Promise<void> {
    if (Date.now() < this.desligadoAte) return;

    try {
      await this.prisma.logRequisicao.create({
        data: {
          metodo: entrada.metodo.slice(0, 10),
          rota: entrada.rota.slice(0, 200),
          caminho: entrada.caminho.slice(0, 500),
          status: entrada.status,
          duracaoMs: Math.max(0, Math.round(entrada.duracaoMs)),
          usuarioId: entrada.usuarioId,
          entidade: entrada.entidade,
          entidadeId: entrada.entidadeId,
          erro: entrada.erro ? entrada.erro.slice(0, 500) : null,
          ipAddress: entrada.ip ? entrada.ip.slice(0, 45) : null,
          userAgent: entrada.userAgent ? entrada.userAgent.slice(0, 500) : null,
        },
      });
      this.gravadas += 1;
      this.ultimaGravacao = new Date();
      this.ultimoErro = null;
      await this.limparAntigas();
    } catch (erro) {
      this.falhas += 1;
      if (tabelaInexistente(erro)) {
        this.ultimoErro =
          'A tabela log_requisicao não existe no banco. Rode backend/db/migration-log-requisicao.sql.';
        this.desligadoAte = Date.now() + 10 * 60_000;
      } else {
        this.ultimoErro = (erro as Error)?.message?.slice(0, 300) ?? String(erro);
        this.desligadoAte = Date.now() + 60_000;
      }
      this.logger.warn(`Registro de requisição desligado: ${this.ultimoErro}`);
    }
  }

  estado(): EstadoRegistro {
    return {
      ativo: Date.now() >= this.desligadoAte,
      politica: this.gravarTodas
        ? 'Todas as chamadas (LOG_REQUISICOES_TODAS=true), menos o próprio painel.'
        : `Chamadas que mudam algo (POST, PUT, PATCH, DELETE), erros (4xx e 5xx) e chamadas com ${LIMITE_LENTA_MS / 1000} s ou mais.`,
      gravarTodas: this.gravarTodas,
      retencaoDias: this.retencaoDias,
      gravadasDesdeInicio: this.gravadas,
      falhasDesdeInicio: this.falhas,
      ultimaGravacao: this.ultimaGravacao?.toISOString() ?? null,
      ultimoErro: this.ultimoErro,
    };
  }

  /** No máximo uma vez por hora, apaga o que passou da retenção. */
  private async limparAntigas(): Promise<void> {
    const agora = Date.now();
    if (agora - this.ultimaLimpeza < HORA_MS) return;
    this.ultimaLimpeza = agora;
    try {
      await this.prisma.logRequisicao.deleteMany({
        where: {
          criadoEm: { lt: new Date(agora - this.retencaoDias * 24 * HORA_MS) },
        },
      });
    } catch (erro) {
      this.logger.warn(
        `Limpeza de log_requisicao falhou: ${(erro as Error)?.message}`,
      );
    }
  }
}
