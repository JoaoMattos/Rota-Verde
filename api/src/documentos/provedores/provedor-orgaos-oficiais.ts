import { Injectable, Logger } from '@nestjs/common';
import { montarManifesto } from '../mtr/montar-mtr';
import {
  AmbienteDocumento,
  DescricaoProvedorDocumentos,
  EntradaEmissao,
  ProvedorDocumentos,
  SaidaEmissao,
  TIPOS_DOCUMENTO,
} from './provedor-documentos';

/**
 * O adaptador dos órgãos de verdade — NÃO registrado no módulo.
 *
 * Este arquivo existe por dois motivos. O primeiro é que metade dele FUNCIONA:
 * o MTR-MG tem webservice REST de homologação, sem certificado, e a integração
 * está escrita aqui inteira, pronta para rodar no minuto em que alguém criar a
 * conta na FEAM e puser três variáveis de ambiente. O segundo é que a outra
 * metade NÃO funciona e não pode funcionar hoje, e o lugar certo de dizer isso
 * é em código, com a lista literal do que falta, e não num comentário solto de
 * issue que ninguém relê.
 *
 * ═══════════════════════════════════════════════════════════════════════════
 * MTR-MG — FEAM/SEMAD (DN COPAM 232/2019). IMPLEMENTADO.
 * ═══════════════════════════════════════════════════════════════════════════
 * Minas Gerais NÃO usa o SINIR / MTR Nacional: usa sistema próprio.
 *
 *   Homologação: https://homologa.mtr.meioambiente.mg.gov.br/api
 *   Produção:    https://mtr.meioambiente.mg.gov.br/api
 *                (o host de produção é o mesmo sem o prefixo `homologa.`;
 *                CONFIRMAR com a FEAM antes do primeiro uso real — a única
 *                URL que este projeto verificou em fonte oficial é a de
 *                homologação.)
 *
 *   POST {API}/gettoken
 *        body  { pessoaCodigo?, pessoaCnpj, usuarioCpf, senha }
 *        saída { token (JWT, validade de 1 hora), chave }
 *   POST {API}/salvarManifestoLote
 *        headers  Authorization: Bearer {token}   e   chave_feam: {chave}
 *        body     o que `montarManifesto` devolve
 *        saída    { manifestoCodigo, retornoCodigo (0 = ok), retorno }
 *
 * Não exige certificado digital: exige credencial (CNPJ + CPF + senha) de uma
 * conta já cadastrada, e que gerador, transportador e destinador também
 * estejam cadastrados lá. O manual manda expressamente NÃO chamar /gettoken a
 * cada requisição — daí o token guardado em memória com validade nesta classe.
 *
 * ═══════════════════════════════════════════════════════════════════════════
 * NF-e — SEFAZ/MG. NÃO IMPLEMENTADO, E É DECISÃO, NÃO PENDÊNCIA ESQUECIDA.
 * ═══════════════════════════════════════════════════════════════════════════
 * Endereços do webservice de MG, documentados aqui para que ligar isso um dia
 * seja pesquisa zero:
 *
 *   Homologação  https://hnfe.fazenda.mg.gov.br/nfe2/services/NFeAutorizacao4
 *                https://hnfe.fazenda.mg.gov.br/nfe2/services/NFeRetAutorizacao4
 *                https://hnfe.fazenda.mg.gov.br/nfe2/services/NFeStatusServico4
 *   Produção     https://nfe.fazenda.mg.gov.br/nfe2/services/NFeAutorizacao4
 *                https://nfe.fazenda.mg.gov.br/nfe2/services/NFeRetAutorizacao4
 *                https://nfe.fazenda.mg.gov.br/nfe2/services/NFeStatusServico4
 *
 *   Métodos      nfeAutorizacaoLote   (envio do lote, layout versão 4.00)
 *                nfeRetAutorizacaoLote (consulta do recibo do lote)
 *                nfeStatusServicoNF   (status do serviço na UF)
 *   Protocolo    SOAP 1.2, com autenticação TLS MÚTUA (o cliente apresenta o
 *                certificado A1 no handshake).
 *
 * POR QUE NÃO ESTÁ ESCRITO: um cliente SOAP 1.2 com TLS mútuo e assinatura
 * XMLDSig é código que NÃO PODE SER TESTADO NEM UMA VEZ sem o certificado
 * ICP-Brasil A1. Homologação da SEFAZ não é sandbox: ela valida a assinatura e
 * exige o certificado no handshake exatamente como produção. Escrever esse
 * cliente agora produziria algumas centenas de linhas que ninguém jamais
 * executou, com a aparência de pronto, esperando o dia em que alguém ligue o
 * certificado e descubra que nada funciona — no pior momento possível, com
 * pressa e com carga parada. Preferimos a ausência declarada: `indisponivel`
 * com a lista do que falta, item por item, que é informação verdadeira e
 * acionável. Quando o certificado existir, escreve-se o cliente COM o
 * certificado em mãos, testando cada passo contra o ambiente de homologação.
 *
 * ═══════════════════════════════════════════════════════════════════════════
 * CREDENCIAIS
 * ═══════════════════════════════════════════════════════════════════════════
 * Tudo vem de variável de ambiente, nunca do repositório, e nada disso entra
 * em log, em mensagem de erro ou em campo de resposta: o que sobe para a tela
 * é o NOME da variável que falta, jamais o valor de nenhuma delas.
 */

