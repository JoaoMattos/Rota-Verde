// ===================================================================
// DOCUMENTOS DA COMPRA — NF-e e MTR do card daquela compra
// ===================================================================
//
// Esta tela não afirma nada que o servidor não confirmou. `documentos.service.ts`
// já resolveu quem pode ver o quê e o que cada documento tem — aqui só se
// formata o que chegou.
//
// A FAIXA DE ADVERTÊNCIA é a peça mais importante deste arquivo, e por isso
// copia o tom de PagamentoModal.jsx à risca: o texto vem de `provedor.aviso`,
// nunca escrito nesta tela. Se um dia o emissor real entrar (certificado A1 da
// SEFAZ, credencial da FEAM), `provedor.simulado` vira `false` no servidor e a
// faixa some sozinha — sem precisar mexer neste arquivo. Reescrever o aviso
// aqui seria a mesma mentira que a faixa existe para impedir: um texto fixo
// continuaria dizendo "simulado" (ou pior, pararia de dizer) sem que ninguém
// tivesse verificado nada.
//
// `documentos` chega no formato que `DocumentosService.apresentar()` monta:
// cada item já tem `rotulo` ('NF-e' / 'MTR'), `situacao`, `pendencias` (nunca
// nulo) e `temConteudo` (só quando a emissão produziu arquivo). Nada aqui
// recalcula isso.
const NOME_TIPO = {
    nfe: 'Nota Fiscal Eletrônica (NF-e)',
    mtr: 'Manifesto de Transporte de Resíduos (MTR)',
};

// Cores por situação, no mesmo espírito de getStatusColor em MinhasCompras.jsx:
// uma paleta pequena e sempre a mesma para o mesmo significado.
const COR_SITUACAO = {
    pendente: 'bg-yellow-100 text-yellow-800 dark:bg-yellow-900 dark:text-yellow-300',
    emitido: 'bg-green-100 text-green-800 dark:bg-green-900 dark:text-green-300',
    rejeitado: 'bg-red-100 text-red-800 dark:bg-red-900 dark:text-red-300',
    falhou: 'bg-red-100 text-red-800 dark:bg-red-900 dark:text-red-300',
    cancelado: 'bg-gray-100 text-gray-600 dark:bg-gray-700 dark:text-gray-300',
};

const ROTULO_SITUACAO = {
    pendente: 'Emitindo…',
    emitido: 'Emitido',
    rejeitado: 'Rejeitado pelo órgão',
    falhou: 'Falha na emissão',
    cancelado: 'Cancelado',
};

// Chave de acesso da NF-e (44 posições) e código de barras do MTR (34
// posições) só ficam legíveis em blocos. Sem isso é uma sequência de 44
// dígitos corridos que ninguém confere a olho.
const formatarEmBlocos = (valor) => {
    const digitos = String(valor ?? '').replace(/\s+/g, '');
    if (!digitos) return '';
    return digitos.match(/.{1,4}/g).join(' ');
};

const formatarData = (valor) => {
    if (!valor) return '';
    const data = new Date(valor);
    if (isNaN(data.getTime())) return '';
    return data.toLocaleString('pt-BR');
};

// A extensão e o Content-Type que a tela oferece dependem só do tipo: NF-e
// sai como XML, MTR como JSON — é o que `DocumentosService.nomeArquivo`
// também assume do lado do servidor.
const extensaoDoTipo = (tipo) => (tipo === 'nfe' ? 'xml' : 'json');

