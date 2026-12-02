import { plainToInstance } from 'class-transformer';
import { validateSync } from 'class-validator';
import { CreateColetaDto } from './create-coleta.dto';

/** Um JPEG mínimo como data URL: o formato que a web e o app mandam. */
const FOTO = 'data:image/jpeg;base64,/9j/4AAQSkZJRg==';

const base = () => ({
  enderecoOrigem: 'Rua das Flores, 100',
  modeloPreco: 'fixo',
  precoSugerido: 150,
  // Etapa 6 do processo: informar o preço do frete passou a ser obrigatório na
  // criação do card, e o card precisa nascer com ao menos uma janela.
  precoFrete: 80,
  quantidadeEstimada: 'Aprox. 50kg',
  // RF09: o anúncio só é publicado com ao menos uma foto do resíduo.
  materiais: [{ categoria: 'plastico', descricao: 'PET', fotos: [FOTO] }],
  disponibilidades: [
    {
      dia: '2026-10-01',
      horaInicio: '08:00',
      horaFim: '12:00',
      tiposLogistica: ['retirada'],
    },
  ],
});

const erros = (corpo: any): string[] => {
  const dto = plainToInstance(CreateColetaDto, corpo, {
    enableImplicitConversion: true,
  });
  return validateSync(dto, { whitelist: true }).flatMap((e) => [
    ...Object.values(e.constraints ?? {}),
    ...(e.children ?? []).flatMap((c) =>
      (c.children ?? []).flatMap((cc) => Object.values(cc.constraints ?? {})),
    ),
  ]);
};

describe('CreateColetaDto', () => {
  it('aceita um corpo completo e válido', () => {
    expect(erros(base())).toHaveLength(0);
  });

  describe('campos obrigatórios do diagrama', () => {
    it.each([
      ['enderecoOrigem', 'endereço'],
      ['quantidadeEstimada', 'quantidade'],
    ])('recusa sem %s, citando o campo na mensagem', (campo, termo) => {
      const corpo: any = base();
      delete corpo[campo];
      const e = erros(corpo);
      expect(e.length).toBeGreaterThan(0);
      expect(e.join(' ').toLowerCase()).toContain(termo);
    });

    it('recusa lista de materiais vazia', () => {
      const e = erros({ ...base(), materiais: [] });
      expect(e.join(' ')).toMatch(/ao menos um tipo de material/);
    });

    it('recusa campo obrigatório preenchido só com espaços', () => {
      expect(erros({ ...base(), enderecoOrigem: '   ' }).length).toBeGreaterThan(0);
    });
  });

  describe('categoria do material', () => {
    it('aceita categoria do catálogo', () => {
      expect(erros(base())).toHaveLength(0);
    });

    it('recusa categoria inventada, listando as válidas', () => {
      const e = erros({
        ...base(),
        materiais: [{ categoria: 'isopor', descricao: 'X' }],
      });
      expect(e.join(' ')).toMatch(/categoria deve ser uma de/);
      expect(e.join(' ')).toContain('plastico');
    });
  });

  describe('modelo de preço', () => {
    it.each(['fixo', 'fixo_negociavel', 'negociavel'])('aceita %s', (m) => {
      const corpo: any = { ...base(), modeloPreco: m };
      if (m === 'negociavel') delete corpo.precoSugerido;
      expect(erros(corpo)).toHaveLength(0);
    });

    it('recusa modelo desconhecido', () => {
      expect(erros({ ...base(), modeloPreco: 'leilao' }).length).toBeGreaterThan(0);
    });

    it('recusa preço negativo', () => {
      expect(erros({ ...base(), precoSugerido: -10 }).length).toBeGreaterThan(0);
    });
  });

  describe('coordenadas', () => {
    it('aceita coordenada válida', () => {
      expect(erros({ ...base(), latOrigem: -19.92, lngOrigem: -43.94 })).toHaveLength(0);
    });

    it('recusa latitude fora do intervalo', () => {
      expect(erros({ ...base(), latOrigem: 120 }).length).toBeGreaterThan(0);
    });
  });

  describe('janelas de disponibilidade', () => {
    it('aceita janela bem formada', () => {
      const e = erros({
        ...base(),
        disponibilidades: [
          { dia: '2026-09-10', horaInicio: '08:00', horaFim: '12:00', tiposLogistica: ['retirada'] },
        ],
      });
      expect(e).toHaveLength(0);
    });

    it('recusa data em formato errado', () => {
      const e = erros({
        ...base(),
        disponibilidades: [{ dia: '10/09/2026', horaInicio: '08:00', horaFim: '12:00' }],
      });
      expect(e.join(' ')).toMatch(/AAAA-MM-DD/);
    });

    it('recusa hora inválida', () => {
      const e = erros({
        ...base(),
        disponibilidades: [{ dia: '2026-09-10', horaInicio: '25:00', horaFim: '12:00' }],
      });
      expect(e.join(' ')).toMatch(/HH:MM/);
    });

    it('recusa modalidade de entrega inexistente', () => {
      const e = erros({
        ...base(),
        disponibilidades: [
          { dia: '2026-09-10', horaInicio: '08:00', horaFim: '12:00', tiposLogistica: ['drone'] },
        ],
      });
      expect(e.join(' ')).toMatch(/tiposLogistica aceita/);
    });
  });

  describe('formas de pagamento', () => {
    it('aceita as do catálogo', () => {
      expect(erros({ ...base(), formasPagamento: ['pix', 'cartao'] })).toHaveLength(0);
    });

    it('recusa forma desconhecida', () => {
      expect(erros({ ...base(), formasPagamento: ['bitcoin'] }).length).toBeGreaterThan(0);
    });
  });
});