/** Cabe em VARCHAR(160), o tamanho da coluna `aviso`. Sem acentos, como o simulado. */
const AVISO =
  'HOMOLOGACAO: documento emitido em ambiente de teste dos orgaos. Sem valor fiscal e sem valor ambiental.';

const API_MTR_HOMOLOGACAO = 'https://homologa.mtr.meioambiente.mg.gov.br/api';

/** O manual fala em 1 hora; a margem evita usar um token que vence no caminho. */
const VALIDADE_TOKEN_MS = 55 * 60 * 1000;

const TIMEOUT_MS = 20000;

/**
 * O que falta para a NF-e, literal e conferido. Esta lista é o produto útil
 * deste adaptador enquanto a NF-e não existe: ela vai para a tela.
 */
const FALTANDO_NFE: readonly string[] = [
  'certificado digital ICP-Brasil A1 (.pfx) com o CNPJ do emitente — usado para assinar o XML (XMLDSig) e para o TLS mútuo',
  'assinatura XMLDSig do elemento infNFe, que este projeto não implementa',
  'credenciamento do CNPJ emitente no Módulo NF-e do SIARE, com Inscrição Estadual ativa',
  'cliente SOAP 1.2 com autenticação mútua contra https://hnfe.fazenda.mg.gov.br/nfe2/services/NFeAutorizacao4',
];

/**
 * Tradução dos códigos de recusa conhecidos do `salvarManifestoLote`.
 *
 * ATENÇÃO ao ler isto: o texto AUTORITATIVO é o campo `retorno` que a própria
 * API devolve, e é ele que vai na frente do motivo. Os rótulos abaixo são a
 * nossa leitura da lista de validações do manual (a mesma lista que
 * `mtr/montar-mtr.ts` usa para antecipar pendências antes de chamar o órgão),
 * escrita em português legível para a tela. Alguns são aproximação: se o
 * `retorno` da FEAM contradisser um rótulo daqui, quem está certo é a FEAM, e
 * o rótulo deve ser corrigido neste arquivo.
 */
const MOTIVOS_MTR: Readonly<Record<number, string>> = {
  901: 'O CNPJ da credencial usada no token não está habilitado como gerador deste manifesto.',
  902: 'Unidade informada (pessoaCodigo) não existe ou não pertence à credencial usada.',
  903: 'Transportador informado não está cadastrado no MTR-MG.',
  904: 'Destinador informado não está cadastrado no MTR-MG.',
  905: 'Responsável do gerador (nome e cargo) não informado.',
  907: 'Data de transporte inválida em relação à data de emissão do manifesto.',
  910: 'Acondicionamento incompatível com o estado físico do resíduo.',
  911: 'Classe do resíduo fora da NBR 10004.',
  913: 'Código de resíduo não encontrado na Lista Brasileira de Resíduos.',
  914: 'Tecnologia de destinação não informada ou não reconhecida.',
  915: 'Unidade de medida não reconhecida pelo MTR-MG.',
  916: 'Quantidade do resíduo inválida.',
  917: 'Linha de resíduo sem os dados obrigatórios do manifesto.',
  918: 'Densidade obrigatória não informada para unidade de medida em volume.',
  920: 'Densidade informada inválida para a unidade de medida do resíduo.',
};

