import {
  BadRequestException,
  ForbiddenException,
  Inject,
  Injectable,
  NotFoundException,
  Logger,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import {
  calcularFechamento,
  paraCentavos,
  paraReais,
  type FechamentoFinanceiro,
  type TipoLogisticaFinanceiro,
} from '../comum/calculo-financeiro';
import { classificar } from './catalogo-residuos';
import { pesoAproximadoDoTexto } from './peso-do-texto';
import { gerarPdfDanfe, gerarPdfMtr } from './pdf/gerar-pdf';
import { MensagensSistemaService } from '../mensagens/mensagens-sistema.service';
import { NotificacoesService } from '../notificacoes/notificacoes.service';
import {
  PROVEDOR_DOCUMENTOS,
  TIPOS_DOCUMENTO,
  type EnderecoFiscal,
  type EntradaEmissao,
  type ItemFiscal,
  type ParticipanteFiscal,
  type ProvedorDocumentos,
  type SaidaEmissao,
  type TipoDocumento,
} from './provedores/provedor-documentos';

/**
 * As situações do documento, iguais ao ENUM do banco.
 *
 * `rejeitado` e `falhou` são coisas diferentes e continuam diferentes aqui
 * pela mesma razão que estão separadas no schema: uma é o órgão dizendo que o
 * dado está errado, a outra é não ter havido pergunta nenhuma. São dois botões
 * diferentes na tela, e misturá-las faria o usuário corrigir dado que estava
 * certo.
 */
type SituacaoDocumento =
  | 'pendente'
  | 'emitido'
  | 'rejeitado'
  | 'falhou'
  | 'cancelado';

/**
 * Quem provocou a transição.
 *
 * `orgao` só aparece quando o provedor NÃO é simulado: enquanto o adaptador
 * responde sozinho, quem respondeu foi o provedor, e escrever 'orgao' na
 * trilha de um documento simulado seria a mesma mentira que este módulo
 * inteiro existe para não contar.
 */
type AtorDocumento =
  | 'comprador'
  | 'vendedor'
  | 'transportadora'
  | 'provedor'
  | 'orgao'
  | 'sistema';

/**
 * Série única, para os dois tipos.
 *
 * Na NF-e a série separa faixas de numeração do mesmo emitente. Aqui só existe
 * uma faixa, e ela é da PLATAFORMA, não do emitente — o que é mais uma razão
 * pela qual nada disto serve para emissão real: numeração de NF-e é por CNPJ
 * emitente, e este serviço numera por tabela. O MTR-MG não tem série nenhuma;
 * o campo existe na linha porque a tabela é a mesma para os dois documentos, e
 * gravar 1 ali é mais honesto do que deixar nulo e depois não saber se o nulo
 * era ausência de série ou falha de gravação.
 */
const SERIE_PADRAO = 1;

/** Só o que falhou se reemite. Documento emitido se cancela, não se repete. */
const SITUACOES_REEMITIVEIS: SituacaoDocumento[] = ['falhou', 'rejeitado'];

/** Rótulo curto de cada tipo, para mensagem de tela e trilha. */
/**
 * O nome do arquivo de um documento: `<chave>-nfe.xml` ou `MTR-<codigo>.json`.
 * Exportado para o painel de administração, que serve os mesmos arquivos sem
 * importar este módulo (ver admin.module.ts).
 */
export function nomeDoArquivoDoDocumento(documento: {
  id: number;
  tipo: string;
  numero?: string | null;
  chaveAcesso?: string | null;
  codigoBarras?: string | null;
}): string {
  if (documento.tipo === 'nfe') {
    const chave = String(documento.chaveAcesso ?? '').replace(/\D/g, '');
    if (chave.length === 44) return `${chave}-nfe.xml`;
    // Sem chave nao ha nome padrao possivel; o numero identifica o registro.
    return `nfe-${documento.numero ?? documento.id}.xml`;
  }
  const codigo = String(documento.codigoBarras ?? '').trim();
  if (codigo) return `MTR-${codigo.replace(/[^\w.-]/g, '-')}.json`;
  return `MTR-${documento.numero ?? documento.id}.json`;
}

const ROTULO: Record<TipoDocumento, string> = {
  nfe: 'NF-e',
  mtr: 'MTR',
};

/**
 * Reconhece a violação de `uk_documento_vivo`, o índice único que o banco
 * mantém sobre (coleta, tipo) enquanto o documento está vivo — isto é,
 * enquanto está em `pendente` ou `emitido`.
 *
 * O erro é lido pelo código (`P2002`), e não por `instanceof` de uma classe do
 * Prisma, pela mesma razão registrada em pagamentos.service.ts: o `instanceof`
 * depende do client gerado, e o teste deste serviço roda com um dublê de
 * Prisma que não carrega client nenhum.
 */
function ehDocumentoJaExistente(erro: unknown): boolean {
  return (erro as any)?.code === 'P2002';
}

/** Mensagem legível de um erro qualquer, para gravar em `motivo_recusa`. */
function mensagemDe(erro: unknown): string {
  const bruta = (erro as any)?.message ?? String(erro ?? 'erro desconhecido');
  return String(bruta).slice(0, 200);
}

function somenteDigitos(valor: unknown): string {
  return String(valor ?? '').replace(/\D+/g, '');
}

/** Acrescenta sem repetir: os montadores de NF-e e MTR escrevem na mesma lista. */
function acrescentarPendencia(pendencias: string[], texto: string): void {
  if (texto && !pendencias.includes(texto)) {
    pendencias.push(texto);
  }
}

function pendenciasUnicas(lista: string[]): string[] {
  return Array.from(new Set((lista ?? []).filter(Boolean)));
}

/** Corta um texto para caber numa mensagem, marcando que foi cortado. */
function resumir(texto: string, tamanho: number): string {
  const limpo = String(texto ?? '').trim();
  return limpo.length > tamanho ? `${limpo.slice(0, tamanho)}...` : limpo;
}

/**
 * Separadores plausíveis num endereço digitado em campo livre.
 *
 * Vírgula, ponto e vírgula e hífen cercado de espaço. O hífen SEM espaço fica
 * de fora de propósito: ele aparece dentro de nome de rua ("Bem-Te-Vi") e
 * dentro de CEP, e quebrar por ele transformaria um logradouro em dois.
 */
const SEPARADOR_ENDERECO = /\s*(?:,|;|\s[-–]\s)\s*/;

/** Parece número de porta: dígitos, com sufixo de letra ou o prefixo "nº". */
const PARECE_NUMERO = /^(?:n[.ºo°]*\s*)?(\d{1,6})\s*([a-zA-Z])?$/;

interface PartesLogradouro {
  logradouro: string;
  numero: string;
  bairro: string;
}

/**
 * Tenta separar um endereço de campo livre em logradouro, número e bairro.
 *
 * O sistema guarda endereço como UMA string de 500 caracteres
 * (`Empresa.endereco`, `Usuario.endereco`), porque nenhuma tela jamais pediu os
 * campos separados. A NF-e exige `xLgr`, `nro` e `xBairro` em tags próprias, e
 * o MTR-MG exige o mesmo do gerador e do destinador.
 *
 * O que esta função NÃO faz, de propósito: adivinhar. Quando o texto não se
 * deixa separar, o campo sai vazio e quem chama acrescenta uma pendência. Um
 * endereço fiscal inventado é pior do que um endereço ausente — o ausente
 * aparece na lista de pendências e alguém corrige; o inventado passa por dado
 * bom e acompanha mercadoria em estrada.
 */
function separarLogradouro(
  bruto: string,
  numeroColuna: string,
  cidade: string,
  uf: string,
): PartesLogradouro {
  const texto = String(bruto ?? '').trim();
  const numeroDeColuna = String(numeroColuna ?? '').trim();

  if (!texto) {
    return { logradouro: '', numero: numeroDeColuna, bairro: '' };
  }

  const partes = texto
    .split(SEPARADOR_ENDERECO)
    .map((p) => p.trim())
    .filter(Boolean);

  const logradouro = partes[0] ?? '';

  let numero = '';
  let indiceNumero = -1;
  for (let i = 1; i < partes.length; i++) {
    const casou = PARECE_NUMERO.exec(partes[i]);
    if (casou) {
      numero = `${casou[1]}${casou[2] ?? ''}`;
      indiceNumero = i;
      break;
    }
  }

  if (!numero && numeroDeColuna) {
    numero = numeroDeColuna;
  }

  // O candidato a bairro é o pedaço logo depois do número; quando o número não
  // veio no texto, é o segundo pedaço. Só vale se não for a própria cidade, a
  // UF, um CEP ou outro punhado de dígitos.
  const candidato =
    indiceNumero >= 0 ? (partes[indiceNumero + 1] ?? '') : (partes[1] ?? '');

  const normalizar = (v: string) => String(v ?? '').trim().toLowerCase();

  const ehCidadeOuUf =
    normalizar(candidato) === normalizar(cidade) ||
    normalizar(candidato) === normalizar(uf);
  const ehSoDigito = /^[\d.\- ]+$/.test(candidato);

  const bairro = candidato && !ehCidadeOuUf && !ehSoDigito ? candidato : '';

  return { logradouro, numero, bairro };
}

/** O que `montarContexto` apura uma vez e os dois documentos reaproveitam. */
interface ContextoEmissao {
  coleta: any;
  pagamento: any;
  transacaoId: number | null;
  fechamento: FechamentoFinanceiro;
  emitente: ParticipanteFiscal;
  destinatario: ParticipanteFiscal;
  transportador: ParticipanteFiscal | null;
  itens: ItemFiscal[];
  modalidadeFrete: '0' | '1' | '2' | '9';
  referencia: string;
  observacoes: string;
  /** Total FISCAL: material + frete. Ver o comentário em `montarContexto`. */
  valorTotalFiscalCentavos: number;
  pendencias: string[];
}

@Injectable()
export class DocumentosService {
  /**
   * As pendências da emissão saem por AQUI, e não pela tela.
   *
   * Elas eram desenhadas em cima dos botões de download, em catorze linhas de
   * linguagem de programador. Quem compra resíduo não causou nenhuma delas e
   * não resolve nenhuma delas: são lacunas de CADASTRO. Continuam gravadas em
   * `documento.pendencias`, para auditoria, e agora também no log, que é onde
   * quem mantém o sistema de fato olha.
   */
  private readonly log = new Logger(DocumentosService.name);

  constructor(
    private readonly prisma: PrismaService,
    // O adaptador entra por token, como no pagamento: trocar de emissor é
    // trocar uma linha no módulo, e nada deste serviço muda.
    @Inject(PROVEDOR_DOCUMENTOS)
    private readonly provedor: ProvedorDocumentos,
    // SEM forwardRef: MensagensModule não importa módulo nenhum, então não há
    // ciclo possível. Mesmo critério já escrito em coletas.module.ts e na
    // entrada de DocumentosModule em pagamentos.module.ts.
    private readonly mensagensSistema: MensagensSistemaService,
    // SEM forwardRef pela mesma razão, conferida e não assumida:
    // NotificacoesModule também não tem array `imports`. O acesso dele ao
    // Prisma vem de PrismaModule, que é `@Global`.
    private readonly notificacoes: NotificacoesService,
  ) {}

  // ============================================================
  // PROVEDOR ATIVO (rota pública)
  // ============================================================

  /**
   * Quem está emitindo os documentos.
   *
   * Espelha `descreverProvedor` do pagamento, e é público pela mesma razão: a
   * advertência de que nada disto é documento fiscal válido não pode depender
   * de ter conta no sistema. Quem avalia o trabalho confere em um clique.
   */
  descreverProvedor() {
    return this.provedor.descrever();
  }

  // ============================================================
  // EMISSÃO — CHAMADA PELO PAGAMENTO
  // ============================================================

  /**
   * Emite NF-e e MTR de uma compra cujo pagamento acabou de entrar em custódia.
   *
   * NÃO LANÇA. NUNCA. Esta é a regra mais importante deste método, e ela é o
   * OPOSTO da regra da contrapartida financeira que está em
   * pagamentos.service.ts — lá a comissão e o card de transporte vêm ANTES da
   * aprovação justamente para que um erro derrube a requisição e nada fique
   * aprovado pela metade.
   *
   * A diferença é qual é o dano de cada lado:
   *
   *   - Contrapartida financeira: se ela falha e o pagamento é aprovado assim
   *     mesmo, sobra dinheiro retido sem transação do outro lado. O certo é
   *     derrubar tudo e deixar o comprador confirmar de novo.
   *   - Emissão documental: o comprador JÁ PAGOU. O valor já está em custódia.
   *     Derrubar a requisição aqui desfaria — ou pior, deixaria pela metade —
   *     um pagamento que deu certo, por causa de um órgão público fora do ar,
   *     de uma credencial que a plataforma nunca teve ou de um dado fiscal que
   *     falta no cadastro. Nenhuma dessas três coisas é culpa de quem pagou, e
   *     nenhuma delas se resolve cobrando de novo.
   *
   * Então tudo aqui é envolvido em try/catch: o que falha vira uma linha de
   * documento em `falhou`, com o motivo gravado e a lista do que está faltando,
   * e as duas pontas são avisadas. O botão de reemitir existe para esse caso.
   */
  async emitirPorPagamento(pagamento: any): Promise<void> {
    try {
      const coleta = await this.carregarColetaCompleta(pagamento?.coletaId);

      if (!coleta) {
        // Sem coleta não há o que documentar, e reclamar disso aqui derrubaria
        // o pagamento por um problema que não é dele.
        return;
      }

      const contexto = await this.montarContexto(coleta, pagamento);

      for (const tipo of TIPOS_DOCUMENTO) {
        // Um try por tipo, dentro de `emitirTipo`: NF-e indisponível não pode
        // impedir o MTR de sair, e vice-versa. São dois órgãos diferentes, com
        // dois motivos diferentes para não responder.
        await this.emitirTipo(contexto, tipo, 1);
      }

      await this.anunciarDocumentosNaConversa(coleta.id);
    } catch (erro) {
      // Rede de segurança do método inteiro. Se algo estourou antes mesmo de
      // existir linha de documento (a leitura da coleta, o cálculo), não há o
      // que gravar — mas também não há o que derrubar: o pagamento continua de
      // pé, e a compra aparece sem documento, que é um estado visível na tela.
      await this.avisarFalhaGeral(pagamento, erro);
    }
  }

  // ============================================================
  // CONSULTA
  // ============================================================

  /**
   * Os documentos de uma compra.
   *
   * A checagem de quem pode ver é EXATAMENTE a de `getTransacao`
   * (compras.service.ts): comprador, gerador ou transportadora daquela coleta.
   * É a mesma pergunta — "você participa desta compra?" — e responder diferente
   * em dois lugares é como nasce o vazamento que ninguém encontra depois.
   *
   * O campo `conteudo` fica FORA da listagem: um XML de NF-e com vários itens
   * passa dos 64 KB, e a lista mostra situação, número e pendências. Quem quer
   * o documento inteiro pede `obterConteudo`.
   */
  async listarPorColeta(coletaId: number, usuarioId: number) {
    await this.exigirParticipante(coletaId, usuarioId);

    const documentos = await this.prisma.documento.findMany({
      where: { coletaId },
      orderBy: { id: 'desc' },
      select: {
        id: true,
        coletaId: true,
        pagamentoId: true,
        tipo: true,
        situacao: true,
        ambiente: true,
        provedor: true,
        simulado: true,
        aviso: true,
        numero: true,
        serie: true,
        chaveAcesso: true,
        codigoBarras: true,
        protocolo: true,
        contentType: true,
        valorTotal: true,
        pendencias: true,
        motivoRecusa: true,
        tentativa: true,
        emitidoEm: true,
        criadoEm: true,
      },
    });

    return (documentos ?? []).map((d: any) => this.apresentar(d));
  }

  /**
   * O documento em si — o XML da NF-e ou o JSON do manifesto.
   *
   * Mesma checagem de participante, agora chegando à coleta pelo documento. A
   * resposta carrega `simulado` e `aviso` de novo, e não só na listagem: este é
   * o conteúdo que alguém pode salvar em arquivo e mandar adiante, e é
   * justamente aí que a advertência precisa ir junto.
   */
  async obterConteudo(documentoId: number, usuarioId: number) {
    const documento = await this.prisma.documento.findUnique({
      where: { id: documentoId },
      include: {
        coleta: {
          select: {
            id: true,
            compradorId: true,
            geradorId: true,
            transportadoraId: true,
          },
        },
      },
    });

    if (!documento) {
      throw new NotFoundException('Documento não encontrado');
    }

    this.conferirParticipante(documento.coleta, usuarioId);

    if (!documento.conteudo) {
      throw new NotFoundException(
        `Este ${ROTULO[documento.tipo as TipoDocumento] ?? 'documento'} não tem conteúdo: a emissão não chegou a produzir arquivo.`,
      );
    }

    return {
      id: documento.id,
      coletaId: documento.coletaId,
      tipo: documento.tipo,
      situacao: documento.situacao,
      contentType: documento.contentType ?? 'text/plain; charset=utf-8',
      nomeArquivo: this.nomeArquivo(documento),
      simulado: documento.simulado,
      aviso: documento.aviso,
      conteudo: documento.conteudo,
    };
  }

  /**
   * O mesmo documento, impresso.
   *
   * GERADO AGORA E NAO GUARDADO. O PDF nasce do XML (ou do JSON do MTR) no
   * momento deste pedido, vai para o navegador e morre. Decidido com o autor
   * em 20/09/2026, depois de medir: o documento legal e o XML, que ja esta no
   * banco, e o DANFE e representacao — guardar o PDF seria guardar um derivado
   * do que ja se guarda. Ver o cabecalho de `pdf/gerar-pdf.ts` e a issue #3.
   *
   * A autorizacao e a MESMA de `obterConteudo`: participante da coleta. Nao
   * reescrita aqui — reusada, porque duas checagens de acesso para o mesmo
   * documento sao duas chances de divergir.
   */
  async obterPdf(documentoId: number, usuarioId: number) {
    const documento = await this.obterConteudo(documentoId, usuarioId);

    const arquivo =
      documento.tipo === 'nfe'
        ? await gerarPdfDanfe(documento.conteudo)
        : await gerarPdfMtr(documento.conteudo, await this.codigoBarrasDe(documentoId));

    return {
      arquivo,
      // O impresso tem nome proprio, nao a extensao trocada: o DANFE e um
      // documento diferente do XML, e `<chave>-danfe.pdf` ao lado de
      // `<chave>-nfe.xml` diz isso sem que ninguem precise abrir os dois.
      nomeArquivo: documento.nomeArquivo
        .replace(/-nfe\.xml$/i, '-danfe.pdf')
        .replace(/\.(xml|json)$/i, '.pdf'),
      simulado: documento.simulado,
    };
  }

  /** Só o código de barras, para o impresso do MTR. */
  private async codigoBarrasDe(documentoId: number): Promise<string | null> {
    const d = await this.prisma.documento.findUnique({
      where: { id: documentoId },
      select: { codigoBarras: true },
    });
    return d?.codigoBarras ?? null;
  }

  // ============================================================
  // REEMISSÃO
  // ============================================================

  /**
   * Tenta de novo o que falhou.
   *
   * Só comprador ou vendedor: a transportadora vê os documentos (ela precisa do
   * MTR no veículo) mas não manda emitir nada em nome de ninguém.
   *
   * Só reemite o que está em `falhou` ou `rejeitado`. Documento emitido não se
   * reemite: numeração fiscal não se repete, e o caminho de um documento
   * emitido errado é o cancelamento junto ao órgão, que é outro ato e não
   * existe neste módulo.
   */
  async reemitir(coletaId: number, usuarioId: number) {
    const coleta = await this.carregarColetaCompleta(coletaId);

    if (!coleta) {
      throw new NotFoundException('Coleta não encontrada');
    }

    if (coleta.compradorId !== usuarioId && coleta.geradorId !== usuarioId) {
      throw new ForbiddenException(
        'Só o comprador ou o vendedor desta compra podem mandar emitir os documentos de novo.',
      );
    }

    const falhados = await this.prisma.documento.findMany({
      where: { coletaId, situacao: { in: SITUACOES_REEMITIVEIS as any } },
      orderBy: { id: 'desc' },
    });

    if (!falhados?.length) {
      throw new BadRequestException(
        'Não há documento com falha nesta compra. Só um documento que falhou ou foi rejeitado pode ser emitido de novo.',
      );
    }

    // A emissão nasce do pagamento, e a modalidade que vale é a CONGELADA nele
    // (ver `montarContexto`). Reemitir sem pagamento confirmado seria emitir
    // documento de uma venda que ninguém pagou.
    const pagamento = await this.prisma.pagamento.findFirst({
      where: { coletaId, situacao: { in: ['em_custodia', 'liberado'] as any } },
      orderBy: { id: 'desc' },
    });

    if (!pagamento) {
      throw new BadRequestException(
        'Esta compra não tem pagamento confirmado. Os documentos são emitidos quando o valor entra em custódia.',
      );
    }

    const contexto = await this.montarContexto(coleta, pagamento);

    // Um por tipo: se a NF-e falhou duas vezes e o MTR só uma, cada linha
    // carrega a própria contagem de tentativas.
    const maisRecentePorTipo = new Map<string, any>();
    for (const documento of falhados) {
      if (!maisRecentePorTipo.has(documento.tipo)) {
        maisRecentePorTipo.set(documento.tipo, documento);
      }
    }

    for (const [tipo, anterior] of maisRecentePorTipo) {
      // O anterior é fechado como `cancelado` antes de a nova tentativa nascer.
      //
      // Hoje `falhou` e `rejeitado` já estão fora da coluna gerada
      // `documento_vivo` (ela só vale para `pendente` e `emitido`), então o
      // índice não estaria bloqueando de qualquer forma. Cancelar não é só
      // liberar o índice: é dizer o que aconteceu com aquela tentativa. Sem
      // isso, a tela mostraria duas falhas para o mesmo documento e ninguém
      // saberia qual delas ainda vale.
      await this.prisma.documento.update({
        where: { id: anterior.id },
        data: { situacao: 'cancelado' as any },
      });

      await this.registrarEvento(
        anterior.id,
        anterior.situacao,
        'cancelado',
        coleta.compradorId === usuarioId ? 'comprador' : 'vendedor',
        usuarioId,
        'Tentativa encerrada para dar lugar a uma reemissão.',
      );

      await this.emitirTipo(
        contexto,
        tipo as TipoDocumento,
        Number(anterior.tentativa ?? 1) + 1,
      );
    }

    // A REEMISSAO TAMBEM ANUNCIA, e este ponto e facil de esquecer.
    //
    // `reemitir` NAO passa por `emitirPorPagamento`: chama `emitirTipo`
    // direto. Sem esta linha, o caso mais provavel de todos ficaria mudo na
    // conversa — a SEFAZ fora do ar na hora do pagamento, o documento saindo
    // meia hora depois pelo botao do card, e o chat nunca contando que a nota
    // existe. Justamente quando alguem estava esperando por ela.
    //
    // Nao ha risco de linha repetida: `registrar` e idempotente por
    // (coleta, evento), entao uma reemissao de uma compra que ja anunciou nao
    // anuncia de novo.
    await this.anunciarDocumentosNaConversa(coletaId);

    return this.listarPorColeta(coletaId, usuarioId);
  }

  // ============================================================
  // INTERNO — EMISSÃO DE UM TIPO
  // ============================================================

  /**
   * Cria a linha, chama o provedor e grava o desfecho.
   *
   * A linha nasce em `pendente` ANTES da chamada, e não depois, porque é ela
   * que ocupa o índice `uk_documento_vivo`: se o registro só existisse depois
   * da resposta, duas confirmações de pagamento chegando juntas passariam as
   * duas e emitiriam o mesmo documento duas vezes. Criar antes também deixa
   * rastro de uma emissão que travou no meio — sem isso, uma chamada que nunca
   * voltou não deixaria vestígio nenhum.
   */
  private async emitirTipo(
    contexto: ContextoEmissao,
    tipo: TipoDocumento,
    tentativa: number,
  ): Promise<void> {
    // Cada tipo leva a sua cópia da lista: `montarXmlNfe` e `montarManifesto`
    // escrevem pendências nela, e o que falta para o MTR não é o que falta
    // para a NF-e.
    const pendencias = [...contexto.pendencias];

    let documento: any;

    try {
      documento = await this.reservarNumeroECriar(
        contexto,
        tipo,
        tentativa,
        pendencias,
      );
    } catch (erro) {
      if (ehDocumentoJaExistente(erro)) {
        // IDEMPOTÊNCIA. Não é erro: é a segunda chegada da mesma confirmação de
        // pagamento (retentativa do provedor, reenvio da tela, dois cliques)
        // encontrando o documento que a primeira já criou. `criarCardTransporte`
        // em compras.service.ts é idempotente pelo mesmo motivo. Emitir de novo
        // seria duplicar a NF-e da mesma venda.
        return;
      }

      // Qualquer outra falha de gravação vira aviso, não exceção: quem chama é
      // a confirmação de um pagamento que já aconteceu.
      await this.avisarFalhaGeral(contexto.pagamento, erro, tipo);
      return;
    }

    await this.registrarEvento(
      documento.id,
      null,
      'pendente',
      'sistema',
      null,
      `Emissão de ${ROTULO[tipo]} iniciada pelo provedor ${this.provedor.nome}.`,
    );

    const entrada = this.montarEntrada(contexto, tipo, documento, pendencias);

    let saida: SaidaEmissao;

    try {
      saida = await this.provedor.emitir(entrada);
    } catch (erro) {
      // O contrato da porta diz que `emitir` não lança por indisponibilidade
      // nem por recusa — só por defeito de programação. Mesmo assim o erro é
      // capturado: um defeito no adaptador não pode escapar por cima de um
      // pagamento já confirmado.
      saida = {
        resultado: 'indisponivel',
        motivo: `O emissor não respondeu: ${mensagemDe(erro)}`,
        faltando: ['Falha interna do adaptador de emissão.'],
      };
    }

    const situacao: SituacaoDocumento =
      saida?.resultado === 'emitido'
        ? 'emitido'
        : saida?.resultado === 'rejeitado'
          ? 'rejeitado'
          : // `indisponivel` vira `falhou`: não houve pergunta a órgão nenhum.
            'falhou';

    // As pendências finais são as da entrada DEPOIS da chamada: os montadores
    // de NF-e e de MTR escrevem nesta mesma lista enquanto montam (está no
    // contrato de `EntradaEmissao.pendencias`), e é a lista completa que a tela
    // mostra.
    const pendenciasFinais = pendenciasUnicas([
      ...(entrada.pendencias ?? []),
      ...(saida?.faltando ?? []),
    ]);

    const motivo = [saida?.motivo, (saida?.faltando ?? []).join(' | ')]
      .filter(Boolean)
      .join(' — ');

    const atualizado = await this.prisma.documento.update({
      where: { id: documento.id },
      data: {
        situacao: situacao as any,
        numero: saida?.numero ?? documento.numero,
        serie: saida?.serie ?? documento.serie,
        chaveAcesso: saida?.chaveAcesso ?? null,
        codigoBarras: saida?.codigoBarras ?? null,
        protocolo: saida?.protocolo ?? null,
        conteudo: saida?.conteudo ?? null,
        contentType: saida?.contentType ?? null,
        pendencias: pendenciasFinais as any,
        motivoRecusa: motivo ? motivo.slice(0, 255) : null,
        emitidoEm:
          situacao === 'emitido' ? (saida?.emitidoEm ?? new Date()) : null,
      },
    });

    await this.registrarEvento(
      documento.id,
      'pendente',
      situacao,
      // Enquanto o provedor é simulado, quem respondeu foi ele — nenhum órgão
      // foi consultado, e a trilha precisa dizer isso sozinha daqui a um ano.
      this.provedor.simulado ? 'provedor' : 'orgao',
      null,
      motivo || `Emissão de ${ROTULO[tipo]} concluída como ${situacao}.`,
    );

    await this.avisarDesfecho(contexto, atualizado ?? documento, tipo, situacao, motivo);
  }

  /**
   * Reserva o número da série e cria a linha, numa transação só.
   *
   * NUMERAÇÃO DE NF-e NÃO ADMITE BURACO NEM DUPLICIDADE: a SEFAZ cobra a
   * sequência do emitente, número pulado precisa ser justificado por
   * inutilização e número repetido é rejeição por duplicidade. Esta
   * implementação lê o maior número já gravado na própria tabela `documento`
   * para aquele tipo e série e soma um, dentro da mesma transação do `create`.
   *
   * ISSO É SUFICIENTE PARA O PROVEDOR SIMULADO E NÃO É SUFICIENTE PARA EMISSÃO
   * REAL. Duas razões:
   *
   *   1. Ler o máximo e escrever em seguida não segura duas transações
   *      simultâneas sem um lock explícito sobre a faixa lida (uma linha de
   *      contador travada com SELECT ... FOR UPDATE). Aqui a colisão é
   *      inofensiva, porque a numeração de um documento simulado não vale
   *      nada; lá seriam duas notas com o mesmo nNF.
   *   2. A numeração real é por CNPJ EMITENTE, e este serviço numera por
   *      tabela. Com emitentes diferentes — que é o caso, porque quem emite é
   *      o vendedor —, cada um precisaria da própria sequência.
   *
   * Antes de qualquer emissão de verdade isto vira uma tabela de contador com
   * lock, chaveada por (emitente, modelo, série).
   *
   * Detalhe que morde: `numero` é VARCHAR no banco, porque o número que um
   * órgão devolve nem sempre é um inteiro. Ordenar por ele em SQL daria ordem
   * lexicográfica, e '9' viria depois de '10'. Por isso o máximo é calculado
   * aqui, como número.
   *
   * Consequência disso no MTR, que é esperada e está tudo bem: o manifesto
   * volta do provedor com um código do órgão no lugar do número reservado, e
   * um código não numérico não entra na conta do máximo — a sequência do MTR
   * recomeça do 1 a cada emissão. Não há o que consertar: o MTR-MG não exige
   * sequência de emitente, e quem identifica o manifesto é o código de barras.
   * A sequência que precisa ser íntegra é a da NF-e, e essa continua numérica
   * porque o emissor devolve o mesmo número que recebeu.
   */
  private async reservarNumeroECriar(
    contexto: ContextoEmissao,
    tipo: TipoDocumento,
    tentativa: number,
    pendencias: string[],
  ) {
    return this.prisma.$transaction(async (tx: any) => {
      const usados = await tx.documento.findMany({
        where: { tipo: tipo as any, serie: String(SERIE_PADRAO) },
        select: { numero: true },
      });

      const maior = (usados ?? []).reduce(
        (maximo: number, linha: any) =>
          Math.max(maximo, Number(linha?.numero) || 0),
        0,
      );

      return tx.documento.create({
        data: {
          coletaId: contexto.coleta.id,
          pagamentoId: contexto.pagamento?.id ?? null,
          transacaoId: contexto.transacaoId,
          tipo: tipo as any,
          situacao: 'pendente' as any,
          // Ambiente, provedor, marca de simulação e aviso saem do adaptador
          // ligado, e não de constante daqui: no dia do emissor real a faixa de
          // advertência some da tela sozinha.
          ambiente: this.provedor.ambiente as any,
          provedor: this.provedor.nome,
          simulado: this.provedor.simulado,
          aviso: this.provedor.aviso,
          numero: String(maior + 1),
          serie: String(SERIE_PADRAO),
          valorTotal: paraReais(contexto.valorTotalFiscalCentavos),
          pendencias: pendenciasUnicas(pendencias) as any,
          tentativa,
        },
      });
    });
  }

  // ============================================================
  // INTERNO — MONTAGEM DA ENTRADA
  // ============================================================

  private async carregarColetaCompleta(coletaId: number) {
    if (!coletaId) return null;

    return this.prisma.coleta.findUnique({
      where: { id: coletaId },
      // Nota e manifesto não levam foto: a prova de recebimento e as fotos do
      // anúncio (base64 de até 2 MB cada) ficam no banco.
      omit: { fotos: true },
      include: {
        materiais: { omit: { fotos: true } },
        gerador: { include: { empresa: true } },
        comprador: { include: { empresa: true } },
        transportadora: { include: { empresa: true } },
      },
    });
  }

  /**
   * Apura tudo que os dois documentos têm em comum.
   *
   * A MODALIDADE VEM DO PAGAMENTO, NUNCA DA COLETA.
   *
   * É a mesma razão registrada em `contrapartidaDaCustodia`
   * (pagamentos.service.ts): a modalidade da coleta ainda pode mudar depois da
   * cobrança, e a que ficou congelada na linha do pagamento é a que o comprador
   * efetivamente pagou. Aqui isso pesa ainda mais, porque a modalidade decide
   * três coisas do documento ao mesmo tempo — se há frete na nota, qual é o
   * `modFrete` e quem é o transportador do MTR. Olhar a coleta faria o
   * documento declarar um transporte que ninguém contratou, e documento fiscal
   * que discorda do dinheiro é exatamente o que uma fiscalização procura.
   */
  private async montarContexto(
    coleta: any,
    pagamento: any,
  ): Promise<ContextoEmissao> {
    const pendencias: string[] = [];

    const tipoLogistica = (pagamento?.tipoLogistica ??
      coleta.tipoLogistica) as TipoLogisticaFinanceiro;

    if (!pagamento?.tipoLogistica) {
      acrescentarPendencia(
        pendencias,
        'A modalidade de transporte não estava congelada no pagamento; foi usada a da coleta, que pode ter mudado depois da cobrança.',
      );
    }

    const fechamento = calcularFechamento(
      coleta.precoFinal,
      coleta.precoFrete,
      tipoLogistica,
    );

    // O EMITENTE DA NF-e É O VENDEDOR, NÃO A PLATAFORMA.
    //
    // A venda é dele: o resíduo é do gerador, o preço é dele, e o Rota Verde
    // apenas intermedeia o encontro das duas pontas e a custódia do dinheiro.
    // Quem vende mercadoria emite a nota da mercadoria; a plataforma, se um dia
    // emitir alguma coisa, emite nota de SERVIÇO (NFS-e, municipal) da comissão
    // que cobra — outro documento, de outro órgão, com outra regra.
    //
    // Se um dia o modelo mudar e a plataforma passar a COMPRAR o resíduo para
    // revender, muda tudo isto junto: passam a existir duas operações e duas
    // notas, o emitente de uma delas vira a plataforma e o CFOP deixa de ser o
    // da venda do produtor para virar o da revenda. Não é ajuste de campo: é
    // outro desenho.
    const emitente = this.montarParticipante(
      'emitente',
      coleta.gerador,
      pendencias,
    );
    const destinatario = this.montarParticipante(
      'destinatario',
      coleta.comprador,
      pendencias,
    );

    const transportador = this.montarTransportador(
      coleta,
      tipoLogistica,
      emitente,
      pendencias,
    );

    const itens = this.montarItens(
      coleta,
      emitente,
      destinatario,
      fechamento,
      pendencias,
    );

    // Toda linha sai com esta pendência, sem exceção. O CFOP e os CST deste
    // módulo foram lidos na legislação por programador e nunca passaram por
    // contador — está escrito no cabeçalho de catalogo-residuos.ts e no de
    // montar-xml-nfe.ts, e precisa estar também na lista que a tela mostra.
    acrescentarPendencia(
      pendencias,
      'CFOP, CST e enquadramento tributário não foram validados por contador: a classificação fiscal deste documento é leitura de programador.',
    );

    if (pendencias.length > 0) {
      this.log.warn(
        `Coleta ${coleta.id}: documento montado com ${pendencias.length} pendência(s) de cadastro — ` +
          pendencias.join(' | '),
      );
    }

    // O TOTAL DO DOCUMENTO NÃO É O TOTAL QUE O COMPRADOR PAGOU.
    //
    // O comprador paga material + 1% de comissão + frete. A comissão é receita
    // de SERVIÇO da plataforma, cobrada do comprador, e não faz parte da venda
    // de mercadoria que o vendedor está documentando: pô-la na NF-e do vendedor
    // faria ele declarar como preço da mercadoria um dinheiro que nunca foi
    // dele. Por isso o total fiscal é material + frete, que é também a conta
    // que `montarXmlNfe` faz sozinha (vNF = vProd + vFrete). A diferença é
    // explicada em `observacoes`, que vai para as informações complementares,
    // para ninguém precisar adivinhar por que o documento e o extrato mostram
    // números diferentes.
    const valorTotalFiscalCentavos =
      fechamento.valorMaterial + fechamento.freteCobrado;

    // A transação é o registro de comissão e nasce no fechamento; o documento
    // pode nascer antes dela. Por isso `transacaoId` é guardado solto, sem
    // relação declarada, e a ausência dele aqui não é problema nenhum.
    const transacao = await this.prisma.transacao
      .findFirst({ where: { coletaId: coleta.id }, select: { id: true } })
      .catch(() => null);

    return {
      coleta,
      pagamento,
      transacaoId: transacao?.id ?? null,
      fechamento,
      emitente,
      destinatario,
      transportador,
      itens,
      modalidadeFrete: this.modalidadeFreteDe(tipoLogistica),
      referencia: `RV-COLETA-${coleta.id}`,
      observacoes: this.montarObservacoes(coleta, fechamento, tipoLogistica),
      valorTotalFiscalCentavos,
      pendencias,
    };
  }

  private montarEntrada(
    contexto: ContextoEmissao,
    tipo: TipoDocumento,
    documento: any,
    pendencias: string[],
  ): EntradaEmissao {
    return {
      referencia: contexto.referencia,
      tipo,
      emitente: contexto.emitente,
      destinatario: contexto.destinatario,
      transportador: contexto.transportador,
      itens: contexto.itens,
      valorProdutosCentavos: contexto.fechamento.valorMaterial,
      valorFreteCentavos: contexto.fechamento.freteCobrado,
      valorTotalCentavos: contexto.valorTotalFiscalCentavos,
      modalidadeFrete: contexto.modalidadeFrete,
      numero: Number(documento.numero) || 0,
      serie: Number(documento.serie) || SERIE_PADRAO,
      emitidoEm: new Date(),
      pendencias,
      observacoes: contexto.observacoes,
    };
  }

  /**
   * A tag `modFrete` da NF-e, derivada da modalidade que o comprador pagou.
   *
   * O mapa é o mesmo que `montar-mtr.ts` lê de volta para descobrir a
   * modalidade ('9' retirada, '0' entrega pelo gerador, '2' terceirizada), e os
   * dois PRECISAM continuar iguais: é por esse campo que o manifesto descobre
   * quem é o transportador.
   *
   * O ponto discutível é a retirada. Ao pé da letra do layout, o comprador indo
   * buscar com veículo próprio seria '4' (transporte próprio por conta do
   * destinatário) ou, na leitura antiga, '1' (FOB). Só que a porta deste módulo
   * admite apenas '0', '1', '2' e '9', e '1' não é reconhecido por
   * `montar-mtr.ts`: cairia em "indefinida" e o manifesto passaria a exigir uma
   * transportadora que não existe nessa modalidade. Entre declarar '1' e
   * quebrar o MTR, ou declarar '9' — sem ocorrência de transporte, que é o que
   * a NOTA enxerga, já que frete nenhum foi cobrado — e manter os dois
   * documentos coerentes, ficou '9'. Fica registrado que é escolha, não leitura
   * óbvia do manual, e que é mais um item para o contador revisar.
   */
  private modalidadeFreteDe(
    tipoLogistica: TipoLogisticaFinanceiro,
  ): '0' | '1' | '2' | '9' {
    if (tipoLogistica === 'entrega_gerador') return '0';
    if (tipoLogistica === 'terceirizada') return '2';
    return '9';
  }

  /**
   * Quem transporta, por modalidade.
   *
   * - retirada: ninguém, do ponto de vista da nota. O comprador vem buscar, e o
   *   contrato da porta diz que o transportador é ausente nesse caso;
   *   `montar-mtr.ts` sabe reaproveitar o destinatário no manifesto.
   * - entrega_gerador: é o próprio vendedor, com os mesmos dados do emitente,
   *   só trocando o papel.
   * - terceirizada: é a transportadora da coleta. Ela pode ainda não ter aceito
   *   a viagem quando o pagamento entra em custódia — nesse caso não se inventa
   *   transportador: fica a pendência.
   */
  private montarTransportador(
    coleta: any,
    tipoLogistica: TipoLogisticaFinanceiro,
    emitente: ParticipanteFiscal,
    pendencias: string[],
  ): ParticipanteFiscal | null {
    if (tipoLogistica === 'retirada') {
      return null;
    }

    if (tipoLogistica === 'entrega_gerador') {
      return { ...emitente, papel: 'transportador' };
    }

    if (coleta.transportadora) {
      return this.montarParticipante(
        'transportador',
        coleta.transportadora,
        pendencias,
      );
    }

    acrescentarPendencia(
      pendencias,
      'Transportadora ainda não definida para esta compra: o documento sai sem transportador, e o MTR-MG exige um antes de qualquer emissão real.',
    );

    return null;
  }

  /**
   * Um `ParticipanteFiscal` a partir de um usuário (com a empresa dele, quando
   * existe).
   *
   * A empresa vem na frente do usuário de propósito: quem aparece na nota é a
   * pessoa jurídica, com razão social e CNPJ. O usuário só é usado quando não
   * há empresa nenhuma — e aí entra a maior pendência de todas, porque pessoa
   * física não emite NF-e de mercadoria sem inscrição de produtor rural.
   */
  private montarParticipante(
    papel: 'emitente' | 'destinatario' | 'transportador',
    usuario: any,
    pendencias: string[],
  ): ParticipanteFiscal {
    const comoTexto: Record<string, string> = {
      emitente: 'do vendedor (emitente)',
      destinatario: 'do comprador (destinatário)',
      transportador: 'do transportador',
    };
    const quem = comoTexto[papel];

    if (!usuario) {
      acrescentarPendencia(
        pendencias,
        `Cadastro ${quem} não encontrado: o documento sai sem esse participante.`,
      );
      return {
        papel,
        nome: '',
        cnpj: '',
        endereco: this.enderecoVazio(),
      };
    }

    const empresa = usuario.empresa ?? null;
    const cnpj = somenteDigitos(empresa?.cnpj ?? usuario.cnpj);
    const cpf = somenteDigitos(usuario.cpf);

    if (!cnpj) {
      acrescentarPendencia(
        pendencias,
        cpf
          ? `O cadastro ${quem} é pessoa física (CPF). Pessoa física não emite nem recebe NF-e de mercadoria sem inscrição estadual de produtor rural, e este documento não substitui essa exigência.`
          : `Não há CNPJ nem CPF no cadastro ${quem}.`,
      );
    }

    const inscricaoEstadual = empresa?.inscricaoEstadual ?? null;
    if (!inscricaoEstadual) {
      acrescentarPendencia(
        pendencias,
        `Inscrição estadual ${quem} não cadastrada (nem o literal "ISENTO"): a NF-e exige o campo, e nenhuma tela do sistema o preenche hoje.`,
      );
    }

    const crt = (empresa?.crt ?? null) as '1' | '2' | '3' | null;
    if (papel === 'emitente' && !crt) {
      acrescentarPendencia(
        pendencias,
        'Código de Regime Tributário (CRT) do vendedor não cadastrado: sem ele não se sabe se a nota sai com CST ou com o CSOSN do Simples Nacional.',
      );
    }

    // O MTR-MG rejeita com erro 905 sem nome E cargo do responsável do gerador,
    // e não existe campo para isso em lugar nenhum do cadastro. O nome do
    // titular da conta até existe, mas "responsável pela unidade geradora" é um
    // papel declarado, não um palpite a partir de quem criou o login — e cargo
    // não existe mesmo. Os dois ficam nulos, com pendência.
    if (papel === 'emitente') {
      acrescentarPendencia(
        pendencias,
        'Responsável pela unidade geradora (nome e cargo) não cadastrado: o MTR-MG rejeita o manifesto sem os dois campos (erro 905).',
      );
    }

    // Código da unidade no MTR-MG: só existe para quem já está cadastrado na
    // FEAM. Ninguém aqui está.
    acrescentarPendencia(
      pendencias,
      `Unidade cadastrada no MTR-MG ${quem} não informada: o manifesto exige que gerador, transportador e destinador já estejam cadastrados na FEAM.`,
    );

    const endereco = this.montarEndereco(usuario, empresa, quem, pendencias);

    return {
      papel,
      nome: String(empresa?.razaoSocial ?? usuario.nomeCompleto ?? '').trim(),
      cnpj,
      cpf: cnpj ? null : cpf || null,
      inscricaoEstadual,
      crt,
      endereco,
      telefone: empresa?.telefone ?? usuario.telefone ?? null,
      email: empresa?.email ?? usuario.email ?? null,
      responsavelNome: null,
      responsavelCargo: null,
      unidadeMtr: null,
    };
  }

  private enderecoVazio(): EnderecoFiscal {
    return {
      logradouro: '',
      numero: '',
      complemento: null,
      bairro: '',
      municipio: '',
      codigoIbge: '',
      uf: '',
      cep: '',
    };
  }

  private montarEndereco(
    usuario: any,
    empresa: any,
    quem: string,
    pendencias: string[],
  ): EnderecoFiscal {
    const bruto = String(empresa?.endereco ?? usuario?.endereco ?? '').trim();
    const numeroColuna = String(empresa?.numero ?? usuario?.numero ?? '').trim();
    const municipio = String(empresa?.cidade ?? usuario?.cidade ?? '').trim();
    const uf = String(empresa?.estado ?? usuario?.estado ?? '')
      .trim()
      .toUpperCase();
    const cep = somenteDigitos(empresa?.cep ?? usuario?.cep);
    const codigoIbge = String(empresa?.codigoIbge ?? '').trim();

    const partes = separarLogradouro(bruto, numeroColuna, municipio, uf);

    if (!bruto) {
      acrescentarPendencia(pendencias, `Endereço ${quem} não cadastrado.`);
    } else if (!partes.logradouro || !partes.numero || !partes.bairro) {
      // O que faltou fica vazio, nunca preenchido a palpite.
      const faltando = [
        !partes.logradouro ? 'logradouro' : null,
        !partes.numero ? 'número' : null,
        !partes.bairro ? 'bairro' : null,
      ]
        .filter(Boolean)
        .join(', ');

      acrescentarPendencia(
        pendencias,
        `Endereço ${quem} não pôde ser separado (${faltando}): o sistema guarda o endereço como texto único e a NF-e exige campos separados. Texto cadastrado: "${resumir(bruto, 80)}".`,
      );
    }

    if (!municipio) {
      acrescentarPendencia(pendencias, `Município ${quem} não cadastrado.`);
    }

    if (!uf) {
      acrescentarPendencia(pendencias, `UF ${quem} não cadastrada.`);
    }

    if (!codigoIbge) {
      acrescentarPendencia(
        pendencias,
        `Código IBGE do município ${quem} não cadastrado: a tag cMun da NF-e não aceita o nome da cidade.`,
      );
    }

    if (!cep) {
      acrescentarPendencia(pendencias, `CEP ${quem} não cadastrado.`);
    }

    return {
      logradouro: partes.logradouro,
      numero: partes.numero,
      complemento: usuario?.complemento ?? null,
      bairro: partes.bairro,
      municipio,
      codigoIbge,
      uf,
      cep,
    };
  }

  /**
   * Os itens do documento, com as duas classificações e o dinheiro rateado.
   *
   * O RATEIO EXISTE PORQUE O PREÇO DA LINHA E O PREÇO DA VENDA NÃO SÃO A MESMA
   * COISA. O card guarda `precoPorKg` por material, que é indicativo; o que
   * vale é `coleta.precoFinal`, o valor fechado entre as duas partes e
   * efetivamente cobrado. A NF-e não aceita essa diferença: a SEFAZ soma as
   * linhas e compara com o total. Então o valor da venda é distribuído entre os
   * itens, proporcionalmente ao peso de cada um no preço indicativo, e o último
   * item absorve a sobra do arredondamento — assim a soma das linhas bate com o
   * total no centavo, sempre.
   */
  private montarItens(
    coleta: any,
    emitente: ParticipanteFiscal,
    destinatario: ParticipanteFiscal,
    fechamento: FechamentoFinanceiro,
    pendencias: string[],
  ): ItemFiscal[] {
    const coletaQuantidadeTexto = String(coleta?.quantidadeEstimada ?? '').trim();
    const materiais: any[] = Array.isArray(coleta.materiais)
      ? coleta.materiais
      : [];

    const ufOrigem = emitente.endereco.uf;
    const ufDestino = destinatario.endereco.uf;

    if (!ufOrigem || !ufDestino) {
      acrescentarPendencia(
        pendencias,
        'UF de origem ou de destino desconhecida: o CFOP foi decidido como operação interestadual, que é o caminho que NÃO concede benefício fiscal.',
      );
    }

    const aproveitarClassificacao = (classificacao: any) => {
      classificacao.pendencias.forEach((p: string) =>
        acrescentarPendencia(pendencias, p),
      );
      if (classificacao.perigoso && classificacao.alertaPerigoso) {
        acrescentarPendencia(pendencias, classificacao.alertaPerigoso);
      }
      return classificacao;
    };

    if (!materiais.length) {
      acrescentarPendencia(
        pendencias,
        'Esta compra não tem material cadastrado: o documento saiu com um único item genérico, sem peso.',
      );

      const classificacao = aproveitarClassificacao(
        classificar('outro', ufOrigem, ufDestino),
      );

      return [
        {
          descricao: 'Resíduo não especificado (compra sem material cadastrado)',
          categoria: 'outro',
          ncm: classificacao.ncm,
          cfop: classificacao.cfop,
          unidadeComercial: classificacao.unidadeComercial,
          origem: classificacao.origem,
          codigoResiduoIbama: classificacao.codigoResiduoIbama,
          classeNbr: classificacao.classeNbr,
          estadoFisico: classificacao.estadoFisico,
          acondicionamento: classificacao.acondicionamento,
          tecnologia: classificacao.tecnologia,
          unidadeMtr: classificacao.unidadeMtr,
          quantidadeKg: 0,
          valorUnitarioCentavos: fechamento.valorMaterial,
          valorTotalCentavos: fechamento.valorMaterial,
        },
      ];
    }

    const pesos = materiais.map((material) => {
      const quantidade = Number(
        material.quantidadeRealKg ?? material.quantidadeEstimadaKg ?? 0,
      );
      const preco = paraCentavos(material.precoPorKg);
      const valida = Number.isFinite(quantidade) && quantidade > 0;
      return {
        quantidade: valida ? quantidade : 0,
        base: valida && preco > 0 ? quantidade * preco : 0,
      };
    });

    const somaBases = pesos.reduce((soma, p) => soma + p.base, 0);
    const somaQuantidades = pesos.reduce((soma, p) => soma + p.quantidade, 0);

    let somaQuantidadesFinal = somaQuantidades;

    if (somaQuantidades <= 0) {
      // ÚLTIMO RECURSO: a quantidade que o vendedor digitou no card.
      //
      // `Material.quantidadeEstimadaKg` é a coluna certa e quase nunca está
      // preenchida — o cadastro pede a quantidade como TEXTO LIVRE, em
      // `Coleta.quantidadeEstimada`, com coisas como "2", "1kg" ou
      // "Aprox. 50kg, 2 sacolas". Até 20/09/2026 esse texto era ignorado e o
      // documento saía com `qCom 0.0000`; o autor viu isso no XML de uma
      // emissão real.
      //
      // Um documento com massa aproximada, declarada como aproximada, é mais
      // útil que um documento com massa zero — que é um valor impossível, não
      // uma estimativa. A pendência continua, com texto diferente: o
      // MTR-MG exige massa real, e isto não é massa real.
      const doTexto = pesoAproximadoDoTexto(coletaQuantidadeTexto);

      if (doTexto > 0) {
        // Dividido igualmente: sem peso por material não há como repartir de
        // outro jeito, e concentrar tudo no primeiro seria pior — daria a um
        // item um peso que o vendedor nunca atribuiu a ele.
        const porMaterial = doTexto / materiais.length;
        for (const p of pesos) p.quantidade = porMaterial;
        somaQuantidadesFinal = doTexto;

        acrescentarPendencia(
          pendencias,
          `Peso APROXIMADO, lido do texto livre do anúncio ("${coletaQuantidadeTexto}"): ` +
            'nenhum material tem quantidade cadastrada em quilos. O MTR-MG exige massa real, ' +
            'e este valor não serve para a emissão oficial.',
        );
      } else {
        acrescentarPendencia(
          pendencias,
          'Nenhum material desta compra tem peso informado: o documento sai com quantidade zero, e o MTR-MG precisa da massa real.',
        );
      }
    }

    const total = fechamento.valorMaterial;
    let distribuido = 0;

    return materiais.map((material, indice) => {
      const { quantidade, base } = pesos[indice];
      const ultimo = indice === materiais.length - 1;

      let valorLinha: number;
      if (ultimo) {
        // O último fecha a conta: sobra de arredondamento não pode virar
        // divergência entre a soma das linhas e o total.
        valorLinha = total - distribuido;
      } else if (somaBases > 0) {
        valorLinha = Math.round((total * base) / somaBases);
      } else if (somaQuantidadesFinal > 0) {
        valorLinha = Math.round((total * quantidade) / somaQuantidadesFinal);
      } else {
        valorLinha = Math.round(total / materiais.length);
      }

      distribuido += valorLinha;

      const categoria = String(material.categoria ?? 'outro');
      const classificacao = aproveitarClassificacao(
        classificar(categoria, ufOrigem, ufDestino),
      );

      return {
        descricao: String(material.descricao ?? categoria),
        categoria,
        ncm: classificacao.ncm,
        cfop: classificacao.cfop,
        unidadeComercial: classificacao.unidadeComercial,
        origem: classificacao.origem,
        codigoResiduoIbama: classificacao.codigoResiduoIbama,
        classeNbr: classificacao.classeNbr,
        estadoFisico: classificacao.estadoFisico,
        acondicionamento: classificacao.acondicionamento,
        tecnologia: classificacao.tecnologia,
        unidadeMtr: classificacao.unidadeMtr,
        quantidadeKg: quantidade,
        valorUnitarioCentavos:
          quantidade > 0 ? Math.round(valorLinha / quantidade) : valorLinha,
        valorTotalCentavos: valorLinha,
      };
    });
  }

  /**
   * O texto que vai para as informações complementares.
   *
   * É aqui que a diferença entre o total do documento e o total pago fica
   * explicada, junto com quem recebe o frete. Quem abrir o XML daqui a um ano
   * precisa conseguir reconstruir a operação sem abrir o banco.
   *
   * Sai sem acento de propósito: este texto vai para dentro do XML, e o campo
   * infCpl é justamente onde caractere fora do padrão costuma derrubar leitor
   * de terceiro.
   */
  private montarObservacoes(
    coleta: any,
    fechamento: FechamentoFinanceiro,
    tipoLogistica: TipoLogisticaFinanceiro,
  ): string {
    const emReais = (centavos: number) =>
      paraReais(centavos).toFixed(2).replace('.', ',');

    const linhas: string[] = [
      `Operacao intermediada pela plataforma Rota Verde (coleta ${coleta.id}).`,
      `Modalidade de transporte: ${tipoLogistica}.`,
      `Comissao da plataforma de R$ ${emReais(fechamento.comissaoComprador)} cobrada do comprador NAO integra o valor deste documento.`,
    ];

    if (fechamento.freteCobrado > 0) {
      linhas.push(
        tipoLogistica === 'terceirizada'
          ? `Frete de R$ ${emReais(fechamento.freteCobrado)} pago pelo comprador e repassado a transportadora contratada.`
          : `Frete de R$ ${emReais(fechamento.freteCobrado)} pago pelo comprador ao proprio vendedor, que faz a entrega.`,
      );
    }

    if (coleta.observacoes) {
      linhas.push(resumir(String(coleta.observacoes), 200));
    }

    return linhas.join(' ');
  }

  // ============================================================
  // INTERNO — PERMISSÃO, TRILHA E AVISOS
  // ============================================================

  private async exigirParticipante(coletaId: number, usuarioId: number) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
      select: {
        id: true,
        compradorId: true,
        geradorId: true,
        transportadoraId: true,
      },
    });

    if (!coleta) {
      throw new NotFoundException('Coleta não encontrada');
    }

    this.conferirParticipante(coleta, usuarioId);

    return coleta;
  }

  /**
   * A mesma pergunta de `getTransacao`, escrita uma vez só.
   *
   * Comprador, gerador ou transportadora. A transportadora entra porque o MTR é
   * documento de porte obrigatório no veículo: negá-lo a quem dirige seria
   * negar o documento justamente a quem a norma manda portá-lo.
   */
  private conferirParticipante(coleta: any, usuarioId: number) {
    if (
      coleta.compradorId !== usuarioId &&
      coleta.geradorId !== usuarioId &&
      coleta.transportadoraId !== usuarioId
    ) {
      throw new ForbiddenException(
        'Você não participa desta compra e não pode ver os documentos dela.',
      );
    }
  }

  /**
   * Conta à conversa que a papelada saiu — e SÓ se ela saiu.
   *
   * POR QUE UMA CONSULTA, E NÃO UM CONTADOR NO LAÇO: `emitirTipo` devolve
   * `void` e tem saídas antecipadas, então um contador local exigiria mudar a
   * assinatura dela em troca de nada. A pergunta que importa — "existe
   * documento emitido nesta coleta?" — o banco responde direto, indexada por
   * `coletaId`, e responde a verdade mesmo quando só um dos dois tipos saiu.
   *
   * QUANDO NENHUM SAIU, A CONVERSA FICA CALADA DE PROPÓSITO. A falha já vira
   * notificação para as duas partes em `avisarDesfecho`, com o motivo e o que
   * fazer. Repetir isso no chat como se fosse marco da transação só diria ao
   * comprador, no meio da conversa com o vendedor, que a plataforma não
   * conseguiu emitir — sem que nenhum dos dois possa fazer algo a respeito.
   *
   * O try/catch é próprio, e não herdado de quem chama: esta função roda
   * DENTRO do `try` de `emitirPorPagamento`, cujo `catch` dispara
   * `avisarFalhaGeral`. Sem este catch, uma falha ao CONTAR documentos
   * avisaria as duas partes de que a emissão falhou quando ela deu certo.
   */
  private async anunciarDocumentosNaConversa(coletaId: number) {
    try {
      const emitidos = await this.prisma.documento.count({
        where: { coletaId, situacao: 'emitido' },
      });

      if (emitidos === 0) {
        return;
      }

      await this.mensagensSistema.registrar(
        coletaId,
        'documentos_emitidos',
        `Os documentos desta compra já estão disponíveis no card, em Minhas Compras. ${this.provedor.aviso}`.trim(),
        null,
      );
    } catch {
      // Engolido de propósito. Ver o bloco acima: o preço de deixar escapar
      // seria um aviso de falha para uma emissão que funcionou.
    }
  }

  private async registrarEvento(
    documentoId: number,
    de: SituacaoDocumento | null,
    para: SituacaoDocumento,
    ator: AtorDocumento,
    atorId?: number | null,
    detalhe?: string | null,
  ) {
    await this.prisma.documentoEvento.create({
      data: {
        documentoId,
        de,
        para: para as any,
        ator,
        atorId: atorId ?? null,
        // A trilha herda a marca do provedor: um dump antigo precisa dizer
        // sozinho que aquele documento não passou por órgão nenhum.
        simulado: this.provedor.simulado,
        detalhe: detalhe ? detalhe.slice(0, 255) : null,
      },
    });
  }

  /** Avisa as duas pontas do desfecho de um documento. */
  private async avisarDesfecho(
    contexto: ContextoEmissao,
    documento: any,
    tipo: TipoDocumento,
    situacao: SituacaoDocumento,
    motivo: string,
  ) {
    const coleta = contexto.coleta;
    const destinatarios = [coleta.compradorId, coleta.geradorId].filter(
      (id, indice, lista) => id && lista.indexOf(id) === indice,
    );

    const emitido = situacao === 'emitido';

    const titulo = emitido
      ? `${ROTULO[tipo]} disponível`
      : `${ROTULO[tipo]} não emitido`;

    // O aviso repete a advertência do provedor. A notificação é de onde a
    // pessoa sai correndo para usar o documento, e é justamente ali que ela
    // precisa ler que ele não vale.
    const mensagem = emitido
      ? `O ${ROTULO[tipo]} desta compra já está no card, em Minhas Compras. ${this.provedor.aviso}`
      : `O ${ROTULO[tipo]} desta compra não pôde ser emitido.${motivo ? ` Motivo: ${resumir(motivo, 160)}` : ''} O pagamento segue normalmente; você pode tentar emitir de novo pelo card da compra.`;

    for (const usuarioId of destinatarios) {
      await this.criarNotificacao(
        usuarioId,
        emitido ? 'documento_emitido' : 'documento_falhou',
        titulo,
        mensagem,
        { coletaId: coleta.id, documentoId: documento?.id ?? null, tipo },
      );
    }
  }

  /**
   * O que sobra quando nem linha de documento deu para criar.
   *
   * Também não lança: é chamada de dentro do catch que protege o pagamento. Se
   * até a notificação falhar, o erro morre aqui — porque a alternativa é
   * derrubar a confirmação de um pagamento que já aconteceu.
   */
  private async avisarFalhaGeral(
    pagamento: any,
    erro: unknown,
    tipo?: TipoDocumento,
  ) {
    try {
      const quais = tipo ? ROTULO[tipo] : 'NF-e e MTR';
      const destinatarios = [pagamento?.compradorId, pagamento?.vendedorId]
        .filter(Boolean)
        .filter((id, indice, lista) => lista.indexOf(id) === indice);

      for (const usuarioId of destinatarios) {
        await this.criarNotificacao(
          usuarioId,
          'documento_falhou',
          'Documentos não emitidos',
          `Não foi possível emitir ${quais} desta compra (${mensagemDe(erro)}). O pagamento não foi afetado; você pode tentar emitir de novo pelo card da compra.`,
          {
            coletaId: pagamento?.coletaId ?? null,
            pagamentoId: pagamento?.id ?? null,
          },
        );
      }
    } catch {
      // Silêncio proposital, e o único do módulo: falhar ao avisar que a
      // emissão falhou não pode, de jeito nenhum, derrubar o pagamento.
    }
  }

  /**
   * DELEGA para `NotificacoesService.criarSeQuiser` (issue #31).
   *
   * Este método era uma cópia literal do mesmo `prisma.notificacao.create`
   * que existia em compras, pagamentos e transporte. Agora ele é só a ponte,
   * e a assinatura ficou IGUAL de propósito: nenhuma das chamadas deste
   * arquivo mudou.
   *
   * Nota para o aviso de falha de emissão logo acima: ele já estava dentro de
   * um `try/catch` que engole tudo, e `criarSeQuiser` também não lança. As
   * duas proteções ficam — a de lá é a que garante que falhar ao avisar não
   * derrube o pagamento, e ela não deve depender de uma promessa feita em
   * outro arquivo.
   */
  private async criarNotificacao(
    usuarioId: number,
    tipo: string,
    titulo: string,
    mensagem: string,
    dados?: any,
  ) {
    await this.notificacoes.criarSeQuiser(
      usuarioId,
      tipo,
      titulo,
      mensagem,
      dados,
    );
  }

  /**
   * Nome que o navegador sugere ao salvar, no padrao de mercado.
   *
   * MUDOU EM 20/09/2026, a pedido do autor: antes era `nfe-simulada-<chave>`.
   * O nome dizia a verdade, mas nao era o que qualquer ERP, contador ou
   * download da SEFAZ produz. A convencao e a CHAVE DE ACESSO PRIMEIRO —
   * porque e por ela que o arquivo e procurado, ordenado e conferido — com o
   * tipo como sufixo.
   *
   * O aviso de simulacao NAO se perdeu, e mudou para onde e mais forte: a
   * marca d'agua atravessa a pagina do PDF, o quadro de dados adicionais
   * repete a frase inteira, o XML carrega `tpAmb=2` e o destinatario da nota
   * e literalmente "NF-E EMITIDA EM AMBIENTE DE HOMOLOGACAO - SEM VALOR
   * FISCAL". Nome de arquivo e a camada mais facil de renomear; nenhuma
   * dessas outras e.
   */
  private nomeArquivo(documento: any): string {
    return nomeDoArquivoDoDocumento(documento);
  }

  /**
   * A linha do documento como a tela precisa dela.
   *
   * `pendencias` sai sempre como lista, mesmo quando o banco devolve nulo: a
   * tela itera sobre ela, e um `null` no meio de um `.map` é o tipo de erro que
   * só aparece na primeira compra que não tiver pendência nenhuma.
   */
  private apresentar(d: any) {
    return {
      id: d.id,
      coletaId: d.coletaId,
      pagamentoId: d.pagamentoId ?? null,
      tipo: d.tipo,
      rotulo: ROTULO[d.tipo as TipoDocumento] ?? d.tipo,
      situacao: d.situacao,
      status: d.situacao,
      ambiente: d.ambiente,
      provedor: d.provedor,
      simulado: d.simulado,
      aviso: d.aviso,
      numero: d.numero ?? null,
      serie: d.serie ?? null,
      chaveAcesso: d.chaveAcesso ?? null,
      codigoBarras: d.codigoBarras ?? null,
      protocolo: d.protocolo ?? null,
      contentType: d.contentType ?? null,
      // Só há o que baixar quando a emissão produziu arquivo.
      temConteudo: Boolean(d.contentType),
      valorTotal:
        d.valorTotal === null || d.valorTotal === undefined
          ? null
          : paraReais(paraCentavos(d.valorTotal)),
      pendencias: Array.isArray(d.pendencias) ? d.pendencias : [],
      motivoRecusa: d.motivoRecusa ?? null,
      tentativa: d.tentativa ?? 1,
      emitidoEm: d.emitidoEm ?? null,
      criadoEm: d.criadoEm ?? null,
    };
  }
}