/**
 * Etapa 6 do processo: quem define o frete é o vendedor, na criação do card, e
 * o card precisa dizer por quais modalidades o material pode sair. Sem isso o
 * comprador escolheria um transporte que não existe.
 */
describe('CreateColetaDto — as exigências da etapa 6', () => {
  it('recusa card sem preço de frete', () => {
    const corpo: any = base();
    delete corpo.precoFrete;
    expect(erros(corpo).join(' ')).toContain('precoFrete');
  });

  it('recusa preço de frete negativo', () => {
    expect(erros({ ...base(), precoFrete: -1 }).join(' ')).toContain('negativo');
  });

  it('aceita frete zero, que é o vendedor dizendo que não cobra', () => {
    expect(erros({ ...base(), precoFrete: 0 })).toHaveLength(0);
  });

  it('recusa card sem nenhuma janela de data e hora', () => {
    expect(erros({ ...base(), disponibilidades: [] }).join(' ')).toContain(
      'janela',
    );
  });

  it('recusa janela sem modalidade de entrega', () => {
    const corpo = base();
    corpo.disponibilidades[0].tiposLogistica = [];
    expect(erros(corpo).length).toBeGreaterThan(0);
  });

  it('aceita peso por material, que alimenta a sugestão de frete', () => {
    const corpo: any = base();
    corpo.materiais[0].quantidadeEstimadaKg = 500;
    expect(erros(corpo)).toHaveLength(0);
  });
});

/**
 * RF09: ao menos uma foto do resíduo para publicar. A regra é do anúncio
 * inteiro, somando os materiais, e cada foto é imagem em data URL de até 2 MB.
 */
