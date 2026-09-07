import { plainToInstance } from 'class-transformer';
import { validateSync } from 'class-validator';
import { CreateColetaDto } from './create-coleta.dto';

const base = () => ({
  enderecoOrigem: 'Rua das Flores, 100',
  modeloPreco: 'fixo',
  precoSugerido: 150,
  quantidadeEstimada: 'Aprox. 50kg',
  materiais: [{ categoria: 'plastico', descricao: 'PET' }],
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
