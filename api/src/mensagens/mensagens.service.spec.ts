import { Test } from '@nestjs/testing';
import {
  BadRequestException,
  ForbiddenException,
  NotFoundException,
} from '@nestjs/common';
import { MensagensService } from './mensagens.service';
import { PrismaService } from '../prisma/prisma.service';
import { BloqueiosService } from '../bloqueios/bloqueios.service';

/**
 * O chat trata de negociação entre partes identificadas. Estes testes fixam a
 * regra de que apenas gerador, comprador e transportadora daquela coleta têm
 * acesso à conversa — e, desde a issue #40, as regras do anexo, do delta do
 * polling e do recibo de leitura.
 */
describe('MensagensService — acesso restrito aos participantes', () => {
  const GERADOR = 10;
  const COMPRADOR = 20;
  const TRANSPORTADORA = 30;
  const ESTRANHO = 99;

  /**
   * Base64 de EXATAMENTE N bytes, usando só 'A'.
   *
   * O preenchimento do fim não é detalhe: sem ele só dá para expressar
   * múltiplos de 3, e 2 MB (2.097.152) não é um. O teste do teto exato
   * dependeria de arredondamento e passaria — ou falharia — por engano.
   */
  const base64DeBytes = (bytes: number) => {
    const resto = bytes % 3;
    const preenchimento = resto === 1 ? '==' : resto === 2 ? '=' : '';
    const caracteres = 4 * Math.ceil(bytes / 3) - preenchimento.length;
    return 'A'.repeat(caracteres) + preenchimento;
  };

  const dataUrl = (tipo: string, bytes = 3) =>
    `data:${tipo};base64,${base64DeBytes(bytes)}`;

  const ANEXO_OK = {
    tipo: 'image/png' as const,
    nome: 'foto.png',
    conteudo: dataUrl('image/png'),
  };

  let service: MensagensService;
  let coleta: any;

  const prisma = {
    coleta: {
      findUnique: jest.fn(async () => coleta),
      findMany: jest.fn(async () => []),
    },
    mensagem: {
      findMany: jest.fn(async () => [] as any[]),
      findUnique: jest.fn(async () => null as any),
      create: jest.fn(async ({ data }: any) => ({ id: 1, ...data })),
      // Abrir a conversa passou a contar quantas mensagens do outro chegaram
      // depois da última leitura, para o selo de "Novo" e o contador.
      count: jest.fn(async () => 0),
      groupBy: jest.fn(async () => []),
    },
    // Tabela nova: é ela que registra o primeiro acesso e apaga o selo.
    conversaLeitura: {
      upsert: jest.fn(async () => ({ id: 1, ultimaLeituraEm: new Date() })),
      findMany: jest.fn(async () => [] as any[]),
    },
    // Entrou com o recibo de leitura: o nome de quem NUNCA abriu a conversa
    // não está em conversa_leitura, porque nem linha ele tem.
    usuario: {
      findMany: jest.fn(async () => [] as any[]),
    },
  };

  // Ninguém bloqueado: o comportamento de antes do bloqueio. Os casos de
  // bloqueio estão em mensagens-bloqueio.spec.ts.
  const bloqueios = {
    idsBloqueadosPor: jest.fn(async (_usuarioId: number) => [] as number[]),
  };

  beforeEach(async () => {
    jest.clearAllMocks();
    // clearAllMocks só zera as chamadas registradas; implementação trocada
    // dentro de um teste vazaria para os seguintes.
    bloqueios.idsBloqueadosPor.mockResolvedValue([]);
    prisma.mensagem.count.mockResolvedValue(0);
    prisma.mensagem.findMany.mockResolvedValue([]);
    prisma.mensagem.findUnique.mockResolvedValue(null);
    prisma.conversaLeitura.findMany.mockResolvedValue([]);
    prisma.usuario.findMany.mockResolvedValue([]);
    coleta = {
      id: 1,
      geradorId: GERADOR,
      compradorId: COMPRADOR,
      transportadoraId: TRANSPORTADORA,
    };

    const mod = await Test.createTestingModule({
      providers: [
        MensagensService,
        { provide: PrismaService, useValue: prisma },
        { provide: BloqueiosService, useValue: bloqueios },
      ],
    }).compile();

    service = mod.get(MensagensService);
  });

  describe('leitura', () => {
    it.each([
      ['gerador', () => GERADOR],
      ['comprador', () => COMPRADOR],
      ['transportadora', () => TRANSPORTADORA],
    ])('permite ao %s ler a conversa', async (_nome, id) => {
      await expect(service.findByColeta(1, id())).resolves.toMatchObject({
        data: [],
        truncado: false,
      });
    });

    it('barra quem não participa da coleta', async () => {
      await expect(service.findByColeta(1, ESTRANHO)).rejects.toBeInstanceOf(
        ForbiddenException,
      );
    });

    it('informa coleta inexistente sem revelar mais nada', async () => {
      coleta = null;
      await expect(service.findByColeta(1, GERADOR)).rejects.toBeInstanceOf(
        NotFoundException,
      );
    });
  });

  describe('envio', () => {
    it('permite ao participante enviar mensagem', async () => {
      const m = await service.create(1, COMPRADOR, { texto: 'olá' });
      expect(m).toMatchObject({
        coletaId: 1,
        remetenteId: COMPRADOR,
        texto: 'olá',
      });
    });

    it('grava a mensagem de gente com tipo usuario', async () => {
      await service.create(1, COMPRADOR, { texto: 'olá' });
      expect(prisma.mensagem.create).toHaveBeenCalledWith(
        expect.objectContaining({
          data: expect.objectContaining({ tipo: 'usuario' }),
        }),
      );
    });

    it('barra o envio por quem não participa', async () => {
      await expect(
        service.create(1, ESTRANHO, { texto: 'olá' }),
      ).rejects.toBeInstanceOf(ForbiddenException);
      expect(prisma.mensagem.create).not.toHaveBeenCalled();
    });

    it('recusa mensagem sem texto e sem anexo', async () => {
      await expect(service.create(1, GERADOR, {})).rejects.toThrow(
        'Escreva uma mensagem ou anexe uma imagem.',
      );
      expect(prisma.mensagem.create).not.toHaveBeenCalled();
    });

    it('recusa texto só de espaço em branco quando não há anexo', async () => {
      await expect(
        service.create(1, GERADOR, { texto: '   ' }),
      ).rejects.toThrow('Escreva uma mensagem ou anexe uma imagem.');
    });

    it('trata coleta sem comprador nem transportadora definidos', async () => {
      coleta = {
        id: 1,
        geradorId: GERADOR,
        compradorId: null,
        transportadoraId: null,
      };
      await expect(
        service.create(1, GERADOR, { texto: 'olá' }),
      ).resolves.toBeDefined();
      await expect(
        service.create(1, COMPRADOR, { texto: 'olá' }),
      ).rejects.toBeInstanceOf(ForbiddenException);
    });
  });

  /**
   * O cliente já confere o anexo antes de mandar, mas cliente é sugestão:
   * quem chama a rota direto não passa por nenhuma linha do navegador. Estes
   * testes fixam a conferência do lado do servidor.
   */
  describe('anexo — validação no servidor', () => {
    it('aceita imagem dentro das regras e grava as três colunas', async () => {
      const m = await service.create(1, COMPRADOR, { anexo: ANEXO_OK });

      expect(prisma.mensagem.create).toHaveBeenCalledWith(
        expect.objectContaining({
          data: expect.objectContaining({
            anexoTipo: 'image/png',
            anexoNome: 'foto.png',
            anexoConteudo: ANEXO_OK.conteudo,
            // Imagem sem legenda grava texto NULO, e não string vazia: é
            // assim que a tela sabe que não há legenda.
            texto: null,
          }),
        }),
      );
      expect(m).toMatchObject({ temAnexo: true, anexoTipo: 'image/png' });
    });

    it('recusa tipo fora da lista branca', async () => {
      await expect(
        service.create(1, COMPRADOR, {
          anexo: {
            tipo: 'application/pdf' as any,
            nome: 'contrato.pdf',
            conteudo: dataUrl('application/pdf'),
          },
        }),
      ).rejects.toBeInstanceOf(BadRequestException);
      expect(prisma.mensagem.create).not.toHaveBeenCalled();
    });

    it('recusa data URL cujo prefixo não bate com o tipo declarado', async () => {
      // Declara PNG e manda HTML: é assim que se engana uma tela que monta a
      // tag <img> a partir do campo `anexoTipo`.
      await expect(
        service.create(1, COMPRADOR, {
          anexo: {
            tipo: 'image/png',
            nome: 'foto.png',
            conteudo: dataUrl('text/html'),
          },
        }),
      ).rejects.toThrow('não confere com o tipo informado');
      expect(prisma.mensagem.create).not.toHaveBeenCalled();
    });

    it('recusa conteúdo que nem data URL é', async () => {
      await expect(
        service.create(1, COMPRADOR, {
          anexo: { tipo: 'image/png', nome: 'foto.png', conteudo: 'AAAA' },
        }),
      ).rejects.toBeInstanceOf(BadRequestException);
    });

    it('recusa base64 malformado mesmo com o prefixo certo', async () => {
      await expect(
        service.create(1, COMPRADOR, {
          anexo: {
            tipo: 'image/png',
            nome: 'foto.png',
            conteudo: 'data:image/png;base64,!!!!',
          },
        }),
      ).rejects.toThrow('base64 válido');
    });

    it('recusa anexo acima de 2 MB já decodificados', async () => {
      // 2.097.153 bytes: um a mais do que o teto, para provar que o corte é
      // no limite e não num arredondamento generoso.
      await expect(
        service.create(1, COMPRADOR, {
          anexo: {
            tipo: 'image/jpeg',
            nome: 'grande.jpg',
            conteudo: dataUrl('image/jpeg', 2 * 1024 * 1024 + 1),
          },
        }),
      ).rejects.toThrow('no máximo 2 MB');
      expect(prisma.mensagem.create).not.toHaveBeenCalled();
    });

    it('aceita anexo exatamente no teto de 2 MB', async () => {
      await expect(
        service.create(1, COMPRADOR, {
          anexo: {
            tipo: 'image/jpeg',
            nome: 'no-limite.jpg',
            conteudo: dataUrl('image/jpeg', 2 * 1024 * 1024),
          },
        }),
      ).resolves.toBeDefined();
    });

    it('tira caminho do nome do arquivo', async () => {
      await service.create(1, COMPRADOR, {
        anexo: { ...ANEXO_OK, nome: '../../etc/passwd.png' },
      });

      expect(prisma.mensagem.create).toHaveBeenCalledWith(
        expect.objectContaining({
          data: expect.objectContaining({ anexoNome: 'passwd.png' }),
        }),
      );
    });

    it('inventa um nome quando não sobra nada depois da limpeza', async () => {
      await service.create(1, COMPRADOR, {
        anexo: {
          ...ANEXO_OK,
          tipo: 'image/webp',
          nome: '///',
          conteudo: dataUrl('image/webp'),
        },
      });

      expect(prisma.mensagem.create).toHaveBeenCalledWith(
        expect.objectContaining({
          data: expect.objectContaining({ anexoNome: 'imagem.webp' }),
        }),
      );
    });

    it('barra o envio de anexo por quem não participa', async () => {
      await expect(
        service.create(1, ESTRANHO, { anexo: ANEXO_OK }),
      ).rejects.toBeInstanceOf(ForbiddenException);
      expect(prisma.mensagem.create).not.toHaveBeenCalled();
    });
  });

  /**
   * A armadilha central da entrega: o polling roda a cada poucos segundos e
   * NÃO pode carimbar leitura, senão a conversa fica eternamente "lida" com a
   * aba esquecida em segundo plano.
   */
  describe('delta do polling', () => {
    it('não escreve ConversaLeitura', async () => {
      await service.novasMensagens(1, COMPRADOR, 7);
      expect(prisma.conversaLeitura.upsert).not.toHaveBeenCalled();
    });

    it('corta por id maior que depoisDe, em ordem crescente e com limite', async () => {
      await service.novasMensagens(1, COMPRADOR, 7);

      const args = (prisma.mensagem.findMany as jest.Mock).mock.calls[0][0];
      expect(args.where).toEqual({ coletaId: 1, id: { gt: 7 } });
      expect(args.orderBy).toEqual({ id: 'asc' });
      expect(args.take).toBeGreaterThan(0);
    });

    it('não pede nem devolve o conteúdo do anexo', async () => {
      prisma.mensagem.findMany.mockResolvedValue([
        {
          id: 8,
          coletaId: 1,
          remetenteId: GERADOR,
          tipo: 'usuario',
          evento: null,
          texto: null,
          anexoTipo: 'image/png',
          anexoNome: 'foto.png',
          criadoEm: new Date('2026-09-19T10:00:00Z'),
          remetente: null,
        },
      ]);

      const resposta = await service.novasMensagens(1, COMPRADOR, 7);

      // Nem sai na resposta...
      expect(resposta.data[0]).not.toHaveProperty('anexoConteudo');
      expect(resposta.data[0]).toMatchObject({ temAnexo: true, id: 8 });
      // ...nem foi pedido ao banco, que é o que realmente evita repetir 2 MB
      // a cada ciclo de polling.
      const select = (prisma.mensagem.findMany as jest.Mock).mock.calls[0][0]
        .select;
      expect(select.anexoConteudo).toBeUndefined();
    });

    it('avisa quando o lote encheu o limite', async () => {
      const lote = Array.from({ length: 100 }, (_, i) => ({
        id: i + 1,
        coletaId: 1,
        remetenteId: GERADOR,
        tipo: 'usuario',
        evento: null,
        texto: 'oi',
        anexoTipo: null,
        anexoNome: null,
        criadoEm: new Date(),
        remetente: null,
      }));
      prisma.mensagem.findMany.mockResolvedValue(lote);

      const resposta = await service.novasMensagens(1, COMPRADOR, 0);
      expect(resposta.completo).toBe(false);
      expect(resposta.ultimoId).toBe(100);
    });

    it('barra quem não participa', async () => {
      await expect(
        service.novasMensagens(1, ESTRANHO, 0),
      ).rejects.toBeInstanceOf(ForbiddenException);
      expect(prisma.mensagem.findMany).not.toHaveBeenCalled();
    });
  });

  describe('recibo de leitura', () => {
    beforeEach(() => {
      prisma.usuario.findMany.mockResolvedValue([
        { id: GERADOR, nomeCompleto: 'Gerador', avatarUrl: null },
        { id: TRANSPORTADORA, nomeCompleto: 'Transportadora', avatarUrl: null },
      ]);
      prisma.conversaLeitura.findMany.mockResolvedValue([
        {
          usuarioId: GERADOR,
          ultimaLeituraEm: new Date('2026-09-19T12:00:00Z'),
        },
      ]);
    });

    it('devolve uma linha por OUTRA parte, com data ou null', async () => {
      const { leitura } = await service.findByColeta(1, COMPRADOR);

      expect(leitura).toEqual([
        {
          usuarioId: GERADOR,
          nome: 'Gerador',
          avatarUrl: null,
          papel: 'gerador',
          ultimaLeituraEm: new Date('2026-09-19T12:00:00Z'),
        },
        {
          usuarioId: TRANSPORTADORA,
          nome: 'Transportadora',
          avatarUrl: null,
          papel: 'transportadora',
          // Nunca abriu a conversa: sem linha em conversa_leitura.
          ultimaLeituraEm: null,
        },
      ]);
    });

    it('não devolve recibo do próprio leitor', async () => {
      const { leitura } = await service.findByColeta(1, COMPRADOR);
      expect(leitura.map((l) => l.usuarioId)).not.toContain(COMPRADOR);
    });

    it('a rota de leitura explícita carimba ConversaLeitura e devolve recibos', async () => {
      const resposta = await service.marcarLida(1, COMPRADOR);

      expect(prisma.conversaLeitura.upsert).toHaveBeenCalledWith(
        expect.objectContaining({
          where: { coletaId_usuarioId: { coletaId: 1, usuarioId: COMPRADOR } },
        }),
      );
      expect(resposta.leitura).toHaveLength(2);
    });

    it('o delta também traz os recibos, para o cliente não fazer duas chamadas', async () => {
      const { leitura } = await service.novasMensagens(1, COMPRADOR, 0);
      expect(leitura).toHaveLength(2);
    });

    it('barra quem não participa na rota de leitura explícita', async () => {
      await expect(service.marcarLida(1, ESTRANHO)).rejects.toBeInstanceOf(
        ForbiddenException,
      );
      expect(prisma.conversaLeitura.upsert).not.toHaveBeenCalled();
    });
  });

  describe('busca dentro da conversa', () => {
    it('filtra por texto e NÃO marca a conversa como lida', async () => {
      await service.findByColeta(1, COMPRADOR, 'endereço');

      expect(prisma.conversaLeitura.upsert).not.toHaveBeenCalled();
      const where = (prisma.mensagem.findMany as jest.Mock).mock.calls[0][0]
        .where;
      expect(where).toEqual({ coletaId: 1, texto: { contains: 'endereço' } });
    });

    it('termo só de espaço não conta como busca — abre a conversa normal', async () => {
      const resposta = await service.findByColeta(1, COMPRADOR, '   ');

      expect(prisma.conversaLeitura.upsert).toHaveBeenCalled();
      expect(resposta.busca).toBeNull();
    });
  });

  describe('teto defensivo da conversa', () => {
    it('devolve as mais recentes e avisa que truncou', async () => {
      // 501 linhas: uma a mais do que o teto, que é como o serviço descobre
      // que sobrou sem precisar de um count separado.
      const lote = Array.from({ length: 501 }, (_, i) => ({
        id: 501 - i, // o banco devolve em ordem decrescente
        coletaId: 1,
        remetenteId: GERADOR,
        tipo: 'usuario',
        evento: null,
        texto: `m${501 - i}`,
        anexoTipo: null,
        anexoNome: null,
        criadoEm: new Date(),
        remetente: null,
      }));
      prisma.mensagem.findMany.mockResolvedValue(lote);

      const resposta = await service.findByColeta(1, COMPRADOR);

      expect(resposta.truncado).toBe(true);
      expect(resposta.data).toHaveLength(500);
      // Invertida: a última da lista é a mensagem mais nova.
      expect(resposta.data[0].id).toBe(2);
      expect(resposta.data[499].id).toBe(501);
    });
  });

  describe('rota do anexo', () => {
    const MENSAGEM_COM_ANEXO = {
      coletaId: 1,
      anexoTipo: 'image/png',
      anexoNome: 'foto.png',
      anexoConteudo: 'data:image/png;base64,AAAA',
    };

    it('entrega o conteúdo ao participante', async () => {
      prisma.mensagem.findUnique.mockResolvedValue(MENSAGEM_COM_ANEXO);

      await expect(service.anexoDaMensagem(8, COMPRADOR)).resolves.toEqual({
        tipo: 'image/png',
        nome: 'foto.png',
        conteudo: 'data:image/png;base64,AAAA',
      });
    });

    it('barra quem não participa da coleta daquela mensagem', async () => {
      prisma.mensagem.findUnique.mockResolvedValue(MENSAGEM_COM_ANEXO);

      await expect(service.anexoDaMensagem(8, ESTRANHO)).rejects.toBeInstanceOf(
        ForbiddenException,
      );
    });

    it('não confirma a existência da mensagem para quem não participa', async () => {
      // Mensagem sem anexo nenhum: mesmo assim o estranho recebe 403, e não
      // "esta mensagem não tem anexo" — que já seria contar que ela existe.
      prisma.mensagem.findUnique.mockResolvedValue({
        coletaId: 1,
        anexoTipo: null,
        anexoNome: null,
        anexoConteudo: null,
      });

      await expect(service.anexoDaMensagem(8, ESTRANHO)).rejects.toBeInstanceOf(
        ForbiddenException,
      );
    });

    it('avisa o participante quando a mensagem não tem anexo', async () => {
      prisma.mensagem.findUnique.mockResolvedValue({
        coletaId: 1,
        anexoTipo: null,
        anexoNome: null,
        anexoConteudo: null,
      });

      await expect(
        service.anexoDaMensagem(8, COMPRADOR),
      ).rejects.toBeInstanceOf(NotFoundException);
    });

    it('mensagem inexistente é 404', async () => {
      prisma.mensagem.findUnique.mockResolvedValue(null);
      await expect(
        service.anexoDaMensagem(8, COMPRADOR),
      ).rejects.toBeInstanceOf(NotFoundException);
    });
  });

  /**
   * Uma compra desfeita devolve a coleta ao mercado, e ela pode ser comprada
   * por outra pessoa. Ter escrito na conversa um dia não pode virar chave
   * permanente: senão o comprador antigo lê — e responde — a negociação do
   * comprador de agora.
   */
  describe('ex-comprador depois que a coleta troca de dono', () => {
    const EX_COMPRADOR = 40;

    beforeEach(() => {
      // O ex-comprador escreveu bastante enquanto a compra era dele; o
      // comprador atual é outro.
      prisma.mensagem.count.mockResolvedValue(3);
      coleta = {
        id: 1,
        geradorId: GERADOR,
        compradorId: COMPRADOR,
        transportadoraId: null,
      };
    });

    it('não deixa mais o ex-comprador ler a conversa', async () => {
      await expect(
        service.findByColeta(1, EX_COMPRADOR),
      ).rejects.toBeInstanceOf(ForbiddenException);
      expect(prisma.conversaLeitura.upsert).not.toHaveBeenCalled();
      expect(prisma.mensagem.findMany).not.toHaveBeenCalled();
    });

    it('não deixa mais o ex-comprador escrever na conversa', async () => {
      await expect(
        service.create(1, EX_COMPRADOR, { texto: 'e aí?' }),
      ).rejects.toBeInstanceOf(ForbiddenException);
      expect(prisma.mensagem.create).not.toHaveBeenCalled();
    });

    it('não deixa o ex-comprador espiar pelo delta do polling', async () => {
      await expect(
        service.novasMensagens(1, EX_COMPRADOR, 0),
      ).rejects.toBeInstanceOf(ForbiddenException);
    });

    it('decide sem consultar o histórico de quem escreveu', async () => {
      await expect(
        service.findByColeta(1, EX_COMPRADOR),
      ).rejects.toBeInstanceOf(ForbiddenException);
      expect(prisma.mensagem.count).not.toHaveBeenCalled();
    });

    it('não lista a conversa para quem apenas escreveu nela', async () => {
      await service.listarConversas(EX_COMPRADOR);

      const where = (prisma.coleta.findMany as jest.Mock).mock.calls[0][0]
        .where;
      expect(where.OR).toEqual([
        { geradorId: EX_COMPRADOR },
        { compradorId: EX_COMPRADOR },
        { transportadoraId: EX_COMPRADOR },
      ]);
    });
  });
});
