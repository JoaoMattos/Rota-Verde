import { BadRequestException, NotFoundException } from '@nestjs/common';
import { ColetasService } from './coletas.service';
import {
  AVISO_FOTOS_DEMAIS,
  AVISO_FOTO_GRANDE,
  AVISO_MINIATURAS_DEMAIS,
  AVISO_MINIATURA_GRANDE,
  AVISO_SEM_FOTO,
  caminhoDaFoto,
  contarFotosDoAnuncio,
  decodificarFoto,
  fotosDaLeitura,
  fotosDaLista,
  fotosDoMaterial,
  lerFoto,
  problemaDaFoto,
  problemaDaMiniatura,
  resumirFotosGravadas,
} from './fotos-do-anuncio';
import {
  bancoDeFotos,
  type MaterialNoBanco,
} from '../../test/fotos-no-banco-de-mentira';

/**
 * RF09: a foto do resíduo é obrigatória na publicação, e as fotos não podem
 * transformar a lista pública de anúncios num download de dezenas de MB.
 * Desde 02/12/2026 cada foto vem com uma miniatura, a lista leva só a
 * miniatura e a foto inteira sai pela rota própria.
 */
const FOTO_A = 'data:image/jpeg;base64,/9j/4AAQSkZJRg==';
const FOTO_B = 'data:image/png;base64,iVBORw0KGgo=';
const FOTO_C = 'data:image/webp;base64,UklGRg==';
const MINI_A = 'data:image/jpeg;base64,/9j/AAAA';
const MINI_B = 'data:image/jpeg;base64,/9j/BBBB';

/** Base64 com exatamente [bytes] bytes decodificados. */
const base64DeBytes = (bytes: number) => {
  const sobra = bytes % 3;
  const blocos = Math.floor(bytes / 3);
  if (sobra === 0) return 'A'.repeat(blocos * 4);
  return 'A'.repeat(blocos * 4 + sobra + 1) + '='.repeat(3 - sobra);
};

