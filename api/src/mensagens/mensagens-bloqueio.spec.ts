import { Test } from '@nestjs/testing';
import { NotFoundException } from '@nestjs/common';
import { MensagensService } from './mensagens.service';
import { PrismaService } from '../prisma/prisma.service';
import { BloqueiosService } from '../bloqueios/bloqueios.service';

/**
 * O que o bloqueio muda no chat.
 *
 * Quem bloqueou alguém não lê o que essa pessoa escreve (conversa, delta do
 * polling, não lidas, prévia, anexo e recibo de leitura), mas mantém as
 * linhas de evento do sistema, e quem foi bloqueado não percebe nada: enviar
 * continua funcionando.
 *
 * O prisma aqui é um dublê, então estes testes provam o FILTRO que vai para o
 * banco, não o SQL. O ponto delicado do filtro (mensagem de autor removido,
 * `remetente_id` NULO, não pode sumir) está descrito em
 * `visiveisParaQuemBloqueou`.
 */
describe('MensagensService — bloqueio de pessoas', () => {
  const EU = 10; // gerador
  const BLOQUEADO = 20; // comprador
  const OUTRO = 30; // transportadora

  /** O filtro exato que o serviço manda ao banco para esconder o bloqueado. */
  const FILTRO = {
    OR: [
      { tipo: 'sistema' },
      { remetenteId: null },
      { remetenteId: { notIn: [BLOQUEADO] } },
    ],
  };

  let service: MensagensService;
  let coleta: any;

  const prisma = {
    coleta: {
      findUnique: jest.fn(),
      findMany: jest.fn(),
    },
    mensagem: {
      findMany: jest.fn(),
      findUnique: jest.fn(),
      create: jest.fn(),
      groupBy: jest.fn(),
    },
    conversaLeitura: {
      upsert: jest.fn(),
      findMany: jest.fn(),
    },
    usuario: { findMany: jest.fn() },
  };
  const bloqueios = { idsBloqueadosPor: jest.fn() };

  const parte = (id: number) => ({
    id,
    nomeCompleto: `Pessoa ${id}`,
    avatarUrl: null,
  });

  /** Uma linha de `coleta.findMany` do jeito que `listarConversas` consome. */
  const linhaDaLista = (
    id: number,
    partes: { gerador: number; comprador: number | null; transportadora: number | null },
  ) => ({
    id,
    status: 'agendada',
    atualizadoEm: new Date('2026-10-20T10:00:00Z'),
    geradorId: partes.gerador,
    compradorId: partes.comprador,
    transportadoraId: partes.transportadora,
    materiais: [],
    gerador: parte(partes.gerador),
    comprador: partes.comprador ? parte(partes.comprador) : null,
    transportadora: partes.transportadora ? parte(partes.transportadora) : null,
    mensagens: [],
    conversaLeituras: [],
  });

  beforeEach(async () => {
    jest.resetAllMocks();
    coleta = {
      id: 1,
      geradorId: EU,
      compradorId: BLOQUEADO,
      transportadoraId: OUTRO,
    };
    prisma.coleta.findUnique.mockImplementation(async () => coleta);
    prisma.coleta.findMany.mockResolvedValue([]);
    prisma.mensagem.findMany.mockResolvedValue([]);
    prisma.mensagem.groupBy.mockResolvedValue([]);
    prisma.mensagem.create.mockImplementation(async ({ data }: any) => ({
      id: 1,
      ...data,
    }));
    prisma.conversaLeitura.upsert.mockResolvedValue({
      id: 1,
      ultimaLeituraEm: new Date(),
    });
    prisma.conversaLeitura.findMany.mockResolvedValue([]);
    prisma.usuario.findMany.mockResolvedValue([]);
    bloqueios.idsBloqueadosPor.mockResolvedValue([BLOQUEADO]);

    const mod = await Test.createTestingModule({
      providers: [
        MensagensService,
        { provide: PrismaService, useValue: prisma },
        { provide: BloqueiosService, useValue: bloqueios },
      ],
    }).compile();
    service = mod.get(MensagensService);
  });

  describe('abrir a conversa', () => {
    it('filtra as mensagens de gente da pessoa bloqueada', async () => {
      await service.findByColeta(1, EU);

      expect(prisma.mensagem.findMany).toHaveBeenCalledWith(
        expect.objectContaining({ where: { coletaId: 1, AND: [FILTRO] } }),
      );
    });

    it('a busca dentro da conversa também respeita o bloqueio', async () => {
      await service.findByColeta(1, EU, 'endereço');

      expect(prisma.mensagem.findMany).toHaveBeenCalledWith(
        expect.objectContaining({
          where: {
            coletaId: 1,
            texto: { contains: 'endereço' },
            AND: [FILTRO],
          },
        }),
      );
    });

    it('sem ninguém bloqueado a consulta fica como era antes do bloqueio', async () => {
      bloqueios.idsBloqueadosPor.mockResolvedValue([]);

      await service.findByColeta(1, EU);

      expect(prisma.mensagem.findMany).toHaveBeenCalledWith(
        expect.objectContaining({ where: { coletaId: 1 } }),
      );
    });

    it('quem foi bloqueado continua lendo a conversa normalmente', async () => {
      // O bloqueio é de quem bloqueou: para o bloqueado nada muda.
      bloqueios.idsBloqueadosPor.mockResolvedValue([]);

      await expect(service.findByColeta(1, BLOQUEADO)).resolves.toMatchObject({
        data: [],
      });
      expect(bloqueios.idsBloqueadosPor).toHaveBeenCalledWith(BLOQUEADO);
    });

    it('o recibo de leitura não mostra a pessoa bloqueada', async () => {
      await service.findByColeta(1, EU);

      const consulta = prisma.usuario.findMany.mock.calls[0][0];
      expect(consulta.where.id.in).toEqual([OUTRO]);
    });
  });

  describe('polling (delta)', () => {
    it('filtra o delta e mantém o corte por id', async () => {
      await service.novasMensagens(1, EU, 42);

      expect(prisma.mensagem.findMany).toHaveBeenCalledWith(
        expect.objectContaining({
          where: { coletaId: 1, id: { gt: 42 }, AND: [FILTRO] },
        }),
      );
    });

    it('marcar como lida devolve recibos sem a pessoa bloqueada', async () => {
      await service.marcarLida(1, EU);

      const consulta = prisma.usuario.findMany.mock.calls[0][0];
      expect(consulta.where.id.in).toEqual([OUTRO]);
    });
  });

  describe('anexo', () => {
    const anexo = (extra: object) => ({
      coletaId: 1,
      tipo: 'usuario',
      remetenteId: BLOQUEADO,
      anexoTipo: 'image/png',
      anexoNome: 'foto.png',
      anexoConteudo: 'data:image/png;base64,AAAA',
      ...extra,
    });

    it('a imagem de quem foi bloqueado não sai, nem pelo id direto (404)', async () => {
      prisma.mensagem.findUnique.mockResolvedValue(anexo({}));

      await expect(service.anexoDaMensagem(7, EU)).rejects.toBeInstanceOf(
        NotFoundException,
      );
    });

    it('a imagem de quem não foi bloqueado sai normalmente', async () => {
      prisma.mensagem.findUnique.mockResolvedValue(
        anexo({ remetenteId: OUTRO }),
      );

      await expect(service.anexoDaMensagem(7, EU)).resolves.toMatchObject({
        tipo: 'image/png',
      });
    });

    it('mensagem do sistema não é afetada pelo bloqueio', async () => {
      prisma.mensagem.findUnique.mockResolvedValue(
        anexo({ tipo: 'sistema', remetenteId: null }),
      );

      await expect(service.anexoDaMensagem(7, EU)).resolves.toMatchObject({
        nome: 'foto.png',
      });
    });
  });

  describe('lista de conversas', () => {
    it('a conversa sai da lista quando todas as outras partes foram bloqueadas', async () => {
      prisma.coleta.findMany.mockResolvedValue([
        linhaDaLista(1, { gerador: EU, comprador: BLOQUEADO, transportadora: null }),
      ]);

      await expect(service.listarConversas(EU)).resolves.toEqual({ data: [] });
    });

    it('com três partes e só uma bloqueada a conversa fica, sem a pessoa bloqueada no cabeçalho', async () => {
      prisma.coleta.findMany.mockResolvedValue([
        linhaDaLista(2, { gerador: EU, comprador: BLOQUEADO, transportadora: OUTRO }),
      ]);

      const { data } = await service.listarConversas(EU);

      expect(data.map((c) => c.coletaId)).toEqual([2]);
      expect(data[0].outrasPartes.map((p) => p.id)).toEqual([OUTRO]);
    });

    it('conversa sem outra parte (coleta ainda sem comprador) continua na lista', async () => {
      prisma.coleta.findMany.mockResolvedValue([
        linhaDaLista(3, { gerador: EU, comprador: null, transportadora: null }),
      ]);

      const { data } = await service.listarConversas(EU);

      expect(data.map((c) => c.coletaId)).toEqual([3]);
    });

    it('a prévia da última mensagem e as não lidas ignoram o que o bloqueado escreveu', async () => {
      prisma.coleta.findMany.mockResolvedValue([
        linhaDaLista(2, { gerador: EU, comprador: BLOQUEADO, transportadora: OUTRO }),
      ]);

      await service.listarConversas(EU);

      const consulta = prisma.coleta.findMany.mock.calls[0][0];
      expect(consulta.select.mensagens.where).toEqual(FILTRO);

      const contagem = prisma.mensagem.groupBy.mock.calls[0][0];
      expect(contagem.where.AND).toEqual(expect.arrayContaining([FILTRO]));
    });

    it('sem bloqueios a lista é consultada como era antes', async () => {
      bloqueios.idsBloqueadosPor.mockResolvedValue([]);
      prisma.coleta.findMany.mockResolvedValue([
        linhaDaLista(1, { gerador: EU, comprador: BLOQUEADO, transportadora: null }),
      ]);

      const { data } = await service.listarConversas(EU);

      expect(data.map((c) => c.coletaId)).toEqual([1]);
      expect(
        prisma.coleta.findMany.mock.calls[0][0].select.mensagens.where,
      ).toBeUndefined();
    });
  });

  describe('enviar', () => {
    it('quem foi bloqueado envia normalmente e não percebe nada', async () => {
      // O envio nem consulta os bloqueios: a mensagem é gravada como sempre, e
      // só a leitura de quem bloqueou a esconde.
      const m = await service.create(1, BLOQUEADO, { texto: 'oi' });

      expect(m).toMatchObject({ remetenteId: BLOQUEADO, texto: 'oi' });
      expect(bloqueios.idsBloqueadosPor).not.toHaveBeenCalled();
    });
  });
});
