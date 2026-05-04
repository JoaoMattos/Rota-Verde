// CADASTRAR RESÍDUO
const CadastrarResiduo = ({ user, onColetaCriada }) => {
    const [materialTypes, setMaterialTypes] = useState([]);
    const [selectedMaterials, setSelectedMaterials] = useState(new Set());
    const [quantidade, setQuantidade] = useState('');
    const [observacoes, setObservacoes] = useState('');
    const [isLoading, setIsLoading] = useState(false);
    const [error, setError] = useState('');

    useEffect(() => {
        fakeApi.getMaterialTypes().then(setMaterialTypes);
    }, []);

    const handleMaterialChange = (material) => {
        const newSet = new Set(selectedMaterials);
        if (newSet.has(material)) {
            newSet.delete(material);
        } else {
            newSet.add(material);
        }
        setSelectedMaterials(newSet);
    };

    const handleSubmit = async (e) => {
        e.preventDefault();
        setError('');

        if (selectedMaterials.size === 0) {
            setError('Selecione pelo menos um tipo de material.');
            return;
        }
        if (!quantidade) {
            setError('Informe a quantidade aproximada.');
            return;
        }

        setIsLoading(true);

        try {
            const collectionData = {
                userId: user.id,
                materiais: Array.from(selectedMaterials),
                quantidade: quantidade,
                observacoes: observacoes
            };
            const newCollection = await fakeApi.createCollection(collectionData);
            alert('Coleta cadastrada com sucesso! Ela aparecerá no mapa da cooperativa.');
            onColetaCriada(newCollection);
        } catch (err) {
            setError(err.message);
        } finally {
            setIsLoading(false);
        }
    };

    return (
        <Card className="max-w-2xl mx-auto">
            <h2 className="text-2xl font-bold mb-6">Solicitar Coleta de Resíduo</h2>
            <p className="text-gray-600 mb-4">
                Selecione os materiais, informe a quantidade e adicione observações.
                Sua coleta será registrada com o endereço do seu perfil:
                <strong className="block mt-1">{user.address || '(Endereço não cadastrado)'}, {user.number || ''}</strong>
            </p>

            {(!user.latitude || !user.longitude) && (
                <p className="bg-yellow-100 text-yellow-800 p-3 rounded-lg mb-4 text-center text-sm">
                    <strong>Aviso:</strong> Seu endereço pode não ter geolocalização precisa. O pino no mapa pode usar uma localização aproximada.
                </p>
            )}

            {error && <p className="bg-red-100 text-red-700 p-3 rounded-lg mb-4 text-center">{error}</p>}

            <form onSubmit={handleSubmit} className="space-y-6">
                <div>
                    <label className="block text-lg font-medium text-gray-700 mb-2">1. Tipos de Materiais</label>
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                        {materialTypes.map(material => (
                            <label key={material} className="flex items-center space-x-3 p-3 border rounded-lg hover:bg-gray-50 cursor-pointer">
                                <input
                                    type="checkbox"
                                    className="h-5 w-5 text-green-600 rounded"
                                    checked={selectedMaterials.has(material)}
                                    onChange={() => handleMaterialChange(material)}
                                />
                                <span className="text-gray-700">{material}</span>
                            </label>
                        ))}
                    </div>
                </div>

                <div>
                    <label htmlFor="quantidade" className="block text-lg font-medium text-gray-700 mb-2">2. Quantidade Aproximada</label>
                    <input
                        type="text"
                        id="quantidade"
                        className="w-full px-4 py-3 border rounded-lg"
                        placeholder="Ex: 2 sacolas, 1 caixa, Aprox. 5kg"
                        value={quantidade}
                        onChange={e => setQuantidade(e.target.value)}
                    />
                </div>

                <div>
                    <label htmlFor="observacoes" className="block text-lg font-medium text-gray-700 mb-2">3. Observações (Opcional)</label>
                    <textarea
                        id="observacoes"
                        rows="3"
                        className="w-full px-4 py-3 border rounded-lg"
                        placeholder="Ex: Deixar na portaria, material frágil, etc."
                        value={observacoes}
                        onChange={e => setObservacoes(e.target.value)}
                    ></textarea>
                </div>

                <button type="submit" disabled={isLoading} className="w-full mt-6 px-4 py-3 bg-green-600 text-white font-semibold rounded-lg disabled:bg-gray-400">
                    {isLoading ? 'Enviando...' : 'Solicitar Coleta'}
                </button>
            </form>
        </Card>
    );
};
