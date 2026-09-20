import { digitoVerificador } from '../nfe/chave-acesso';
import {
  EntradaEmissao,
  ItemFiscal,
  ParticipanteFiscal,
} from './provedor-documentos';
import { ProvedorDocumentosSimulado, gerarCNFSimulado } from './provedor-simulado';

/**
 * O que este teste guarda não é o formato da saída: é a honestidade dela.
 *
 * Três promessas do adaptador simulado, e é por elas que vale a pena falhar o
 * build: nunca sai protocolo de autorização; o aviso cabe no campo do banco,
 * porque um aviso truncado é um aviso que deixa de avisar; e todo identificador
 * que possa ser confundido com um número oficial é reconhecível como simulado
 * — inclusive a chave de acesso, que é válida no formato mas nasce sempre na
 * faixa reservada de `cNF`.
 */
describe('ProvedorDocumentosSimulado', () => {
  const provedor = new ProvedorDocumentosSimulado();

  const endereco = () => ({
    logradouro: 'Rua das Acácias',
    numero: '100',
    bairro: 'Centro',
    municipio: 'Belo Horizonte',
    codigoIbge: '3106200',
    uf: 'MG',
    cep: '30130000',
  });

  const participante = (extra: Partial<ParticipanteFiscal> = {}): ParticipanteFiscal => ({
    papel: 'emitente',
    nome: 'Empresa Exemplo Ltda',
    cnpj: '11222333000181',
    inscricaoEstadual: '0623079040081',
    crt: '3',
    endereco: endereco(),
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
    tipo: 'nfe',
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
    numero: 1234,
    serie: 1,
    emitidoEm: new Date('2026-09-18T12:00:00Z'),
    pendencias: [],
    ...extra,
  });

  describe('identidade do provedor', () => {
    it('anuncia-se como simulado, em ambiente simulado', () => {
      expect(provedor.nome).toBe('simulado');
      expect(provedor.ambiente).toBe('simulado');
      expect(provedor.simulado).toBe(true);
      expect(provedor.descrever().simulado).toBe(true);
      expect(provedor.descrever().ambiente).toBe('simulado');
    });

    it('o aviso cabe em VARCHAR(160) e diz que nada foi transmitido', () => {
      // O tamanho não é detalhe: o aviso é gravado em `documento.aviso`, que é
      // VARCHAR(160). Se ele crescer além disso, o MySQL corta e o usuário lê
      // meia advertência.
      expect(provedor.aviso.length).toBeGreaterThan(0);
      expect(provedor.aviso.length).toBeLessThanOrEqual(160);
      expect(provedor.aviso).toContain('SIMULACAO');
      expect(provedor.aviso).toContain('SEFAZ');
      expect(provedor.aviso).toContain('MTR-MG');
    });

    it('o nome cabe em VARCHAR(40), que é a coluna `provedor`', () => {
      expect(provedor.nome.length).toBeLessThanOrEqual(40);
    });

    it('não declara pré-requisitos faltando: não depende de nada externo', () => {
      expect(provedor.descrever().prerequisitosFaltando).toEqual([]);
    });
  });

  describe('NF-e simulada', () => {
    it('emite XML com chave de 44 dígitos e SEM protocolo', async () => {
      const saida = await provedor.emitir(entrada());

      expect(saida.resultado).toBe('emitido');
      expect(saida.contentType).toBe('application/xml');
      expect(saida.chaveAcesso).toMatch(/^\d{44}$/);
      // A promessa central deste módulo.
      expect(saida.protocolo).toBeNull();
    });

    it('a chave tem dígito verificador consistente', async () => {
      const saida = await provedor.emitir(entrada());
      const chave = saida.chaveAcesso as string;
      expect(digitoVerificador(chave.slice(0, 43))).toBe(chave.slice(43));
    });

    it('o cNF da chave nasce sempre na faixa reservada da simulação', async () => {
      for (let i = 0; i < 50; i++) {
        const saida = await provedor.emitir(entrada({ numero: 1000 + i }));
        const cNF = (saida.chaveAcesso as string).slice(35, 43);
        expect(cNF.startsWith('99')).toBe(true);
      }
    });

    it('o cNF da chave é o mesmo que o XML declara em ide', async () => {
      // Se discordarem, é a Rejeição 502 — e o XML deixa de fazer sentido até
      // como exercício.
      const saida = await provedor.emitir(entrada());
      const cNF = (saida.chaveAcesso as string).slice(35, 43);
      expect(saida.conteudo).toContain(`<cNF>${cNF}</cNF>`);
      expect(saida.conteudo).toContain(`Id="NFe${saida.chaveAcesso}"`);
    });

    it('o XML carrega a advertência do provedor em infCpl', async () => {
      const saida = await provedor.emitir(entrada());
      const infCpl = /<infCpl>([\s\S]*?)<\/infCpl>/.exec(saida.conteudo as string);
      expect(infCpl).not.toBeNull();
      expect(infCpl![1]).toContain(provedor.aviso);
    });

    it('preserva as observações que já vinham na entrada', async () => {
      const saida = await provedor.emitir(entrada({ observacoes: 'CARGA COM PRAZO CURTO' }));
      const infCpl = /<infCpl>([\s\S]*?)<\/infCpl>/.exec(saida.conteudo as string)![1];
      expect(infCpl).toContain(provedor.aviso);
      expect(infCpl).toContain('CARGA COM PRAZO CURTO');
    });

    it('o XML não tem assinatura nem invólucro de autorização', async () => {
      const saida = await provedor.emitir(entrada());
      expect(saida.conteudo).not.toContain('<Signature');
      expect(saida.conteudo).not.toContain('<protNFe');
      expect(saida.conteudo).not.toContain('<nfeProc');
    });

    it('devolve número e série como texto, para irem direto ao banco', async () => {
      const saida = await provedor.emitir(entrada({ numero: 77, serie: 2 }));
      expect(saida.numero).toBe('77');
      expect(saida.serie).toBe('2');
    });

    it('recusa em vez de truncar quando a chave não pode ser montada', async () => {
      // CNPJ com mais de 14 dígitos estoura o corpo de 43 posições. Truncar
      // dígito de chave fiscal seria o pior desfecho possível.
      const saida = await provedor.emitir(
        entrada({ emitente: participante({ cnpj: '112223330001811234' }) }),
      );
      expect(saida.resultado).toBe('rejeitado');
      expect(saida.chaveAcesso).toBeUndefined();
      expect(saida.protocolo).toBeUndefined();
    });
  });

  describe('MTR simulado', () => {
    it('emite o manifesto em JSON, SEM protocolo', async () => {
      const saida = await provedor.emitir(entrada({ tipo: 'mtr' }));

      expect(saida.resultado).toBe('emitido');
      expect(saida.contentType).toBe('application/json');
      expect(saida.protocolo).toBeNull();
      expect(JSON.parse(saida.conteudo as string).manifestoJSONDtos).toHaveLength(1);
    });

    it('número e código de barras são reconhecíveis como simulados', async () => {
      const saida = await provedor.emitir(entrada({ tipo: 'mtr' }));

      expect(saida.numero!.startsWith('SIMULACAO-')).toBe(true);
      expect(saida.codigoBarras!.startsWith('SIMULACAO-')).toBe(true);
      // Nenhum leitor de código de barras aceita letras nas dez primeiras
      // posições — que é exatamente o ponto.
      expect(/^\d+$/.test(saida.codigoBarras as string)).toBe(false);
    });

    it('os identificadores cabem nas colunas do banco', async () => {
      const saida = await provedor.emitir(entrada({ tipo: 'mtr' }));
      // `numero` é VARCHAR(20) e `codigo_barras` é VARCHAR(40).
      expect(saida.numero!.length).toBeLessThanOrEqual(20);
      expect(saida.codigoBarras!.length).toBeLessThanOrEqual(40);
      // O MTR-MG usa 34 posições; a simulação mantém o comprimento.
      expect(saida.codigoBarras!.length).toBe(34);
    });

    it('as pendências levantadas na montagem chegam a quem grava', async () => {
      const e = entrada({
        tipo: 'mtr',
        emitente: participante({ responsavelNome: null, responsavelCargo: null }),
      });
      await provedor.emitir(e);
      expect(e.pendencias.length).toBeGreaterThan(0);
    });
  });

  describe('nenhum protocolo, em nenhum caminho', () => {
    it('não devolve protocolo em nenhuma emissão, de nenhum tipo', async () => {
      for (let i = 0; i < 25; i++) {
        const nfe = await provedor.emitir(entrada({ tipo: 'nfe', numero: 100 + i }));
        const mtr = await provedor.emitir(entrada({ tipo: 'mtr', numero: 100 + i }));
        expect(nfe.protocolo).toBeNull();
        expect(mtr.protocolo).toBeNull();
      }
    });
  });

  describe('gerarCNFSimulado', () => {
    it('sempre devolve oito dígitos na faixa reservada', () => {
      for (let i = 0; i < 500; i++) {
        const cNF = gerarCNFSimulado(i + 1);
        expect(cNF).toMatch(/^99\d{6}$/);
      }
    });

    it('nunca devolve um cNF que a rejeição 897 recusaria', () => {
      for (let i = 0; i < 500; i++) {
        const nNF = 99000000 + i;
        const cNF = gerarCNFSimulado(nNF);
        expect(Number(cNF)).not.toBe(nNF);
        expect(/^(\d)\1{7}$/.test(cNF)).toBe(false);
      }
    });
  });

  it('tipo fora do contrato vira indisponível, não exceção', async () => {
    const saida = await provedor.emitir(entrada({ tipo: 'cte' as any }));
    expect(saida.resultado).toBe('indisponivel');
    expect(saida.faltando!.length).toBeGreaterThan(0);
  });
});
