import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { DocumentosService } from './documentos.service';
import { ProvedorDocumentosSimulado } from './provedores/provedor-simulado';
import { NotificacoesService } from '../notificacoes/notificacoes.service';
import {
  TIPOS_DOCUMENTO,
  type EntradaEmissao,
  type SaidaEmissao,
} from './provedores/provedor-documentos';

/**
 * O que este serviço promete, e é o que está provado aqui:
 *
 *  - falha de emissão NÃO derruba o pagamento que já foi feito;
 *  - a mesma confirmação chegando duas vezes não emite dois documentos;
 *  - quem não participa da compra não vê documento nenhum;
 *  - a modalidade que vale é a CONGELADA no pagamento, não a da coleta;
 *  - dado fiscal que falta vira pendência escrita, nunca valor inventado;
 *  - só se reemite o que falhou.
 *
 * O dublê de Prisma segue o formato de pagamentos.service.spec.ts: objetos
 * simples guardando arrays, sem client gerado — é por isso que o tratamento do
 * P2002 no serviço compara `erro.code` em vez de usar `instanceof`.
 */
describe('DocumentosService', () => {
  let documentos: any[];
  let eventos: any[];
  let notificacoes: any[];
  let pagamentos: any[];
  let coleta: any;

  const CNPJ_VENDEDOR = '12.345.678/0001-95';
  const CNPJ_COMPRADOR = '98.765.432/0001-10';

  /** Empresa como o cadastro de hoje a produz: sem IE, sem IBGE, sem CRT. */
  const empresa = (extra: any = {}) => ({
    razaoSocial: 'Recicla Minas LTDA',
    cnpj: CNPJ_VENDEDOR,
    email: 'contato@exemplo.test',
    telefone: '31999990000',
    endereco: 'Rua das Flores, 123 - Centro',
    cep: '30110-000',
    numero: null,
    cidade: 'Belo Horizonte',
    estado: 'MG',
    inscricaoEstadual: null,
    codigoIbge: null,
    crt: null,
    ...extra,
  });

  const usuario = (id: number, nome: string, comEmpresa: any) => ({
    id,
    nomeCompleto: nome,
    email: `u${id}@exemplo.test`,
    telefone: '31988880000',
    cpf: null,
    cnpj: null,
    endereco: 'Rua das Flores, 123 - Centro',
    numero: null,
    complemento: null,
    cidade: 'Belo Horizonte',
    estado: 'MG',
    cep: '30110-000',
    empresa: comEmpresa,
  });

  const novaColeta = (extra: any = {}) => ({
    id: 1,
    geradorId: 10,
    compradorId: 20,
    transportadoraId: 30,
    status: 'em_transito',
    ativo: true,
    precoFinal: 500,
    precoFrete: 80,
    tipoLogistica: 'terceirizada',
    observacoes: null,
    materiais: [
      {
        id: 1,
        categoria: 'plastico',
        descricao: 'PET pos-consumo prensado',
        quantidadeEstimadaKg: 200,
        quantidadeRealKg: 200,
        precoPorKg: 2.5,
      },
    ],
    gerador: usuario(10, 'Maria Geradora', empresa()),
    comprador: usuario(
      20,
      'Joao Comprador',
      empresa({ razaoSocial: 'Industria Compradora SA', cnpj: CNPJ_COMPRADOR }),
    ),
    transportadora: usuario(
      30,
      'Transportes Rapidos',
      empresa({
        razaoSocial: 'Transportes Rapidos ME',
        cnpj: '11.222.333/0001-44',
      }),
    ),
    ...extra,
  });

  const novoPagamento = (extra: any = {}) => ({
    id: 77,
    coletaId: 1,
    compradorId: 20,
    vendedorId: 10,
    situacao: 'em_custodia',
    // A modalidade CONGELADA no pagamento. É esta que manda.
    tipoLogistica: 'terceirizada',
    valorTotal: 585,
    ...extra,
  });

  const casa = (linha: any, where: any = {}) => {
    if (where.coletaId !== undefined && linha.coletaId !== where.coletaId) {
      return false;
    }
    if (where.tipo !== undefined && linha.tipo !== where.tipo) return false;
    if (where.serie !== undefined && String(linha.serie) !== String(where.serie)) {
      return false;
    }
    if (where.situacao !== undefined) {
      const aceitas = where.situacao?.in ?? [where.situacao];
      if (!aceitas.includes(linha.situacao)) return false;
    }
    return true;
  };

  /**
   * O dublê é reconstruído a cada teste, e não declarado uma vez só.
   *
   * Vários testes trocam a implementação de `documento.create` para simular o
   * P2002 ou a queda do banco; `jest.clearAllMocks()` limpa as chamadas mas
   * NÃO devolve a implementação original, então um dublê compartilhado levaria
   * a falha de um teste para dentro do seguinte.
   */
  const criarPrisma = () => {
    const prisma: any = {
    coleta: {
      // Serve tanto para o `include` completo da emissão quanto para o
      // `select` enxuto da checagem de participante: campo a mais não atrapalha.
      findUnique: jest.fn(async ({ where }: any) =>
        where.id === coleta.id ? coleta : null,
      ),
    },
    documento: {
      findMany: jest.fn(async ({ where }: any) =>
        documentos
          .filter((d) => casa(d, where))
          .slice()
          .reverse(),
      ),
      findUnique: jest.fn(async ({ where }: any) => {
        const achado = documentos.find((d) => d.id === where.id);
        return achado ? { ...achado, coleta } : null;
      }),
      create: jest.fn(async ({ data }: any) => {
        const linha = { id: documentos.length + 1, criadoEm: new Date(), ...data };
        documentos.push(linha);
        return linha;
      }),
      update: jest.fn(async ({ where, data }: any) => {
        const linha = documentos.find((d) => d.id === where.id);
        Object.assign(linha, data);
        return linha;
      }),
      // Usado pelo anúncio na conversa, para saber se ao menos um documento
      // saiu. Faltar aqui não daria erro visível: a chamada estouraria dentro
      // do try/catch do anúncio e o evento simplesmente nunca seria escrito,
      // com todos os testes continuando verdes. Foi o que aconteceu até este
      // dublê ganhar o método.
      count: jest.fn(async ({ where }: any) =>
        documentos.filter((d) => casa(d, where)).length,
      ),
    },
    documentoEvento: {
      create: jest.fn(async ({ data }: any) => {
        eventos.push(data);
        return data;
      }),
    },
    notificacao: {
      create: jest.fn(async ({ data }: any) => {
        notificacoes.push(data);
        return data;
      }),
    },
    // Lido por NotificacoesService.criarSeQuiser antes de gravar.
    // `preferencias: null` = conta que nunca abriu Configurações = tudo
    // ligado, que é o que estes testes assumem.
    usuario: {
      findUnique: jest.fn(async () => ({ preferencias: null })),
    },
    pagamento: {
      findFirst: jest.fn(async ({ where }: any) => {
        const achados = pagamentos.filter((p) => casa(p, where));
        return achados.length ? achados[achados.length - 1] : null;
      }),
    },
    transacao: {
      findFirst: jest.fn(async () => null),
    },
    // O dublê roda o corpo da transação contra ele mesmo. Não simula
    // isolamento — quem garante a exclusividade de verdade é o índice
    // `uk_documento_vivo`, e o que se testa aqui é o tratamento do P2002 que
    // ele devolve.
    $transaction: jest.fn(async (fn: any) => fn(prisma)),
    };

    return prisma;
  };

  let prisma: any;
  // Dublê do registro de eventos na conversa, reconstruído a cada teste.
  let mensagensSistema: any;

  /** Um provedor de mentira, para decidir o desfecho em cada teste. */
  const espiao = (
    emitir: (entrada: EntradaEmissao) => Promise<SaidaEmissao>,
  ) => {
    const provedor: any = {
      nome: 'espiao',
      rotulo: 'Emissor de teste',
      ambiente: 'simulado',
      simulado: true,
      aviso: 'SIMULACAO — documento sem valor fiscal.',
      tipos: TIPOS_DOCUMENTO,
      descrever: () => ({
        provedor: 'espiao',
        nome: 'Emissor de teste',
        ambiente: 'simulado',
        simulado: true,
        aviso: 'SIMULACAO — documento sem valor fiscal.',
        tipos: TIPOS_DOCUMENTO,
        prerequisitosFaltando: [],
      }),
      entradas: [] as EntradaEmissao[],
    };

    provedor.emitir = jest.fn(async (entrada: EntradaEmissao) => {
      // Cópia rasa: o serviço reaproveita o array de pendências, e guardar a
      // referência viva faria o teste ler o estado de depois.
      provedor.entradas.push({ ...entrada, pendencias: [...entrada.pendencias] });
      return emitir(entrada);
    });

    return provedor;
  };

  // O serviço de notificação entra REAL, rodando contra o mesmo dublê de
  // Prisma, e não como mais um `jest.fn`. A razão: a partir da issue #31 é ele
  // quem decide se a notificação é gravada, consultando a preferência do
  // usuário. Um dublê aqui provaria apenas que este serviço pediu a criação —
  // e os testes deste arquivo afirmam que a notificação EXISTE.
  //
  // `usuario.findUnique` do dublê devolve `preferencias: null`, que é o
  // estado de quem nunca abriu Configurações: tudo ligado. É o cenário que
  // estes testes sempre assumiram.
  const comProvedor = (provedor: any) =>
    new DocumentosService(
      prisma,
      provedor,
      mensagensSistema,
      new NotificacoesService(prisma as any),
    );

  const comSimulado = () =>
    new DocumentosService(
      prisma,
      new ProvedorDocumentosSimulado(),
      mensagensSistema,
      new NotificacoesService(prisma as any),
    );

  beforeEach(() => {
    documentos = [];
    eventos = [];
    notificacoes = [];
    mensagensSistema = { registrar: jest.fn(async () => undefined) };
    coleta = novaColeta();
    pagamentos = [novoPagamento()];
    prisma = criarPrisma();
  });

  // ============================================================
  // O CAMINHO FELIZ, COM O PROVEDOR SIMULADO DE VERDADE
  // ============================================================

  it('emite NF-e e MTR quando o pagamento entra em custódia, os dois marcados como simulados', async () => {
    await comSimulado().emitirPorPagamento(novoPagamento());

    expect(documentos.map((d) => d.tipo).sort()).toEqual(['mtr', 'nfe']);
    expect(documentos.every((d) => d.situacao === 'emitido')).toBe(true);
    expect(documentos.every((d) => d.simulado === true)).toBe(true);
    expect(documentos.every((d) => d.ambiente === 'simulado')).toBe(true);
    expect(documentos.every((d) => String(d.aviso).length > 0)).toBe(true);

    // A trilha registra as duas transições de cada documento.
    expect(eventos.map((e) => `${e.de ?? ''}>${e.para}`)).toEqual([
      '>pendente',
      'pendente>emitido',
      '>pendente',
      'pendente>emitido',
    ]);
    expect(eventos.every((e) => e.simulado === true)).toBe(true);

    // As duas pontas avisadas, com o tipo de notificação novo.
    expect(notificacoes.map((n) => n.tipo)).toEqual([
      'documento_emitido',
      'documento_emitido',
      'documento_emitido',
      'documento_emitido',
    ]);
    expect(notificacoes.map((n) => n.usuarioId).sort()).toEqual([
      10, 10, 20, 20,
    ]);
  });

  it('o XML da NF-e sai gravado no documento, com content type', async () => {
    await comSimulado().emitirPorPagamento(novoPagamento());

    const nfe = documentos.find((d) => d.tipo === 'nfe');
    expect(nfe.contentType).toBe('application/xml');
    expect(nfe.conteudo).toContain('<infNFe');
    expect(String(nfe.chaveAcesso)).toHaveLength(44);
    // Sem protocolo: nenhum órgão autorizou nada.
    expect(nfe.protocolo).toBeNull();
  });

  // ============================================================
  // FALHA DO PROVEDOR NÃO DERRUBA O PAGAMENTO
  // ============================================================

  // ============================================================
  // O MARCO DOS DOCUMENTOS NA CONVERSA
  // ============================================================

  it('anuncia na conversa quando a papelada sai', async () => {
    await comSimulado().emitirPorPagamento(novoPagamento());

    expect(mensagensSistema.registrar).toHaveBeenCalledTimes(1);
    const [coletaId, evento, texto, atorId] =
      mensagensSistema.registrar.mock.calls[0];
    expect(coletaId).toBe(coleta.id);
    expect(evento).toBe('documentos_emitidos');
    // Sem ator: nenhuma pessoa emitiu, foi consequência do pagamento.
    expect(atorId).toBeNull();
    // A advertência de simulação viaja junto. É no chat que a pessoa vai atrás
    // do documento, e é ali que ela precisa ler que ele não vale.
    expect(texto.toUpperCase()).toContain('SIMULA');
  });

  /**
   * O SILÊNCIO TAMBÉM É UMA DECISÃO, E ESTE TESTE A PRENDE.
   *
   * Quando nada foi emitido, a conversa não diz nada. A falha já vira
   * notificação para as duas partes, com motivo e com o que fazer; repeti-la
   * no chat como marco da transação só anunciaria ao comprador, no meio da
   * conversa com o vendedor, um problema que nenhum dos dois pode resolver.
   */
  it('fica calada na conversa quando nenhum documento saiu', async () => {
    const provedor = espiao(async () => ({
      resultado: 'indisponivel',
      motivo: 'Sem certificado A1 para assinar o XML.',
      faltando: ['certificado ICP-Brasil A1'],
    }));

    await comProvedor(provedor).emitirPorPagamento(novoPagamento());

    expect(documentos.every((d) => d.situacao === 'falhou')).toBe(true);
    expect(mensagensSistema.registrar).not.toHaveBeenCalled();
    // Mas a notificação, essa sai: quem precisa saber, sabe — por onde é o
    // lugar certo.
    expect(notificacoes.every((n) => n.tipo === 'documento_falhou')).toBe(true);
  });

  it('um tipo só que saiu já é motivo para anunciar', async () => {
    // NF-e sai, MTR não. Do ponto de vista de quem lê a conversa existe
    // documento disponível, e dizer que não há seria falso.
    let chamadas = 0;
    const provedor = espiao(async () => {
      chamadas += 1;
      return chamadas === 1
        ? ({ resultado: 'emitido' } as any)
        : ({
            resultado: 'indisponivel',
            motivo: 'Sem credencial do MTR-MG.',
            faltando: ['credencial do MTR-MG'],
          } as any);
    });

    await comProvedor(provedor).emitirPorPagamento(novoPagamento());

    expect(documentos.filter((d) => d.situacao === 'emitido')).toHaveLength(1);
    expect(mensagensSistema.registrar).toHaveBeenCalledTimes(1);
    expect(mensagensSistema.registrar.mock.calls[0][1]).toBe(
      'documentos_emitidos',
    );
  });

  /**
   * A ARMADILHA QUE O try/catch DO ANÚNCIO EVITA.
   *
   * O anúncio roda DENTRO do try de `emitirPorPagamento`, cujo catch dispara
   * `avisarFalhaGeral`. Sem um catch próprio, uma falha ao ANUNCIAR — ou ao
   * contar os documentos — avisaria as duas partes de que a emissão falhou
   * justamente quando ela deu certo: documento emitido na tela e notificação
   * dizendo que não saiu.
   */
  it('falha no anúncio não vira aviso de emissão falhada', async () => {
    mensagensSistema.registrar.mockRejectedValueOnce(
      new Error('banco fora do ar'),
    );

    await expect(
      comSimulado().emitirPorPagamento(novoPagamento()),
    ).resolves.toBeUndefined();

    // Os documentos continuam emitidos...
    expect(documentos.every((d) => d.situacao === 'emitido')).toBe(true);
    // ...e ninguém foi avisado de falha nenhuma.
    expect(notificacoes.some((n) => n.tipo === 'documento_falhou')).toBe(false);
  });

  it('falha ao CONTAR documentos também não vira aviso de emissão falhada', async () => {
    prisma.documento.count.mockRejectedValueOnce(new Error('banco fora do ar'));

    await expect(
      comSimulado().emitirPorPagamento(novoPagamento()),
    ).resolves.toBeUndefined();

    expect(documentos.every((d) => d.situacao === 'emitido')).toBe(true);
    expect(notificacoes.some((n) => n.tipo === 'documento_falhou')).toBe(false);
  });

  it('não lança quando o provedor devolve indisponível: grava falhou e avisa', async () => {
    const provedor = espiao(async () => ({
      resultado: 'indisponivel',
      motivo: 'Sem certificado A1 para assinar o XML.',
      faltando: ['certificado ICP-Brasil A1', 'credencial do MTR-MG'],
    }));

    await expect(
      comProvedor(provedor).emitirPorPagamento(novoPagamento()),
    ).resolves.toBeUndefined();

    expect(documentos).toHaveLength(2);
    expect(documentos.every((d) => d.situacao === 'falhou')).toBe(true);
    expect(documentos[0].motivoRecusa).toMatch(/certificado/i);
    expect(documentos[0].conteudo).toBeNull();
    expect(notificacoes.every((n) => n.tipo === 'documento_falhou')).toBe(true);
  });

  it('não lança nem quando o provedor explode no meio da chamada', async () => {
    const provedor = espiao(async () => {
      throw new Error('webservice da SEFAZ fora do ar');
    });

    await expect(
      comProvedor(provedor).emitirPorPagamento(novoPagamento()),
    ).resolves.toBeUndefined();

    expect(documentos.every((d) => d.situacao === 'falhou')).toBe(true);
    expect(documentos[0].motivoRecusa).toMatch(/fora do ar/i);
  });

  it('não lança nem quando a própria gravação do documento falha', async () => {
    prisma.documento.create.mockImplementation(async () => {
      throw new Error('banco indisponível');
    });

    const provedor = espiao(async () => ({ resultado: 'emitido' }));

    await expect(
      comProvedor(provedor).emitirPorPagamento(novoPagamento()),
    ).resolves.toBeUndefined();

    expect(provedor.emitir).not.toHaveBeenCalled();
    expect(notificacoes.length).toBeGreaterThan(0);
    expect(notificacoes.every((n) => n.tipo === 'documento_falhou')).toBe(true);
  });

  // ============================================================
  // IDEMPOTÊNCIA — A CONFIRMAÇÃO PODE CHEGAR DUAS VEZES
  // ============================================================

  it('a violação de uk_documento_vivo é "já existe", não erro', async () => {
    const provedor = espiao(async () => ({ resultado: 'emitido' }));

    prisma.documento.create.mockImplementation(async () => {
      const erro: any = new Error(
        'Unique constraint failed on the constraint: `uk_documento_vivo`',
      );
      erro.code = 'P2002';
      erro.meta = { target: ['documento_vivo'] };
      throw erro;
    });

    await expect(
      comProvedor(provedor).emitirPorPagamento(novoPagamento()),
    ).resolves.toBeUndefined();

    // Nada aconteceu: nem emissão, nem trilha, nem aviso duplicado.
    expect(provedor.emitir).not.toHaveBeenCalled();
    expect(eventos).toHaveLength(0);
    expect(notificacoes).toHaveLength(0);
  });

  it('a segunda confirmação do mesmo pagamento não cria um segundo par de documentos', async () => {
    const servico = comSimulado();
    await servico.emitirPorPagamento(novoPagamento());

    // A partir daqui o banco de verdade recusaria pelo índice único.
    prisma.documento.create.mockImplementation(async () => {
      const erro: any = new Error('Unique constraint failed');
      erro.code = 'P2002';
      throw erro;
    });

    await servico.emitirPorPagamento(novoPagamento());

    expect(documentos).toHaveLength(2);
  });

  // ============================================================
  // A MODALIDADE É A CONGELADA NO PAGAMENTO
  // ============================================================

  it('usa a modalidade do pagamento, mesmo quando a da coleta mudou depois', async () => {
    const provedor = espiao(async () => ({ resultado: 'emitido' }));

    // A coleta virou retirada depois da cobrança. O comprador pagou frete de
    // transportadora, e é isso que o documento tem de contar.
    coleta = novaColeta({ tipoLogistica: 'retirada' });

    await comProvedor(provedor).emitirPorPagamento(
      novoPagamento({ tipoLogistica: 'terceirizada' }),
    );

    const entrada = provedor.entradas[0];
    // '2' é frete por conta de terceiros — a leitura que montar-mtr.ts faz
    // para descobrir que a modalidade é terceirizada.
    expect(entrada.modalidadeFrete).toBe('2');
    expect(entrada.valorFreteCentavos).toBe(8000);
    expect(entrada.transportador?.nome).toBe('Transportes Rapidos ME');
    expect(entrada.observacoes).toContain('terceirizada');
  });

  it('na retirada não há frete nem transportador, e o modFrete é 9', async () => {
    const provedor = espiao(async () => ({ resultado: 'emitido' }));

    // A coleta continua dizendo terceirizada; o pagamento diz retirada.
    await comProvedor(provedor).emitirPorPagamento(
      novoPagamento({ tipoLogistica: 'retirada' }),
    );

    const entrada = provedor.entradas[0];
    expect(entrada.modalidadeFrete).toBe('9');
    expect(entrada.valorFreteCentavos).toBe(0);
    expect(entrada.transportador).toBeNull();
  });

  it('a comissão do comprador não entra no valor do documento', async () => {
    const provedor = espiao(async () => ({ resultado: 'emitido' }));

    await comProvedor(provedor).emitirPorPagamento(novoPagamento());

    const entrada = provedor.entradas[0];
    // P = 500,00 e F = 80,00. O comprador paga 585,00 (com 1% de comissão);
    // o documento declara 580,00, que é a mercadoria mais o frete.
    expect(entrada.valorProdutosCentavos).toBe(50000);
    expect(entrada.valorFreteCentavos).toBe(8000);
    expect(entrada.valorTotalCentavos).toBe(58000);
    expect(entrada.observacoes).toContain('NAO integra o valor deste documento');
    expect(documentos[0].valorTotal).toBe(580);
  });

  it('o valor da venda é rateado entre os itens e fecha no centavo', async () => {
    const provedor = espiao(async () => ({ resultado: 'emitido' }));

    coleta = novaColeta({
      // Preço fechado (333,33) diferente da soma dos preços indicativos: quem
      // manda é o valor da venda.
      precoFinal: 333.33,
      materiais: [
        {
          categoria: 'plastico',
          descricao: 'PET',
          quantidadeRealKg: 100,
          precoPorKg: 2,
        },
        {
          categoria: 'papel',
          descricao: 'Aparas',
          quantidadeRealKg: 50,
          precoPorKg: 1,
        },
        {
          categoria: 'metal',
          descricao: 'Latinhas',
          quantidadeRealKg: 10,
          precoPorKg: 5,
        },
      ],
    });

    await comProvedor(provedor).emitirPorPagamento(novoPagamento());

    const entrada = provedor.entradas[0];
    const soma = entrada.itens.reduce(
      (t: number, i: any) => t + i.valorTotalCentavos,
      0,
    );
    expect(soma).toBe(33333);
    expect(entrada.itens).toHaveLength(3);
    expect(entrada.itens[0].quantidadeKg).toBe(100);
  });

  // ============================================================
  // O QUE FALTA VIRA PENDÊNCIA ESCRITA
  // ============================================================

  it('junta as pendências fiscais que o cadastro de hoje não tem como preencher', async () => {
    const provedor = espiao(async () => ({ resultado: 'emitido' }));

    await comProvedor(provedor).emitirPorPagamento(novoPagamento());

    const pendencias: string[] = documentos[0].pendencias;
    const tem = (padrao: RegExp) => pendencias.some((p) => padrao.test(p));

    expect(tem(/inscri..o estadual/i)).toBe(true);
    expect(tem(/c.digo ibge/i)).toBe(true);
    expect(tem(/regime tribut.rio/i)).toBe(true);
    expect(tem(/respons.vel pela unidade geradora/i)).toBe(true);
    expect(tem(/unidade cadastrada no mtr-mg/i)).toBe(true);
    expect(tem(/contador/i)).toBe(true);

    // Nenhuma repetida: os montadores escrevem na mesma lista.
    expect(new Set(pendencias).size).toBe(pendencias.length);
  });

  it('endereço que não se deixa separar fica vazio e vira pendência — nunca é inventado', async () => {
    const provedor = espiao(async () => ({ resultado: 'emitido' }));

    coleta = novaColeta();
    coleta.gerador.empresa.endereco = 'Rodovia BR-040 km 12 galpao dos fundos';
    coleta.gerador.empresa.numero = null;

    await comProvedor(provedor).emitirPorPagamento(novoPagamento());

    const endereco = provedor.entradas[0].emitente.endereco;
    expect(endereco.numero).toBe('');
    expect(endereco.bairro).toBe('');
    // O que dá para saber continua preenchido.
    expect(endereco.municipio).toBe('Belo Horizonte');
    expect(endereco.uf).toBe('MG');

    const pendencias: string[] = documentos[0].pendencias;
    expect(
      pendencias.some((p) => /n.o p.de ser separado/i.test(p) && /BR-040/.test(p)),
    ).toBe(true);
  });

  it('endereço com logradouro, número e bairro separáveis não gera pendência de endereço', async () => {
    const provedor = espiao(async () => ({ resultado: 'emitido' }));

    await comProvedor(provedor).emitirPorPagamento(novoPagamento());

    const endereco = provedor.entradas[0].emitente.endereco;
    expect(endereco.logradouro).toBe('Rua das Flores');
    expect(endereco.numero).toBe('123');
    expect(endereco.bairro).toBe('Centro');

    const pendencias: string[] = documentos[0].pendencias;
    expect(pendencias.some((p) => /n.o p.de ser separado/i.test(p))).toBe(false);
  });

  it('sem transportadora escolhida, a terceirizada registra a pendência e não inventa transportador', async () => {
    const provedor = espiao(async () => ({ resultado: 'emitido' }));

    coleta = novaColeta({ transportadoraId: null, transportadora: null });

    await comProvedor(provedor).emitirPorPagamento(novoPagamento());

    expect(provedor.entradas[0].transportador).toBeNull();
    expect(
      (documentos[0].pendencias as string[]).some((p) =>
        /transportadora ainda n.o definida/i.test(p),
      ),
    ).toBe(true);
  });

  // ============================================================
  // QUEM PODE VER
  // ============================================================

  it('lista os documentos para comprador, vendedor e transportadora', async () => {
    const servico = comSimulado();
    await servico.emitirPorPagamento(novoPagamento());

    for (const usuarioId of [10, 20, 30]) {
      const lista = await servico.listarPorColeta(1, usuarioId);
      expect(lista).toHaveLength(2);
    }
  });

  it('recusa quem não participa da compra', async () => {
    const servico = comSimulado();
    await servico.emitirPorPagamento(novoPagamento());

    await expect(servico.listarPorColeta(1, 99)).rejects.toBeInstanceOf(
      ForbiddenException,
    );

    await expect(
      servico.obterConteudo(documentos[0].id, 99),
    ).rejects.toBeInstanceOf(ForbiddenException);
  });

  it('a listagem não carrega o conteúdo, e o conteúdo vem pela rota própria', async () => {
    const servico = comSimulado();
    await servico.emitirPorPagamento(novoPagamento());

    const lista: any[] = await servico.listarPorColeta(1, 20);
    expect(lista.every((d) => (d as any).conteudo === undefined)).toBe(true);
    expect(lista.every((d) => d.temConteudo === true)).toBe(true);

    const nfe = documentos.find((d) => d.tipo === 'nfe');
    const conteudo = await servico.obterConteudo(nfe.id, 20);
    expect(conteudo.conteudo).toContain('<infNFe');
    expect(conteudo.simulado).toBe(true);
    // NOME NO PADRAO DE MERCADO, mudado em 20/09/2026 a pedido do autor: a
    // chave de acesso primeiro, que e como ERP, contador e download da
    // SEFAZ nomeiam o arquivo, e e por ela que ele e procurado.
    expect(conteudo.nomeArquivo).toMatch(/^[0-9]{44}-nfe\.xml$/);

    // O impresso tem nome proprio, e nao a extensao trocada: DANFE e XML
    // sao documentos diferentes e precisam poder conviver na mesma pasta.
    const impresso = await servico.obterPdf(nfe.id, 20);
    expect(impresso.nomeArquivo).toMatch(/^[0-9]{44}-danfe\.pdf$/);
    expect(impresso.nomeArquivo).not.toContain('.xml');

    // O MTR segue a convencao do proprio sistema: MTR-<numero>.
    const mtr = documentos.find((d) => d.tipo === 'mtr');
    if (mtr) {
      const doMtr = await servico.obterConteudo(mtr.id, 20);
      expect(doMtr.nomeArquivo.startsWith('MTR-')).toBe(true);
      expect(doMtr.nomeArquivo.endsWith('.json')).toBe(true);
    }
  });

  // ============================================================
  // REEMISSÃO
  // ============================================================

  it('reemite só o que falhou, cancelando a tentativa anterior', async () => {
    let falhar = true;
    const provedor = espiao(async () =>
      falhar
        ? ({
            resultado: 'indisponivel',
            motivo: 'Sem credencial do MTR-MG.',
          } as SaidaEmissao)
        : ({ resultado: 'emitido', numero: '9' } as SaidaEmissao),
    );

    const servico = comProvedor(provedor);
    await servico.emitirPorPagamento(novoPagamento());
    expect(documentos).toHaveLength(2);

    // A NF-e "deu certo" na primeira: só o MTR fica como falha.
    documentos[0].situacao = 'emitido';

    falhar = false;
    await servico.reemitir(1, 20);

    const porSituacao = documentos.map((d) => `${d.tipo}:${d.situacao}`);
    expect(porSituacao).toEqual([
      'nfe:emitido',
      'mtr:cancelado',
      'mtr:emitido',
    ]);
    expect(documentos[2].tentativa).toBe(2);
  });

  /**
   * O CASO MAIS PROVAVEL DE TODOS, e o que ficaria mudo sem uma linha extra.
   *
   * `reemitir` nao passa por `emitirPorPagamento`: chama `emitirTipo` direto.
   * O roteiro real e SEFAZ fora do ar na hora do pagamento, nada emitido,
   * nenhum anuncio (correto), e o documento saindo depois pelo botao do card.
   * Se a reemissao nao anunciasse, a conversa nunca contaria que a nota
   * existe — justamente para quem estava esperando por ela.
   */
  it('a reemissão que dá certo anuncia na conversa o que a primeira não pôde', async () => {
    let falhar = true;
    const provedor = espiao(async () =>
      falhar
        ? ({
            resultado: 'indisponivel',
            motivo: 'Sem certificado A1.',
          } as SaidaEmissao)
        : ({ resultado: 'emitido', numero: '9' } as SaidaEmissao),
    );

    const servico = comProvedor(provedor);
    await servico.emitirPorPagamento(novoPagamento());

    // Nada saiu: a conversa fica calada, como manda o outro teste.
    expect(mensagensSistema.registrar).not.toHaveBeenCalled();

    falhar = false;
    await servico.reemitir(1, 20);

    expect(mensagensSistema.registrar).toHaveBeenCalledTimes(1);
    expect(mensagensSistema.registrar.mock.calls[0][1]).toBe(
      'documentos_emitidos',
    );
  });

  it('não reemite quando não há documento com falha', async () => {
    const servico = comSimulado();
    await servico.emitirPorPagamento(novoPagamento());

    await expect(servico.reemitir(1, 20)).rejects.toBeInstanceOf(
      BadRequestException,
    );
    expect(documentos).toHaveLength(2);
  });

  it('a transportadora vê os documentos mas não manda reemitir', async () => {
    const provedor = espiao(async () => ({
      resultado: 'indisponivel',
      motivo: 'Sem credencial.',
    }));
    const servico = comProvedor(provedor);
    await servico.emitirPorPagamento(novoPagamento());

    await expect(servico.reemitir(1, 30)).rejects.toBeInstanceOf(
      ForbiddenException,
    );
    await expect(servico.reemitir(1, 99)).rejects.toBeInstanceOf(
      ForbiddenException,
    );
  });

  it('não reemite compra sem pagamento confirmado', async () => {
    const provedor = espiao(async () => ({
      resultado: 'indisponivel',
      motivo: 'Sem credencial.',
    }));
    const servico = comProvedor(provedor);
    await servico.emitirPorPagamento(novoPagamento());

    pagamentos = [];

    await expect(servico.reemitir(1, 20)).rejects.toThrow(/pagamento/i);
  });

  // ============================================================
  // O PROVEDOR SE APRESENTA
  // ============================================================

  it('publica o provedor ativo com a advertência de simulação', () => {
    const d = comSimulado().descreverProvedor();

    expect(d.simulado).toBe(true);
    expect(d.ambiente).toBe('simulado');
    expect(d.tipos).toEqual(['nfe', 'mtr']);
    expect(String(d.aviso).length).toBeGreaterThan(0);
  });
});