const DocumentosDaCompra = ({ coletaId, documentos, provedor, carregando, erro, onReemitir, reemitindo }) => {
    // Estado local só do download: qual documento está sendo baixado agora,
    // e o erro de um download específico (não é o `erro` de carregar a lista).
    const [baixando, setBaixando] = useState(null);
    // Separado de `baixando`: os dois botoes convivem na mesma linha e
    // um so estado faria o clique no PDF desabilitar o do XML tambem.
    const [baixandoPdf, setBaixandoPdf] = useState(null);
    const [erroDownload, setErroDownload] = useState('');

    const lista = Array.isArray(documentos) ? documentos : [];

    // A faixa de simulação só afirma alguma coisa quando o servidor já
    // respondeu. Enquanto `provedor` é `null` (ainda não chegou, ou a consulta
    // falhou), a tela não escreve nada sobre simulação — o mesmo cuidado que
    // PagamentoModal.jsx tem com o pagamento.
    const eSimulado = provedor && typeof provedor.simulado === 'boolean' ? provedor.simulado : null;
    const avisoSimulacao = (provedor && provedor.aviso) || '';

    const baixar = async (documento) => {
        if (!documento || !documento.temConteudo) return;
        if (typeof fakeApi === 'undefined' || typeof fakeApi.baixarDocumento !== 'function') {
            setErroDownload('Este navegador está com uma versão antiga da tela em cache. Atualize a página (Ctrl+F5) e tente de novo.');
            return;
        }
        setErroDownload('');
        setBaixando(documento.id);
        try {
            const resposta = await fakeApi.baixarDocumento(documento.id);
            const conteudo = resposta && resposta.conteudo;
            if (!conteudo) {
                throw new Error('O documento não tem conteúdo para baixar.');
            }
            const tipoConteudo = (resposta && resposta.contentType) ||
                (documento.tipo === 'nfe' ? 'application/xml' : 'application/json');
            const nomeArquivo = (resposta && resposta.nomeArquivo) ||
                `${documento.tipo}-${documento.tipo === 'nfe' ? 'simulada' : 'simulado'}-${documento.id}.${extensaoDoTipo(documento.tipo)}`;

            // O conteúdo chega embrulhado em JSON (`GET /documentos/item/:id`),
            // e não como arquivo cru — é a mesma decisão do controller, para o
            // navegador não tratar o XML como documento fiscal por conta
            // própria. Aqui, na tela, é onde ele vira Blob e sai como download,
            // já com o nome dizendo "simulada"/"simulado".
            const blob = new Blob([conteudo], { type: tipoConteudo });
            const url = URL.createObjectURL(blob);
            const link = document.createElement('a');
            link.href = url;
            link.download = nomeArquivo;
            document.body.appendChild(link);
            link.click();
            document.body.removeChild(link);
            URL.revokeObjectURL(url);
        } catch (err) {
            setErroDownload(err.message || 'Não foi possível baixar o documento.');
        } finally {
            setBaixando(null);
        }
    };

    /**
     * Baixa o impresso em PDF.
     *
     * Separado de `baixar` porque a resposta é de outra natureza: o XML vem
     * embrulhado em JSON e vira Blob aqui; o PDF já chega como arquivo, com o
     * nome no cabeçalho. Tentar unificar os dois numa função só deixaria a
     * mais simples das duas cheia de condicional.
     *
     * O PDF é gerado no servidor no momento deste clique e não fica guardado
     * em lugar nenhum — ver o cabeçalho de `api/src/documentos/pdf/gerar-pdf.ts`.
     */
    const baixarPdf = async (documento) => {
        if (!documento || !documento.temConteudo) return;
        if (typeof fakeApi === 'undefined' || typeof fakeApi.baixarDocumentoPdf !== 'function') {
            setErroDownload('Este navegador está com uma versão antiga da tela em cache. Atualize a página (Ctrl+F5) e tente de novo.');
            return;
        }
        setErroDownload('');
        setBaixandoPdf(documento.id);
        try {
            const { blob, nomeArquivo } = await fakeApi.baixarDocumentoPdf(documento.id, documento);
            const url = URL.createObjectURL(blob);
            const link = document.createElement('a');
            link.href = url;
            link.download = nomeArquivo;
            document.body.appendChild(link);
            link.click();
            document.body.removeChild(link);
            URL.revokeObjectURL(url);
        } catch (err) {
            setErroDownload(err.message || 'Não foi possível gerar o PDF.');
        } finally {
            setBaixandoPdf(null);
        }
    };

    return (
        <div>
            {/* A faixa fica no TOPO da seção, antes até do título — não é
                discreta de propósito: mesma disciplina da faixa de simulação
                de PagamentoModal.jsx, e pela mesma razão. Nenhum destes
                documentos pode passar por NF-e autorizada ou MTR registrado
                sem que quem olhar o card perceba de cara, antes de ler
                qualquer outra coisa. */}
            {eSimulado === true && avisoSimulacao && (
                <div className="bg-amber-400 text-amber-950 px-4 py-3 rounded-lg border-2 border-amber-600 mb-3">
                    <p className="font-bold text-sm flex items-center gap-2">
                        <i className="fas fa-triangle-exclamation"></i>
                        DOCUMENTOS SIMULADOS
                    </p>
                    <p className="text-xs mt-1 leading-snug">{avisoSimulacao}</p>
                </div>
            )}

            <p className="text-sm font-semibold text-gray-700 dark:text-gray-300 mb-2">
                <i className="fas fa-file-invoice mr-1"></i>
                Documentos da compra
            </p>

            {carregando && (
                <p className="text-sm text-gray-500 dark:text-gray-400">
                    <i className="fas fa-circle-notch fa-spin mr-1"></i>
                    Consultando os documentos desta compra...
                </p>
            )}

            {!carregando && erro && (
                <p className="text-sm text-red-600 dark:text-red-400">{erro}</p>
            )}

            {!carregando && !erro && lista.length === 0 && (
                <p className="text-sm text-gray-500 dark:text-gray-400">
                    Nenhum documento foi emitido para esta compra ainda.
                </p>
            )}

            {!carregando && lista.length > 0 && (
                <div className="space-y-3">
                    {lista.map(documento => {
                        const nomeCompleto = NOME_TIPO[documento.tipo] || documento.rotulo || documento.tipo;
                        const corSituacao = COR_SITUACAO[documento.situacao] || 'bg-gray-100 text-gray-600 dark:bg-gray-700 dark:text-gray-300';
                        const rotuloSituacao = ROTULO_SITUACAO[documento.situacao] || documento.situacao;
                        const chaveFormatada = formatarEmBlocos(documento.chaveAcesso);
                        const codigoFormatado = formatarEmBlocos(documento.codigoBarras);
                        const dataDoDocumento = formatarData(documento.emitidoEm || documento.criadoEm);
                        const pendencias = Array.isArray(documento.pendencias) ? documento.pendencias : [];
                        const podeReemitir = documento.situacao === 'falhou' || documento.situacao === 'rejeitado';
                        const baixandoEste = baixando === documento.id;
                        const baixandoPdfEste = baixandoPdf === documento.id;

                        return (
                            <div key={documento.id} className="border border-gray-200 dark:border-gray-700 rounded-lg p-3 bg-gray-50 dark:bg-gray-900">
                                <div className="flex items-start justify-between gap-2 flex-wrap">
                                    <div>
                                        <p className="text-sm font-semibold text-gray-800 dark:text-gray-100">{nomeCompleto}</p>
                                        {documento.numero && (
                                            <p className="text-xs text-gray-500 dark:text-gray-400">
                                                Número {documento.numero}{documento.serie ? ` · série ${documento.serie}` : ''}
                                            </p>
                                        )}
                                    </div>
                                    <span className={`px-2 py-0.5 rounded-full text-xs font-medium ${corSituacao}`}>
                                        {rotuloSituacao}
                                    </span>
                                </div>

                                {chaveFormatada && (
                                    <p className="text-xs text-gray-600 dark:text-gray-300 mt-2 font-mono break-all">
                                        Chave de acesso: {chaveFormatada}
                                    </p>
                                )}
                                {codigoFormatado && (
                                    <p className="text-xs text-gray-600 dark:text-gray-300 mt-2 font-mono break-all">
                                        Código de barras: {codigoFormatado}
                                    </p>
                                )}
                                {dataDoDocumento && (
                                    <p className="text-xs text-gray-500 dark:text-gray-400 mt-1">
                                        {documento.situacao === 'emitido' ? 'Emitido em' : 'Última tentativa em'} {dataDoDocumento}
                                    </p>
                                )}

                                {/* As pendências NÃO vão para a tela.

                                    Elas saíam aqui como uma lista de catorze linhas em
                                    linguagem de programador — "a tag cMun da NF-e não
                                    aceita o nome da cidade" — logo acima dos botões de
                                    download. Quem compra resíduo não tem o que fazer com
                                    isso, não causou nenhum daqueles itens e não consegue
                                    resolver nenhum deles: são lacunas do CADASTRO, não
                                    da compra.

                                    Elas continuam gravadas em `documento.pendencias` e
                                    no log do servidor, que é onde servem para alguma
                                    coisa. O que o usuário precisa saber é uma frase, e
                                    ela está logo abaixo. */}
                                {pendencias.length > 0 && (
                                    <p className="text-xs text-gray-500 dark:text-gray-400 mt-2">
                                        <i className="fas fa-circle-info mr-1"></i>
                                        Documento emitido com dados de cadastro incompletos.
                                        Isso não afeta a sua compra.
                                    </p>
                                )}

                                {documento.motivoRecusa && (
                                    <p className="text-xs text-red-600 dark:text-red-400 mt-2">{documento.motivoRecusa}</p>
                                )}

                                <div className="flex items-center gap-2 flex-wrap mt-2">
                                    {documento.temConteudo && (
                                        <button
                                            onClick={() => baixar(documento)}
                                            disabled={baixandoEste}
                                            className="px-3 py-1.5 border border-gray-300 dark:border-gray-600 text-gray-700 dark:text-gray-300 text-xs font-semibold rounded-lg hover:bg-gray-100 dark:hover:bg-gray-700 disabled:opacity-60"
                                        >
                                            <i className={`fas ${baixandoEste ? 'fa-circle-notch fa-spin' : 'fa-download'} mr-1`}></i>
                                            {baixandoEste ? 'Baixando...' : `Baixar ${documento.tipo === 'nfe' ? 'XML' : 'JSON'}`}
                                        </button>
                                    )}

                                    {/* O PDF vem PRIMEIRO na leitura de quem
                                        não é técnico, mas fica DEPOIS do XML
                                        de propósito: o XML é o documento, o
                                        PDF é a representação dele. Quem sabe
                                        a diferença encontra o original na
                                        frente; quem não sabe clica no que
                                        entende. */}
                                    {documento.temConteudo && (
                                        <button
                                            onClick={() => baixarPdf(documento)}
                                            disabled={baixandoPdfEste}
                                            className="px-3 py-1.5 bg-red-50 dark:bg-red-950 border border-red-300 dark:border-red-800 text-red-800 dark:text-red-300 text-xs font-semibold rounded-lg hover:bg-red-100 dark:hover:bg-red-900 disabled:opacity-60"
                                        >
                                            <i className={`fas ${baixandoPdfEste ? 'fa-circle-notch fa-spin' : 'fa-file-pdf'} mr-1`}></i>
                                            {baixandoPdfEste ? 'Gerando...' : 'Baixar PDF'}
                                        </button>
                                    )}

                                    {podeReemitir && (
                                        <button
                                            onClick={() => onReemitir && onReemitir(coletaId)}
                                            disabled={reemitindo}
                                            className="px-3 py-1.5 bg-green-600 text-white text-xs font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-300 dark:disabled:bg-gray-600"
                                        >
                                            <i className={`fas ${reemitindo ? 'fa-circle-notch fa-spin' : 'fa-rotate-right'} mr-1`}></i>
                                            {reemitindo ? 'Emitindo de novo...' : 'Tentar emitir de novo'}
                                        </button>
                                    )}
                                </div>
                            </div>
                        );
                    })}
                </div>
            )}

            {erroDownload && (
                <p className="text-xs text-red-600 dark:text-red-400 mt-2">{erroDownload}</p>
            )}
        </div>
    );
};