describe('fotos-do-anuncio — as regras puras', () => {
  it('lê a coluna como lista ou como texto com a lista', () => {
    expect(fotosDoMaterial([FOTO_A])).toEqual([FOTO_A]);
    expect(fotosDoMaterial(JSON.stringify([FOTO_A]))).toEqual([FOTO_A]);
    // O texto '[]' que a criação gravava antes do RF09.
    expect(fotosDoMaterial('[]')).toEqual([]);
    expect(fotosDoMaterial(null)).toEqual([]);
    expect(fotosDoMaterial('não é json')).toEqual([]);
  });

  it('ignora item que nenhuma tela sabe mostrar', () => {
    expect(fotosDoMaterial(['', '  ', 42, null, { url: 'https://x/y.jpg' }])).toEqual([
      { url: 'https://x/y.jpg' },
    ]);
  });

  it('lê os três formatos que a coluna já viu', () => {
    // O de hoje.
    expect(lerFoto({ foto: FOTO_A, miniatura: MINI_A })).toEqual({
      foto: FOTO_A,
      miniatura: MINI_A,
    });
    // O de 30/11 a 02/12: só o texto da foto.
    expect(lerFoto(` ${FOTO_A} `)).toEqual({ foto: FOTO_A, miniatura: null });
    // O objeto com endereço que as telas sempre souberam ler.
    expect(lerFoto({ src: 'https://x/y.jpg' })).toEqual({
      foto: 'https://x/y.jpg',
      miniatura: null,
    });
    // Miniatura que não é imagem não passa como miniatura.
    expect(lerFoto({ foto: FOTO_A, miniatura: 'https://x/y.jpg' })).toEqual({
      foto: FOTO_A,
      miniatura: null,
    });
    expect(lerFoto({ miniatura: MINI_A })).toBeNull();
    expect(lerFoto(42)).toBeNull();
  });

  it('o resumo da coluna inteira traz o total e as miniaturas por posição', () => {
    expect(
      resumirFotosGravadas([{ foto: FOTO_A, miniatura: MINI_A }, FOTO_B]),
    ).toEqual({
      total: 2,
      miniaturas: [MINI_A, null],
      fotos: [
        { foto: FOTO_A, miniatura: MINI_A },
        { foto: FOTO_B, miniatura: null },
      ],
    });
  });

  it('conta as fotos somando os materiais', () => {
    expect(
      contarFotosDoAnuncio([{ fotos: [FOTO_A] }, { fotos: [FOTO_B, FOTO_C] }, {}]),
    ).toBe(3);
    expect(contarFotosDoAnuncio(undefined)).toBe(0);
  });

  it.each([FOTO_A, FOTO_B, FOTO_C])('aceita imagem em data URL: %s', (foto) => {
    expect(problemaDaFoto(foto)).toBeNull();
  });

  it.each([
    ['endereço da internet', 'https://exemplo.com/a.jpg'],
    ['html disfarçado', 'data:text/html;base64,PGgxPg=='],
    ['número', 42],
  ])('recusa %s', (_n, foto) => {
    expect(problemaDaFoto(foto)).toMatch(/JPEG, PNG ou WebP/);
  });

  it('recusa base64 quebrado', () => {
    expect(problemaDaFoto('data:image/jpeg;base64,abc')).toMatch(/não é uma imagem válida/);
    expect(problemaDaFoto('data:image/jpeg;base64,ab$d')).toMatch(/não é uma imagem válida/);
    expect(problemaDaFoto('data:image/jpeg;base64,')).toMatch(/não é uma imagem válida/);
  });

  it('o teto de 2 MB é exato, contado nos bytes da imagem', () => {
    const limite = 2 * 1024 * 1024;
    expect(problemaDaFoto(`data:image/jpeg;base64,${base64DeBytes(limite)}`)).toBeNull();
    expect(problemaDaFoto(`data:image/jpeg;base64,${base64DeBytes(limite + 1)}`)).toBe(
      AVISO_FOTO_GRANDE,
    );
  });

  it('o teto da miniatura é de 60 KB, exato', () => {
    const limite = 60 * 1024;
    expect(problemaDaMiniatura(`data:image/jpeg;base64,${base64DeBytes(limite)}`)).toBeNull();
    expect(
      problemaDaMiniatura(`data:image/jpeg;base64,${base64DeBytes(limite + 1)}`),
    ).toBe(AVISO_MINIATURA_GRANDE);
    expect(problemaDaMiniatura('data:text/html;base64,PGgxPg==')).toMatch(/miniatura/);
  });

  it('na lista fica só a MINIATURA da primeira foto do anúncio, com o total ao lado', () => {
    const resumos = new Map([
      [2, { total: 2, miniaturas: [MINI_A, MINI_B] }],
      [3, { total: 1, miniaturas: [null] }],
    ]);
    const r = fotosDaLista(
      [{ id: 1 }, { id: 2 }, { id: 3 }],
      resumos,
    );
    expect(r.totalDeFotos).toBe(3);
    expect(r.materiais.map((m) => m.fotos)).toEqual([[], [MINI_A], []]);
    // O resto do material não muda.
    expect(r.materiais.map((m) => m.id)).toEqual([1, 2, 3]);
  });

  it('a primeira foto sem miniatura não vira capa: a lista nunca leva a foto inteira', () => {
    const r = fotosDaLista(
      [{ id: 1 }],
      new Map([[1, resumirFotosGravadas([FOTO_A, { foto: FOTO_B, miniatura: MINI_B }])]]),
    );
    expect(r.materiais[0].fotos).toEqual([]);
    expect(r.totalDeFotos).toBe(2);
  });

  it('na leitura, cada foto tem a miniatura e o endereço, contados no anúncio inteiro', () => {
    const r = fotosDaLeitura(
      7,
      [{ id: 1 }, { id: 2 }, { id: 3 }],
      new Map([
        [1, { total: 2, miniaturas: [MINI_A, null] }],
        [3, { total: 1, miniaturas: [MINI_B] }],
      ]),
    );
    expect(r.totalDeFotos).toBe(3);
    expect(r.materiais.map((m) => m.fotos)).toEqual([
      [
        { miniatura: MINI_A, url: '/coletas/7/fotos/0' },
        { miniatura: null, url: '/coletas/7/fotos/1' },
      ],
      [],
      [{ miniatura: MINI_B, url: '/coletas/7/fotos/2' }],
    ]);
    expect(caminhoDaFoto(7, 2)).toBe('/coletas/7/fotos/2');
  });

  it('decodifica a foto em bytes e tipo, e recusa o que não é imagem embutida', () => {
    const png = decodificarFoto(FOTO_B);
    expect(png?.tipo).toBe('image/png');
    expect(png?.bytes.subarray(0, 4)).toEqual(Buffer.from([0x89, 0x50, 0x4e, 0x47]));
    expect(decodificarFoto('https://x/y.jpg')).toBeNull();
    expect(decodificarFoto('data:image/jpeg;base64,')).toBeNull();
    expect(decodificarFoto(null)).toBeNull();
  });
});