interface ConfiguracaoMtr {
  cnpj: string;
  cpf: string;
  senha: string;
  unidade: string;
}

interface TokenMtr {
  token: string;
  chave: string;
  expiraEm: number;
}

function variavel(nome: string): string {
  const valor = process.env[nome];
  return typeof valor === 'string' ? valor.trim() : '';
}

@Injectable()
export class ProvedorOrgaosOficiais implements ProvedorDocumentos {
  readonly nome = 'orgaos-oficiais';
  readonly rotulo = 'Órgãos oficiais (homologação)';
  readonly ambiente: AmbienteDocumento = 'homologacao';
  readonly simulado = false;
  readonly aviso = AVISO;
  readonly tipos = TIPOS_DOCUMENTO;

  private readonly logger = new Logger(ProvedorOrgaosOficiais.name);

  /**
   * O token guardado em memória, com a hora em que vence.
   *
   * Em memória, e não em banco nem em cache compartilhado, porque é um segredo
   * de vida curta: um processo que reinicia simplesmente pede outro. O motivo
   * de existir é o manual do MTR-MG dizer expressamente para não chamar
   * /gettoken a cada requisição.
   */
  private tokenEmMemoria: TokenMtr | null = null;

  descrever(): DescricaoProvedorDocumentos {
    return {
      provedor: this.nome,
      nome: this.rotulo,
      ambiente: this.ambiente,
      simulado: this.simulado,
      aviso: this.aviso,
      tipos: this.tipos,
      prerequisitosFaltando: this.prerequisitosFaltando(),
    };
  }

  /**
   * Item por item, o que impede este adaptador de emitir hoje.
   *
   * Só o NOME da variável de ambiente aparece aqui. Nem o valor, nem parte
   * dele, nem o tamanho: esta lista é servida por uma rota e acaba numa tela.
   */
  private prerequisitosFaltando(): string[] {
    const faltando: string[] = [];

    if (!variavel('NFE_CERTIFICADO_PFX_BASE64')) {
      faltando.push(
        'variável de ambiente NFE_CERTIFICADO_PFX_BASE64 (certificado ICP-Brasil A1 do emitente, em base64)',
      );
    }
    if (!variavel('NFE_CERTIFICADO_SENHA')) {
      faltando.push('variável de ambiente NFE_CERTIFICADO_SENHA (senha do certificado A1)');
    }
    if (!variavel('NFE_CNPJ_EMITENTE')) {
      faltando.push(
        'variável de ambiente NFE_CNPJ_EMITENTE (CNPJ credenciado no Módulo NF-e do SIARE)',
      );
    }

    if (!variavel('MTR_MG_CNPJ')) {
      faltando.push('variável de ambiente MTR_MG_CNPJ (CNPJ da conta cadastrada no MTR-MG)');
    }
    if (!variavel('MTR_MG_CPF')) {
      faltando.push('variável de ambiente MTR_MG_CPF (CPF do usuário da conta MTR-MG)');
    }
    if (!variavel('MTR_MG_SENHA')) {
      faltando.push('variável de ambiente MTR_MG_SENHA (senha do usuário da conta MTR-MG)');
    }
    if (!variavel('MTR_MG_UNIDADE')) {
      // Fica na lista, mas marcada: o /gettoken aceita login sem
      // `pessoaCodigo` quando a conta tem uma unidade só. Listar como falta
      // sem o "opcional" faria alguém caçar um dado que talvez não exista.
      faltando.push(
        'variável de ambiente MTR_MG_UNIDADE (código da unidade no MTR-MG; opcional, necessária quando a conta tem mais de uma unidade)',
      );
    }

    // As quatro faltas estruturais da NF-e, que nenhuma variável resolve.
    faltando.push(...FALTANDO_NFE);

    return faltando;
  }

