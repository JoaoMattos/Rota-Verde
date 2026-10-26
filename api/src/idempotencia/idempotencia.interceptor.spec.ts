import {
  BadRequestException,
  ConflictException,
  ExecutionContext,
  UnprocessableEntityException,
} from '@nestjs/common';
import { HTTP_CODE_METADATA } from '@nestjs/common/constants';
import { lastValueFrom, of, throwError } from 'rxjs';
import { IdempotenciaInterceptor } from './idempotencia.interceptor';
import { IdempotenciaService } from './idempotencia.service';

const CHAVE = 'a1b2c3d4-e5f6-4789-abcd-0123456789ab';

/** Um serviço de verdade sobre um banco de mentira mínimo. */
function servicoReal() {
  const linhas: any[] = [];
  let proximo = 1;
  const prisma = {
    chaveIdempotencia: {
      create: jest.fn(async ({ data }: any) => {
        if (
          linhas.some(
            (l) => l.usuarioId === data.usuarioId && l.chave === data.chave,
          )
        ) {
          const e: any = new Error('dup');
          e.code = 'P2002';
          throw e;
        }
        const l = { id: proximo++, status: null, resposta: null, ...data };
        linhas.push(l);
        return { id: l.id };
      }),
      findUnique: jest.fn(async ({ where }: any) => {
        const { usuarioId, chave } = where.usuarioId_chave;
        return (
          linhas.find((l) => l.usuarioId === usuarioId && l.chave === chave) ??
          null
        );
      }),
      update: jest.fn(async ({ where, data }: any) => {
        Object.assign(
          linhas.find((l) => l.id === where.id),
          data,
        );
      }),
      deleteMany: jest.fn(async ({ where }: any) => {
        for (let i = linhas.length - 1; i >= 0; i--) {
          if (where.id !== undefined && linhas[i].id === where.id) {
            linhas.splice(i, 1);
          }
        }
        return { count: 0 };
      }),
    },
  };
  return { servico: new IdempotenciaService(prisma as any), linhas, prisma };
}

function contexto(
  req: Record<string, any>,
  opcoes: { httpCode?: number } = {},
) {
  const cabecalhos: Record<string, string> = {};
  const res = {
    setHeader: (k: string, v: string) => {
      cabecalhos[k] = v;
    },
  };
  const handler = function rota() {};
  if (opcoes.httpCode !== undefined) {
    Reflect.defineMetadata(HTTP_CODE_METADATA, opcoes.httpCode, handler);
  }
  const ctx = {
    getType: () => 'http',
    getHandler: () => handler,
    switchToHttp: () => ({ getRequest: () => req, getResponse: () => res }),
  } as unknown as ExecutionContext;
  return { ctx, cabecalhos };
}

const requisicao = (sobre: Record<string, any> = {}) => ({
  method: 'POST',
  originalUrl: '/api/mensagens/12?x=1',
  headers: { 'idempotency-key': CHAVE },
  body: { texto: 'oi' },
  user: { id: 7 },
  ...sobre,
});