describe('ColetasService — a foto do resíduo na criação (RF09)', () => {
  const GERADOR = 10;
  let gravado: any;
  let prisma: any;
  let service: ColetasService;

  const corpo = (materiais: any[]) => ({
    enderecoOrigem: 'Rua das Flores, 100',
    latOrigem: -19.92,
    lngOrigem: -43.94,
    modeloPreco: 'fixo',
    precoSugerido: 150,
    precoFrete: 80,
    quantidadeEstimada: 'Aprox. 50kg',
    materiais,
    disponibilidades: [
      { dia: '2026-12-10', horaInicio: '08:00', horaFim: '12:00', tiposLogistica: ['retirada'] },
    ],
  });

  beforeEach(() => {
    gravado = undefined;
    prisma = {
      coleta: {
        create: jest.fn(async ({ data }: any) => {
          gravado = data;
          // O banco devolve os materiais criados, em ordem, sem as fotos.
          const materiais = (data.materiais?.create ?? []).map((m: any, i: number) => {
            const { fotos: _f, ...resto } = m;
            return { id: 100 + i, ...resto };
          });
          return { id: 1, ...data, materiais, disponibilidades: [] };
        }),
      },
      usuario: { findUnique: jest.fn(async () => null) },
    };
    service = new ColetasService(
      prisma,
      { geocodificar: jest.fn() } as any,
      { sugerir: jest.fn(() => ({ valorSugerido: 90 })) } as any,
      {} as any,
      {} as any,
      {} as any,
    );
  });

  it('recusa publicar sem foto nenhuma, e nem chega ao banco', async () => {
    await expect(
      service.create(GERADOR, corpo([{ categoria: 'plastico', descricao: 'PET' }])),
    ).rejects.toThrow(AVISO_SEM_FOTO);
    expect(prisma.coleta.create).not.toHaveBeenCalled();
  });

  it('recusa mais de cinco fotos somando os materiais', async () => {
    await expect(
      service.create(
        GERADOR,
        corpo([
          { categoria: 'plastico', descricao: 'PET', fotos: [FOTO_A, FOTO_A, FOTO_A] },
          { categoria: 'papelao', descricao: 'Papelão', fotos: [FOTO_A, FOTO_A, FOTO_A] },
        ]),
      ),
    ).rejects.toThrow(AVISO_FOTOS_DEMAIS);
  });

  it('confere cada foto, mesmo por fora da rota HTTP', async () => {
    await expect(
      service.create(
        GERADOR,
        corpo([{ categoria: 'plastico', descricao: 'PET', fotos: ['data:text/html;base64,PGgxPg=='] }]),
      ),
    ).rejects.toBeInstanceOf(BadRequestException);
    expect(prisma.coleta.create).not.toHaveBeenCalled();
  });

  it('grava cada foto com a sua miniatura, e lista vazia no material sem foto', async () => {
    await service.create(
      GERADOR,
      corpo([
        {
          categoria: 'plastico',
          descricao: 'PET',
          fotos: [`  ${FOTO_A}  `, FOTO_B],
          miniaturas: [` ${MINI_A} `, null],
        },
        { categoria: 'papelao', descricao: 'Papelão' },
      ]),
    );
    expect(gravado.materiais.create.map((m: any) => m.fotos)).toEqual([
      [
        { foto: FOTO_A, miniatura: MINI_A },
        { foto: FOTO_B, miniatura: null },
      ],
      [],
    ]);
  });

  it('cliente antigo, sem miniatura nenhuma, continua publicando', async () => {
    await service.create(
      GERADOR,
      corpo([{ categoria: 'plastico', descricao: 'PET', fotos: [FOTO_A] }]),
    );
    expect(gravado.materiais.create[0].fotos).toEqual([{ foto: FOTO_A, miniatura: null }]);
  });

  it('recusa miniatura acima de 60 KB, mesmo por fora da rota HTTP', async () => {
    await expect(
      service.create(
        GERADOR,
        corpo([
          {
            categoria: 'plastico',
            descricao: 'PET',
            fotos: [FOTO_A],
            miniaturas: [`data:image/jpeg;base64,${base64DeBytes(60 * 1024 + 1)}`],
          },
        ]),
      ),
    ).rejects.toThrow(AVISO_MINIATURA_GRANDE);
    expect(prisma.coleta.create).not.toHaveBeenCalled();
  });

  it('recusa mais miniaturas que fotos no material', async () => {
    await expect(
      service.create(
        GERADOR,
        corpo([
          { categoria: 'plastico', descricao: 'PET', fotos: [FOTO_A], miniaturas: [MINI_A, MINI_B] },
        ]),
      ),
    ).rejects.toThrow(AVISO_MINIATURAS_DEMAIS);
  });

  it('a resposta da criação não devolve a foto inteira: miniatura e endereço', async () => {
    const criada: any = await service.create(
      GERADOR,
      corpo([
        { categoria: 'plastico', descricao: 'PET', fotos: [FOTO_A, FOTO_B], miniaturas: [MINI_A] },
      ]),
    );
    expect(criada.materiais[0].fotos).toEqual([
      { miniatura: MINI_A, url: '/coletas/1/fotos/0' },
      { miniatura: null, url: '/coletas/1/fotos/1' },
    ]);
    expect(criada.totalDeFotos).toBe(2);
    expect(JSON.stringify(criada)).not.toContain(FOTO_B);
    // E a consulta nem pede as fotos de volta.
    const args = prisma.coleta.create.mock.calls[0][0];
    expect(args.omit).toEqual({ fotos: true });
    expect(args.include.materiais.omit).toEqual({ fotos: true });
  });

  it('descarta ativo e compradorId: o anúncio nasce ativo e sem comprador', async () => {
    await service.create(GERADOR, {
      ...corpo([{ categoria: 'plastico', descricao: 'PET', fotos: [FOTO_A] }]),
      ativo: false,
      compradorId: 99,
    });
    expect(gravado).not.toHaveProperty('ativo');
    expect(gravado).not.toHaveProperty('compradorId');
    expect(gravado.geradorId).toBe(GERADOR);
  });
});

