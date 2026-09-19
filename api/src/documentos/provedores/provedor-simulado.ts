import { Injectable } from '@nestjs/common';
import { montarManifesto } from '../mtr/montar-mtr';
import { cNFValido, montarChaveAcesso } from '../nfe/chave-acesso';
import { montarXmlNfe } from '../nfe/montar-xml-nfe';
import {
  AmbienteDocumento,
  DescricaoProvedorDocumentos,
  EntradaEmissao,
  ProvedorDocumentos,
  SaidaEmissao,
  TIPOS_DOCUMENTO,
} from './provedor-documentos';

/**
 * O adaptador de simulação da emissão documental — o registrado por padrão.
 *
 * Nenhum órgão é consultado aqui. Nenhum XML é assinado, nada é transmitido à
 * SEFAZ e nada chega ao MTR-MG da FEAM. O que sai deste arquivo tem a FORMA de
 * uma NF-e e a FORMA de um manifesto, e é só isso — e o sistema inteiro
 * precisa dizer isso o tempo todo. A advertência sai daqui, é gravada em cada
 * linha de `documento` e é a mesma que a tela exibe, pela mesma disciplina do
 * `ProvedorSimulado` do pagamento: assim não existe a possibilidade de o banco
 * dizer uma coisa e a tela outra.
 *
 * ── A DECISÃO MAIS IMPORTANTE DESTE ARQUIVO: NÃO HÁ PROTOCOLO ──
 *
 * `SaidaEmissao.protocolo` sai SEMPRE nulo, nos dois tipos. O protocolo de
 * autorização é exatamente o que prova que a SEFAZ autorizou a nota: é ele que
 * um fiscal confere, é ele que faz o DANFE valer para acompanhar a mercadoria,
 * e é ele que uma consulta pública ao Portal da NF-e devolve. Forjar um
 * protocolo — mesmo prefixado, mesmo "só para a tela ficar completa" — seria a
 * pior mentira possível deste módulo, porque seria a única mentira capaz de
 * fazer alguém colocar uma carga na estrada achando que está documentada. O
 * campo nulo é o documento dizendo, na própria estrutura, que ninguém
 * autorizou nada.
 *
 * ── A TENSÃO DOS IDENTIFICADORES, E COMO ELA FOI RESOLVIDA ──
 *
 * A regra geral deste arquivo é que todo identificador que possa ser confundido
 * com um identificador oficial precisa ser reconhecível como simulado: daí o
 * prefixo `SIMULACAO-` no número e no código de barras do MTR.
 *
 * A chave de acesso da NF-e é a exceção, e é uma exceção incômoda. Ela não pode
 * ser prefixada nem embaralhada: são 44 dígitos com dígito verificador módulo
 * 11, e o `Id` do `infNFe` é montado a partir dela. Uma chave "avisadamente
 * falsa" seria uma chave estruturalmente inválida, e aí o XML inteiro deixa de
 * fazer sentido — inclusive como exercício, inclusive para o dia em que o
 * emissor real for ligado e alguém quiser comparar as duas saídas.
 *
 * A resolução tem duas partes:
 *
 *   1. A chave é estruturalmente VÁLIDA, mas o seu código numérico (`cNF`,
 *      posições 36 a 43) é sempre sorteado na faixa reservada 99000000 a
 *      99999999. Quem lê os nossos próprios registros consegue separar
 *      simulação de emissão real olhando oito dígitos.
 *   2. O XML carrega a advertência dentro dele, em `infCpl` — o aviso deste
 *      provedor é empurrado para as observações da entrada, e a montagem do XML
 *      já escreve por conta própria que o documento não tem valor fiscal e não
 *      foi assinado nem transmitido.
 *
 * RISCO RESIDUAL, declarado: a faixa 99xxxxxx é convenção NOSSA. A SEFAZ não
 * reserva faixa de `cNF` para teste, e uma nota real pode legitimamente sortear
 * um `cNF` que comece com 99. Ou seja: a faixa serve para LER os nossos dados,
 * e não serve para um terceiro provar, só pela chave, que o documento é
 * simulado. A prova que vale para terceiros é outra, e é definitiva: a chave
 * não existe na base da SEFAZ, a consulta pública não a encontra, e o XML não
 * tem assinatura nem protocolo. Se algum dia esse risco incomodar mais do que a
 * conveniência, o caminho é parar de gerar chave na simulação — não é inventar
 * um prefixo que quebre o formato.
 */

