// ===================================================================
// CADASTRAR RESÍDUO — Fluxo completo de venda (conforme diagrama)
// Etapas: Info → Preço → Disponibilidade → Pagamento → Confirmação
// ===================================================================
const CadastrarResiduo = ({ user, onColetaCriada }) => {
    const [etapa, setEtapa] = useState(1);
    const [materialTypes, setMaterialTypes] = useState([]);
    const [isLoading, setIsLoading] = useState(false);
    const [error, setError] = useState('');

    // Etapa 1: Informações do resíduo
    const [selectedMaterials, setSelectedMaterials] = useState(new Set());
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

    // Etapa 3: Disponibilidade
    const [disponibilidades, setDisponibilidades] = useState([]);

    // Etapa 4: Pagamento
    const [formasPagamento, setFormasPagamento] = useState(new Set(['pix']));

    useEffect(() => {
        fakeApi.getMaterialTypes().then(setMaterialTypes);
    }, []);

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

    const addDisponibilidade = () => {
        setDisponibilidades([...disponibilidades, { dia: '', horaInicio: '', horaFim: '', tiposLogistica: ['retirada'] }]);
    };

    const updateDisponibilidade = (index, field, value) => {
        const updated = [...disponibilidades];
        updated[index][field] = value;
        setDisponibilidades(updated);
    };

    const toggleLogistica = (index, tipo) => {
        const updated = [...disponibilidades];
        const current = updated[index].tiposLogistica;
        if (current.includes(tipo)) {
            updated[index].tiposLogistica = current.filter(t => t !== tipo);
        } else {
            updated[index].tiposLogistica = [...current, tipo];
        }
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
            if (!endereco) { setError('Informe o endereço.'); return false; }
        }
        if (etapa === 2) {
            if ((modeloPreco === 'fixo' || modeloPreco === 'fixo_negociavel') && !precoSugerido) {
                setError('Informe o preço.'); return false;
            }
        }
        if (etapa === 3) {
            if (disponibilidades.length === 0) { setError('Adicione pelo menos uma disponibilidade.'); return false; }
            for (let d of disponibilidades) {
                if (!d.dia || !d.horaInicio || !d.horaFim) { setError('Preencha todos os campos de disponibilidade.'); return false; }
                if (d.tiposLogistica.length === 0) { setError('Selecione pelo menos um tipo de logística por horário.'); return false; }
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
        setIsLoading(true);
        setError('');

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
                quantidadeEstimada: quantidade,
                observacoes: observacoes || null,
                formasPagamento: Array.from(formasPagamento),
                materiais: Array.from(selectedMaterials).map(m => ({
                    categoria: mapCategoria(m),
                    descricao: m
                })),
                disponibilidades: disponibilidades.map(d => ({
                    dia: d.dia,
                    horaInicio: d.horaInicio,
                    horaFim: d.horaFim,
                    tiposLogistica: d.tiposLogistica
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
                        <div className={`w-7 h-7 rounded-full flex items-center justify-center text-xs font-bold ${etapa > i + 1 ? 'bg-green-600 text-white' : etapa === i + 1 ? 'bg-green-600 text-white' : 'bg-gray-200 text-gray-500'}`}>
                            {etapa > i + 1 ? '✓' : i + 1}
                        </div>
                        <span className={`ml-1 hidden sm:inline ${etapa === i + 1 ? 'text-green-700 font-medium' : 'text-gray-400'}`}>{label}</span>
                        {i < 4 && <div className={`flex-1 h-0.5 mx-2 ${etapa > i + 1 ? 'bg-green-600' : 'bg-gray-200'}`}></div>}
                    </div>
                ))}
            </div>

            {error && <p className="bg-red-100 text-red-700 p-3 rounded-lg mb-4 text-center text-sm">{error}</p>}

            {/* ETAPA 1: Informações */}
            {etapa === 1 && (
                <div className="space-y-5">
                    <div>
                        <label className="block text-base font-medium text-gray-700 mb-2">Tipos de Materiais *</label>
                        <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                            {materialTypes.map(material => (
                                <label key={material} className="flex items-center space-x-3 p-3 border rounded-lg hover:bg-gray-50 cursor-pointer">
                                    <input type="checkbox" className="h-4 w-4 text-green-600 rounded" checked={selectedMaterials.has(material)} onChange={() => handleMaterialChange(material)} />
                                    <span className="text-sm text-gray-700">{material}</span>
                                </label>
                            ))}
                        </div>
                    </div>
                    <div>
                        <label className="block text-base font-medium text-gray-700 mb-2">Quantidade Aproximada *</label>
                        <input type="text" className="w-full px-4 py-3 border rounded-lg" placeholder="Ex: Aprox. 50kg, 2 sacolas" value={quantidade} onChange={e => setQuantidade(e.target.value)} />
                    </div>
                    <div>
                        <label className="block text-base font-medium text-gray-700 mb-2">Endereço *</label>
                        <div className="flex gap-2 mb-2">
                            <input type="text" className="w-40 px-4 py-3 border rounded-lg" placeholder="CEP" value={cep}
                                onChange={e => setCep(e.target.value)}
                                onBlur={e => buscarCep(e.target.value)} />
                            <span className="self-center text-xs text-gray-500">
                                {buscandoCep ? 'Buscando endereço...' : 'O CEP define a posição no mapa.'}
                            </span>
                        </div>
                        <div className="flex gap-2 mb-3">
                            <input type="text" className="flex-1 px-4 py-3 border rounded-lg" placeholder="Rua, Bairro, Cidade" value={endereco} onChange={e => setEndereco(e.target.value)} />
                            <input type="text" className="w-24 px-4 py-3 border rounded-lg" placeholder="Nº" value={numero} onChange={e => setNumero(e.target.value)} />
                        </div>
                        <p className="text-xs text-gray-600 mb-2">
                            Confirme no mapa onde o comprador deve chegar. Arraste o pino se ele
                            não estiver exatamente no local.
                        </p>
                        <SeletorDeLocal cep={cep} valorInicial={local} onConfirmar={setLocal} />
                    </div>
                    <div>
                        <label className="block text-base font-medium text-gray-700 mb-2">Observações (Opcional)</label>
                        <textarea rows="2" className="w-full px-4 py-3 border rounded-lg" placeholder="Ex: Material limpo, separado por tipo..." value={observacoes} onChange={e => setObservacoes(e.target.value)}></textarea>
                    </div>
                </div>
            )}

            {/* ETAPA 2: Preço */}
            {etapa === 2 && (
                <div className="space-y-5">
                    <p className="text-gray-600 text-sm">Defina como será o preço do seu resíduo.</p>
                    <div className="space-y-3">
                        <label className={`flex items-start gap-3 p-4 border rounded-lg cursor-pointer ${modeloPreco === 'fixo' ? 'border-green-500 bg-green-50' : 'hover:bg-gray-50'}`}>
                            <input type="radio" name="modeloPreco" value="fixo" checked={modeloPreco === 'fixo'} onChange={() => setModeloPreco('fixo')} className="mt-1 h-4 w-4 text-green-600" />
                            <div>
                                <p className="font-medium text-gray-800">Preço fixo</p>
                                <p className="text-xs text-gray-500">Você define o valor. Compradores aceitam ou não.</p>
                            </div>
                        </label>
                        <label className={`flex items-start gap-3 p-4 border rounded-lg cursor-pointer ${modeloPreco === 'fixo_negociavel' ? 'border-green-500 bg-green-50' : 'hover:bg-gray-50'}`}>
                            <input type="radio" name="modeloPreco" value="fixo_negociavel" checked={modeloPreco === 'fixo_negociavel'} onChange={() => setModeloPreco('fixo_negociavel')} className="mt-1 h-4 w-4 text-green-600" />
                            <div>
                                <p className="font-medium text-gray-800">Preço fixo + aceitar propostas</p>
                                <p className="text-xs text-gray-500">Você define um preço, mas aceita propostas de outros valores.</p>
                            </div>
                        </label>
                        <label className={`flex items-start gap-3 p-4 border rounded-lg cursor-pointer ${modeloPreco === 'negociavel' ? 'border-green-500 bg-green-50' : 'hover:bg-gray-50'}`}>
                            <input type="radio" name="modeloPreco" value="negociavel" checked={modeloPreco === 'negociavel'} onChange={() => setModeloPreco('negociavel')} className="mt-1 h-4 w-4 text-green-600" />
                            <div>
                                <p className="font-medium text-gray-800">Apenas aceitar propostas</p>
                                <p className="text-xs text-gray-500">Sem preço definido. Compradores enviam propostas de valor.</p>
                            </div>
                        </label>
                    </div>
                    {(modeloPreco === 'fixo' || modeloPreco === 'fixo_negociavel') && (
                        <div>
                            <label className="block text-base font-medium text-gray-700 mb-2">Preço (R$) *</label>
                            <input type="number" min="0" step="0.01" className="w-full px-4 py-3 border rounded-lg" placeholder="Ex: 150.00" value={precoSugerido} onChange={e => setPrecoSugerido(e.target.value)} />
                        </div>
                    )}
                </div>
            )}

            {/* ETAPA 3: Disponibilidade */}
            {etapa === 3 && (
                <div className="space-y-5">
                    <p className="text-gray-600 text-sm">Informe os dias e horários que você está disponível para entrega/retirada.</p>
                    {disponibilidades.map((d, index) => (
                        <div key={index} className="border rounded-lg p-4 space-y-3 relative">
                            <button onClick={() => removeDisponibilidade(index)} className="absolute top-2 right-2 text-red-400 hover:text-red-600 text-sm">✕</button>
                            <div className="grid grid-cols-3 gap-2">
                                <div>
                                    <label className="block text-xs text-gray-500 mb-1">Data</label>
                                    <input type="date" className="w-full px-3 py-2 border rounded-lg text-sm" value={d.dia} onChange={e => updateDisponibilidade(index, 'dia', e.target.value)} />
                                </div>
                                <div>
                                    <label className="block text-xs text-gray-500 mb-1">Início</label>
                                    <input type="time" className="w-full px-3 py-2 border rounded-lg text-sm" value={d.horaInicio} onChange={e => updateDisponibilidade(index, 'horaInicio', e.target.value)} />
                                </div>
                                <div>
                                    <label className="block text-xs text-gray-500 mb-1">Fim</label>
                                    <input type="time" className="w-full px-3 py-2 border rounded-lg text-sm" value={d.horaFim} onChange={e => updateDisponibilidade(index, 'horaFim', e.target.value)} />
                                </div>
                            </div>
                            <div>
                                <label className="block text-xs text-gray-500 mb-1">Tipo de logística aceito neste horário:</label>
                                <div className="flex flex-wrap gap-2">
                                    {[{id: 'retirada', icon: '🚗', label: 'Retirada'}, {id: 'entrega_gerador', icon: '📦', label: 'Eu entrego'}, {id: 'terceirizada', icon: '🚚', label: 'Transportadora'}].map(tipo => (
                                        <label key={tipo.id} className={`flex items-center gap-1 px-3 py-1.5 border rounded-full text-xs cursor-pointer ${d.tiposLogistica.includes(tipo.id) ? 'bg-green-100 border-green-400 text-green-800' : 'bg-gray-50 border-gray-200 text-gray-600'}`}>
                                            <input type="checkbox" className="hidden" checked={d.tiposLogistica.includes(tipo.id)} onChange={() => toggleLogistica(index, tipo.id)} />
                                            <span>{tipo.icon}</span> {tipo.label}
                                        </label>
                                    ))}
                                </div>
                            </div>
                        </div>
                    ))}
                    <button onClick={addDisponibilidade} className="w-full py-3 border-2 border-dashed border-gray-300 rounded-lg text-gray-500 hover:border-green-400 hover:text-green-600 transition-colors">
                        + Adicionar horário
                    </button>
                </div>
            )}

            {/* ETAPA 4: Pagamento */}
            {etapa === 4 && (
                <div className="space-y-5">
                    <p className="text-gray-600 text-sm">Selecione as formas de pagamento que você aceita.</p>
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                        {[{id: 'pix', label: 'PIX', icon: '💳'}, {id: 'transferencia', label: 'Transferência Bancária', icon: '🏦'}, {id: 'boleto', label: 'Boleto', icon: '📄'}, {id: 'dinheiro', label: 'Dinheiro', icon: '💵'}, {id: 'cartao', label: 'Cartão', icon: '💳'}].map(forma => (
                            <label key={forma.id} className={`flex items-center gap-3 p-4 border rounded-lg cursor-pointer ${formasPagamento.has(forma.id) ? 'border-green-500 bg-green-50' : 'hover:bg-gray-50'}`}>
                                <input type="checkbox" className="h-4 w-4 text-green-600 rounded" checked={formasPagamento.has(forma.id)} onChange={() => handlePagamentoChange(forma.id)} />
                                <span className="text-lg">{forma.icon}</span>
                                <span className="text-sm text-gray-700">{forma.label}</span>
                            </label>
                        ))}
                    </div>
                </div>
            )}

            {/* ETAPA 5: Confirmação */}
            {etapa === 5 && (
                <div className="space-y-4">
                    <p className="text-gray-600 text-sm mb-4">Revise as informações antes de publicar.</p>
                    <div className="bg-gray-50 rounded-lg p-4 space-y-2 text-sm">
                        <p><strong>Materiais:</strong> {Array.from(selectedMaterials).join(', ')}</p>
                        <p><strong>Quantidade:</strong> {quantidade}</p>
                        <p><strong>Endereço:</strong> {endereco}, {numero}</p>
                        {observacoes && <p><strong>Observações:</strong> {observacoes}</p>}
                        <p><strong>Preço:</strong> {modeloPreco === 'fixo' ? `R$ ${precoSugerido} (fixo)` : modeloPreco === 'fixo_negociavel' ? `R$ ${precoSugerido} (aceita propostas)` : 'Apenas propostas'}</p>
                        <p><strong>Disponibilidades:</strong> {disponibilidades.length} horário(s)</p>
                        <p><strong>Pagamento:</strong> {Array.from(formasPagamento).map(f => f.charAt(0).toUpperCase() + f.slice(1)).join(', ')}</p>
                    </div>
                </div>
            )}

            {/* Botões de navegação */}
            <div className="flex justify-between mt-6 pt-4 border-t">
                {etapa > 1 ? (
                    <button onClick={voltar} className="px-6 py-3 border border-gray-300 text-gray-700 rounded-lg hover:bg-gray-50">Voltar</button>
                ) : <div></div>}
                {etapa < 5 ? (
                    <button onClick={avancar} className="px-6 py-3 bg-green-600 text-white font-semibold rounded-lg hover:bg-green-700">Próximo</button>
                ) : (
                    <button onClick={handleSubmit} disabled={isLoading} className="px-6 py-3 bg-green-600 text-white font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-400">
                        {isLoading ? 'Publicando...' : 'Publicar Resíduo'}
                    </button>
                )}
            </div>
        </Card>
    );
};