  async emitir(entrada: EntradaEmissao): Promise<SaidaEmissao> {
    if (entrada?.tipo === 'mtr') return this.emitirMtr(entrada);
    if (entrada?.tipo === 'nfe') return this.emitirNfe();

    return {
      resultado: 'indisponivel',
      motivo: `Tipo de documento nao suportado: ${String(entrada?.tipo)}.`,
      faltando: [`suporte ao tipo de documento "${String(entrada?.tipo)}" neste provedor`],
    };
  }

  /**
   * NF-e: SEMPRE `indisponivel`.
   *
   * Não há caminho condicional aqui de propósito. Mesmo que amanhã as três
   * variáveis do certificado estejam configuradas, continuam faltando a
   * assinatura XMLDSig e o cliente SOAP — que são código, não configuração. O
   * dia em que isto deixar de ser `indisponivel` é o dia em que alguém
   * escrever esse cliente, e aí esta função inteira é reescrita.
   */
  private async emitirNfe(): Promise<SaidaEmissao> {
    return {
      resultado: 'indisponivel',
      motivo:
        'Emissão de NF-e não disponível: falta certificado digital A1, assinatura XMLDSig e cliente SOAP com autenticação mútua.',
      faltando: [...FALTANDO_NFE],
    };
  }

  private configuracaoMtr(): ConfiguracaoMtr {
    return {
      cnpj: variavel('MTR_MG_CNPJ'),
      cpf: variavel('MTR_MG_CPF'),
      senha: variavel('MTR_MG_SENHA'),
      unidade: variavel('MTR_MG_UNIDADE'),
    };
  }

  /** Só as três obrigatórias. `MTR_MG_UNIDADE` é opcional — ver acima. */
  private faltandoParaMtr(cfg: ConfiguracaoMtr): string[] {
    const faltando: string[] = [];
    if (!cfg.cnpj) faltando.push('variável de ambiente MTR_MG_CNPJ (CNPJ da conta no MTR-MG)');
    if (!cfg.cpf) faltando.push('variável de ambiente MTR_MG_CPF (CPF do usuário da conta)');
    if (!cfg.senha) faltando.push('variável de ambiente MTR_MG_SENHA (senha do usuário da conta)');
    return faltando;
  }

  /**
   * MTR-MG de verdade: autentica, monta o manifesto e envia o lote.
   *
   * Nunca lança por indisponibilidade nem por recusa do órgão — é o que a
   * porta manda, e é o que permite ao serviço gravar a tentativa em vez de
   * perdê-la. Só defeito de programação sobe como exceção.
   */
  private async emitirMtr(entrada: EntradaEmissao): Promise<SaidaEmissao> {
    const cfg = this.configuracaoMtr();
    const faltando = this.faltandoParaMtr(cfg);
    if (faltando.length > 0) {
      return {
        resultado: 'indisponivel',
        motivo: 'Credencial do MTR-MG não configurada neste ambiente.',
        faltando,
      };
    }

    const manifesto = montarManifesto(entrada);

    let autenticacao: TokenMtr;
    try {
      autenticacao = await this.obterToken(cfg);
    } catch (erro) {
      return this.indisponivelPorFalha('autenticação no MTR-MG', erro);
    }

    let resposta: any;
    try {
      resposta = await this.enviarLote(manifesto, autenticacao);
    } catch (erro) {
      if (erro instanceof NaoAutorizadoMtr) {
        // O token pode ter sido invalidado do lado da FEAM antes da hora.
        // Uma única segunda tentativa com token novo; mais do que isso viraria
        // laço de repetição contra credencial errada.
        this.tokenEmMemoria = null;
        try {
          const novo = await this.obterToken(cfg);
          resposta = await this.enviarLote(manifesto, novo);
        } catch (erroDois) {
          return this.indisponivelPorFalha('envio do manifesto ao MTR-MG', erroDois);
        }
      } else {
        return this.indisponivelPorFalha('envio do manifesto ao MTR-MG', erro);
      }
    }

    return this.interpretarResposta(resposta, entrada);
  }

