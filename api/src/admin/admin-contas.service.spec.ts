import {
  BadRequestException,
  ForbiddenException,
  NotFoundException,
  ValidationPipe,
} from '@nestjs/common';
import {
  AdminContasService,
  mascararCpf,
  papeisAposEdicao,
} from './admin-contas.service';
import { AlterarSituacaoContaDto } from './dto/gestao-admin.dto';

describe('mascararCpf', () => {
  it('mostra só o final', () => {
    expect(mascararCpf('123.456.789-00')).toBe('***.***.789-00');
    expect(mascararCpf('12345678900')).toBe('***.***.789-00');
  });
  it('vazio continua vazio; formato estranho não vaza', () => {
    expect(mascararCpf(null)).toBeNull();
    expect(mascararCpf('123')).toBe('***');
  });
});

describe('papeisAposEdicao', () => {
  it('troca os papéis de operação e preserva admin', () => {
    expect(papeisAposEdicao('["gerador","admin"]', ['comprador', 'transportadora'])).toEqual([
      'comprador',
      'transportadora',
      'admin',
    ]);
  });
  it('nunca CONCEDE admin, mesmo se pedido', () => {
    expect(papeisAposEdicao('["gerador"]', ['admin', 'comprador'])).toEqual(['comprador']);
  });
  it('remove repetidos e papéis desconhecidos', () => {
    expect(papeisAposEdicao(['gerador'], ['gerador', 'gerador', 'hacker'])).toEqual(['gerador']);
  });
});

describe('AdminContasService — ações', () => {
  function montar(contas: Record<number, any>, todas: any[] = Object.values(contas)) {
    const prisma: any = {
      usuario: {
        findUnique: jest.fn(async ({ where }: any) => contas[where.id] ?? null),
        findMany: jest.fn(async () => todas),
        update: jest.fn(async ({ where, data }: any) => ({ ...contas[where.id], ...data })),
      },
    };
    const auditoria = { registrar: jest.fn(async () => undefined) };
    return { prisma, auditoria, servico: new AdminContasService(prisma, auditoria as any) };
  }

  it('suspende, grava antes/depois com motivo e autor', async () => {
    const { servico, prisma, auditoria } = montar({
      5: { id: 5, ativo: true, roles: '["gerador"]' },
    });
    const r = await servico.alterarSituacao(1, 5, false, 'documentos falsos', {
      ip: '1.1.1.1',
      userAgent: 'UA',
    });

    expect(r).toEqual({ id: 5, ativo: false, alterado: true });
    expect(prisma.usuario.update).toHaveBeenCalledWith({ where: { id: 5 }, data: { ativo: false } });
    expect(auditoria.registrar).toHaveBeenCalledWith(
      expect.objectContaining({
        usuarioId: 1,
        acao: 'atualizar',
        entidade: 'usuario',
        entidadeId: 5,
        dadosAntes: { ativo: true },
        dadosDepois: expect.objectContaining({ ativo: false, motivo: 'documentos falsos' }),
        ip: '1.1.1.1',
      }),
    );
  });

  it('não deixa suspender a própria conta', async () => {
    const { servico } = montar({ 1: { id: 1, ativo: true, roles: '["admin"]' } });
    await expect(servico.alterarSituacao(1, 1, false, 'teste')).rejects.toBeInstanceOf(
      ForbiddenException,
    );
  });

  it('não deixa suspender o ÚLTIMO administrador ativo', async () => {
    const { servico, prisma } = montar({
      1: { id: 1, ativo: true, roles: '["gerador"]' },
      2: { id: 2, ativo: true, roles: '["admin"]' },
    });
    await expect(servico.alterarSituacao(1, 2, false, 'motivo')).rejects.toBeInstanceOf(
      BadRequestException,
    );
    expect(prisma.usuario.update).not.toHaveBeenCalled();
  });

  it('pedir a situação que já está não grava nada', async () => {
    const { servico, prisma, auditoria } = montar({ 5: { id: 5, ativo: true, roles: '[]' } });
    const r = await servico.alterarSituacao(1, 5, true, '');
    expect(r.alterado).toBe(false);
    expect(prisma.usuario.update).not.toHaveBeenCalled();
    expect(auditoria.registrar).not.toHaveBeenCalled();
  });

  it('conta inexistente responde 404', async () => {
    const { servico } = montar({});
    await expect(servico.alterarSituacao(1, 99, false, 'motivo')).rejects.toBeInstanceOf(
      NotFoundException,
    );
  });

  it('edita papéis no formato do cadastro e deixa trilha', async () => {
    const { servico, prisma, auditoria } = montar({
      7: { id: 7, roles: '["gerador"]' },
    });
    const r = await servico.alterarPapeis(1, 7, ['gerador', 'transportadora']);

    expect(r).toEqual({ id: 7, papeis: ['gerador', 'transportadora'], alterado: true });
    expect(prisma.usuario.update).toHaveBeenCalledWith({
      where: { id: 7 },
      data: { roles: JSON.stringify(['gerador', 'transportadora']) },
    });
    expect((auditoria.registrar.mock.calls[0] as any)[0]).toMatchObject({
      dadosAntes: { papeis: ['gerador'] },
      dadosDepois: { papeis: ['gerador', 'transportadora'] },
    });
  });

  it('recusa pedir admin pelo painel, com o caminho certo na mensagem', async () => {
    const { servico } = montar({ 7: { id: 7, roles: '["gerador"]' } });
    await expect(servico.alterarPapeis(1, 7, ['admin'])).rejects.toThrow('admin:criar');
  });

  it('recusa deixar a conta sem papel de operação', async () => {
    const { servico } = montar({ 7: { id: 7, roles: '["gerador"]' } });
    await expect(servico.alterarPapeis(1, 7, [])).rejects.toBeInstanceOf(BadRequestException);
  });
});

describe('AlterarSituacaoContaDto', () => {
  const pipe = new ValidationPipe({
    whitelist: true,
    transform: true,
    transformOptions: { enableImplicitConversion: true },
  });
  const rodar = (valor: any) =>
    pipe.transform(valor, { type: 'body', metatype: AlterarSituacaoContaDto } as any);

  it('suspender sem motivo é recusado', async () => {
    await expect(rodar({ ativo: false })).rejects.toThrow();
    await expect(rodar({ ativo: false, motivo: '  ab ' })).rejects.toThrow();
  });

  it('reativar não exige motivo', async () => {
    const r: any = await rodar({ ativo: true });
    expect(r.ativo).toBe(true);
  });

  it('suspender com motivo passa, sem espaços nas pontas', async () => {
    const r: any = await rodar({ ativo: false, motivo: '  documentos falsos  ' });
    expect(r.motivo).toBe('documentos falsos');
  });
});
