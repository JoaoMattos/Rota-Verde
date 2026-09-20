import { Logger } from '@nestjs/common';
import {
  EntradaEmissao,
  ItemFiscal,
  ParticipanteFiscal,
} from './provedor-documentos';
import { ProvedorOrgaosOficiais } from './provedor-orgaos-oficiais';

/**
 * Este teste vigia duas coisas que, se quebrarem, quebram em silêncio.
 *
 * A primeira é a NF-e: ela precisa devolver `indisponivel` SEMPRE, inclusive
 * com todas as variáveis de ambiente do certificado configuradas — porque o
 * que falta ali não é configuração, é código (assinatura XMLDSig e cliente
 * SOAP). No dia em que alguém puser as variáveis e o sistema começar a dizer
 * "emitido", é este teste que precisa gritar.
 *
 * A segunda é o vazamento de credencial. A senha do MTR-MG viaja no corpo do
 * /gettoken e em nenhum outro lugar: não pode aparecer em log, não pode
 * aparecer em mensagem de erro e não pode aparecer em nenhum campo da
 * `SaidaEmissao`, que sobe para a tela.
 */
describe('ProvedorOrgaosOficiais', () => {
  const SENHA = 'senha-secretissima-do-mtr-9871';
  const CNPJ = '11222333000181';
  const CPF = '12345678909';
  const SENHA_CERTIFICADO = 'senha-do-pfx-4455';
  const PFX = 'QkFTRTY0LURPLUNFUlRJRklDQURP';

  const VARIAVEIS = [
    'NFE_CERTIFICADO_PFX_BASE64',
    'NFE_CERTIFICADO_SENHA',
    'NFE_CNPJ_EMITENTE',
    'MTR_MG_CNPJ',
    'MTR_MG_CPF',
    'MTR_MG_SENHA',
    'MTR_MG_UNIDADE',
  ];

  let ambienteOriginal: Record<string, string | undefined>;
  let fetchOriginal: any;
  let capturado: string[];

  const participante = (extra: Partial<ParticipanteFiscal> = {}): ParticipanteFiscal => ({
    papel: 'emitente',
    nome: 'Empresa Exemplo Ltda',
    cnpj: '11222333000181',
    endereco: {
      logradouro: 'Rua das Acácias',
      numero: '100',
      bairro: 'Centro',
      municipio: 'Belo Horizonte',
      codigoIbge: '3106200',
      uf: 'MG',
      cep: '30130000',
    },
    responsavelNome: 'Maria Responsável',
    responsavelCargo: 'Gerente Ambiental',
    unidadeMtr: 'MTR-0001',
    ...extra,
  });

  const item = (extra: Partial<ItemFiscal> = {}): ItemFiscal => ({
    descricao: 'Sucata de ferro',
    categoria: 'metal',
    ncm: '72044100',
    cfop: '5101',
    unidadeComercial: 'KG',
    origem: '0',
    codigoResiduoIbama: '160117',
    classeNbr: 'IIB',
    estadoFisico: 'solido',
    acondicionamento: 'Big bag',
    tecnologia: 'Reciclagem',
    unidadeMtr: 'kg',
    quantidadeKg: 500,
    valorUnitarioCentavos: 100,
    valorTotalCentavos: 50000,
    ...extra,
  });

  const entrada = (extra: Partial<EntradaEmissao> = {}): EntradaEmissao => ({
    referencia: 'RV-COLETA-123',
    tipo: 'mtr',
    emitente: participante({ papel: 'emitente' }),
    destinatario: participante({
      papel: 'destinatario',
      nome: 'Compradora Exemplo S.A.',
      cnpj: '99888777000166',
      unidadeMtr: 'MTR-0002',
    }),
    transportador: null,
    itens: [item()],
    valorProdutosCentavos: 50000,
    valorFreteCentavos: 0,
    valorTotalCentavos: 50000,
    modalidadeFrete: '9',
    numero: 1,
    serie: 1,
    emitidoEm: new Date('2026-09-18T12:00:00Z'),
    pendencias: [],
    ...extra,
  });

  /** Resposta mínima no formato que o código consome do `fetch`. */
  const resposta = (status: number, corpo: any) => ({
    ok: status >= 200 && status < 300,
    status,
    json: async () => corpo,
  });

  const configurarMtr = (comUnidade = false) => {
    process.env.MTR_MG_CNPJ = CNPJ;
    process.env.MTR_MG_CPF = CPF;
    process.env.MTR_MG_SENHA = SENHA;
    if (comUnidade) process.env.MTR_MG_UNIDADE = '4321';
  };

  const configurarNfe = () => {
    process.env.NFE_CERTIFICADO_PFX_BASE64 = PFX;
    process.env.NFE_CERTIFICADO_SENHA = SENHA_CERTIFICADO;
    process.env.NFE_CNPJ_EMITENTE = CNPJ;
  };

  beforeEach(() => {
    ambienteOriginal = {};
    for (const nome of VARIAVEIS) {
      ambienteOriginal[nome] = process.env[nome];
      delete process.env[nome];
    }

    fetchOriginal = (global as any).fetch;

    // Tudo que o provedor tentar registrar fica aqui, e nada é impresso.
    capturado = [];
    const registrar = (...args: any[]) => {
      capturado.push(args.map((a) => String(a)).join(' '));
    };
    for (const metodo of ['log', 'warn', 'error', 'debug', 'verbose'] as const) {
      jest.spyOn(Logger.prototype, metodo).mockImplementation(registrar as any);
      jest.spyOn(console, metodo === 'verbose' ? 'log' : metodo).mockImplementation(registrar as any);
    }
  });

  afterEach(() => {
    for (const nome of VARIAVEIS) {
      if (ambienteOriginal[nome] === undefined) delete process.env[nome];
      else process.env[nome] = ambienteOriginal[nome];
    }
    (global as any).fetch = fetchOriginal;
    jest.restoreAllMocks();
  });

  describe('identidade', () => {
    it('anuncia-se como não simulado, em homologação', () => {
      const provedor = new ProvedorOrgaosOficiais();
      expect(provedor.nome).toBe('orgaos-oficiais');
      expect(provedor.ambiente).toBe('homologacao');
      expect(provedor.simulado).toBe(false);
      expect(provedor.nome.length).toBeLessThanOrEqual(40);
      expect(provedor.aviso.length).toBeLessThanOrEqual(160);
    });

    it('lista item por item o que não está configurado', () => {
      const faltando = new ProvedorOrgaosOficiais().descrever().prerequisitosFaltando;

      for (const nome of VARIAVEIS) {
        expect(faltando.some((f) => f.includes(nome))).toBe(true);
      }
      // As faltas estruturais da NF-e não são variáveis de ambiente.
      expect(faltando.some((f) => f.includes('XMLDSig'))).toBe(true);
      expect(faltando.some((f) => f.includes('SOAP'))).toBe(true);
      expect(faltando.some((f) => f.includes('SIARE'))).toBe(true);
      expect(faltando.some((f) => f.includes('A1'))).toBe(true);
    });

    it('a variável configurada sai da lista de faltas', () => {
      configurarMtr(true);
      const faltando = new ProvedorOrgaosOficiais().descrever().prerequisitosFaltando;

      expect(faltando.some((f) => f.includes('MTR_MG_CNPJ'))).toBe(false);
      expect(faltando.some((f) => f.includes('MTR_MG_SENHA'))).toBe(false);
      expect(faltando.some((f) => f.includes('MTR_MG_UNIDADE'))).toBe(false);
      expect(faltando.some((f) => f.includes('NFE_CNPJ_EMITENTE'))).toBe(true);
    });

    it('a lista de faltas não contém valor de credencial nenhuma', () => {
      configurarMtr(true);
      configurarNfe();
      const faltando = new ProvedorOrgaosOficiais().descrever().prerequisitosFaltando;
      const texto = JSON.stringify(faltando);

      expect(texto).not.toContain(SENHA);
      expect(texto).not.toContain(SENHA_CERTIFICADO);
      expect(texto).not.toContain(PFX);
      expect(texto).not.toContain(CPF);
    });
  });

  describe('NF-e', () => {
    it('devolve indisponível mesmo sem nada configurado', async () => {
      const saida = await new ProvedorOrgaosOficiais().emitir(entrada({ tipo: 'nfe' }));

      expect(saida.resultado).toBe('indisponivel');
      expect(saida.faltando).toHaveLength(4);
      expect(saida.conteudo).toBeUndefined();
      expect(saida.protocolo).toBeUndefined();
    });

    it('continua indisponível COM o certificado configurado', async () => {
      // O ponto do teste: configuração não destrava a NF-e. O que falta é
      // código — assinatura XMLDSig e cliente SOAP.
      configurarNfe();
      configurarMtr(true);

      const saida = await new ProvedorOrgaosOficiais().emitir(entrada({ tipo: 'nfe' }));

      expect(saida.resultado).toBe('indisponivel');
      expect(saida.faltando!.some((f) => f.includes('XMLDSig'))).toBe(true);
      expect(saida.faltando!.some((f) => f.includes('SOAP 1.2'))).toBe(true);
    });

    it('não chama nenhum webservice para a NF-e', async () => {
      configurarNfe();
      const espia = jest.fn();
      (global as any).fetch = espia;

      await new ProvedorOrgaosOficiais().emitir(entrada({ tipo: 'nfe' }));

      expect(espia).not.toHaveBeenCalled();
    });
  });

  describe('MTR sem credencial', () => {
    it('devolve indisponível nomeando as variáveis que faltam', async () => {
      const espia = jest.fn();
      (global as any).fetch = espia;

      const saida = await new ProvedorOrgaosOficiais().emitir(entrada());

      expect(saida.resultado).toBe('indisponivel');
      expect(saida.faltando!.some((f) => f.includes('MTR_MG_CNPJ'))).toBe(true);
      expect(saida.faltando!.some((f) => f.includes('MTR_MG_CPF'))).toBe(true);
      expect(saida.faltando!.some((f) => f.includes('MTR_MG_SENHA'))).toBe(true);
      expect(espia).not.toHaveBeenCalled();
    });

    it('não lança quando falta só uma das credenciais', async () => {
      process.env.MTR_MG_CNPJ = CNPJ;
      const provedor = new ProvedorOrgaosOficiais();

      await expect(provedor.emitir(entrada())).resolves.toMatchObject({
        resultado: 'indisponivel',
      });
    });

    it('a unidade continua opcional: não impede a emissão', async () => {
      configurarMtr(false);
      const chamadas: any[] = [];
      (global as any).fetch = jest.fn(async (url: string, opcoes: any) => {
        chamadas.push({ url, opcoes });
        if (String(url).endsWith('/gettoken')) {
          return resposta(200, { token: 'jwt-abc', chave: 'chave-feam-xyz' });
        }
        return resposta(200, { manifestoCodigo: 987654, retornoCodigo: 0, retorno: 'OK' });
      });

      const saida = await new ProvedorOrgaosOficiais().emitir(entrada());

      expect(saida.resultado).toBe('emitido');
      const corpoToken = JSON.parse(chamadas[0].opcoes.body);
      expect(corpoToken.pessoaCodigo).toBeUndefined();
    });
  });

  describe('MTR com credencial', () => {
    let chamadas: any[];

    beforeEach(() => {
      configurarMtr(true);
      chamadas = [];
      (global as any).fetch = jest.fn(async (url: string, opcoes: any) => {
        chamadas.push({ url: String(url), opcoes });
        if (String(url).endsWith('/gettoken')) {
          return resposta(200, { token: 'jwt-abc', chave: 'chave-feam-xyz' });
        }
        return resposta(200, { manifestoCodigo: 987654, retornoCodigo: 0, retorno: 'OK' });
      });
    });

    it('autentica e envia o lote com Bearer e chave_feam', async () => {
      const saida = await new ProvedorOrgaosOficiais().emitir(entrada());

      expect(chamadas[0].url).toBe('https://homologa.mtr.meioambiente.mg.gov.br/api/gettoken');
      expect(chamadas[1].url).toBe(
        'https://homologa.mtr.meioambiente.mg.gov.br/api/salvarManifestoLote',
      );
      expect(chamadas[1].opcoes.headers.Authorization).toBe('Bearer jwt-abc');
      expect(chamadas[1].opcoes.headers.chave_feam).toBe('chave-feam-xyz');
      expect(saida.resultado).toBe('emitido');
      expect(saida.numero).toBe('987654');
    });

    it('manda o manifesto montado, dentro de manifestoJSONDtos', async () => {
      await new ProvedorOrgaosOficiais().emitir(entrada());
      const corpo = JSON.parse(chamadas[1].opcoes.body);
      expect(corpo.manifestoJSONDtos).toHaveLength(1);
    });

    it('guarda o token em memória em vez de pedir outro a cada emissão', async () => {
      // O manual do MTR-MG manda expressamente não chamar /gettoken a cada
      // requisição.
      const provedor = new ProvedorOrgaosOficiais();
      await provedor.emitir(entrada());
      await provedor.emitir(entrada());
      await provedor.emitir(entrada());

      const chamadasToken = chamadas.filter((c) => c.url.endsWith('/gettoken'));
      expect(chamadasToken).toHaveLength(1);
    });

    it('usa a unidade como pessoaCodigo quando ela existe', async () => {
      await new ProvedorOrgaosOficiais().emitir(entrada());
      const corpo = JSON.parse(chamadas[0].opcoes.body);
      expect(corpo.pessoaCodigo).toBe('4321');
      expect(corpo.pessoaCnpj).toBe(CNPJ);
      expect(corpo.usuarioCpf).toBe(CPF);
    });
  });

  describe('recusas do órgão', () => {
    const comRetorno = (retornoCodigo: number, retorno?: string) => {
      (global as any).fetch = jest.fn(async (url: string) => {
        if (String(url).endsWith('/gettoken')) {
          return resposta(200, { token: 'jwt-abc', chave: 'chave-feam-xyz' });
        }
        return resposta(200, { retornoCodigo, retorno });
      });
    };

    beforeEach(() => configurarMtr(true));

    it.each([905, 910, 911, 914, 915, 918, 920])(
      'traduz o código %i para rejeitado com motivo legível',
      async (codigo) => {
        comRetorno(codigo);
        const saida = await new ProvedorOrgaosOficiais().emitir(entrada());

        expect(saida.resultado).toBe('rejeitado');
        expect(saida.motivo).toContain(String(codigo));
        expect(saida.motivo!.length).toBeGreaterThan(String(codigo).length + 10);
      },
    );

    it('o texto da própria FEAM vem na frente do nosso rótulo', async () => {
      comRetorno(910, 'Acondicionamento nao permitido para o estado fisico informado');
      const saida = await new ProvedorOrgaosOficiais().emitir(entrada());

      expect(saida.motivo!.startsWith('Acondicionamento nao permitido')).toBe(true);
    });

    it('código desconhecido também é rejeição, não exceção', async () => {
      comRetorno(999, 'Erro nao catalogado');
      const saida = await new ProvedorOrgaosOficiais().emitir(entrada());

      expect(saida.resultado).toBe('rejeitado');
      expect(saida.motivo).toContain('Erro nao catalogado');
    });

    it('aceita a resposta em lista, como o endpoint de lote permite', async () => {
      (global as any).fetch = jest.fn(async (url: string) => {
        if (String(url).endsWith('/gettoken')) {
          return resposta(200, { token: 'jwt-abc', chave: 'chave-feam-xyz' });
        }
        return resposta(200, [{ manifestoCodigo: 5, retornoCodigo: 0, retorno: 'OK' }]);
      });

      const saida = await new ProvedorOrgaosOficiais().emitir(entrada());
      expect(saida.resultado).toBe('emitido');
      expect(saida.numero).toBe('5');
    });
  });

  describe('falhas de comunicação', () => {
    beforeEach(() => configurarMtr(true));

    it('credencial recusada vira indisponível, não rejeitado', async () => {
      // `rejeitado` faria o usuário procurar erro no dado da coleta, que está
      // certo. O problema é a credencial do servidor.
      (global as any).fetch = jest.fn(async () => resposta(401, {}));

      const saida = await new ProvedorOrgaosOficiais().emitir(entrada());

      expect(saida.resultado).toBe('indisponivel');
      expect(saida.faltando!.some((f) => f.includes('MTR_MG_SENHA'))).toBe(true);
    });

    it('rede fora do ar vira indisponível, sem lançar', async () => {
      (global as any).fetch = jest.fn(async () => {
        throw new Error('getaddrinfo ENOTFOUND homologa.mtr.meioambiente.mg.gov.br');
      });

      const provedor = new ProvedorOrgaosOficiais();
      await expect(provedor.emitir(entrada())).resolves.toMatchObject({
        resultado: 'indisponivel',
      });
    });

    it('resposta sem token vira indisponível', async () => {
      (global as any).fetch = jest.fn(async () => resposta(200, { mensagem: 'ops' }));

      const saida = await new ProvedorOrgaosOficiais().emitir(entrada());
      expect(saida.resultado).toBe('indisponivel');
    });

    it('token vencido no meio do caminho é renovado uma vez', async () => {
      let envios = 0;
      (global as any).fetch = jest.fn(async (url: string) => {
        if (String(url).endsWith('/gettoken')) {
          return resposta(200, { token: 'jwt-abc', chave: 'chave-feam-xyz' });
        }
        envios += 1;
        if (envios === 1) return resposta(401, {});
        return resposta(200, { manifestoCodigo: 1, retornoCodigo: 0, retorno: 'OK' });
      });

      const saida = await new ProvedorOrgaosOficiais().emitir(entrada());
      expect(saida.resultado).toBe('emitido');
      expect(envios).toBe(2);
    });
  });

  describe('nenhuma credencial vaza', () => {
    const cenarios: Array<[string, () => void]> = [
      [
        'emissão bem-sucedida',
        () => {
          (global as any).fetch = jest.fn(async (url: string) => {
            if (String(url).endsWith('/gettoken')) {
              return resposta(200, { token: 'jwt-abc', chave: 'chave-feam-xyz' });
            }
            return resposta(200, { manifestoCodigo: 1, retornoCodigo: 0, retorno: 'OK' });
          });
        },
      ],
      [
        'credencial recusada',
        () => {
          (global as any).fetch = jest.fn(async () => resposta(401, {}));
        },
      ],
      [
        'erro de rede com a senha na mensagem',
        () => {
          // O pior caso imaginável: a biblioteca de rede devolve um erro que
          // repete o corpo enviado. Nem assim a senha pode chegar à tela.
          (global as any).fetch = jest.fn(async () => {
            throw new Error(`falha ao enviar {"senha":"${SENHA}"}`);
          });
        },
      ],
      [
        'recusa do órgão',
        () => {
          (global as any).fetch = jest.fn(async (url: string) => {
            if (String(url).endsWith('/gettoken')) {
              return resposta(200, { token: 'jwt-abc', chave: 'chave-feam-xyz' });
            }
            return resposta(200, { retornoCodigo: 905, retorno: 'Responsavel ausente' });
          });
        },
      ],
    ];

    it.each(cenarios)('não vaza credencial na %s', async (_nome, preparar) => {
      configurarMtr(true);
      configurarNfe();
      preparar();

      const saida = await new ProvedorOrgaosOficiais().emitir(entrada());
      const respostaSerializada = JSON.stringify(saida);
      const logSerializado = capturado.join('\n');

      for (const segredo of [SENHA, SENHA_CERTIFICADO, PFX]) {
        expect(respostaSerializada).not.toContain(segredo);
        expect(logSerializado).not.toContain(segredo);
      }
    });

    it('a NF-e indisponível também não devolve credencial', async () => {
      configurarNfe();
      const saida = await new ProvedorOrgaosOficiais().emitir(entrada({ tipo: 'nfe' }));
      const texto = JSON.stringify(saida);

      expect(texto).not.toContain(SENHA_CERTIFICADO);
      expect(texto).not.toContain(PFX);
    });
  });
});
