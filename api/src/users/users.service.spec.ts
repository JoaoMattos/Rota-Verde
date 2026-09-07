import { Test } from '@nestjs/testing';
import { UsersService } from './users.service';
import { PrismaService } from '../prisma/prisma.service';

/**
 * `PATCH /users/me` recebe o corpo cru. Estes testes fixam quais campos o
 * próprio usuário não pode alterar por essa rota — sobretudo `roles`, cuja
 * ausência de filtro permitia autopromoção.
 */
describe('UsersService — campos protegidos em updateProfile', () => {
  let service: UsersService;
  let dadosGravados: any;

  const prisma = {
    usuario: {
      update: jest.fn(async ({ data }: any) => {
        dadosGravados = data;
        return { id: 1, senhaHash: 'hash', ...data };
      }),
    },
  };

  beforeEach(async () => {
    jest.clearAllMocks();
    dadosGravados = undefined;
    const mod = await Test.createTestingModule({
      providers: [UsersService, { provide: PrismaService, useValue: prisma }],
    }).compile();
    service = mod.get(UsersService);
  });

  it('descarta roles enviado no corpo', async () => {
    await service.updateProfile(1, {
      nomeCompleto: 'Novo Nome',
      roles: JSON.stringify(['admin']),
    });

    expect(dadosGravados).not.toHaveProperty('roles');
    expect(dadosGravados.nomeCompleto).toBe('Novo Nome');
  });

  it.each(['senhaHash', 'id', 'email', 'empresaId', 'ativo', 'deletadoEm', 'criadoEm'])(
    'descarta %s enviado no corpo',
    async (campo) => {
      await service.updateProfile(1, { nomeCompleto: 'X', [campo]: 'valor' });
      expect(dadosGravados).not.toHaveProperty(campo);
    },
  );

  it('preserva os campos que o usuário pode editar', async () => {
    await service.updateProfile(1, {
      nomeCompleto: 'Fulano',
      telefone: '31999990000',
      sobre: 'texto',
      cep: '30000-000',
      roles: '["admin"]',
    });

    expect(dadosGravados).toEqual({
      nomeCompleto: 'Fulano',
      telefone: '31999990000',
      sobre: 'texto',
      cep: '30000-000',
    });
  });

  it('não devolve o hash da senha na resposta', async () => {
    const r = await service.updateProfile(1, { nomeCompleto: 'Fulano' });
    expect(r).not.toHaveProperty('senhaHash');
  });
});