describe('ColetasService — fotos na lista e na leitura do card', () => {
  const VENDEDOR = 10;
  const COMPRADOR = 20;
  const TRANSPORTADORA = 30;

  const coleta = (id: number, extra: any = {}) => ({
    id,
    ativo: true,
    status: 'disponivel',
    geradorId: VENDEDOR,
    compradorId: null,
    transportadoraId: null,
    modeloPreco: 'fixo',
    precoSugerido: 100,
    precoFinal: null,
    precoFrete: 20,
    freteSugerido: 18,
    expiraEm: null,
    disponibilidades: [{ tiposLogistica: ['retirada'] }],
    ...extra,
  });

  /**
   * Monta o serviço sobre um banco de mentira: `linhas` são as coletas (com os
   * materiais SEM fotos, como a consulta com `omit` as devolve), `materiais`
   * é a tabela `material` com a coluna `fotos`, e `prova` a prova de
   * recebimento gravada em cada coleta.
   */
  const montar = (
    linhas: any[],
    materiais: MaterialNoBanco[],
    opcoes: { jsonFalha?: boolean; prova?: Record<number, unknown>; cache?: any } = {},
  ) => {
    const banco = bancoDeFotos(materiais, { falhar: opcoes.jsonFalha });
    const prisma: any = {
      $queryRaw: banco.$queryRaw,
      coleta: {
        findMany: jest.fn(async () => linhas),
        count: jest.fn(async () => linhas.length),
        findUnique: jest.fn(async ({ where, select }: any) => {
          const c = linhas.find((l) => l.id === where.id);
          if (!c) return null;
          if (select?.fotos) return { fotos: opcoes.prova?.[c.id] ?? [] };
          if (select) return { id: c.id, ativo: c.ativo };
          return c;
        }),
      },
      material: {
        findMany: jest.fn(async ({ where }: any) =>
          materiais
            .filter((m) =>
              where.coletaId?.in
                ? where.coletaId.in.includes(m.coletaId)
                : m.coletaId === where.coletaId,
            )
            .sort((a, b) => a.id - b.id)
            .map((m) => ({ id: m.id, fotos: m.fotos })),
        ),
      },
    };
    const service = new ColetasService(
      prisma,
      {} as any,
      {} as any,
      { verificarExpiracao: jest.fn(async () => false) } as any,
      {} as any,
      {} as any,
      opcoes.cache,
    );
    return { service, prisma, banco };
  };

  const doisMateriais = (coletaId: number): MaterialNoBanco[] => [
    {
      id: 11,
      coletaId,
      fotos: [
        { foto: FOTO_A, miniatura: MINI_A },
        { foto: FOTO_B, miniatura: MINI_B },
      ],
    },
    { id: 12, coletaId, fotos: [{ foto: FOTO_C, miniatura: null }] },
  ];

  const materiaisDaLinha = [
    { id: 11, categoria: 'plastico', descricao: 'PET' },
    { id: 12, categoria: 'papelao', descricao: 'Papelão' },
  ];

  it('a lista leva só a miniatura da primeira foto do anúncio e o total', async () => {
    const { service } = montar([coleta(1, { materiais: materiaisDaLinha })], doisMateriais(1));

    const { data } = await service.findAll({});

    expect(data[0].materiais.map((m: any) => m.fotos)).toEqual([[MINI_A], []]);
    expect(data[0].totalDeFotos).toBe(3);
    // Foto inteira nenhuma, de nenhum material.
    const texto = JSON.stringify(data);
    for (const foto of [FOTO_A, FOTO_B, FOTO_C]) expect(texto).not.toContain(foto);
  });

  it('a consulta da lista nem pede as fotos ao banco, e o recorte vem pelo próprio banco', async () => {
    const { service, prisma, banco } = montar(
      [coleta(1, { materiais: materiaisDaLinha })],
      doisMateriais(1),
    );

    await service.findAll({});

    const args = prisma.coleta.findMany.mock.calls[0][0];
    expect(args.omit).toEqual({ fotos: true });
    expect(args.include.materiais).toEqual({ omit: { fotos: true }, orderBy: { id: 'asc' } });
    expect(banco.consultas).toHaveLength(1);
    expect(banco.consultas[0]).toMatch(/JSON_EXTRACT\(m\.fotos, '\$\[0\]\.miniatura'\)/);
    expect(prisma.material.findMany).not.toHaveBeenCalled();
  });

  it('se o banco recusar as funções de JSON, lê a coluna inteira e o resultado é o mesmo', async () => {
    const { service, prisma, banco } = montar(
      [coleta(1, { materiais: materiaisDaLinha })],
      doisMateriais(1),
      { jsonFalha: true },
    );

    const { data } = await service.findAll({});
    expect(data[0].materiais.map((m: any) => m.fotos)).toEqual([[MINI_A], []]);
    expect(data[0].totalDeFotos).toBe(3);
    expect(prisma.material.findMany).toHaveBeenCalledTimes(1);

    // E não paga a falha a cada pedido: a próxima já vai direto à coluna.
    await service.findAll({});
    expect(banco.tentativas).toBe(1);
    expect(prisma.material.findMany).toHaveBeenCalledTimes(2);
  });

  it('a foto do formato de 30/11, sem miniatura, não vira capa: o card mostra o ícone', async () => {
    const { service } = montar(
      [coleta(1, { materiais: [{ id: 11, categoria: 'plastico', descricao: 'PET' }] })],
      [{ id: 11, coletaId: 1, fotos: [FOTO_A, FOTO_B] }],
    );

    const { data } = await service.findAll({});

    expect(data[0].materiais[0].fotos).toEqual([]);
    expect(data[0].totalDeFotos).toBe(2);
    expect(JSON.stringify(data)).not.toContain(FOTO_A);
  });

  it('a prova de recebimento não sai na lista pública', async () => {
    const { service } = montar(
      [
        coleta(1, {
          status: 'finalizada',
          // Mesmo que a linha viesse com ela, sai.
          fotos: [FOTO_C],
          materiais: [{ id: 11, categoria: 'plastico', descricao: 'PET' }],
        }),
      ],
      [{ id: 11, coletaId: 1, fotos: [{ foto: FOTO_A, miniatura: MINI_A }] }],
    );

    const { data } = await service.findAll({});

    expect(data[0]).not.toHaveProperty('fotos');
    expect(JSON.stringify(data)).not.toContain(FOTO_C);
  });

  it('anúncio antigo, sem foto e com o texto "[]", continua listando', async () => {
    const { service } = montar(
      [
        coleta(1, { materiais: [{ id: 11, categoria: 'plastico', descricao: 'PET' }] }),
        coleta(2, { materiais: [{ id: 21, categoria: 'vidro', descricao: 'Vidro' }] }),
      ],
      [
        { id: 11, coletaId: 1, fotos: '[]' },
        { id: 21, coletaId: 2, fotos: null },
      ],
    );

    const { data } = await service.findAll({});

    expect(data).toHaveLength(2);
    expect(data.map((c: any) => c.totalDeFotos)).toEqual([0, 0]);
    expect(data.map((c: any) => c.materiais[0].fotos)).toEqual([[], []]);
  });

  it('a leitura do card devolve miniatura e endereço de cada foto, sem base64 da foto', async () => {
    const { service } = montar([coleta(1, { materiais: materiaisDaLinha })], doisMateriais(1));

    const card: any = await service.findById(1);

    expect(card.materiais.map((m: any) => m.fotos)).toEqual([
      [
        { miniatura: MINI_A, url: '/coletas/1/fotos/0' },
        { miniatura: MINI_B, url: '/coletas/1/fotos/1' },
      ],
      [{ miniatura: null, url: '/coletas/1/fotos/2' }],
    ]);
    expect(card.totalDeFotos).toBe(3);
    const texto = JSON.stringify(card);
    for (const foto of [FOTO_A, FOTO_B, FOTO_C]) expect(texto).not.toContain(foto);
  });

  describe('a prova de recebimento na leitura do card', () => {
    const PROVA = ['data:image/jpeg;base64,/9j/PROVA'];
    const comprada = () =>
      coleta(1, {
        status: 'finalizada',
        compradorId: COMPRADOR,
        transportadoraId: TRANSPORTADORA,
        materiais: materiaisDaLinha,
      });

    it.each([
      ['visitante sem login', null],
      ['outra conta qualquer', { id: 99, roles: ['comprador'] }],
    ])('não sai para %s, e nem é lida do banco', async (_quem, leitor) => {
      const { service, prisma } = montar([comprada()], doisMateriais(1), {
        prova: { 1: PROVA },
      });

      const card: any = await service.findById(1, leitor as any);

      expect(card).not.toHaveProperty('fotos');
      expect(JSON.stringify(card)).not.toContain('PROVA');
      expect(
        prisma.coleta.findUnique.mock.calls.some(([a]: any) => a.select?.fotos),
      ).toBe(false);
      // A consulta principal também não a pede.
      expect(prisma.coleta.findUnique.mock.calls[0][0].omit).toEqual({ fotos: true });
    });

    it.each([
      ['o vendedor', { id: VENDEDOR }],
      ['o comprador', { id: COMPRADOR }],
      ['a transportadora', { id: TRANSPORTADORA }],
      ['a administração (papéis gravados como texto)', { id: 77, roles: '["admin"]' }],
    ])('sai para %s', async (_quem, leitor) => {
      const { service } = montar([comprada()], doisMateriais(1), { prova: { 1: PROVA } });

      const card: any = await service.findById(1, leitor as any);

      expect(card.fotos).toEqual(PROVA);
    });
  });

  it('a compra que vence ao ler o card apaga o cache da lista', async () => {
    const cache = { invalidar: jest.fn() };
    const vencida = coleta(1, {
      status: 'negociando',
      expiraEm: new Date(Date.now() - 60_000),
      materiais: materiaisDaLinha,
    });
    const { service } = montar([vencida], doisMateriais(1), { cache });
    let primeira = true;
    (service as any).compras.verificarExpiracao = jest.fn(async () => {
      if (!primeira) return false;
      primeira = false;
      return true;
    });

    await service.findById(1);

    expect(cache.invalidar).toHaveBeenCalledTimes(1);
  });

  describe('a foto inteira (GET /coletas/:id/fotos/:indice)', () => {
    it('o índice conta as fotos do anúncio inteiro, material a material', async () => {
      const { service, banco } = montar([coleta(1, { materiais: materiaisDaLinha })], doisMateriais(1));

      const primeira = await service.fotoDoAnuncio(1, 0);
      const terceira = await service.fotoDoAnuncio(1, 2);

      expect(primeira.tipo).toBe('image/jpeg');
      expect(primeira.bytes).toEqual(decodificarFoto(FOTO_A)!.bytes);
      expect(terceira.tipo).toBe('image/webp');
      expect(terceira.bytes).toEqual(decodificarFoto(FOTO_C)!.bytes);
      // Só a foto pedida atravessou a rede: o banco recortou a posição.
      expect(banco.consultas.some((sql) => /JSON_EXTRACT\(m\.fotos, '\$\[0\]'\)/.test(sql))).toBe(
        true,
      );
    });

    it('o ETag é do conteúdo: a mesma foto dá o mesmo ETag, outra foto dá outro', async () => {
      const { service } = montar([coleta(1, { materiais: materiaisDaLinha })], doisMateriais(1));

      const a1 = await service.fotoDoAnuncio(1, 0);
      const a2 = await service.fotoDoAnuncio(1, 0);
      const b = await service.fotoDoAnuncio(1, 1);

      expect(a1.etag).toMatch(/^"[A-Za-z0-9_-]+"$/);
      expect(a1.etag).toBe(a2.etag);
      expect(b.etag).not.toBe(a1.etag);
    });

    it('serve a foto do formato antigo (só o texto) e a da coluna gravada como texto JSON', async () => {
      const { service } = montar(
        [coleta(1, { materiais: [{ id: 11 }, { id: 12 }] })],
        [
          { id: 11, coletaId: 1, fotos: [FOTO_B] },
          { id: 12, coletaId: 1, fotos: JSON.stringify([FOTO_C]) },
        ],
      );

      expect((await service.fotoDoAnuncio(1, 0)).tipo).toBe('image/png');
      expect((await service.fotoDoAnuncio(1, 1)).tipo).toBe('image/webp');
    });

    it('cai na coluna inteira se o banco recusar as funções de JSON', async () => {
      const { service, prisma } = montar(
        [coleta(1, { materiais: materiaisDaLinha })],
        doisMateriais(1),
        { jsonFalha: true },
      );

      const foto = await service.fotoDoAnuncio(1, 1);

      expect(foto.tipo).toBe('image/png');
      expect(prisma.material.findMany).toHaveBeenCalled();
    });

    it.each([
      ['índice além das fotos', 1, 3],
      ['índice negativo', 1, -1],
      ['card que não existe', 9, 0],
    ])('404 para %s', async (_caso, id, indice) => {
      const { service } = montar([coleta(1, { materiais: materiaisDaLinha })], doisMateriais(1));
      await expect(service.fotoDoAnuncio(id, indice)).rejects.toBeInstanceOf(NotFoundException);
    });

    it('404 para card fora do ar e para foto que não é imagem embutida', async () => {
      const fora = montar(
        [coleta(1, { ativo: false, materiais: materiaisDaLinha })],
        doisMateriais(1),
      );
      await expect(fora.service.fotoDoAnuncio(1, 0)).rejects.toBeInstanceOf(NotFoundException);

      const endereco = montar(
        [coleta(1, { materiais: [{ id: 11 }] })],
        [{ id: 11, coletaId: 1, fotos: [{ url: 'https://exemplo.com/a.jpg' }] }],
      );
      await expect(endereco.service.fotoDoAnuncio(1, 0)).rejects.toBeInstanceOf(
        NotFoundException,
      );
    });
  });
});

describe('fotosDoMaterial lê o formato de hoje', () => {
  it('o objeto { foto, miniatura } conta como foto', () => {
    expect(fotosDoMaterial([{ foto: FOTO_A, miniatura: MINI_A }, { miniatura: MINI_A }])).toEqual([
      { foto: FOTO_A, miniatura: MINI_A },
    ]);
  });
});
