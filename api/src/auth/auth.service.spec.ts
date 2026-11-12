import { Test } from '@nestjs/testing';
import { JwtService } from '@nestjs/jwt';
import { BadRequestException } from '@nestjs/common';
import { AuthService } from './auth.service';
import { PrismaService } from '../prisma/prisma.service';
import { GeocodingService } from '../geocoding/geocoding.service';
import { AuditoriaService } from '../auditoria/auditoria.service';

/**
 * Cobre a resolução de perfis e papéis no cadastro, e o vínculo com a empresa
 * criada para pessoa jurídica.
 */
describe('AuthService — cadastro por perfil de atuação', () => {
  let service: AuthService;
  let usuarioCriado: any;
  let empresaCriada: any;
  let empresaExistente: any;

  const tx = {
    empresa: {
      findUnique: jest.fn(async () => empresaExistente),
      create: jest.fn(async ({ data }: any) => {
        empresaCriada = data;
        return { id: 99, ...data };
      }),
    },
    usuario: {
      create: jest.fn(async ({ data }: any) => {
        usuarioCriado = data;
        return { id: 1, senhaHash: 'hash', ...data };
      }),
    },
  };

  const prisma = {
    usuario: { findUnique: jest.fn(async () => null) },
    $transaction: jest.fn(async (fn: any) => fn(tx)),
  };

  const base = {
    nomeCompleto: 'Empresa Teste',
    email: 'teste@exemplo.com',
    password: 'Senha@123',
    endereco: 'Rua Um',
    cep: '30000-000',
    numero: '10',
  };

  beforeEach(async () => {
    usuarioCriado = undefined;
    empresaCriada = undefined;
    empresaExistente = null;
    jest.clearAllMocks();

    const mod = await Test.createTestingModule({
      providers: [
        AuthService,
        { provide: PrismaService, useValue: prisma },
        { provide: JwtService, useValue: { sign: () => 'token' } },
        // Sem coordenada resolvida: o cadastro deve seguir mesmo assim
        { provide: GeocodingService, useValue: { geocodificar: jest.fn(async () => null) } },
        { provide: AuditoriaService, useValue: { registrar: jest.fn() } },
      ],
    }).compile();

    service = mod.get(AuthService);
  });

  const rolesDoUsuario = () => JSON.parse(usuarioCriado.roles);

  it('mantém o comportamento anterior quando o cadastro não informa perfis', async () => {
    await service.register({ ...base, userType: 'Pessoa Fisica' } as any);
    expect(rolesDoUsuario()).toEqual(['gerador']);
  });

  it('mantém o papel de empresa para pessoa jurídica sem perfis informados', async () => {
    await service.register({ ...base, userType: 'Empresa' } as any);
    expect(rolesDoUsuario()).toEqual(expect.arrayContaining(['gerador', 'empresa']));
  });

  it('concede o papel de transportadora quando o perfil é escolhido', async () => {
    await service.register({
      ...base,
      userType: 'Empresa',
      cnpj: '11.111.111/0001-11',
      perfis: ['transportadora'],
    } as any);

    expect(rolesDoUsuario()).toContain('transportadora');
    expect(rolesDoUsuario()).not.toContain('gerador');
  });

  it('concede compra e transporte à cooperativa', async () => {
    await service.register({
      ...base,
      userType: 'Empresa',
      cnpj: '22.222.222/0001-22',
      perfis: ['cooperativa'],
    } as any);

    expect(rolesDoUsuario()).toEqual(
      expect.arrayContaining(['cooperativa', 'comprador', 'transportadora']),
    );
  });

  it('aceita mais de um perfil sem duplicar papéis', async () => {
    await service.register({
      ...base,
      userType: 'Empresa',
      cnpj: '33.333.333/0001-33',
      perfis: ['geradora', 'compradora', 'geradora'],
    } as any);

    const roles = rolesDoUsuario();
    expect(roles).toEqual(expect.arrayContaining(['gerador', 'comprador']));
    expect(new Set(roles).size).toBe(roles.length);
  });

  it('recusa perfil desconhecido', async () => {
    await expect(
      service.register({
        ...base,
        userType: 'Empresa',
        perfis: ['reciclador'],
      } as any),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('grava o perfil escolhido no tipo da empresa criada', async () => {
    await service.register({
      ...base,
      userType: 'Empresa',
      cnpj: '44.444.444/0001-44',
      razaoSocial: 'Transportes Exemplo LTDA',
      perfis: ['transportadora'],
    } as any);

    expect(empresaCriada.tipo).toBe('transportadora');
    expect(empresaCriada.razaoSocial).toBe('Transportes Exemplo LTDA');
    expect(usuarioCriado.empresaId).toBe(99);
  });

  it('reaproveita empresa já cadastrada com o mesmo CNPJ', async () => {
    empresaExistente = { id: 7, cnpj: '55.555.555/0001-55' };

    await service.register({
      ...base,
      userType: 'Empresa',
      cnpj: '55.555.555/0001-55',
      perfis: ['compradora'],
    } as any);

    expect(tx.empresa.create).not.toHaveBeenCalled();
    expect(usuarioCriado.empresaId).toBe(7);
  });

  it('não cria empresa para pessoa física', async () => {
    await service.register({
      ...base,
      userType: 'Pessoa Fisica',
      cpf: '111.222.333-44',
      perfis: ['transportadora'],
    } as any);

    expect(tx.empresa.create).not.toHaveBeenCalled();
    expect(usuarioCriado.empresaId).toBeNull();
    expect(rolesDoUsuario()).toEqual(['transportadora']);
  });
});
