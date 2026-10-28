import { montarManifesto } from './montar-mtr';
import {
  EntradaEmissao,
  ItemFiscal,
  ParticipanteFiscal,
} from '../provedores/provedor-documentos';

/**
 * Cobre o que `montar-mtr.ts` promete: o envelope `manifestoJSONDtos` que o
 * webservice do MTR-MG exige, a idempotência via `seuCodigoReferencia`, os
 * campos obrigatórios do GERADOR (erro 905), a incompatibilidade
 * acondicionamento x estado físico (erro 910), a densidade nunca inventada
 * para unidade em volume (erros 918/920) e as três modalidades de logística
 * produzindo transportadores diferentes — sem nunca lançar exceção por dado
 * incompleto, só empurrando pendência.
 */
describe('montarManifesto', () => {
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
    cfop: '5949',
    unidadeComercial: 'KG',
    origem: '0',
    codigoResiduoIbama: '160117',
    classeNbr: 'IIB',
    estadoFisico: 'solido',
    acondicionamento: 'tambor',
    tecnologia: 'reciclagem',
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

  it('devolve o manifesto dentro de manifestoJSONDtos', () => {
    const saida: any = montarManifesto(entrada());
    expect(Array.isArray(saida.manifestoJSONDtos)).toBe(true);
    expect(saida.manifestoJSONDtos).toHaveLength(1);
  });

  it('usa a referência da entrada como seuCodigoReferencia', () => {
    const e = entrada({ referencia: 'RV-COLETA-999' });
    const saida: any = montarManifesto(e);
    expect(saida.manifestoJSONDtos[0].seuCodigoReferencia).toBe('RV-COLETA-999');
  });

  it('falta de responsável do gerador vira pendência, não exceção', () => {
    const e = entrada({
      emitente: participante({
        papel: 'emitente',
        responsavelNome: null,
        responsavelCargo: null,
      }),
    });

    expect(() => montarManifesto(e)).not.toThrow();
    montarManifesto(e);
    expect(e.pendencias.some((p) => p.includes('Responsável do gerador'))).toBe(true);
  });

  it('não gera pendência de responsável quando nome e cargo estão presentes', () => {
    const e = entrada();
    montarManifesto(e);
    expect(e.pendencias.some((p) => p.includes('Responsável do gerador'))).toBe(false);
  });

  it('acondicionamento de item líquido é validado diferente do de item sólido', () => {
    // "sacaria" é válida para sólido, mas não para líquido: a mesma embalagem
    // precisa passar num caso e falhar no outro, provando que a checagem
    // olha o par (estado físico, acondicionamento) e não um valor fixo.
    const eSolido = entrada({
      itens: [item({ estadoFisico: 'solido', acondicionamento: 'sacaria' })],
    });
    montarManifesto(eSolido);
    expect(eSolido.pendencias.some((p) => p.includes('Acondicionamento'))).toBe(false);

    const eLiquido = entrada({
      itens: [item({ estadoFisico: 'liquido', acondicionamento: 'sacaria' })],
    });
    montarManifesto(eLiquido);
    expect(eLiquido.pendencias.some((p) => p.includes('Acondicionamento'))).toBe(true);
  });

  it('unidade litro exige densidade real e gera pendência', () => {
    const e = entrada({
      itens: [item({ unidadeMtr: 'litro', estadoFisico: 'liquido', acondicionamento: 'tambor' })],
    });
    const saida: any = montarManifesto(e);

    expect(e.pendencias.some((p) => p.includes('Densidade real'))).toBe(true);
    expect(saida.manifestoJSONDtos[0].residuos[0].tipoDensidadeUnidade).toBe(2);
  });

  it('unidade kg não exige densidade e usa tipoDensidadeUnidade 1', () => {
    const e = entrada({ itens: [item({ unidadeMtr: 'kg' })] });
    const saida: any = montarManifesto(e);

    expect(e.pendencias.some((p) => p.includes('Densidade real'))).toBe(false);
    expect(saida.manifestoJSONDtos[0].residuos[0].tipoDensidadeUnidade).toBe(1);
  });

  it('transportador ausente na modalidade terceirizada gera pendência', () => {
    const e = entrada({ modalidadeFrete: '2', transportador: null });
    const saida: any = montarManifesto(e);

    expect(e.pendencias.some((p) => p.includes('Transportador ainda não definido'))).toBe(true);
    expect(saida.manifestoJSONDtos[0].manifTransportadorCnpj).toBe('');
  });

  it('as três modalidades de logística produzem transportadores diferentes', () => {
    const transportadoraTerceira = participante({
      papel: 'transportador',
      nome: 'Transportadora Exemplo Ltda',
      cnpj: '55444333000122',
      unidadeMtr: 'MTR-0003',
    });

    const retirada: any = montarManifesto(
      entrada({ modalidadeFrete: '9', transportador: null }),
    );
    const entregaGerador: any = montarManifesto(
      entrada({ modalidadeFrete: '0', transportador: null }),
    );
    const terceirizada: any = montarManifesto(
      entrada({ modalidadeFrete: '2', transportador: transportadoraTerceira }),
    );

    const cnpjRetirada = retirada.manifestoJSONDtos[0].manifTransportadorCnpj;
    const cnpjEntregaGerador = entregaGerador.manifestoJSONDtos[0].manifTransportadorCnpj;
    const cnpjTerceirizada = terceirizada.manifestoJSONDtos[0].manifTransportadorCnpj;

    // retirada: transporta quem compra (destinatário da entrada).
    expect(cnpjRetirada).toBe(entrada().destinatario.cnpj);
    // entrega pelo gerador: transporta o próprio vendedor (emitente).
    expect(cnpjEntregaGerador).toBe(entrada().emitente.cnpj);
    // terceirizada: transporta a transportadora informada.
    expect(cnpjTerceirizada).toBe(transportadoraTerceira.cnpj);

    expect(new Set([cnpjRetirada, cnpjEntregaGerador, cnpjTerceirizada]).size).toBe(3);
  });

  it('modalidade de frete desconhecida vira pendência e exige transportador explícito', () => {
    const e = entrada({ modalidadeFrete: '1', transportador: null });
    montarManifesto(e);

    expect(e.pendencias.some((p) => p.includes('não corresponde a nenhuma modalidade'))).toBe(
      true,
    );
    expect(e.pendencias.some((p) => p.includes('Transportador ainda não definido'))).toBe(true);
  });

  it('gerador sem unidade cadastrada no MTR-MG gera pendência', () => {
    const e = entrada({ emitente: participante({ papel: 'emitente', unidadeMtr: null }) });
    montarManifesto(e);
    expect(e.pendencias.some((p) => p.includes('Gerador sem código de unidade'))).toBe(true);
  });

  it('classe fora da NBR 10004 gera pendência', () => {
    const e = entrada({ itens: [item({ classeNbr: 'III' })] });
    montarManifesto(e);
    expect(e.pendencias.some((p) => p.includes('não é uma classe NBR 10004'))).toBe(true);
  });
});