  /**
   * Devolve o token guardado enquanto ele valer; senão, pede outro.
   *
   * A senha aparece no corpo desta requisição e em nenhum outro lugar: não é
   * guardada em campo da instância, não vai para log e não sobe na resposta.
   */
  private async obterToken(cfg: ConfiguracaoMtr): Promise<TokenMtr> {
    const agora = Date.now();
    if (this.tokenEmMemoria && this.tokenEmMemoria.expiraEm > agora) {
      return this.tokenEmMemoria;
    }

    const corpo: Record<string, string> = {
      pessoaCnpj: cfg.cnpj,
      usuarioCpf: cfg.cpf,
      senha: cfg.senha,
    };
    // `pessoaCodigo` só entra quando existe: mandar vazio faz o /gettoken
    // recusar a conta de unidade única.
    if (cfg.unidade) corpo.pessoaCodigo = cfg.unidade;

    const resposta = await this.postar(`${API_MTR_HOMOLOGACAO}/gettoken`, corpo);

    if (resposta.status === 401 || resposta.status === 403) {
      throw new CredencialRecusadaMtr();
    }
    if (!resposta.ok) {
      throw new Error(`O /gettoken respondeu HTTP ${resposta.status}.`);
    }

    const dados: any = await this.lerJson(resposta);
    const token = typeof dados?.token === 'string' ? dados.token : '';
    const chave = typeof dados?.chave === 'string' ? dados.chave : '';
    if (!token || !chave) {
      throw new Error('O /gettoken respondeu sem `token` ou sem `chave`.');
    }

    this.tokenEmMemoria = { token, chave, expiraEm: Date.now() + VALIDADE_TOKEN_MS };
    return this.tokenEmMemoria;
  }

  private async enviarLote(manifesto: object, autenticacao: TokenMtr): Promise<any> {
    const resposta = await this.postar(
      `${API_MTR_HOMOLOGACAO}/salvarManifestoLote`,
      manifesto,
      {
        Authorization: `Bearer ${autenticacao.token}`,
        chave_feam: autenticacao.chave,
      },
    );

    if (resposta.status === 401 || resposta.status === 403) {
      throw new NaoAutorizadoMtr();
    }
    if (!resposta.ok) {
      throw new Error(`O /salvarManifestoLote respondeu HTTP ${resposta.status}.`);
    }

    return this.lerJson(resposta);
  }