/**
 * Cabe em VARCHAR(160), que é o tamanho da coluna `aviso`. Sem acentos de
 * propósito: esta mesma string é copiada para dentro do XML, e infCpl viaja
 * melhor sem depender da codificação de quem for abrir o arquivo.
 */
const AVISO =
  'SIMULACAO: documento nao transmitido a SEFAZ nem ao MTR-MG. Sem valor fiscal e sem valor ambiental.';

/** Prefixo de tudo que sai daqui e poderia ser confundido com número oficial. */
const PREFIXO_SIMULACAO = 'SIMULACAO-';

/**
 * Os mesmos valores fixos que `montar-xml-nfe.ts` escreve no grupo `ide`.
 * Precisam ser os mesmos nos dois lugares, senão a chave e o XML discordam e
 * isso é a Rejeição 502 (chave inconsistente com os dados da NF-e).
 */
const CODIGO_UF_MG = '31';
const MODELO_NFE = '55';
const TP_EMIS_NORMAL = '1';

/** A faixa reservada do `cNF`. Ver o comentário do cabeçalho. */
const CNF_PREFIXO_RESERVADO = '99';

/** Fuso de Brasília, o mesmo deslocamento que `montar-xml-nfe.ts` aplica. */
const MINUTOS_FUSO_BRASILIA = -180;

/**
 * `numero` é VARCHAR(20) no banco. O prefixo come 10 posições, então sobram
 * exatamente 10 para o sufixo — e é esse o tamanho usado, para o número nascer
 * cheio em vez de nascer curto e parecer truncado.
 */
const DIGITOS_NUMERO_MTR = 10;

/**
 * O código de barras do MTR-MG tem 34 posições. O simulado mantém o mesmo
 * comprimento (prefixo de 10 + 24 dígitos) para caber em qualquer campo que
 * espere um código de barras, mas as dez primeiras posições não são numéricas,
 * então nenhum leitor de código de barras real vai aceitá-lo.
 */
const DIGITOS_CODIGO_BARRAS_MTR = 24;

/** AAMM da chave, no fuso de Brasília, para não discordar do `dhEmi` do XML. */
function anoMesDaChave(data: Date): string {
  const base = data instanceof Date && !isNaN(data.getTime()) ? data : new Date();
  const deslocada = new Date(base.getTime() + MINUTOS_FUSO_BRASILIA * 60 * 1000);
  const ano = String(deslocada.getUTCFullYear()).slice(2);
  const mes = String(deslocada.getUTCMonth() + 1).padStart(2, '0');
  return ano + mes;
}

function digitosAleatorios(quantidade: number): string {
  let saida = '';
  while (saida.length < quantidade) {
    saida += String(Math.floor(Math.random() * 1e6)).padStart(6, '0');
  }
  return saida.slice(0, quantidade);
}

/**
 * Sorteia um `cNF` dentro da faixa reservada que ainda passe pela rejeição 897
 * (`cNFValido`). São 10^6 combinações na faixa contra onze valores proibidos,
 * então o laço é rede de segurança contra bug de lógica, não expectativa real.
 */
export function gerarCNFSimulado(nNF: number | string): string {
  for (let tentativa = 0; tentativa < 1000; tentativa++) {
    const cNF =
      CNF_PREFIXO_RESERVADO + digitosAleatorios(8 - CNF_PREFIXO_RESERVADO.length);
    if (cNFValido(cNF, nNF)) return cNF;
  }
  throw new Error(
    'Nao foi possivel sortear um cNF na faixa reservada da simulacao apos 1000 tentativas.',
  );
}

@Injectable()
export class ProvedorDocumentosSimulado implements ProvedorDocumentos {
  readonly nome = 'simulado';
  readonly rotulo = 'Emissor simulado';
  readonly ambiente: AmbienteDocumento = 'simulado';
  readonly simulado = true;
  readonly aviso = AVISO;
  readonly tipos = TIPOS_DOCUMENTO;

  descrever(): DescricaoProvedorDocumentos {
    return {
      provedor: this.nome,
      nome: this.rotulo,
      ambiente: this.ambiente,
      simulado: this.simulado,
      aviso: this.aviso,
      tipos: this.tipos,
      // Vazio, e não porque o adaptador esteja pronto para emitir de verdade:
      // é que este adaptador não depende de nada externo. O que falta para uma
      // emissão real está declarado no `ProvedorOrgaosOficiais`, que é quem
      // tem o direito de listar isso.
      prerequisitosFaltando: [],
    };
  }