describe('CreateColetaDto — a foto do resíduo (RF09)', () => {
  it('recusa anúncio sem foto nenhuma, com mensagem em português', () => {
    const corpo: any = base();
    delete corpo.materiais[0].fotos;
    expect(erros(corpo).join(' ')).toContain('anexe ao menos uma foto do resíduo');
  });

  it('recusa lista de fotos vazia', () => {
    const corpo: any = base();
    corpo.materiais[0].fotos = [];
    expect(erros(corpo).join(' ')).toContain('ao menos uma foto');
  });

  it('aceita a foto em qualquer material do lote, não exige uma por material', () => {
    const corpo: any = base();
    corpo.materiais = [
      { categoria: 'plastico', descricao: 'PET' },
      { categoria: 'papelao', descricao: 'Papelão', fotos: [FOTO] },
    ];
    expect(erros(corpo)).toHaveLength(0);
  });

  it.each([
    ['PNG', 'data:image/png;base64,iVBORw0KGgo='],
    ['WebP', 'data:image/webp;base64,UklGRg=='],
  ])('aceita %s', (_n, foto) => {
    const corpo: any = base();
    corpo.materiais[0].fotos = [foto];
    expect(erros(corpo)).toHaveLength(0);
  });

  it.each([
    ['endereço da internet', 'https://exemplo.com/foto.jpg'],
    ['outro tipo de arquivo', 'data:text/html;base64,PGgxPg=='],
    ['imagem sem base64', 'data:image/svg+xml,<svg/>'],
  ])('recusa %s', (_n, foto) => {
    const corpo: any = base();
    corpo.materiais[0].fotos = [foto];
    expect(erros(corpo).join(' ')).toContain('JPEG, PNG ou WebP');
  });

  it('recusa mais de cinco fotos no anúncio, somando os materiais', () => {
    const corpo: any = base();
    corpo.materiais = [
      { categoria: 'plastico', descricao: 'PET', fotos: [FOTO, FOTO, FOTO] },
      { categoria: 'papelao', descricao: 'Papelão', fotos: [FOTO, FOTO, FOTO] },
    ];
    expect(erros(corpo).join(' ')).toContain('no máximo 5 fotos');
  });

  it('aceita até cinco fotos', () => {
    const corpo: any = base();
    corpo.materiais[0].fotos = [FOTO, FOTO, FOTO, FOTO, FOTO];
    expect(erros(corpo)).toHaveLength(0);
  });

  it('recusa foto acima de 2 MB já no DTO', () => {
    const corpo: any = base();
    corpo.materiais[0].fotos = ['data:image/jpeg;base64,' + 'A'.repeat(3_000_000)];
    expect(erros(corpo).join(' ')).toContain('2 MB');
  });
});

/**
 * A miniatura de cada foto, que a lista do mapa mostra no lugar da foto
 * inteira. Opcional e alinhada pelo índice com as fotos.
 */
describe('CreateColetaDto — a miniatura de cada foto', () => {
  const MINIATURA = 'data:image/jpeg;base64,/9j/4AAQ';

  it('aceita o corpo sem miniatura nenhuma (cliente antigo)', () => {
    expect(erros(base())).toHaveLength(0);
  });

  it('aceita uma miniatura por foto, e null onde a tela não conseguiu gerar', () => {
    const corpo: any = base();
    corpo.materiais[0].fotos = [FOTO, FOTO];
    corpo.materiais[0].miniaturas = [MINIATURA, null];
    expect(erros(corpo)).toHaveLength(0);
  });

  it('recusa mais miniaturas que fotos no material', () => {
    const corpo: any = base();
    corpo.materiais[0].miniaturas = [MINIATURA, MINIATURA];
    expect(erros(corpo).join(' ')).toMatch(/mais miniaturas que fotos/);
  });

  it('recusa miniatura que não é imagem', () => {
    const corpo: any = base();
    corpo.materiais[0].miniaturas = ['data:text/html;base64,PGgxPg=='];
    expect(erros(corpo).join(' ')).toMatch(/JPEG, PNG ou WebP de até 60 KB/);
  });

  it('recusa miniatura acima de 60 KB já no DTO', () => {
    const corpo: any = base();
    corpo.materiais[0].miniaturas = ['data:image/jpeg;base64,' + 'A'.repeat(90_000)];
    expect(erros(corpo).join(' ')).toMatch(/60 KB/);
  });

  it('a miniatura passa pelo whitelist (está declarada no DTO)', () => {
    const corpo: any = base();
    corpo.materiais[0].miniaturas = [MINIATURA];
    const dto = plainToInstance(CreateColetaDto, corpo);
    expect(validateSync(dto, { whitelist: true })).toHaveLength(0);
    expect(dto.materiais[0].miniaturas).toEqual([MINIATURA]);
  });
});

/**
 * `ativo` e `compradorId` saíram do corpo: o anúncio nasce ativo e sem
 * comprador. Com o `whitelist` do ValidationPipe, campo não declarado é
 * descartado — e é isso que impede publicar um anúncio já "vendido".
 */
describe('CreateColetaDto — campos que o vendedor não escolhe', () => {
  it.each(['ativo', 'compradorId'])('descarta %s em silêncio', (campo) => {
    const dto: any = plainToInstance(
      CreateColetaDto,
      { ...base(), ativo: false, compradorId: 99 },
      { enableImplicitConversion: true },
    );
    validateSync(dto, { whitelist: true });
    expect(dto).not.toHaveProperty(campo);
  });
});
