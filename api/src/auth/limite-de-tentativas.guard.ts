import {
  CanActivate,
  ExecutionContext,
  HttpException,
  HttpStatus,
  Injectable,
  SetMetadata,
} from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import type { Request, Response } from 'express';
import {
  AuditoriaService,
  mascararEmail,
  origemDaRequisicao,
} from '../auditoria/auditoria.service';
import {
  Bloqueio,
  LimiteDeTentativasService,
  TipoDeFalha,
} from './limite-de-tentativas.service';

const CHAVE_TIPO_DE_FALHA = 'rota-verde:tipo-de-falha';

/**
 * Marca a rota cujas falhas contam por e-mail (`login` ou `codigo`). A rota
 * sem a marca só passa pelo teto por IP.
 */
export const ContaFalhasDe = (tipo: TipoDeFalha) =>
  SetMetadata(CHAVE_TIPO_DE_FALHA, tipo);

/**
 * A porta das rotas de /auth (RNF12): confere os tetos ANTES de o serviço
 * gastar um bcrypt com a tentativa.
 *
 * A resposta de bloqueio é 429 com a mensagem em português — a web e o app
 * mostram `message` como vem —, o cabeçalho `Retry-After` em segundos e o
 * mesmo número em `tenteDeNovoEmSegundos`, para a tela não precisar ler
 * cabeçalho.
 *
 * Quem CONTA as falhas não é este guard, é o controller, que sabe se a senha
 * ou o código estavam errados. Este só lê os contadores.
 */
@Injectable()
export class LimiteDeTentativasGuard implements CanActivate {
  constructor(
    private readonly limites: LimiteDeTentativasService,
    private readonly reflector: Reflector,
    private readonly auditoria: AuditoriaService,
  ) {}

  async canActivate(contexto: ExecutionContext): Promise<boolean> {
    const http = contexto.switchToHttp();
    const req = http.getRequest<Request>();
    const origem = origemDaRequisicao(req);
    const ip = origem.ip ?? 'sem-ip';
    const tipo = this.reflector.get<TipoDeFalha | undefined>(
      CHAVE_TIPO_DE_FALHA,
      contexto.getHandler(),
    );
    const email = tipo ? (req.body as { email?: unknown } | undefined)?.email : undefined;

    const porIp = this.limites.consumirIp(ip);
    const bloqueio = porIp ?? (tipo ? this.limites.bloqueioPorFalhas(tipo, email, ip) : null);
    if (!bloqueio) return true;

    // A tentativa barrada de entrar numa conta também vai para a trilha,
    // como as outras falhas de login: é ela que mostra ao administrador que o
    // ataque continua depois do bloqueio. Barrada pelo teto de IP, não vai —
    // ali não há conta em jogo, e gravar cada martelada seria um INSERT por
    // requisição justamente quando alguém está inundando a rota.
    if (tipo === 'login' && bloqueio.motivo !== 'ip') {
      await this.auditoria.registrar({
        acao: 'login',
        entidade: 'usuario',
        entidadeId: null,
        dadosDepois: {
          resultado: 'falha',
          motivo: 'limite_de_tentativas',
          email: mascararEmail(typeof email === 'string' ? email : null),
        },
        ...origem,
      });
    }

    recusarPorBloqueio(http.getResponse<Response>(), bloqueio);
  }
}

/**
 * A resposta de todo bloqueio, a mesma nas rotas de acesso e na troca de
 * senha: 429, `Retry-After` em segundos e o mesmo número no corpo.
 */
function recusarPorBloqueio(res: Response, bloqueio: Bloqueio): never {
  const segundos = Math.ceil(bloqueio.esperaMs / 1000);
  res.setHeader('Retry-After', String(segundos));
  throw new HttpException(
    {
      statusCode: HttpStatus.TOO_MANY_REQUESTS,
      error: 'Too Many Requests',
      message: bloqueio.mensagem,
      tenteDeNovoEmSegundos: segundos,
    },
    HttpStatus.TOO_MANY_REQUESTS,
  );
}

/**
 * A porta da troca de senha do usuário logado (`PATCH /auth/senha`): cinco
 * senhas atuais erradas do mesmo usuário em 15 minutos, e a próxima tentativa
 * volta 429 antes de o serviço gastar um bcrypt com ela.
 *
 * Não cabe no `LimiteDeTentativasGuard`, que é da classe e roda ANTES do
 * `JwtAuthGuard` da rota — ali ainda não se sabe quem é o usuário. Este vai na
 * própria rota, DEPOIS do `JwtAuthGuard`: `@UseGuards(JwtAuthGuard,
 * LimiteDaTrocaDeSenhaGuard)`, nessa ordem. Como o outro, só lê o contador;
 * quem conta a senha errada é o controller.
 */
@Injectable()
export class LimiteDaTrocaDeSenhaGuard implements CanActivate {
  constructor(private readonly limites: LimiteDeTentativasService) {}

  canActivate(contexto: ExecutionContext): boolean {
    const http = contexto.switchToHttp();
    const usuario = http.getRequest<Request>().user as
      | { id?: unknown }
      | undefined;
    const usuarioId = usuario?.id;
    // Sem usuário o JwtAuthGuard já teria recusado; não há o que contar.
    if (typeof usuarioId !== 'number') return true;

    const bloqueio = this.limites.bloqueioDaTrocaDeSenha(usuarioId);
    if (!bloqueio) return true;
    recusarPorBloqueio(http.getResponse<Response>(), bloqueio);
  }
}
