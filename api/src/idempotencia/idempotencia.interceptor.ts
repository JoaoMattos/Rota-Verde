import {
  BadRequestException,
  CallHandler,
  ConflictException,
  ExecutionContext,
  Injectable,
  NestInterceptor,
  UnprocessableEntityException,
} from '@nestjs/common';
import { HTTP_CODE_METADATA } from '@nestjs/common/constants';
import { Observable, catchError, from, mergeMap, of } from 'rxjs';
import { IdempotenciaService } from './idempotencia.service';

const METODOS_QUE_ESCREVEM = ['POST', 'PUT', 'PATCH', 'DELETE'];

/**
 * Aplica a chave de idempotência (`Idempotency-Key`) às rotas que escrevem.
 *
 * Roda **depois** dos guards, então `req.user` já existe: só requisição
 * autenticada participa, e a chave é sempre lida junto com o usuário. Sem o
 * cabeçalho, nada muda: a web e qualquer outro cliente seguem exatamente como
 * antes.
 *
 * Global de propósito: a fila do aplicativo reenvia ações de rotas diferentes
 * (mensagem, recebimento, início de viagem) e não faz sentido cada controlador
 * lembrar de aderir.
 */
@Injectable()
export class IdempotenciaInterceptor implements NestInterceptor {
  constructor(private readonly idempotencia: IdempotenciaService) {}

  intercept(
    context: ExecutionContext,
    next: CallHandler,
  ): Observable<unknown> | Promise<Observable<unknown>> {
    if (context.getType() !== 'http') return next.handle();
    const http = context.switchToHttp();
    const req = http.getRequest();
    const res = http.getResponse();

    if (!METODOS_QUE_ESCREVEM.includes(String(req.method).toUpperCase())) {
      return next.handle();
    }
    const cabecalho = req.headers?.['idempotency-key'];
    if (cabecalho === undefined) return next.handle();

    const usuarioId = req.user?.id;
    if (typeof usuarioId !== 'number') return next.handle();

    if (!this.idempotencia.chaveValida(cabecalho)) {
      throw new BadRequestException(
        'Idempotency-Key inválida: use de 16 a 64 letras, números, "-" ou "_".',
      );
    }

    // O corpo já foi lido e validado pelos pipes de entrada; o caminho é o da
    // requisição real, sem a query string.
    const caminho = String(req.originalUrl ?? req.url ?? '').split('?')[0];
    const statusPrevisto = this.statusPrevisto(context, String(req.method));

    return from(
      this.idempotencia.reservar(
        usuarioId,
        cabecalho,
        String(req.method),
        caminho,
        req.body,
      ),
    ).pipe(
      mergeMap((reserva) => {
        switch (reserva.tipo) {
          case 'desligada':
            return next.handle();
          case 'conflito':
            throw new UnprocessableEntityException(
              'Esta Idempotency-Key já foi usada em outra requisição.',
            );
          case 'em_andamento':
            res.setHeader?.('Retry-After', '2');
            throw new ConflictException(
              'A requisição original ainda está em andamento. Tente de novo em instantes.',
            );
          case 'repetida':
            res.setHeader?.('Idempotency-Replayed', 'true');
            return of(reserva.corpo);
          case 'nova':
            return next.handle().pipe(
              mergeMap(async (corpo) => {
                await this.idempotencia.concluir(
                  reserva.id,
                  statusPrevisto,
                  corpo,
                );
                return corpo;
              }),
              catchError(async (erro) => {
                await this.idempotencia.liberar(reserva.id);
                throw erro;
              }),
            );
        }
      }),
    );
  }

  /**
   * O código HTTP que o Nest vai usar: o do `@HttpCode` da rota ou, sem ele,
   * 201 para POST e 200 para os demais. Dentro do interceptor a resposta ainda
   * não recebeu o código final.
   */
  private statusPrevisto(context: ExecutionContext, metodo: string): number {
    const definido = Reflect.getMetadata(
      HTTP_CODE_METADATA,
      context.getHandler(),
    );
    if (typeof definido === 'number') return definido;
    return metodo.toUpperCase() === 'POST' ? 201 : 200;
  }
}