describe('IdempotenciaInterceptor', () => {
  it('sem o cabeçalho, não faz nada (a web segue como sempre)', async () => {
    const { servico, prisma } = servicoReal();
    const i = new IdempotenciaInterceptor(servico);
    const handle = jest.fn(() => of({ ok: 1 }));
    const { ctx } = contexto(requisicao({ headers: {} }));

    const r = await lastValueFrom(await i.intercept(ctx, { handle }));

    expect(r).toEqual({ ok: 1 });
    expect(prisma.chaveIdempotencia.create).not.toHaveBeenCalled();
  });

  it('GET nunca participa, mesmo com o cabeçalho', async () => {
    const { servico, prisma } = servicoReal();
    const i = new IdempotenciaInterceptor(servico);
    const { ctx } = contexto(requisicao({ method: 'GET' }));
    await lastValueFrom(await i.intercept(ctx, { handle: () => of(1) }));
    expect(prisma.chaveIdempotencia.create).not.toHaveBeenCalled();
  });

  it('sem usuário autenticado, não faz nada', async () => {
    const { servico, prisma } = servicoReal();
    const i = new IdempotenciaInterceptor(servico);
    const { ctx } = contexto(requisicao({ user: undefined }));
    await lastValueFrom(await i.intercept(ctx, { handle: () => of(1) }));
    expect(prisma.chaveIdempotencia.create).not.toHaveBeenCalled();
  });

  it('chave malformada é 400', async () => {
    const { servico } = servicoReal();
    const i = new IdempotenciaInterceptor(servico);
    const { ctx } = contexto(
      requisicao({ headers: { 'idempotency-key': 'curta' } }),
    );
    expect(() => i.intercept(ctx, { handle: () => of(1) })).toThrow(
      BadRequestException,
    );
  });

  it('o reenvio recebe a mesma resposta e a operação roda UMA vez', async () => {
    const { servico } = servicoReal();
    const i = new IdempotenciaInterceptor(servico);
    const operacao = jest.fn(() => of({ id: 99, texto: 'oi' }));

    const primeira = contexto(requisicao());
    const a = await lastValueFrom(
      await i.intercept(primeira.ctx, { handle: operacao }),
    );
    // A conexão caiu: o aplicativo manda de novo, com a mesma chave.
    const segunda = contexto(requisicao());
    const b = await lastValueFrom(
      await i.intercept(segunda.ctx, { handle: operacao }),
    );

    expect(a).toEqual({ id: 99, texto: 'oi' });
    expect(b).toEqual({ id: 99, texto: 'oi' });
    expect(operacao).toHaveBeenCalledTimes(1);
    expect(segunda.cabecalhos['Idempotency-Replayed']).toBe('true');
    expect(primeira.cabecalhos['Idempotency-Replayed']).toBeUndefined();
  });

  it('guarda o status que o Nest vai usar (201 no POST, @HttpCode quando há)', async () => {
    const { servico, linhas } = servicoReal();
    const i = new IdempotenciaInterceptor(servico);

    await lastValueFrom(
      await i.intercept(contexto(requisicao()).ctx, { handle: () => of({}) }),
    );
    expect(linhas[0].status).toBe(201);

    await lastValueFrom(
      await i.intercept(
        contexto(
          requisicao({
            method: 'PATCH',
            headers: { 'idempotency-key': 'b'.repeat(20) },
          }),
        ).ctx,
        { handle: () => of({}) },
      ),
    );
    expect(linhas[1].status).toBe(200);

    await lastValueFrom(
      await i.intercept(
        contexto(
          requisicao({ headers: { 'idempotency-key': 'c'.repeat(20) } }),
          { httpCode: 202 },
        ).ctx,
        { handle: () => of({}) },
      ),
    );
    expect(linhas[2].status).toBe(202);
  });

  it('a operação que falha não é lembrada: o reenvio executa de novo', async () => {
    const { servico, linhas } = servicoReal();
    const i = new IdempotenciaInterceptor(servico);

    const falha = new BadRequestException('Não é possível agora');
    await expect(
      lastValueFrom(
        await i.intercept(contexto(requisicao()).ctx, {
          handle: () => throwError(() => falha),
        }),
      ),
    ).rejects.toBe(falha);
    expect(linhas).toHaveLength(0);

    const r = await lastValueFrom(
      await i.intercept(contexto(requisicao()).ctx, {
        handle: () => of({ ok: true }),
      }),
    );
    expect(r).toEqual({ ok: true });
  });

  it('enquanto a original roda, o reenvio leva 409 com Retry-After', async () => {
    const { servico } = servicoReal();
    const i = new IdempotenciaInterceptor(servico);
    await servico.reservar(7, CHAVE, 'POST', '/api/mensagens/12', {
      texto: 'oi',
    });

    const { ctx, cabecalhos } = contexto(requisicao());
    await expect(
      lastValueFrom(await i.intercept(ctx, { handle: () => of(1) })),
    ).rejects.toBeInstanceOf(ConflictException);
    expect(cabecalhos['Retry-After']).toBe('2');
  });

  it('a mesma chave com outro corpo é 422', async () => {
    const { servico } = servicoReal();
    const i = new IdempotenciaInterceptor(servico);
    await lastValueFrom(
      await i.intercept(contexto(requisicao()).ctx, { handle: () => of({}) }),
    );

    const { ctx } = contexto(requisicao({ body: { texto: 'outra coisa' } }));
    await expect(
      lastValueFrom(await i.intercept(ctx, { handle: () => of({}) })),
    ).rejects.toBeInstanceOf(UnprocessableEntityException);
  });

  it('sem a tabela, a requisição segue como se não houvesse chave', async () => {
    const { servico, prisma } = servicoReal();
    prisma.chaveIdempotencia.create.mockImplementation(async () => {
      const e: any = new Error('tabela não existe');
      e.code = 'P2021';
      throw e;
    });
    const i = new IdempotenciaInterceptor(servico);
    const operacao = jest.fn(() => of({ ok: true }));

    const r = await lastValueFrom(
      await i.intercept(contexto(requisicao()).ctx, { handle: operacao }),
    );
    expect(r).toEqual({ ok: true });
    expect(operacao).toHaveBeenCalledTimes(1);
  });

  it('pessoas diferentes com a mesma chave não se enxergam', async () => {
    const { servico } = servicoReal();
    const i = new IdempotenciaInterceptor(servico);
    const operacao = jest.fn((id: number) => of({ dono: id }));

    const a = await lastValueFrom(
      await i.intercept(contexto(requisicao({ user: { id: 7 } })).ctx, {
        handle: () => operacao(7),
      }),
    );
    const b = await lastValueFrom(
      await i.intercept(contexto(requisicao({ user: { id: 8 } })).ctx, {
        handle: () => operacao(8),
      }),
    );
    expect(a).toEqual({ dono: 7 });
    expect(b).toEqual({ dono: 8 });
  });
});
