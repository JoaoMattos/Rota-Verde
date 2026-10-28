// MODAL DE PERFIL DO USUÁRIO / EMPRESA
const UserProfileModal = ({ userId, onClose }) => {
    const [user, setUser] = useState(null);
    const [isLoading, setIsLoading] = useState(true);
    const [viewingDoc, setViewingDoc] = useState(null);

    useEffect(() => {
        setIsLoading(true);
        fetch(`${API_BASE_URL}/users/${userId}/profile`, {
            headers: getAuthHeaders()
        })
        .then(r => r.json())
        .then(data => {
            setUser({
                id: data.id,
                full_name: data.nomeCompleto,
                email: data.email,
                cpf: data.cpf,
                cnpj: data.cnpj,
                address: data.endereco,
                cep: data.cep,
                number: data.numero,
                role: Array.isArray(data.roles) ? data.roles[0] : 'gerador',
                sobre: data.sobre,
                fundada_em: data.fundadaEm,
                no_app_desde: data.noAppDesde,
                certificados: data.certificados || [],
                documentos: data.documentos || [],
                company_id: data.empresaId
            });
        })
        .catch(err => {
            console.error('Erro ao buscar perfil:', err);
            setUser(null);
        })
        .finally(() => setIsLoading(false));
    }, [userId]);

    if (isLoading) return (
        <div className="fixed inset-0 bg-black bg-opacity-60 z-[1000] flex items-center justify-center p-4">
            <div className="bg-white dark:bg-gray-800 rounded-2xl p-8 text-center">
                <p className="text-gray-600 dark:text-gray-300">Carregando perfil...</p>
            </div>
        </div>
    );

    if (!user) return null;

    const isEmpresa = user.role === 'Empresa' || !!user.cnpj;
    const displayName = user.full_name;

    const handleBackdropClick = () => {
        if (!viewingDoc) onClose();
    };

    return (
        <>
            <div className="fixed inset-0 bg-black bg-opacity-60 z-[1000] flex items-center justify-center p-4" onClick={handleBackdropClick}>
                <div className="bg-white dark:bg-gray-800 rounded-2xl shadow-2xl w-full max-w-2xl max-h-[90vh] overflow-y-auto" onClick={e => e.stopPropagation()}>
                <div className="bg-gradient-to-r from-green-600 to-green-700 rounded-t-2xl p-6 text-white relative">
                    <button onClick={onClose} className="absolute top-4 right-4 text-white/80 hover:text-white w-8 h-8 rounded-full hover:bg-white dark:hover:bg-gray-700/20 flex items-center justify-center">
                        <i className="fas fa-times"></i>
                    </button>
                    <div className="flex items-center">
                        <div className="w-16 h-16 bg-white dark:bg-gray-800/20 rounded-full flex items-center justify-center mr-4 border-2 border-white/30">
                            <i className={`fas ${isEmpresa ? 'fa-building' : 'fa-user'} text-2xl`}></i>
                        </div>
                        <div>
                            <h2 className="text-2xl font-bold">{displayName}</h2>
                            <span className="inline-block mt-1 px-3 py-0.5 bg-white dark:bg-gray-800/20 rounded-full text-sm">{isEmpresa ? 'Empresa' : 'Pessoa Física'}</span>
                        </div>
                    </div>
                </div>

                <div className="p-6 space-y-6">
                    {user.sobre && (
                        <div>
                            <h3 className="text-sm font-bold text-gray-500 dark:text-gray-400 uppercase tracking-wider mb-2"><i className="fas fa-info-circle mr-2"></i>Sobre</h3>
                            <p className="text-gray-700 dark:text-gray-300">{user.sobre}</p>
                        </div>
                    )}

                    <div>
                        <h3 className="text-sm font-bold text-gray-500 dark:text-gray-400 uppercase tracking-wider mb-3"><i className="fas fa-id-card mr-2"></i>Dados</h3>
                        <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                            <div className="bg-gray-50 dark:bg-gray-900 rounded-lg p-3">
                                <p className="text-xs text-gray-500 dark:text-gray-400 font-medium">{isEmpresa ? 'CNPJ' : 'CPF'}</p>
                                <p className="text-gray-800 dark:text-gray-100 font-semibold">{user.cnpj || user.cpf || 'Não informado'}</p>
                            </div>
                            <div className="bg-gray-50 dark:bg-gray-900 rounded-lg p-3">
                                <p className="text-xs text-gray-500 dark:text-gray-400 font-medium">Email</p>
                                <p className="text-gray-800 dark:text-gray-100 font-semibold">{user.email}</p>
                            </div>
                            <div className="bg-gray-50 dark:bg-gray-900 rounded-lg p-3">
                                <p className="text-xs text-gray-500 dark:text-gray-400 font-medium">Localização</p>
                                <p className="text-gray-800 dark:text-gray-100 font-semibold">{user.address || 'Não informado'}{user.number ? `, ${user.number}` : ''}</p>
                            </div>
                            <div className="bg-gray-50 dark:bg-gray-900 rounded-lg p-3">
                                <p className="text-xs text-gray-500 dark:text-gray-400 font-medium">CEP</p>
                                <p className="text-gray-800 dark:text-gray-100 font-semibold">{user.cep || 'Não informado'}</p>
                            </div>
                            {user.fundada_em && (
                                <div className="bg-gray-50 dark:bg-gray-900 rounded-lg p-3">
                                    <p className="text-xs text-gray-500 dark:text-gray-400 font-medium">{isEmpresa ? 'Fundada em' : 'Data de Nascimento'}</p>
                                    <p className="text-gray-800 dark:text-gray-100 font-semibold">{new Date(user.fundada_em).toLocaleDateString('pt-BR')}</p>
                                </div>
                            )}
                            {user.no_app_desde && (
                                <div className="bg-gray-50 dark:bg-gray-900 rounded-lg p-3">
                                    <p className="text-xs text-gray-500 dark:text-gray-400 font-medium">No app desde</p>
                                    <p className="text-gray-800 dark:text-gray-100 font-semibold">{new Date(user.no_app_desde).toLocaleDateString('pt-BR')}</p>
                                </div>
                            )}
                        </div>
                    </div>

                    {user.certificados && user.certificados.length > 0 && (
                        <div>
                            <h3 className="text-sm font-bold text-gray-500 dark:text-gray-400 uppercase tracking-wider mb-3"><i className="fas fa-award mr-2"></i>Certificados</h3>
                            <div className="space-y-2">
                                {user.certificados.map((cert, i) => (
                                    <div key={i} className="flex items-center bg-green-50 dark:bg-green-950 border border-green-200 dark:border-green-800 rounded-lg p-3">
                                        <i className="fas fa-certificate text-green-500 mr-3"></i>
                                        <span className="text-gray-700 dark:text-gray-300 text-sm font-medium">{cert}</span>
                                    </div>
                                ))}
                            </div>
                        </div>
                    )}

                    {user.documentos && user.documentos.length > 0 && (
                        <div>
                            <h3 className="text-sm font-bold text-gray-500 dark:text-gray-400 uppercase tracking-wider mb-3"><i className="fas fa-folder-open mr-2"></i>Documentos</h3>
                            <div className="space-y-2">
                                {user.documentos.map((doc, i) => (
                                    <button key={i} onClick={() => setViewingDoc(doc)} className="w-full flex items-center bg-white dark:bg-gray-800 border border-gray-200 dark:border-gray-700 rounded-lg p-3 hover:bg-blue-50 hover:border-blue-300 transition text-left group">
                                        <div className="w-10 h-10 bg-red-100 dark:bg-red-900 rounded-lg flex items-center justify-center mr-3 flex-shrink-0">
                                            <i className="fas fa-file-pdf text-red-500 text-lg"></i>
                                        </div>
                                        <div className="flex-1 min-w-0">
                                            <p className="text-sm font-semibold text-gray-800 dark:text-gray-100 truncate">{doc.nome}</p>
                                            <p className="text-xs text-gray-500 dark:text-gray-400 uppercase">{doc.tipo}</p>
                                        </div>
                                        <i className="fas fa-external-link-alt text-gray-400 dark:text-gray-500 group-hover:text-blue-500 ml-2"></i>
                                    </button>
                                ))}
                            </div>
                        </div>
                    )}

                    {!user.sobre && (!user.certificados || user.certificados.length === 0) && (
                        <div className="text-center py-6 text-gray-400 dark:text-gray-500">
                            <i className="fas fa-user-slash text-3xl mb-3"></i>
                            <p>Este usuário ainda não completou seu perfil.</p>
                        </div>
                    )}
                </div>
            </div>
            </div>

            {viewingDoc && <DocumentViewer doc={viewingDoc} onClose={() => setViewingDoc(null)} />}
        </>
    );
};
