import { Injectable, Logger } from '@nestjs/common';
import { LogAcao, Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';

/**
 * De onde veio a requisição. Os dois campos existem na tabela
 * `log_auditoria` desde o primeiro schema e nunca foram preenchidos.
 */
export interface OrigemRequisicao {
  ip: string | null;
  userAgent: string | null;
}

export interface RegistroAuditoria {
  /** Quem agiu. Nulo quando ninguém está autenticado (login que falhou). */
  usuarioId?: number | null;
  acao: LogAcao;
  /** Nome da entidade afetada, em minúsculas: `usuario`, `pagamento`... */
  entidade: string;
  entidadeId?: number | null;
  dadosAntes?: unknown;
  dadosDepois?: unknown;
  ip?: string | null;
  userAgent?: string | null;
}

/**
 * Chaves cujo valor nunca entra na trilha. A trilha é lida por quem
 * administra o sistema, e um segredo gravado ali passa a viver num segundo
 * lugar — com a diferença de que ninguém pensa em protegê-lo.
 */
const CHAVE_SENSIVEL =
  /senha|password|token|secret|segredo|authorization|cookie|cartao|cvv/i;

/**
 * Prepara um valor para ir ao JSON da trilha: remove segredos, converte o que
 * o JSON não representa (Date, Decimal, bigint) e corta a profundidade.
 */
export function sanitizarParaAuditoria(
  valor: unknown,
  profundidade = 0,
): unknown {
  if (valor === null || valor === undefined) return valor;
  if (typeof valor === 'bigint') return Number(valor);
  if (typeof valor !== 'object') return valor;
  if (profundidade > 6) return '[profundo demais]';

  // Date e Decimal (Prisma) sabem se serializar; é o que o JSON.stringify faria.
  const comJson = valor as { toJSON?: () => unknown };
  if (typeof comJson.toJSON === 'function') {
    return sanitizarParaAuditoria(comJson.toJSON(), profundidade + 1);
  }

  if (Array.isArray(valor)) {
    return valor.map((v) => sanitizarParaAuditoria(v, profundidade + 1));
  }

  const saida: Record<string, unknown> = {};
  for (const [chave, v] of Object.entries(valor as Record<string, unknown>)) {
    saida[chave] = CHAVE_SENSIVEL.test(chave)
      ? '[oculto]'
      : sanitizarParaAuditoria(v, profundidade + 1);
  }
  return saida;
}

/**
 * `tiago.barros@gmail.com` vira `t***@gmail.com`.
 *
 * Tentativa de login com e-mail que não existe é exatamente o sinal que a
 * trilha precisa guardar — mas o e-mail digitado pode ser de uma pessoa real
 * que errou o próprio endereço, e ele não precisa ficar inteiro para o sinal
 * valer.
 */
export function mascararEmail(email: string | null | undefined): string {
  if (!email) return '***';
  const arroba = email.indexOf('@');
  if (arroba < 1) return '***';
  return `${email.slice(0, 1)}***${email.slice(arroba)}`;
}

/**
 * Lê IP e navegador de uma requisição Express.
 *
 * O IP é o `req.ip`, que o Express já resolveu atrás do proxy da Render com o
 * `trust proxy` de `main.ts` (ver `proxy-confiavel.ts`). O `X-Forwarded-For`
 * NÃO é lido aqui: o começo dele quem escreve é o cliente, e era por ali que
 * um script inventava um IP por tentativa e fugia do limite de login. Este é o
 * único lugar que lê o IP — limite de tentativas, trilha de auditoria,
 * registro de requisições e cota do registro do navegador passam todos por
 * aqui.
 *
 * Aceita qualquer objeto no formato mínimo para poder ser chamado de teste sem
 * montar uma requisição.
 */
export function origemDaRequisicao(req: {
  headers?: Record<string, string | string[] | undefined>;
  ip?: string;
  socket?: { remoteAddress?: string };
}): OrigemRequisicao {
  const ip = req.ip || req.socket?.remoteAddress || null;

  const ua = req.headers?.['user-agent'];
  const userAgent = (Array.isArray(ua) ? ua[0] : ua) || null;

  return {
    ip: ip ? ip.slice(0, 45) : null,
    userAgent: userAgent ? userAgent.slice(0, 500) : null,
  };
}

/**
 * Escreve na trilha de auditoria (RNF14).
 *
 * `registrar` NUNCA LANÇA. A trilha é um efeito colateral da operação, não
 * parte dela: um banco que recusa o INSERT do log não pode impedir alguém de
 * entrar no sistema nem desfazer um pagamento já feito. O custo é aceito
 * conscientemente — uma falha aqui vira aviso no log do servidor, não erro
 * para o usuário —, e o aviso é o que permite notar que a trilha tem furo.
 */
@Injectable()
export class AuditoriaService {
  private readonly logger = new Logger(AuditoriaService.name);

  constructor(private readonly prisma: PrismaService) {}

  async registrar(registro: RegistroAuditoria): Promise<void> {
    try {
      await this.prisma.logAuditoria.create({
        data: {
          usuarioId: registro.usuarioId ?? null,
          acao: registro.acao,
          entidade: registro.entidade.slice(0, 100),
          entidadeId: registro.entidadeId ?? null,
          dadosAntes:
            registro.dadosAntes === undefined
              ? undefined
              : (sanitizarParaAuditoria(
                  registro.dadosAntes,
                ) as Prisma.InputJsonValue),
          dadosDepois:
            registro.dadosDepois === undefined
              ? undefined
              : (sanitizarParaAuditoria(
                  registro.dadosDepois,
                ) as Prisma.InputJsonValue),
          ipAddress: registro.ip ?? null,
          userAgent: registro.userAgent ?? null,
        },
      });
    } catch (erro) {
      this.logger.warn(
        `Falha ao gravar a trilha (${registro.acao} ${registro.entidade}): ${
          erro instanceof Error ? erro.message : String(erro)
        }`,
      );
    }
  }
}
