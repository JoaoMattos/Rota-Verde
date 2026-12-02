// ===================================================================
// CADASTRAR RESÍDUO — Fluxo completo de venda (conforme diagrama)
// Etapas: Info → Preço → Disponibilidade → Pagamento → Confirmação
//
// O preço do frete é definido aqui, na criação do card. Quando o comprador
// escolhe a modalidade de transporte já não existe ninguém para cotar o frete,
// e é esse valor que entra no fechamento financeiro da compra.
// ===================================================================
const CadastrarResiduo = ({ user, onColetaCriada }) => {
    const [etapa, setEtapa] = useState(1);
    const [materialTypes, setMaterialTypes] = useState([]);
    const [isLoading, setIsLoading] = useState(false);
    const [error, setError] = useState('');

    // Etapa 1: Informações do resíduo
    const [selectedMaterials, setSelectedMaterials] = useState(new Set());
    // Peso por material, em kg, indexado pela descrição do material — que é a
    // chave que a lista de seleção manipula. Sem peso informado a sugestão de
    // frete usa o peso escrito na quantidade aproximada e, se nem lá houver,
    // o valor padrão do servidor — e o vendedor precisa saber disso.
    const [pesosMateriais, setPesosMateriais] = useState({});
    const [quantidade, setQuantidade] = useState('');
    const [observacoes, setObservacoes] = useState('');
    const [endereco, setEndereco] = useState(user.address || '');
    const [numero, setNumero] = useState(user.number || '');
    // O CEP é o que permite localizar a coleta no mapa. Vem preenchido com o do
    // perfil, mas precisa ser editável: quem anuncia resíduo de outro endereço
    // tem CEP diferente, e sem isso a oferta cairia no lugar errado.
    const [cep, setCep] = useState(user.cep || '');
    const [buscandoCep, setBuscandoCep] = useState(false);
    // Coordenada confirmada pelo usuário no mapa. Enquanto for nula, o servidor
    // tenta resolver sozinho pelo CEP — o que nem sempre acerta o bairro.
    const [local, setLocal] = useState(null);

    // Fotos do resíduo (RF09): obrigatória ao menos uma. Cada uma já fica aqui
    // reduzida, como data URL — é assim que o servidor as guarda, dentro do
    // material, no mesmo formato da foto de entrega e do anexo do chat.
    //
    // Cada item é `{ foto, miniatura }`: desde 02/12/2026 a tela gera também
    // a MINIATURA, que é o que a lista do mapa mostra (a foto inteira só sai
    // quando alguém abre a oferta). `miniatura` é nula quando não deu para
    // gerá-la — a foto vai do mesmo jeito, e o card aparece com o ícone.
    const [fotos, setFotos] = useState([]);
    const [lendoFoto, setLendoFoto] = useState(false);
    const [erroFoto, setErroFoto] = useState('');
    const entradaDeFoto = useRef(null);

    // Lado maior de 1024 px em JPEG 0,75: uma foto de celular de vários MB
    // vira algo perto de 100 a 200 KB, que o banco aguenta.
    // O servidor recusa acima de 2 MB e mais de cinco fotos por anúncio.
    const LADO_MAX_FOTO = 1024;
    const QUALIDADE_FOTO = 0.75;
    const MAX_FOTOS = 5;
    // 2 MB de imagem em base64, mais o prefixo: o mesmo teto do servidor.
    const LIMITE_FOTO_CARACTERES = 4 * Math.ceil((2 * 1024 * 1024) / 3) + 64;

    // A miniatura: lado maior de 320 px em JPEG 0,6, mirando 30 KB. Se passar
    // do alvo (foto muito detalhada), tenta de novo com qualidade menor; acima
    // de 60 KB o servidor recusa, e aí a foto segue sem miniatura.
    const LADO_MINIATURA = 320;
    const QUALIDADES_MINIATURA = [0.6, 0.45, 0.3];
    const ALVO_MINIATURA_CARACTERES = 4 * Math.ceil((30 * 1024) / 3) + 64;
    const LIMITE_MINIATURA_CARACTERES = 4 * Math.ceil((60 * 1024) / 3) + 64;

    // Desenha a imagem com o lado maior em `lado` px, sobre fundo branco.
    const desenhar = (img, lado) => {
        const escala = Math.min(1, lado / Math.max(img.width, img.height));
        const tela = document.createElement('canvas');
        tela.width = Math.max(1, Math.round(img.width * escala));
        tela.height = Math.max(1, Math.round(img.height * escala));
        const contexto = tela.getContext('2d');
        // JPEG não tem transparência: sem o fundo branco, a parte
        // transparente de um PNG sairia preta.
        contexto.fillStyle = '#ffffff';
        contexto.fillRect(0, 0, tela.width, tela.height);
        contexto.drawImage(img, 0, 0, tela.width, tela.height);
        return tela;
    };

    const gerarMiniatura = (img) => {
        try {
            const tela = desenhar(img, LADO_MINIATURA);
            let melhor = null;
            for (const qualidade of QUALIDADES_MINIATURA) {
                melhor = tela.toDataURL('image/jpeg', qualidade);
                if (melhor.length <= ALVO_MINIATURA_CARACTERES) break;
            }
            return melhor && melhor.length <= LIMITE_MINIATURA_CARACTERES ? melhor : null;
        } catch (e) {
            // Canvas recusado (memória, navegador antigo): sem miniatura, a
            // foto continua valendo.
            return null;
        }
    };

    const comprimirFoto = (arquivo) => new Promise((resolve, reject) => {
        if (!arquivo || !arquivo.type || arquivo.type.indexOf('image/') !== 0) {
            reject(new Error('Escolha um arquivo de imagem (JPEG, PNG ou WebP).'));
            return;
        }
        const leitor = new FileReader();
        leitor.onload = () => {
            const img = new Image();
            img.onload = () => {
                const foto = desenhar(img, LADO_MAX_FOTO).toDataURL('image/jpeg', QUALIDADE_FOTO);
                resolve({ foto, miniatura: gerarMiniatura(img) });
            };
            img.onerror = () => reject(new Error('Não foi possível ler a imagem. Escolha outra.'));
            img.src = leitor.result;
        };
        leitor.onerror = () => reject(new Error('Não foi possível ler o arquivo. Escolha outro.'));
        leitor.readAsDataURL(arquivo);
    });

    const adicionarFotos = async (lista) => {
        setErroFoto('');
        const arquivos = Array.from(lista || []);
        if (arquivos.length === 0) return;
        const cabem = MAX_FOTOS - fotos.length;
        if (cabem <= 0) {
            setErroFoto(`O anúncio aceita até ${MAX_FOTOS} fotos. Remova uma para trocar.`);
            return;
        }
        setLendoFoto(true);
        const novas = [];
        let problema = '';
        for (const arquivo of arquivos.slice(0, cabem)) {
            try {
                const reduzida = await comprimirFoto(arquivo);
                if (reduzida.foto.length > LIMITE_FOTO_CARACTERES) {
                    problema = 'Uma das fotos passa de 2 MB mesmo reduzida. Escolha outra.';
                } else {
                    novas.push(reduzida);
                }
            } catch (e) {
                problema = e.message;
            }
        }
        if (arquivos.length > cabem) {
            problema = `O anúncio aceita até ${MAX_FOTOS} fotos: as que passaram disso ficaram de fora.`;
        }
        setFotos(atuais => atuais.concat(novas).slice(0, MAX_FOTOS));
        setErroFoto(problema);
        setLendoFoto(false);
        // Limpa o campo para a mesma foto poder ser escolhida de novo depois
        // de removida.
        if (entradaDeFoto.current) entradaDeFoto.current.value = '';
    };

    const removerFoto = (indice) => {
        setErroFoto('');
        setFotos(atuais => atuais.filter((_, i) => i !== indice));
    };

    // Preenche o endereço a partir do CEP, como já acontece no cadastro.
    const buscarCep = async (valor) => {
        const digitos = (valor || '').replace(/\D/g, '');
        if (digitos.length !== 8) return;
        setBuscandoCep(true);
        try {
            const r = await fetch(`https://viacep.com.br/ws/${digitos}/json/`);
            const d = await r.json();
            if (!d.erro) {
                setEndereco(`${d.logradouro}, ${d.bairro}, ${d.localidade} - ${d.uf}`);
            }
        } catch (e) {
            // Falha aqui não impede o cadastro: o endereço continua editável.
        } finally {
            setBuscandoCep(false);
        }
    };

    // Etapa 2: Preço
    const [modeloPreco, setModeloPreco] = useState('fixo');
    const [precoSugerido, setPrecoSugerido] = useState('');

    // Etapa 2: Frete
    //
    // A fórmula do frete mora só no servidor. Esta tela pede a sugestão, mostra
    // a memória de cálculo que veio e nunca refaz a conta: duas implementações
    // da mesma regra divergiriam no primeiro ajuste de parâmetro, e é o número
    // do servidor que fica gravado em frete_sugerido para calibração futura.
    const [precoFrete, setPrecoFrete] = useState('');
    const [sugestaoFrete, setSugestaoFrete] = useState(null);
    const [buscandoFrete, setBuscandoFrete] = useState(false);
    const [erroFrete, setErroFrete] = useState('');

    // Etapa 3: Disponibilidade
    const [disponibilidades, setDisponibilidades] = useState([]);

    // Etapa 4: Pagamento
    const [formasPagamento, setFormasPagamento] = useState(new Set(['pix']));

    // "Quem faz o transporte?" (decisão do João, 30/11/2026): uma escolha
    // ÚNICA por janela, no lugar das três modalidades soltas. Continua por
    // janela (RF12, modalidade de entrega por janela) e vira, no envio, a
    // lista `tiposLogistica` que a janela sempre gravou — os três modos e as
    // listas de cada um estão em common.jsx (TIPOS_DO_MODO, INFO_DO_MODO).
    const rotuloDoModo = (modo) => (INFO_DO_MODO[modo] ? INFO_DO_MODO[modo].rotulo : 'Não escolhido');

    // Com transportadora no caminho (terceiro, ou o comprador sem transporte
    // próprio) o frete é o que ela recebe: zero deixaria a viagem sem
    // pagamento, e o servidor recusaria a cobrança depois. Zero só faz
    // sentido quando o próprio vendedor entrega.
    const modoPrecisaDeFrete = (modo) => modo === 'terceiro' || modo === 'comprador';
    const freteEmNumero = () => parseFloat(String(precoFrete).replace(',', '.'));

    useEffect(() => {
        fakeApi.getMaterialTypes().then(setMaterialTypes);
    }, []);

    // Campo de peso vazio significa "não sei", não zero: o servidor tenta a
    // quantidade aproximada, depois o peso padrão, e avisa na tela se estimou.
    const pesoEmKg = (material) => {
        const bruto = pesosMateriais[material];
        if (bruto === undefined || bruto === null || String(bruto).trim() === '') return undefined;
        const numero = parseFloat(String(bruto).replace(',', '.'));
        return Number.isFinite(numero) && numero > 0 ? numero : undefined;
    };

    const setPesoMaterial = (material, valor) => {
        setPesosMateriais(prev => ({ ...prev, [material]: valor }));
    };

    // Mesma lista de materiais serve para pedir a sugestão e para publicar o
    // card. Montar nos dois lugares deixaria a sugestão calculada sobre um peso
    // diferente do que acaba gravado.
    const montarMateriais = () => Array.from(selectedMaterials).map(material => {
        const kg = pesoEmKg(material);
        const item = { categoria: mapCategoria(material), descricao: material };
        if (kg !== undefined) item.quantidadeEstimadaKg = kg;
        return item;
    });

    // O CEP entra só como registro na memória de cálculo e fica fora da conta,
    // mas o servidor valida o formato: mandar um CEP pela metade derrubaria a
    // sugestão com um erro vindo de um campo que nem pesa no resultado.
    const cepParaSugestao = () => {
        const digitos = String(cep || '').replace(/\D/g, '');
        return digitos.length === 8 ? digitos : undefined;
    };

    // A quantidade aproximada vai como texto: quem escreve "1kg" ali e deixa o
    // peso por material em branco já disse o peso, e o servidor lê dela. Ele
    // aceita até 100 caracteres, o tamanho da coluna.
    const quantidadeParaSugestao = () => {
        const texto = String(quantidade || '').trim();
        return texto ? texto.slice(0, 100) : undefined;
    };

    const buscarSugestaoFrete = async () => {
        if (selectedMaterials.size === 0) return;
        setBuscandoFrete(true);
        setErroFrete('');
        try {
            const resposta = await fakeApi.sugerirFrete(montarMateriais(), cepParaSugestao(), quantidadeParaSugestao());
            setSugestaoFrete(resposta || null);
        } catch (e) {
            setSugestaoFrete(null);
            setErroFrete(e && e.message ? e.message : 'serviço indisponível');
        } finally {
            setBuscandoFrete(false);
        }
    };

    // A sugestão depende dos materiais e dos pesos escolhidos na etapa 1, então
    // só é pedida quando o vendedor chega na etapa do preço — e de novo a cada
    // volta, para acompanhar quem corrigiu o peso lá atrás.
    useEffect(() => {
        if (etapa !== 2) return;
        buscarSugestaoFrete();
    }, [etapa]);

    // A resposta do serviço é { valorSugerido, memoria, estimouPeso, aviso }.
    const memoriaFrete = sugestaoFrete ? sugestaoFrete.memoria : null;
    const valorSugeridoFrete = Number(sugestaoFrete ? sugestaoFrete.valorSugerido : NaN);
    const temSugestaoFrete = Number.isFinite(valorSugeridoFrete);
    const estimouPeso = Boolean(sugestaoFrete && sugestaoFrete.estimouPeso);

    const emReais = (v) => `R$ ${Number(v).toFixed(2).replace('.', ',')}`;
    const semZeroAtoa = (v) => String(Number(v)).replace('.', ',');

    // Os parâmetros da fórmula, um a um. O vendedor tem que enxergar de onde
    // saiu o número antes de aceitá-lo, senão a sugestão vira caixa-preta — e
    // são estes parâmetros que ainda vão ser calibrados com frete real.
    const parametrosDaSugestao = () => {
        if (!memoriaFrete) return [];
        const p = memoriaFrete.parametros || {};
        const linhas = [];
        const acrescenta = (rotulo, valor, formata) => {
            const numero = Number(valor);
            if (Number.isFinite(numero)) linhas.push({ rotulo, texto: formata(numero) });
        };
        acrescenta('Tarifa base', p.tarifaBase, emReais);
        acrescenta('Custo por km', p.custoPorKm, emReais);
        acrescenta('Raio considerado', p.raioKm, (v) => `${semZeroAtoa(v)} km`);
        acrescenta('Custo por kg', p.custoPorKg, emReais);
        acrescenta('Peso usado no cálculo', memoriaFrete.pesoTotalKg, (v) => `${semZeroAtoa(v)} kg`);
        acrescenta('Fator da categoria', memoriaFrete.fatorAplicado, (v) => {
            const categoria = memoriaFrete.categoriaDoFator;
            return categoria ? `× ${semZeroAtoa(v)} (${categoria})` : `× ${semZeroAtoa(v)}`;
        });
        acrescenta('Piso do frete', memoriaFrete.piso, emReais);
        acrescenta('Múltiplo do arredondamento', memoriaFrete.multiplo, emReais);
        return linhas;
    };

    const handleMaterialChange = (material) => {
        const newSet = new Set(selectedMaterials);
        if (newSet.has(material)) newSet.delete(material);
        else newSet.add(material);
        setSelectedMaterials(newSet);
    };

    const handlePagamentoChange = (forma) => {
        const newSet = new Set(formasPagamento);
        if (newSet.has(forma)) newSet.delete(forma);
        else newSet.add(forma);
        setFormasPagamento(newSet);
    };

    // A janela nova começa com a escolha da anterior: na prática o vendedor
    // usa o mesmo transporte em todos os horários, e repetir a pergunta a cada
    // janela era trabalho à toa. A primeira começa sem escolha, para ninguém
    // publicar um modo que não decidiu.
    const addDisponibilidade = () => {
        const anterior = disponibilidades[disponibilidades.length - 1];
        setDisponibilidades([...disponibilidades, { dia: '', horaInicio: '', horaFim: '', modo: anterior ? anterior.modo : null }]);
    };

    const updateDisponibilidade = (index, field, value) => {
        const updated = [...disponibilidades];
        updated[index] = { ...updated[index], [field]: value };
        setDisponibilidades(updated);
    };

    const removeDisponibilidade = (index) => {
        setDisponibilidades(disponibilidades.filter((_, i) => i !== index));
    };

    const validarEtapa = () => {
        setError('');
        if (etapa === 1) {
            if (selectedMaterials.size === 0) { setError('Selecione pelo menos um tipo de material.'); return false; }
            if (!quantidade) { setError('Informe a quantidade aproximada.'); return false; }
            if (lendoFoto) { setError('Espere a foto terminar de carregar.'); return false; }
            if (fotos.length === 0) { setError('Adicione ao menos uma foto do resíduo: é por ela que o comprador confere o material.'); return false; }
            if (!endereco) { setError('Informe o endereço.'); return false; }
        }
        if (etapa === 2) {
            if ((modeloPreco === 'fixo' || modeloPreco === 'fixo_negociavel') && !precoSugerido) {
                setError('Informe o preço.'); return false;
            }
            // O frete é obrigatório desde a criação: o comprador escolhe a
            // modalidade de transporte sem ninguém para cotar, e o servidor
            // recusa a criação do card sem este valor.
            const frete = parseFloat(String(precoFrete).replace(',', '.'));
            if (!Number.isFinite(frete) || frete < 0) {
                setError('Informe o preço do frete. Use a sugestão do sistema se preferir.'); return false;
            }
        }
        if (etapa === 3) {
            if (disponibilidades.length === 0) { setError('Adicione pelo menos uma disponibilidade.'); return false; }
            for (let d of disponibilidades) {
                if (!d.dia || !d.horaInicio || !d.horaFim) { setError('Preencha todos os campos de disponibilidade.'); return false; }
                if (!TIPOS_DO_MODO[d.modo]) { setError('Escolha quem faz o transporte em cada horário.'); return false; }
            }
            const frete = freteEmNumero();
            if (disponibilidades.some(d => modoPrecisaDeFrete(d.modo)) && !(frete > 0)) {
                setError('Com transportadora no caminho o frete não pode ser zero: ele é o que a transportadora recebe. Volte à etapa Preço e informe o frete, ou escolha "Eu, o vendedor".');
                return false;
            }
        }
        if (etapa === 4) {
            if (formasPagamento.size === 0) { setError('Selecione pelo menos uma forma de pagamento.'); return false; }
        }
        return true;
    };

    const avancar = () => { if (validarEtapa()) setEtapa(etapa + 1); };
    const voltar = () => { setError(''); setEtapa(etapa - 1); };

    const handleSubmit = async () => {
        if (!validarEtapa()) return;
        // A foto é conferida na etapa 1, mas a publicação confere de novo: é
        // aqui que o anúncio sai, e sem foto o servidor recusaria de qualquer
        // jeito — melhor dizer onde resolver.
        if (fotos.length === 0) {
            setError('Adicione ao menos uma foto do resíduo. Volte à etapa Informações.');
            return;
        }
        setIsLoading(true);
        setError('');

        // As fotos vão no primeiro material: a regra do servidor é ao menos uma
        // foto no ANÚNCIO, e quem lê (o mapa, o app) procura em todos. Ficam
        // fora de `montarMateriais` porque aquela lista também vai para a
        // sugestão de frete, que não precisa de imagem nenhuma. As miniaturas
        // vão ao lado, na mesma ordem (nula onde não deu para gerar).
        const materiais = montarMateriais();
        if (materiais.length > 0) {
            materiais[0] = {
                ...materiais[0],
                fotos: fotos.map(f => f.foto),
                miniaturas: fotos.map(f => f.miniatura || null)
            };
        }

        try {
            const body = {
                enderecoOrigem: `${endereco}, ${numero}`,
                // É o CEP que o servidor usa para achar a coordenada. Sem ele a
                // busca recai no texto do endereço, que o Nominatim não resolve.
                cepOrigem: cep || undefined,
                // A coordenada vem do pino que o usuário confirmou no mapa, e é a
                // única fonte confiável: nenhum serviço gratuito de CEP acerta o
                // número do imóvel. Se ele pular a confirmação, vai sem coordenada
                // e o servidor resolve pelo CEP, com precisão de bairro.
                latOrigem: local ? local.lat : undefined,
                lngOrigem: local ? local.lng : undefined,
                modeloPreco: modeloPreco,
                precoSugerido: (modeloPreco === 'fixo' || modeloPreco === 'fixo_negociavel') ? parseFloat(precoSugerido) : null,
                // Obrigatório no servidor: sem ele a criação volta 400. Vai em
                // reais, como o preço do material — a conversão para centavos é
                // feita do lado de lá, onde a aritmética do dinheiro mora.
                precoFrete: parseFloat(String(precoFrete).replace(',', '.')),
                quantidadeEstimada: quantidade,
                observacoes: observacoes || null,
                formasPagamento: Array.from(formasPagamento),
                materiais: materiais,
                // O modo vira a lista exata da regra: transportadora =
                // ['terceirizada']; comprador = ['retirada', 'terceirizada'];
                // vendedor = ['entrega_gerador'].
                disponibilidades: disponibilidades.map(d => ({
                    dia: d.dia,
                    horaInicio: d.horaInicio,
                    horaFim: d.horaFim,
                    tiposLogistica: TIPOS_DO_MODO[d.modo].slice()
                }))
            };

            const response = await fetch(`${API_BASE_URL}/coletas`, {
                method: 'POST',
                headers: {
                    'Content-Type': 'application/json',
                    'Authorization': `Bearer ${localStorage.getItem('authToken')}`
                },
                body: JSON.stringify(body)
            });

            const data = await response.json();
            if (!response.ok) throw new Error(data.message || 'Erro ao criar coleta');

            window.showToast && window.showToast({ type: 'success', title: 'Resíduo cadastrado!', message: 'Ele aparecerá no mapa para compradores.' });
            onColetaCriada({
                collection_id: data.id,
                user_id: data.geradorId,
                status: 'Pendente',
                address: data.enderecoOrigem,
                latitude: data.latOrigem,
                longitude: data.lngOrigem,
                materiais: Array.from(selectedMaterials),
                quantidade: quantidade,
                // A mesma capa que `getColetas` monta com `fotoDoResiduo`: a
                // miniatura (sem ela, o ícone do material, como na lista).
                foto_residuo: (fotos[0] && fotos[0].miniatura) || null,
                total_de_fotos: fotos.length,
                fotos_residuo: fotosDoResiduoInteiras(data.id, fotos.length),
                empresa: user.full_name
            });
        } catch (err) {
            setError(err.message);
        } finally {
            setIsLoading(false);
        }
    };

    // Helper para mapear categoria
    const mapCategoria = (descricao) => {
        const desc = (descricao || '').toLowerCase();
        if (desc.includes('plástico') || desc.includes('plastico') || desc.includes('pet')) return 'plastico';
        if (desc.includes('papel') && !desc.includes('papelão')) return 'papel';
        if (desc.includes('papelão') || desc.includes('papelao') || desc.includes('caixa')) return 'papelao';
        if (desc.includes('vidro')) return 'vidro';
        if (desc.includes('metal') || desc.includes('lata') || desc.includes('alumínio')) return 'metal';
        if (desc.includes('óleo') || desc.includes('oleo')) return 'oleo';
        if (desc.includes('eletrônico') || desc.includes('eletronico')) return 'eletronico';
        if (desc.includes('orgânico') || desc.includes('organico')) return 'organico';
        return 'outro';
    };

    return (
        <Card className="max-w-2xl mx-auto">
            <h2 className="text-2xl font-bold mb-2">Cadastrar Resíduo para Venda</h2>

            {/* Stepper */}
            <div className="flex items-center justify-between mb-6 text-sm">
                {['Informações', 'Preço', 'Disponibilidade', 'Pagamento', 'Confirmar'].map((label, i) => (
                    <div key={i} className={`flex items-center ${i < 4 ? 'flex-1' : ''}`}>
                        <div className={`w-7 h-7 rounded-full flex items-center justify-center text-xs font-bold ${etapa > i + 1 ? 'bg-j-tint text-j-tint-ink' : etapa === i + 1 ? 'bg-j-tint text-j-tint-ink' : 'bg-j-fill text-j-fg2 '}`}>
                            {etapa > i + 1 ? '✓' : i + 1}
                        </div>
                        <span className={`ml-1 hidden sm:inline ${etapa === i + 1 ? 'text-j-tint font-medium' : 'text-j-fg2 '}`}>{label}</span>
                        {i < 4 && <div className={`flex-1 h-0.5 mx-2 ${etapa > i + 1 ? 'bg-j-tint' : 'bg-j-fill '}`}></div>}
                    </div>
                ))}
            </div>

            {error && <p className="bg-j-bad-bg text-j-bad p-3 rounded-xl mb-4 text-center text-sm">{error}</p>}

            {/* ETAPA 1: Informações */}
            {etapa === 1 && (
                <div className="space-y-5">
                    <div>
                        <label className="block text-base font-medium text-j-fg mb-2">Tipos de Materiais *</label>
                        <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                            {materialTypes.map(material => (
                                <label key={material} className="flex items-center space-x-3 p-3 border rounded-xl hover:bg-j-fill cursor-pointer">
                                    <input type="checkbox" className="h-4 w-4 text-j-tint rounded" checked={selectedMaterials.has(material)} onChange={() => handleMaterialChange(material)} />
                                    <span className="text-sm text-j-fg ">{material}</span>
                                </label>
                            ))}
                        </div>
                    </div>
                    {selectedMaterials.size > 0 && (
                        <div>
                            <label className="block text-base font-medium text-j-fg mb-1">Peso por material (kg) — opcional</label>
                            <p className="text-xs text-j-fg2 mb-2">
                                Em branco, o frete usa o peso escrito na quantidade aproximada
                                (ex.: 50 kg) e, se ela não disser o peso, um valor padrão.
                            </p>
                            <div className="space-y-2">
                                {Array.from(selectedMaterials).map(material => (
                                    <div key={material} className="flex items-center gap-3">
                                        <span className="flex-1 text-sm text-j-fg ">{material}</span>
                                        <input type="number" min="0" step="0.1" className="w-32 px-3 py-2 border rounded-xl text-sm"
                                            placeholder="kg"
                                            value={pesosMateriais[material] || ''}
                                            onChange={e => setPesoMaterial(material, e.target.value)} />
                                    </div>
                                ))}
                            </div>
                        </div>
                    )}
                    <div>
                        <label className="block text-base font-medium text-j-fg mb-2">Quantidade Aproximada *</label>
                        <input type="text" className="w-full px-4 py-3 border rounded-xl" placeholder="Ex: Aprox. 50kg, 2 sacolas" value={quantidade} onChange={e => setQuantidade(e.target.value)} />
                    </div>
                    <div>
                        <label className="block text-base font-medium text-j-fg mb-1" htmlFor="fotos-residuo">Fotos do resíduo *</label>
                        <p className="text-xs text-j-fg2 mb-2">
                            Ao menos uma, até {MAX_FOTOS}. É por ela que o comprador confere o material; a
                            primeira aparece no mapa.
                        </p>
                        {fotos.length > 0 && (
                            <div className="flex flex-wrap gap-2 mb-2">
                                {fotos.map((foto, indice) => (
                                    <div key={indice} className="relative">
                                        <img src={foto.miniatura || foto.foto} alt={`Foto ${indice + 1} do resíduo`}
                                            className="w-24 h-24 object-cover rounded-xl border border-j-sep" />
                                        {indice === 0 && (
                                            <span className="absolute bottom-1 left-1 text-[10px] font-semibold px-1.5 py-0.5 rounded bg-j-tint text-j-tint-ink">Capa</span>
                                        )}
                                        <button type="button" onClick={() => removerFoto(indice)}
                                            aria-label={`Remover a foto ${indice + 1}`}
                                            className="absolute -top-2 -right-2 w-6 h-6 rounded-full bg-j-bad text-white text-xs font-bold shadow">
                                            ✕
                                        </button>
                                    </div>
                                ))}
                            </div>
                        )}
                        <input id="fotos-residuo" ref={entradaDeFoto} type="file" accept="image/jpeg,image/png,image/webp,image/*"
                            multiple className="hidden" onChange={e => adicionarFotos(e.target.files)} />
                        <button type="button" onClick={() => entradaDeFoto.current && entradaDeFoto.current.click()}
                            disabled={lendoFoto || fotos.length >= MAX_FOTOS}
                            className="w-full py-3 border-2 border-dashed border-j-sep rounded-xl text-j-fg2 hover:border-j-tint hover:text-j-tint transition-colors disabled:opacity-40">
                            {lendoFoto ? 'Preparando a foto...' : fotos.length === 0 ? '+ Adicionar fotos' : fotos.length >= MAX_FOTOS ? `Limite de ${MAX_FOTOS} fotos` : '+ Adicionar outra foto'}
                        </button>
                        {erroFoto && <p className="text-xs text-j-bad mt-2">{erroFoto}</p>}
                    </div>
                    <div>
                        <label className="block text-base font-medium text-j-fg mb-2">Endereço *</label>
                        <div className="flex gap-2 mb-2">
                            <input type="text" className="w-40 px-4 py-3 border rounded-xl" placeholder="CEP" value={cep}
                                onChange={e => setCep(e.target.value)}
                                onBlur={e => buscarCep(e.target.value)} />
                            <span className="self-center text-xs text-j-fg2 ">
                                {buscandoCep ? 'Buscando endereço...' : 'O CEP define a posição no mapa.'}
                            </span>
                        </div>
                        <div className="flex gap-2 mb-3">
                            <input type="text" className="flex-1 px-4 py-3 border rounded-xl" placeholder="Rua, Bairro, Cidade" value={endereco} onChange={e => setEndereco(e.target.value)} />
                            <input type="text" className="w-24 px-4 py-3 border rounded-xl" placeholder="Nº" value={numero} onChange={e => setNumero(e.target.value)} />
                        </div>
                        <p className="text-xs text-j-fg2 mb-2">
                            Confirme no mapa onde o comprador deve chegar. Arraste o pino se ele
                            não estiver exatamente no local.
                        </p>
                        <SeletorDeLocal cep={cep} valorInicial={local} onConfirmar={setLocal} />
                    </div>
                    <div>
                        <label className="block text-base font-medium text-j-fg mb-2">Observações (Opcional)</label>
                        <textarea rows="2" className="w-full px-4 py-3 border rounded-xl" placeholder="Ex: Material limpo, separado por tipo..." value={observacoes} onChange={e => setObservacoes(e.target.value)}></textarea>
                    </div>
                </div>
            )}

            {/* ETAPA 2: Preço */}
            {etapa === 2 && (
                <div className="space-y-5">
                    <p className="text-j-fg2 text-sm">Defina como será o preço do seu resíduo.</p>
                    <div className="space-y-3">
                        <label className={`flex items-start gap-3 p-4 border rounded-xl cursor-pointer ${modeloPreco === 'fixo' ? 'border-j-tint bg-j-tint-bg ' : 'hover:bg-j-fill '}`}>
                            <input type="radio" name="modeloPreco" value="fixo" checked={modeloPreco === 'fixo'} onChange={() => setModeloPreco('fixo')} className="mt-1 h-4 w-4 text-j-tint" />
                            <div>
                                <p className="font-medium text-j-fg ">Preço fixo</p>
                                <p className="text-xs text-j-fg2 ">Você define o valor. Compradores aceitam ou não.</p>
                            </div>
                        </label>
                        <label className={`flex items-start gap-3 p-4 border rounded-xl cursor-pointer ${modeloPreco === 'fixo_negociavel' ? 'border-j-tint bg-j-tint-bg ' : 'hover:bg-j-fill '}`}>
                            <input type="radio" name="modeloPreco" value="fixo_negociavel" checked={modeloPreco === 'fixo_negociavel'} onChange={() => setModeloPreco('fixo_negociavel')} className="mt-1 h-4 w-4 text-j-tint" />
                            <div>
                                <p className="font-medium text-j-fg ">Preço fixo + aceitar propostas</p>
                                <p className="text-xs text-j-fg2 ">Você define um preço, mas aceita propostas de outros valores.</p>
                            </div>
                        </label>
                        <label className={`flex items-start gap-3 p-4 border rounded-xl cursor-pointer ${modeloPreco === 'negociavel' ? 'border-j-tint bg-j-tint-bg ' : 'hover:bg-j-fill '}`}>
                            <input type="radio" name="modeloPreco" value="negociavel" checked={modeloPreco === 'negociavel'} onChange={() => setModeloPreco('negociavel')} className="mt-1 h-4 w-4 text-j-tint" />
                            <div>
                                <p className="font-medium text-j-fg ">Apenas aceitar propostas</p>
                                <p className="text-xs text-j-fg2 ">Sem preço definido. Compradores enviam propostas de valor.</p>
                            </div>
                        </label>
                    </div>
                    {(modeloPreco === 'fixo' || modeloPreco === 'fixo_negociavel') && (
                        <div>
                            <label className="block text-base font-medium text-j-fg mb-2">Preço (R$) *</label>
                            <input type="number" min="0" step="0.01" className="w-full px-4 py-3 border rounded-xl" placeholder="Ex: 150.00" value={precoSugerido} onChange={e => setPrecoSugerido(e.target.value)} />
                        </div>
                    )}

                    {/* FRETE — definido aqui porque na hora da compra não há mais quem cote */}
                    <div className="border-t pt-5">
                        <label className="block text-base font-medium text-j-fg mb-1">Preço do frete (R$) *</label>
                        <p className="text-xs text-j-fg2 mb-2">
                            Calculado e pedido em todos os casos. Entra no total do comprador quando
                            uma transportadora leva ou quando você entrega; só fica de fora quando o
                            comprador busca com transporte próprio. Zero só vale se você mesmo entregar.
                        </p>
                        <input type="number" min="0" step="0.01" className="w-full px-4 py-3 border rounded-xl" placeholder="Ex: 80.00" value={precoFrete} onChange={e => setPrecoFrete(e.target.value)} />

                        <div className="mt-3 bg-j-fill border border-j-sep rounded-xl p-4">
                            <div className="flex items-center justify-between mb-2">
                                <p className="text-sm font-medium text-j-fg ">Sugestão do sistema</p>
                                <button type="button" onClick={buscarSugestaoFrete} disabled={buscandoFrete} className="text-xs text-j-tint hover:underline disabled:opacity-40 disabled:no-underline">
                                    {buscandoFrete ? 'Calculando...' : 'Recalcular'}
                                </button>
                            </div>

                            {buscandoFrete && (
                                <p className="text-xs text-j-fg2 ">Consultando o serviço de frete...</p>
                            )}

                            {!buscandoFrete && erroFrete && (
                                <p className="text-xs text-j-bad ">
                                    Não foi possível calcular agora ({erroFrete}). Informe o valor do frete manualmente.
                                </p>
                            )}

                            {!buscandoFrete && !erroFrete && !sugestaoFrete && (
                                <p className="text-xs text-j-fg2 ">Clique em recalcular para ver a sugestão do sistema.</p>
                            )}

                            {!buscandoFrete && !erroFrete && sugestaoFrete && (
                                <div>
                                    <div className="flex items-center justify-between gap-3">
                                        <p className="text-xl font-bold text-j-tint ">
                                            {temSugestaoFrete ? emReais(valorSugeridoFrete) : 'Sem valor'}
                                        </p>
                                        {temSugestaoFrete && (
                                            <button type="button" onClick={() => setPrecoFrete(Number(valorSugeridoFrete).toFixed(2))} className="px-3 py-1.5 bg-j-tint text-j-tint-ink text-xs font-semibold rounded-xl hover:opacity-90">
                                                Usar este valor
                                            </button>
                                        )}
                                    </div>
                                    <p className="text-xs text-j-fg2 mt-2">
                                        É uma sugestão: o valor que vale é o que ficar no campo acima.
                                        Como o sistema chegou nele:
                                    </p>
                                    <ul className="mt-1 space-y-1.5 text-xs text-j-fg2 ">
                                        {(memoriaFrete && memoriaFrete.itens ? memoriaFrete.itens : []).map(item => (
                                            <li key={item.rotulo}>
                                                <div className="flex justify-between gap-2">
                                                    <span className="text-j-fg ">{item.rotulo}</span>
                                                    <span className="font-medium text-j-fg ">{emReais(item.valor)}</span>
                                                </div>
                                                {item.detalhe && <p className="text-j-fg2 ">{item.detalhe}</p>}
                                            </li>
                                        ))}
                                    </ul>
                                    {memoriaFrete && Number.isFinite(Number(memoriaFrete.bruto)) && (
                                        <div className="flex justify-between gap-2 text-xs text-j-fg border-t mt-2 pt-2">
                                            <span>Soma antes do arredondamento</span>
                                            <span className="font-medium">{emReais(memoriaFrete.bruto)}</span>
                                        </div>
                                    )}
                                    {memoriaFrete && memoriaFrete.arredondamento && (
                                        <p className="text-xs text-j-fg2 mt-1">{memoriaFrete.arredondamento}</p>
                                    )}

                                    {parametrosDaSugestao().length > 0 && (
                                        <div className="mt-3 border-t pt-2">
                                            <p className="text-xs font-medium text-j-fg mb-1">Parâmetros usados</p>
                                            <ul className="space-y-1 text-xs text-j-fg2 ">
                                                {parametrosDaSugestao().map(linha => (
                                                    <li key={linha.rotulo} className="flex justify-between gap-2">
                                                        <span>{linha.rotulo}</span>
                                                        <span className="font-medium text-j-fg ">{linha.texto}</span>
                                                    </li>
                                                ))}
                                            </ul>
                                        </div>
                                    )}

                                    {memoriaFrete && memoriaFrete.origemDosParametros && (
                                        <p className="mt-2 text-xs text-j-fg2 italic">{memoriaFrete.origemDosParametros}</p>
                                    )}

                                    {estimouPeso && (
                                        <p className="mt-3 text-xs text-j-warn bg-j-warn-bg border border-j-sep rounded p-2">
                                            {sugestaoFrete.aviso || 'Nenhum peso foi informado nos materiais e o sistema assumiu um peso padrão.'}
                                            {' '}Os dois campos ficam na etapa de informações: use Voltar.
                                        </p>
                                    )}
                                </div>
                            )}
                        </div>
                    </div>
                </div>
            )}

            {/* ETAPA 3: Disponibilidade */}
            {etapa === 3 && (
                <div className="space-y-5">
                    <p className="text-j-fg2 text-sm">Informe os dias e horários em que o material pode sair.</p>
                    <p className="text-xs text-j-fg bg-j-tint-bg border border-j-sep rounded-xl p-3">
                        Em cada horário, diga quem faz o transporte. O horário novo já vem com a
                        escolha do anterior; troque se precisar. O comprador vê o que você escolheu
                        aqui, e o frete entra ou não no total conforme essa escolha.
                    </p>
                    {disponibilidades.map((d, index) => (
                        <div key={index} className="border rounded-xl p-4 space-y-3 relative">
                            <button onClick={() => removeDisponibilidade(index)} className="absolute top-2 right-2 text-j-bad hover:text-j-bad text-sm">✕</button>
                            <div className="grid grid-cols-3 gap-2">
                                <div>
                                    <label className="block text-xs text-j-fg2 mb-1">Data</label>
                                    <input type="date" className="w-full px-3 py-2 border rounded-xl text-sm" value={d.dia} onChange={e => updateDisponibilidade(index, 'dia', e.target.value)} />
                                </div>
                                <div>
                                    <label className="block text-xs text-j-fg2 mb-1">Início</label>
                                    <input type="time" className="w-full px-3 py-2 border rounded-xl text-sm" value={d.horaInicio} onChange={e => updateDisponibilidade(index, 'horaInicio', e.target.value)} />
                                </div>
                                <div>
                                    <label className="block text-xs text-j-fg2 mb-1">Fim</label>
                                    <input type="time" className="w-full px-3 py-2 border rounded-xl text-sm" value={d.horaFim} onChange={e => updateDisponibilidade(index, 'horaFim', e.target.value)} />
                                </div>
                            </div>
                            <fieldset>
                                <legend className="block text-xs text-j-fg2 mb-1">Quem faz o transporte? *</legend>
                                <div className="grid grid-cols-1 sm:grid-cols-3 gap-2" role="radiogroup">
                                    {MODOS_TRANSPORTE.map(modo => {
                                        const info = INFO_DO_MODO[modo];
                                        const marcado = d.modo === modo;
                                        return (
                                            <label key={modo} className={`flex items-start gap-2 p-3 border rounded-xl cursor-pointer ${marcado ? 'border-j-tint bg-j-tint-bg' : 'border-j-sep hover:bg-j-fill'}`}>
                                                <input type="radio" name={'modo-' + index} value={modo} aria-label={info.rotulo} className="mt-1 h-4 w-4 text-j-tint" checked={marcado} onChange={() => updateDisponibilidade(index, 'modo', modo)} />
                                                <span>
                                                    <span className="flex items-center gap-1 text-sm font-medium text-j-fg"><JIcon nome={info.icone} style={{ fontSize: '1.1rem' }} />{info.rotulo}</span>
                                                    <span className="block text-xs text-j-fg2 mt-0.5">{info.cadastro}</span>
                                                </span>
                                            </label>
                                        );
                                    })}
                                </div>
                                {modoPrecisaDeFrete(d.modo) && !(freteEmNumero() > 0) && (
                                    <p className="text-xs text-j-warn mt-2">
                                        Com transportadora no caminho o frete não pode ser zero. Informe o frete na etapa Preço.
                                    </p>
                                )}
                            </fieldset>
                        </div>
                    ))}
                    <button onClick={addDisponibilidade} className="w-full py-3 border-2 border-dashed border-j-sep rounded-xl text-j-fg2 hover:border-j-tint hover:text-j-tint transition-colors">
                        + Adicionar horário
                    </button>
                </div>
            )}

            {/* ETAPA 4: Pagamento */}
            {etapa === 4 && (
                <div className="space-y-5">
                    <p className="text-j-fg2 text-sm">Selecione as formas de pagamento que você aceita.</p>
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                        {[{id: 'pix', label: 'PIX', icon: '💳'}, {id: 'transferencia', label: 'Transferência Bancária', icon: '🏦'}, {id: 'boleto', label: 'Boleto', icon: '📄'}, {id: 'dinheiro', label: 'Dinheiro', icon: '💵'}, {id: 'cartao', label: 'Cartão', icon: '💳'}].map(forma => (
                            <label key={forma.id} className={`flex items-center gap-3 p-4 border rounded-xl cursor-pointer ${formasPagamento.has(forma.id) ? 'border-j-tint bg-j-tint-bg ' : 'hover:bg-j-fill '}`}>
                                <input type="checkbox" className="h-4 w-4 text-j-tint rounded" checked={formasPagamento.has(forma.id)} onChange={() => handlePagamentoChange(forma.id)} />
                                <span className="text-lg">{forma.icon}</span>
                                <span className="text-sm text-j-fg ">{forma.label}</span>
                            </label>
                        ))}
                    </div>
                </div>
            )}

            {/* ETAPA 5: Confirmação */}
            {etapa === 5 && (
                <div className="space-y-4">
                    <p className="text-j-fg2 text-sm mb-4">Revise as informações antes de publicar.</p>
                    <div className="bg-j-fill rounded-xl p-4 space-y-2 text-sm">
                        <p><strong>Materiais:</strong> {Array.from(selectedMaterials).join(', ')}</p>
                        <p><strong>Quantidade:</strong> {quantidade}</p>
                        <div>
                            <strong>Fotos:</strong> {fotos.length}
                            <div className="flex flex-wrap gap-2 mt-1">
                                {fotos.map((foto, indice) => (
                                    <img key={indice} src={foto.miniatura || foto.foto} alt={`Foto ${indice + 1} do resíduo`}
                                        className="w-14 h-14 object-cover rounded-lg border border-j-sep" />
                                ))}
                            </div>
                        </div>
                        <p><strong>Endereço:</strong> {endereco}, {numero}</p>
                        {observacoes && <p><strong>Observações:</strong> {observacoes}</p>}
                        <p><strong>Preço:</strong> {modeloPreco === 'fixo' ? `R$ ${precoSugerido} (fixo)` : modeloPreco === 'fixo_negociavel' ? `R$ ${precoSugerido} (aceita propostas)` : 'Apenas propostas'}</p>
                        <p><strong>Frete:</strong> {emReais(freteEmNumero() || 0)} <span className="text-j-fg2 ">(fica fora do total só quando o comprador busca com transporte próprio)</span></p>
                        <p><strong>Disponibilidades:</strong> {disponibilidades.length} horário(s)</p>
                        <div>
                            <strong>Quem faz o transporte:</strong>
                            <ul className="mt-1 space-y-0.5">
                                {disponibilidades.map((d, i) => (
                                    <li key={i} className="text-j-fg2">
                                        {d.dia ? d.dia.split('-').reverse().join('/') : 'Sem data'} {d.horaInicio}–{d.horaFim}: <span className="text-j-fg">{rotuloDoModo(d.modo)}</span>
                                    </li>
                                ))}
                            </ul>
                        </div>
                        <p><strong>Pagamento:</strong> {Array.from(formasPagamento).map(f => f.charAt(0).toUpperCase() + f.slice(1)).join(', ')}</p>
                    </div>
                </div>
            )}

            {/* Botões de navegação */}
            <div className="flex justify-between mt-6 pt-4 border-t">
                {etapa > 1 ? (
                    <button onClick={voltar} className="px-6 py-3 border border-j-sep text-j-fg rounded-xl hover:bg-j-fill ">Voltar</button>
                ) : <div></div>}
                {etapa < 5 ? (
                    <button onClick={avancar} className="px-6 py-3 bg-j-tint text-j-tint-ink font-semibold rounded-xl hover:opacity-90">Próximo</button>
                ) : (
                    <button onClick={handleSubmit} disabled={isLoading} className="px-6 py-3 bg-j-tint text-j-tint-ink font-semibold rounded-xl hover:opacity-90 disabled:opacity-40">
                        {isLoading ? 'Publicando...' : 'Publicar Resíduo'}
                    </button>
                )}
            </div>
        </Card>
    );
};
