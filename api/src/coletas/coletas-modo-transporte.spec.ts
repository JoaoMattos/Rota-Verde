import { ColetasService } from './coletas.service';

/**
 * O card diz quem faz o transporte (`modosTransporte`) e quanto o comprador
 * paga em cada modalidade (`previaFechamento`), para o checkout mudar o total
 * na hora sem refazer conta na tela.
 */
describe('ColetasService — quem faz o transporte e a prévia do total', () => {
  const base = {
    id: 1,
    ativo: true,
    status: 'disponivel',
    geradorId: 10,
    modeloPreco: 'fixo',
    precoSugerido: 200,
    precoFinal: null,
    precoFrete: 50,
    freteSugerido: 48,
    expiraEm: null,
  };

  const montar = (coletas: any[]) => {
    const prisma: any = {
      coleta: {
        findMany: jest.fn(async () => coletas),
        count: jest.fn(async () => coletas.length),
        findUnique: jest.fn(async () => coletas[0]),
      },
      // As fotos são lidas à parte (ver coletas-fotos.spec.ts); aqui, nenhuma.
      $queryRaw: jest.fn(async () => []),
    };
    return new ColetasService(
      prisma,
      {} as any,
      {} as any,
      { verificarExpiracao: jest.fn() } as any,
      {} as any,
      {} as any,
    );
  };

  it('lista os modos das janelas e a prévia por modalidade, em reais', async () => {
    const service = montar([
      {
        ...base,
        disponibilidades: [
          { tiposLogistica: ['entrega_gerador'] },
          { tiposLogistica: ['retirada', 'terceirizada'] },
        ],
      },
    ]);

    const { data } = await service.findAll({});

    expect(data[0].modosTransporte).toEqual(['comprador', 'vendedor']);
    expect(data[0].previaFechamento).toEqual({
      // 200 + 1% (2) = 202, sem frete
      retirada: { valorMaterial: 200, freteCobrado: 0, comissaoComprador: 2, totalComprador: 202 },
      entrega_gerador: { valorMaterial: 200, freteCobrado: 50, comissaoComprador: 2, totalComprador: 252 },
      terceirizada: { valorMaterial: 200, freteCobrado: 50, comissaoComprador: 2, totalComprador: 252 },
    });
    // A sugestão do frete continua fora da lista pública.
    expect(data[0]).not.toHaveProperty('freteSugerido');
  });

  it('a prévia usa o preço acordado quando há negociação fechada', async () => {
    const service = montar([
      { ...base, precoFinal: 150, disponibilidades: [{ tiposLogistica: ['terceirizada'] }] },
    ]);
    const { data } = await service.findAll({});
    expect(data[0].modosTransporte).toEqual(['terceiro']);
    expect(data[0].previaFechamento!.terceirizada.totalComprador).toBe(201.5);
  });

  it('sem preço (só propostas) não há prévia, e janela antiga mostra o modo mais próximo', async () => {
    const service = montar([
      {
        ...base,
        modeloPreco: 'negociavel',
        precoSugerido: null,
        disponibilidades: [{ tiposLogistica: '["retirada","entrega_gerador","terceirizada"]' }],
      },
    ]);
    const { data } = await service.findAll({});
    expect(data[0].previaFechamento).toBeNull();
    expect(data[0].modosTransporte).toEqual(['comprador']);
  });

  it('o detalhe do card traz os mesmos campos', async () => {
    const service = montar([
      { ...base, disponibilidades: [{ tiposLogistica: ['entrega_gerador'] }], negociacoes: [] },
    ]);
    const coleta = await service.findById(1);
    expect(coleta.modosTransporte).toEqual(['vendedor']);
    expect(coleta.previaFechamento!.entrega_gerador.totalComprador).toBe(252);
  });
});
