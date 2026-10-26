import { Injectable, Logger } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

/** Chamada mais lenta que isto é gravada mesmo sendo um GET bem-sucedido. */
export const LIMITE_LENTA_MS = 2000;
/** Consulta idêntica (mesma pessoa, mesmo endereço) entra uma vez por janela. */
export const JANELA_REPETICAO_MS = 5 * 60_000;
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
  /**
   * Desde 24/10/2026 grava tudo. `LOG_REQUISICOES_TODAS=false` volta à
   * política enxuta de antes (só escrita, erro e lentidão).
   */
  readonly gravarTodas = process.env.LOG_REQUISICOES_TODAS !== 'false';

  /** Pessoa + endereço → quando a última consulta igual foi gravada. */
  private readonly ultimasConsultas = new Map<string, number>();
  private desligadoAte = 0;
  private ultimaLimpeza = 0;
  private gravadas = 0;
  private falhas = 0;
  private ultimaGravacao: Date | null = null;
  private ultimoErro: string | null = null;

  constructor(private readonly prisma: PrismaService) {}

  /**
   * Toda chamada, menos três que não dizem nada sobre quem usa o sistema:
   *   - o preflight do navegador (OPTIONS/HEAD);
   *   - o próprio painel consultando a si mesmo (GET /admin bem-sucedido),
   *     que se repete a cada 10 s e viraria a maior parte do registro;
   *   - a rota que recebe os erros do navegador, que já grava em
   *     `log_navegador` (contar duas vezes só esconderia o erro).
   *
   * E uma amostragem: GET bem-sucedido e rápido IDÊNTICO a um gravado há
   * menos de 5 minutos (mesma pessoa, mesmo endereço) não entra de novo. É o
   * polling das telas — notificações, conversas, coletas —, que sozinho daria
   * 8 mil linhas por usuário por dia. A primeira consulta entra sempre; erro,
   * lentidão e escrita entram todas as vezes.
   *
   * `repeticao` identifica "a mesma consulta"; sem ela, não há amostragem.
   */
  deveGravar(
    metodo: string,
    rota: string,
    status: number,
    duracaoMs: number,
    repeticao?: string,
    agora: number = Date.now(),
  ) {
    const m = metodo.toUpperCase();
    if (m === 'OPTIONS' || m === 'HEAD') return false;
    if (rota.startsWith('/api/logs/navegador')) return false;
    // O envio de posição da transportadora (um PUT a cada ~15 s por viagem)
    // não entra: encheria a tabela com uma linha por envio, por 90 dias, e o
    // que importa dele (quem aceitou compartilhar e quando) já está na trilha
    // de auditoria. O DELETE, que é a pessoa parando, entra como toda escrita.
    if (m === 'PUT' && rota.startsWith('/api/posicao')) return false;
    if (m === 'GET' && status < 400 && rota.startsWith('/api/admin')) {
      return false;
    }
    if (m !== 'GET') return true;
    if (status >= 400) return true;
    if (duracaoMs >= LIMITE_LENTA_MS) return true;
    if (!this.gravarTodas) return false;
    return repeticao ? this.primeiraNaJanela(repeticao, agora) : true;
  }

  private primeiraNaJanela(chave: string, agora: number): boolean {
    const ultima = this.ultimasConsultas.get(chave);
    if (ultima !== undefined && agora - ultima < JANELA_REPETICAO_MS) return false;
    this.ultimasConsultas.set(chave, agora);
    if (this.ultimasConsultas.size > 20_000) {
      for (const [k, t] of this.ultimasConsultas) {
        if (agora - t >= JANELA_REPETICAO_MS) this.ultimasConsultas.delete(k);
      }
    }
    return true;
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
        ? `Todas as chamadas. A mesma consulta repetida (mesma pessoa, mesmo endereço, sem erro) entra uma vez a cada ${JANELA_REPETICAO_MS / 60_000} minutos; as consultas do próprio painel não entram.`
        : `Chamadas que mudam algo (POST, PUT, PATCH, DELETE), erros (4xx e 5xx) e chamadas com ${LIMITE_LENTA_MS / 1000} s ou mais (LOG_REQUISICOES_TODAS=false).`,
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