  async emitir(entrada: EntradaEmissao): Promise<SaidaEmissao> {
    if (entrada?.tipo === 'nfe') return this.emitirNfe(entrada);
    if (entrada?.tipo === 'mtr') return this.emitirMtr(entrada);

    // Nem `emitido` nem `rejeitado`: não houve pergunta a fazer. Tipo fora do
    // contrato é defeito de quem chamou, mas derrubar a emissão inteira por
    // isso deixaria a coleta sem registro nenhum da tentativa.
    return {
      resultado: 'indisponivel',
      motivo: `Tipo de documento nao suportado: ${String(entrada?.tipo)}.`,
      faltando: [
        `suporte ao tipo de documento "${String(entrada?.tipo)}" neste provedor`,
      ],
    };
  }

  /**
   * NF-e simulada: chave estruturalmente válida, XML montado, protocolo NULO.
   */
  private async emitirNfe(entrada: EntradaEmissao): Promise<SaidaEmissao> {
    let chave: string;
    try {
      chave = montarChaveAcesso({
        cUF: CODIGO_UF_MG,
        aamm: anoMesDaChave(entrada.emitidoEm),
        cnpj: entrada.emitente?.cnpj ?? '',
        mod: MODELO_NFE,
        serie: entrada.serie,
        nNF: entrada.numero,
        tpEmis: TP_EMIS_NORMAL,
        cNF: gerarCNFSimulado(entrada.numero),
      });
    } catch (erro) {
      // `montarChaveAcesso` lança quando algum campo estoura o tamanho fixo —
      // CNPJ com mais de 14 dígitos, por exemplo. Mesmo numa simulação isso
      // não vira chave truncada: sem os 44 dígitos certos não há documento, e
      // a recusa fica registrada para alguém corrigir o cadastro.
      return {
        resultado: 'rejeitado',
        motivo: `Nao foi possivel montar a chave de acesso: ${
          erro instanceof Error ? erro.message : String(erro)
        }`,
      };
    }

    // O aviso entra em infCpl pelas observações, sem sobrescrever o que já
    // viesse na entrada. A montagem do XML acrescenta, por conta própria, as
    // linhas de "sem valor fiscal" e "não assinado nem transmitido"; esta aqui
    // é a advertência DO PROVEDOR, e existe para que o texto de dentro do
    // arquivo seja o mesmo texto do banco e o mesmo texto da tela.
    const observacoes = [AVISO, entrada.observacoes]
      .filter((parte) => !!parte && String(parte).trim().length > 0)
      .join(' | ');

    const xml = montarXmlNfe({ ...entrada, observacoes }, chave);

    return {
      resultado: 'emitido',
      numero: String(entrada.numero ?? ''),
      serie: String(entrada.serie ?? ''),
      chaveAcesso: chave,
      // NULO, e é uma decisão, não um esquecimento. Ver o cabeçalho.
      protocolo: null,
      conteudo: xml,
      contentType: 'application/xml',
      emitidoEm: entrada.emitidoEm instanceof Date ? entrada.emitidoEm : new Date(),
    };
  }

  /**
   * MTR simulado: manifesto montado no formato que o webservice da FEAM
   * receberia, gravado como JSON, com número e código de barras que ninguém
   * confunde com os do órgão.
   *
   * `montarManifesto` empurra pendências no array `entrada.pendencias` (é o
   * campo que o contrato reserva para isso). A entrada é passada direto, e não
   * uma cópia, justamente para que essas pendências cheguem a quem grava o
   * documento — um manifesto com pendência é um manifesto que alguém precisa
   * olhar antes de acreditar.
   */
  private async emitirMtr(entrada: EntradaEmissao): Promise<SaidaEmissao> {
    const manifesto = montarManifesto(entrada);

    return {
      resultado: 'emitido',
      numero: PREFIXO_SIMULACAO + digitosAleatorios(DIGITOS_NUMERO_MTR),
      serie: null,
      codigoBarras: PREFIXO_SIMULACAO + digitosAleatorios(DIGITOS_CODIGO_BARRAS_MTR),
      // Mesma regra da NF-e: o MTR-MG devolveria um `manifestoCodigo` de
      // verdade e nós não temos nenhum. Nada aqui finge ter recebido resposta
      // da FEAM.
      protocolo: null,
      conteudo: JSON.stringify(manifesto, null, 2),
      contentType: 'application/json',
      emitidoEm: entrada.emitidoEm instanceof Date ? entrada.emitidoEm : new Date(),
    };
  }
}
