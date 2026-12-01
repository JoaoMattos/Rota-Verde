import { BadRequestException } from '@nestjs/common';
import { ColetasService } from './coletas.service';
import {
  AVISO_FOTOS_DEMAIS,
  AVISO_FOTO_GRANDE,
  AVISO_SEM_FOTO,
  contarFotosDoAnuncio,
  fotosDoMaterial,
  problemaDaFoto,
  resumirFotosParaLista,
} from './fotos-do-anuncio';

/**
 * RF09: a foto do resíduo é obrigatória na publicação, e as fotos não podem
 * transformar a lista pública de anúncios num download de dezenas de MB.
 */
const FOTO_A = 'data:image/jpeg;base64,/9j/4AAQSkZJRg==';
const FOTO_B = 'data:image/png;base64,iVBORw0KGgo=';
const FOTO_C = 'data:image/webp;base64,UklGRg==';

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

  it('na lista fica só a primeira foto do anúncio, com o total ao lado', () => {
    const r = resumirFotosParaLista([
      { id: 1, fotos: [] },
      { id: 2, fotos: [FOTO_A, FOTO_B] },
      { id: 3, fotos: [FOTO_C] },
    ]);
    expect(r.totalDeFotos).toBe(3);
    expect(r.materiais.map((m) => m.fotos)).toEqual([[], [FOTO_A], []]);
    // O resto do material não muda.
    expect(r.materiais.map((m) => m.id)).toEqual([1, 2, 3]);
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
          return { id: 1, ...data, materiais: [], disponibilidades: [] };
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

  it('grava as fotos como LISTA em cada material, e lista vazia no material sem foto', async () => {
    await service.create(
      GERADOR,
      corpo([
        { categoria: 'plastico', descricao: 'PET', fotos: [`  ${FOTO_A}  `, FOTO_B] },
        { categoria: 'papelao', descricao: 'Papelão' },
      ]),
    );
    expect(gravado.materiais.create.map((m: any) => m.fotos)).toEqual([[FOTO_A, FOTO_B], []]);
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
  const coleta = (id: number, materiais: any[], extra: any = {}) => ({
    id,
    ativo: true,
    status: 'disponivel',
    geradorId: 10,
    modeloPreco: 'fixo',
    precoSugerido: 100,
    precoFinal: null,
    precoFrete: 20,
    freteSugerido: 18,
    expiraEm: null,
    // A prova de recebimento, gravada na própria coleta.
    fotos: [FOTO_C],
    materiais,
    disponibilidades: [{ tiposLogistica: ['retirada'] }],
    ...extra,
  });

  const montar = (linhas: any[]) =>
    new ColetasService(
      {
        coleta: {
          findMany: jest.fn(async () => linhas),
          count: jest.fn(async () => linhas.length),
          findUnique: jest.fn(async () => linhas[0]),
        },
      } as any,
      {} as any,
      {} as any,
      { verificarExpiracao: jest.fn() } as any,
      {} as any,
      {} as any,
    );

  it('a lista leva só a primeira foto do anúncio e o total', async () => {
    const service = montar([
      coleta(1, [
        { id: 11, categoria: 'plastico', descricao: 'PET', fotos: [FOTO_A, FOTO_B] },
        { id: 12, categoria: 'papelao', descricao: 'Papelão', fotos: [FOTO_C] },
      ]),
    ]);

    const { data } = await service.findAll({});

    expect(data[0].materiais.map((m: any) => m.fotos)).toEqual([[FOTO_A], []]);
    expect(data[0].totalDeFotos).toBe(3);
  });

  it('a prova de recebimento não sai na lista pública', async () => {
    const service = montar([
      coleta(1, [{ id: 11, categoria: 'plastico', descricao: 'PET', fotos: [FOTO_A] }], {
        status: 'finalizada',
      }),
    ]);

    const { data } = await service.findAll({});

    expect(data[0]).not.toHaveProperty('fotos');
    expect(JSON.stringify(data)).not.toContain(FOTO_C);
  });

  it('anúncio antigo, sem foto e com o texto "[]", continua listando', async () => {
    const service = montar([
      coleta(1, [{ id: 11, categoria: 'plastico', descricao: 'PET', fotos: '[]' }]),
      coleta(2, [{ id: 21, categoria: 'vidro', descricao: 'Vidro', fotos: null }]),
    ]);

    const { data } = await service.findAll({});

    expect(data).toHaveLength(2);
    expect(data.map((c: any) => c.totalDeFotos)).toEqual([0, 0]);
    expect(data.map((c: any) => c.materiais[0].fotos)).toEqual([[], []]);
  });

  it('a leitura do card devolve todas as fotos', async () => {
    const service = montar([
      coleta(1, [
        { id: 11, categoria: 'plastico', descricao: 'PET', fotos: [FOTO_A, FOTO_B] },
      ]),
    ]);

    const card: any = await service.findById(1);

    expect(card.materiais[0].fotos).toEqual([FOTO_A, FOTO_B]);
  });
});
