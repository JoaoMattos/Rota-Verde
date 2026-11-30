// ============================
// MODAL DE EDIÇÃO DE PERFIL
// ============================
const EditProfileModal = ({ isOpen, onClose, onSave, currentUser }) => {
    const [fullName, setFullName] = useState(currentUser.full_name);
    const [email, setEmail] = useState(currentUser.email);
    const [cep, setCep] = useState(currentUser.cep || '');
    const [address, setAddress] = useState(currentUser.address || '');
    const [number, setNumber] = useState(currentUser.number || '');
    let latitude = currentUser.latitude || null;
    let longitude = currentUser.longitude || null;

    const [isFetchingCep, setIsFetchingCep] = useState(false);
    const [error, setError] = useState('');
    const [isLoading, setIsLoading] = useState(false);

    useEffect(() => {
        if (isOpen) {
            setFullName(currentUser.full_name);
            setEmail(currentUser.email);
            setCep(currentUser.cep || '');
            setAddress(currentUser.address || '');
            setNumber(currentUser.number || '');
            latitude = currentUser.latitude || null;
            longitude = currentUser.longitude || null;
            setError('');
        }
    }, [isOpen, currentUser]);

    // *** FUNÇÃO handleCepChange CORRIGIDA ***
    const handleCepChange = async (e) => {
        let value = e.target.value.replace(/\D/g, '');
        if (value.length > 5) {
            value = value.slice(0, 5) + '-' + value.slice(5, 8);
        }
        setCep(value);
        const cepDigits = value.replace(/\D/g, '');

        if (cepDigits.length === 8) {
            setAddress('');
            setIsFetchingCep(true);
            setError('');

            try {
                const response = await fetch(`https://viacep.com.br/ws/${cepDigits}/json/`);
                if (!response.ok) { throw new Error('Falha ao buscar CEP.'); }
                const data = await response.json();
                if (data.erro) { throw new Error('CEP não encontrado.'); }

                // *** LÓGICA DE FORMATAÇÃO MELHORADA ***
                const addressParts = [
                    data.logradouro,
                    data.bairro,
                    data.localidade,
                    data.uf
                ].filter(part => part); // Remove partes vazias

                let formattedAddress = '';
                if (addressParts.length > 0) {
                    formattedAddress = addressParts.slice(0, -1).join(', '); // Junta rua, bairro, cidade com vírgula
                    if (addressParts.length > 1) {
                        formattedAddress += ' - ' + addressParts[addressParts.length - 1]; // Adiciona UF com hífen
                    } else {
                        formattedAddress = addressParts[0]; // Caso só tenha uma parte
                    }
                }
                setAddress(formattedAddress);
                // ===================================

            } catch (err) {
                setError(err.message || 'Erro ao buscar o CEP.');
                setAddress('');
            }
            finally { setIsFetchingCep(false); }
        } else {
            setError('');
            setAddress('');
        }
    };

    const handleSubmit = async (e) => {
        e.preventDefault();
        setIsLoading(true);
        setError('');

        const updatedData = {
            full_name: fullName, email,
            cep: cep, // Salva formatado
            address, number,
            latitude, longitude
        };

        try {
            await onSave(updatedData);
        } catch (err) {
            setError(err.message);
        } finally {
            setIsLoading(false);
        }
    };

    if (!isOpen) return null;

    return (
        <div className="fixed inset-0 z-[1000] flex items-center justify-center bg-j-dim bg-opacity-50 transition-opacity p-4">
            <Card className="j-dialogo w-full max-w-lg mx-auto relative max-h-[95vh] overflow-y-auto">
                <h2 className="text-2xl font-bold text-j-fg mb-6">Editar Perfil</h2>
                <button onClick={onClose} aria-label="Fechar" className="absolute top-4 right-4 j-circ" disabled={isLoading}><JIcon nome="close" /></button>
                {error && <p className="bg-j-bad-bg text-j-bad p-3 rounded-xl mb-4 text-center">{error}</p>}
                <form onSubmit={handleSubmit} className="space-y-4">
                    <div><label className="block text-sm font-medium text-j-fg mb-1">Nome Completo</label><input type="text" required className="w-full px-4 py-3 border rounded-xl" value={fullName} onChange={e => setFullName(e.target.value)} /></div>
                    <div><label className="block text-sm font-medium text-j-fg mb-1">Email</label><input type="email" required className="w-full px-4 py-3 border rounded-xl" value={email} onChange={e => setEmail(e.target.value)} /></div>
                    {currentUser.role === 'Pessoa Fisica' ? (
                        <div><label className="block text-sm font-medium text-j-fg mb-1">CPF</label><input type="text" className="w-full px-4 py-3 border rounded-xl bg-j-fill text-j-fg2 " value={currentUser.cpf || ''} disabled readOnly /></div>
                    ) : (
                        <div><label className="block text-sm font-medium text-j-fg mb-1">CNPJ</label><input type="text" className="w-full px-4 py-3 border rounded-xl bg-j-fill text-j-fg2 " value={currentUser.cnpj || ''} disabled readOnly /></div>
                    )}
                    <hr className="my-4" />
                    <h3 className="text-lg font-semibold text-j-fg ">Endereço</h3>
                    <div>
                        <label className="block text-sm font-medium text-j-fg mb-1">CEP</label>
                        <input
                            type="text"
                            placeholder={isFetchingCep ? "Buscando..." : "CEP"}
                            required
                            className="w-full px-4 py-3 border rounded-xl"
                            value={cep}
                            onChange={handleCepChange}
                            maxLength="9"
                            disabled={isFetchingCep}
                        />
                    </div>
                    <div>
                        <label className="block text-sm font-medium text-j-fg mb-1">Endereço</label>
                        <input
                            type="text"
                            placeholder="Endereço (Rua, Bairro, Cidade)"
                            required
                            className="w-full px-4 py-3 border rounded-xl"
                            value={address}
                            onChange={e => setAddress(e.target.value)}
                            disabled={isFetchingCep || !address}
                        />
                    </div>
                    <div>
                        <label className="block text-sm font-medium text-j-fg mb-1">Número</label>
                        <input
                            type="text"
                            placeholder="Número"
                            required
                            className="w-full px-4 py-3 border rounded-xl"
                            value={number}
                            onChange={e => setNumber(e.target.value)}
                        />
                    </div>

                    <div className="flex justify-end pt-4 space-x-3">
                        <button type="button" onClick={onClose} disabled={isLoading} className="px-4 py-2 bg-j-fill text-j-fg font-semibold rounded-xl hover:bg-j-fill">Cancelar</button>
                        <button type="submit" disabled={isLoading || isFetchingCep} className="px-4 py-2 bg-j-tint text-j-tint-ink font-semibold rounded-xl hover:opacity-90 disabled:opacity-40">{isLoading ? 'Salvando...' : 'Salvar Alterações'}</button>
                    </div>
                </form>
            </Card>
        </div>
    );
};