  /** POST com timeout. `fetch` nativo do Node; nenhuma dependência nova. */
  private async postar(
    url: string,
    corpo: unknown,
    cabecalhos: Record<string, string> = {},
  ): Promise<any> {
    const controle = new AbortController();
    const relogio = setTimeout(() => controle.abort(), TIMEOUT_MS);
    try {
      return await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', ...cabecalhos },
        body: JSON.stringify(corpo),
        signal: controle.signal,
      });
    } finally {
      clearTimeout(relogio);
    }
  }

  private async lerJson(resposta: any): Promise<any> {
    try {
      return await resposta.json();
    } catch {
      throw new Error('A resposta do MTR-MG não veio em JSON legível.');
    }
  }

  /**
   * Traduz o que voltou do `salvarManifestoLote`.
   *
   * A resposta pode chegar como objeto único ou como lista (é um endpoint de
   * LOTE, e hoje mandamos um manifesto por vez). Os dois formatos são aceitos,
   * e do lote lemos o primeiro elemento.
   */
  private interpretarResposta(resposta: any, entrada: EntradaEmissao): SaidaEmissao {
    const item = Array.isArray(resposta) ? resposta[0] : resposta;
    const codigo = Number(item?.retornoCodigo);
    const textoOrgao =
      typeof item?.retorno === 'string' && item.retorno.trim().length > 0
        ? item.retorno.trim()
        : '';

    if (codigo === 0) {
      const manifestoCodigo =
        item?.manifestoCodigo !== undefined && item?.manifestoCodigo !== null
          ? String(item.manifestoCodigo)
          : null;

      return {
        resultado: 'emitido',
        numero: manifestoCodigo,
        serie: null,
        // O código de barras vem em campo cujo nome ainda não foi conferido no
        // manual completo; enquanto não for, sai nulo em vez de sair com um
        // valor adivinhado do lugar errado.
        codigoBarras:
          typeof item?.manifestoCodigoBarras === 'string' ? item.manifestoCodigoBarras : null,
        // Aqui, ao contrário da NF-e, o "protocolo" que o órgão devolve É o
        // próprio código do manifesto; não há segundo número de autorização.
        protocolo: manifestoCodigo,
        conteudo: JSON.stringify(item ?? resposta ?? null, null, 2),
        contentType: 'application/json',
        emitidoEm: entrada?.emitidoEm instanceof Date ? entrada.emitidoEm : new Date(),
      };
    }

    // Qualquer código diferente de zero é o órgão dizendo não — inclusive os
    // que não estão na nossa tabela. A escolha por `rejeitado` (e não
    // `indisponivel`) é deliberada: houve pergunta e houve resposta. Se um dia
    // aparecer um código que signifique "sistema fora do ar", ele precisa ser
    // tratado à parte, porque aí o usuário não teria nada a corrigir.
    const rotulo = MOTIVOS_MTR[codigo];
    const partes = [
      textoOrgao || null,
      rotulo || null,
      Number.isFinite(codigo) ? `(codigo ${codigo})` : null,
    ].filter((p): p is string => !!p);

    return {
      resultado: 'rejeitado',
      motivo: partes.length > 0 ? partes.join(' ') : 'O MTR-MG recusou o manifesto sem informar o motivo.',
      conteudo: JSON.stringify(item ?? resposta ?? null, null, 2),
      contentType: 'application/json',
    };
  }

  /**
   * Falha de comunicação vira `indisponivel`, nunca exceção e nunca
   * `rejeitado`: não houve resposta do órgão, então não há dado a corrigir.
   *
   * A mensagem registrada é a do erro, que vem do `fetch` ou dos lançamentos
   * desta classe — nenhuma delas carrega credencial. O `catch` de
   * `CredencialRecusadaMtr` é o único caso em que o problema É a credencial, e
   * mesmo ali o que sobe é o nome das variáveis a conferir.
   */
  private indisponivelPorFalha(etapa: string, erro: unknown): SaidaEmissao {
    if (erro instanceof CredencialRecusadaMtr) {
      this.logger.warn(`MTR-MG recusou a credencial na ${etapa}.`);
      return {
        resultado: 'indisponivel',
        motivo: 'O MTR-MG recusou a credencial configurada.',
        faltando: [
          'credencial válida no MTR-MG: conferir MTR_MG_CNPJ, MTR_MG_CPF e MTR_MG_SENHA (e MTR_MG_UNIDADE, se a conta tiver mais de uma unidade)',
        ],
      };
    }

    const detalhe = this.redigir(erro instanceof Error ? erro.message : String(erro));
    this.logger.warn(`Falha na ${etapa}: ${detalhe}`);
    return {
      resultado: 'indisponivel',
      motivo: `Falha na ${etapa}: ${detalhe}`,
      faltando: ['comunicação com o webservice do MTR-MG'],
    };
  }

  /**
   * Apaga qualquer segredo configurado de um texto antes de ele virar log ou
   * resposta.
   *
   * Parece paranoia e não é: a mensagem que passa por aqui vem de bibliotecas
   * que não controlamos, e é prática comum um cliente HTTP repetir o corpo da
   * requisição dentro da mensagem de erro. O corpo do `/gettoken` tem a senha.
   * Sem esta função, um erro de rede no momento errado levaria a senha para o
   * log do servidor e, pior, para a tela do usuário. A regra é substituir, e
   * não truncar: truncar deixaria pedaço de segredo visível.
   */
  private redigir(texto: string): string {
    const segredos = [
      variavel('MTR_MG_SENHA'),
      variavel('NFE_CERTIFICADO_SENHA'),
      variavel('NFE_CERTIFICADO_PFX_BASE64'),
      this.tokenEmMemoria?.token ?? '',
      this.tokenEmMemoria?.chave ?? '',
    ].filter((s) => s.length > 0);

    let saida = texto;
    for (const segredo of segredos) saida = saida.split(segredo).join('[REDIGIDO]');
    return saida;
  }
}

/** HTTP 401/403 no /gettoken: a credencial em si foi recusada. */
class CredencialRecusadaMtr extends Error {
  constructor() {
    super('Credencial recusada pelo MTR-MG.');
  }
}

/** HTTP 401/403 no /salvarManifestoLote: o token provavelmente venceu. */
class NaoAutorizadoMtr extends Error {
  constructor() {
    super('Token do MTR-MG não aceito.');
  }
}
