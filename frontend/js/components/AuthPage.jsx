// ============================
// TELA DE AUTENTICAÇÃO
// ============================
const AuthPage = ({ onLoginSuccess, initialViewMode = 'login', onBackClick }) => {
    // viewMode controla 'login' e 'register'.
    //
    // A recuperação de senha ('forgot', 'verifyCode', 'resetPassword') saiu
    // dos requisitos (decisão do João, 30/11/2026). O servidor nunca enviou o
    // código por e-mail — guardava na memória —, e a tela mandava a pessoa
    // procurá-lo no console do navegador. Oferecer um caminho que não chega a
    // lugar nenhum é pior que não oferecer.
    const [viewMode, setViewMode] = useState(initialViewMode);
    const [error, setError] = useState('');

    const [isLoading, setIsLoading] = useState(false);
    const [isFetchingCep, setIsFetchingCep] = useState(false);

    // Estados do formulário
    const [fullName, setFullName] = useState('');
    const [email, setEmail] = useState(''); // Usado para login e cadastro
    const [password, setPassword] = useState('');

    const [cpf, setCpf] = useState('');
    const [cnpj, setCnpj] = useState('');
    const [address, setAddress] = useState('');
    const [cep, setCep] = useState('');
    const [number, setNumber] = useState('');
    const [userType, setUserType] = useState('Pessoa Fisica');
    // As coordenadas são resolvidas pelo servidor, que geocodifica o endereço
    // no cadastro. Antes eram constantes nulas enviadas ao backend.

    const [passwordValidation, setPasswordValidation] = useState({ minLength: false, hasUpper: false, hasSpecial: false, hasNumber: false });

    // Função para limpar todos os campos e erros
    const resetFormState = () => {
        setError('');
        setFullName('');
        setEmail('');
        setPassword('');
        setCpf('');
        setCnpj('');
        setAddress('');
        setCep('');
        setNumber('');
        setUserType('Pessoa Fisica');
        setPasswordValidation({ minLength: false, hasUpper: false, hasSpecial: false, hasNumber: false });
        setIsLoading(false);
        setIsFetchingCep(false);
    };

    const validatePassword = (pw) => {
        const minLength = pw.length >= 8;
        const hasUpper = /[A-Z]/.test(pw);
        const hasSpecial = /[!@#$%^&*(),.?":{}|<>]/.test(pw);
        const hasNumber = /[0-9]/.test(pw);
        setPasswordValidation({ minLength, hasUpper, hasSpecial, hasNumber });
        return minLength && hasUpper && hasSpecial && hasNumber;
    };

    const handlePasswordChange = (e) => {
        const newPassword = e.target.value;
        setPassword(newPassword);
        if (viewMode === 'register') {
            validatePassword(newPassword);
        }
    };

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
                        formattedAddress = addressParts[0]; // Caso só tenha uma parte (ex: só cidade)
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

    const handleCpfChange = (e) => {
        const digits = e.target.value.replace(/\D/g, '');
        const formatted = digits.replace(/(\d{3})(\d)/, '$1.$2').replace(/(\d{3})(\d)/, '$1.$2').replace(/(\d{3})(\d{1,2})$/, '$1-$2');
        setCpf(formatted);
    };
    const handleCnpjChange = (e) => {
        const digits = e.target.value.replace(/\D/g, '');
        const formatted = digits.replace(/(\d{2})(\d)/, '$1.$2').replace(/(\d{3})(\d)/, '$1.$2').replace(/(\d{3})(\d)/, '$1/$2').replace(/(\d{4})(\d{1,2})$/, '$1-$2');
        setCnpj(formatted);
    };

    const handleAuth = async (e) => {
        e.preventDefault();
        setError('');
        setIsLoading(true);
        try {
            if (viewMode === 'login') {
                const data = await fakeApi.login(email, password);
                onLoginSuccess(data.token, data.user);

            } else if (viewMode === 'register') {
                const isPasswordValid = validatePassword(password);
                if (!isPasswordValid) {
                    throw new Error('A sua senha não cumpre todos os requisitos.');
                }

                const userData = {
                    fullName, email, password,
                    cpf: userType === 'Pessoa Fisica' ? cpf : '',
                    cnpj: userType === 'Empresa' ? cnpj : '',
                    address, cep, number, userType,
                };
                const data = await fakeApi.register(userData);
                window.showToast && window.showToast({ type: 'success', title: 'Cadastro realizado!', message: 'Faça o login para continuar.' });
                resetFormState();
                setViewMode('login');
            }
        } catch (err) {
            setError(err.message);
        }
        finally {
            setIsLoading(false);
        }
    };

    // Funções de navegação da UI
    const toggleLoginRegister = (e) => {
        e.preventDefault();
        resetFormState();
        setViewMode(prev => prev === 'login' ? 'register' : 'login');
    };

    // Textos dinâmicos baseados no modo
    const titles = {
        login: 'Aceda à sua conta',
        register: 'Crie uma nova conta'
    };
    const subtitles = {
        login: 'Bem-vindo de volta!',
        register: 'Preencha seus dados para começar'
    };
    const buttonTexts = {
        login: 'Entrar',
        register: 'Cadastrar'
    };

    return (
        <div className="flex items-center justify-center min-h-screen bg-j-bg text-j-fg p-4 pt-20 relative">
            <button onClick={(e) => { e.preventDefault(); if(onBackClick) onBackClick(); }} className="absolute top-6 left-6 j-btn j-btn--plain j-btn--sm">
                <JIcon nome="chevron_left" /> Voltar ao site
            </button>
            <Card className="w-full max-w-md mx-auto z-10">
                <div className="text-center mb-8">
                    <h1 className="j-display-lg text-j-tint mb-2 flex items-center justify-center gap-2"><JIcon nome="eco" cheio style={{ fontSize: "2.25rem" }} />Rota Verde</h1>
                    <h2 className="j-title-lg text-j-fg">{titles[viewMode]}</h2>
                    <p className="j-body-md text-j-fg2 mt-1">{subtitles[viewMode]}</p>
                </div>

                {error && <p className="bg-j-bad-bg text-j-bad p-3 rounded-xl mb-4 text-center">{error}</p>}

                <form onSubmit={handleAuth}>
                    <div className="space-y-4">

                        {/* --- Campo de Email (login e cadastro) --- */}
                        <input
                            type="email"
                            placeholder="Email"
                            required
                            className="w-full px-4 py-3 rounded-xl bg-j-fill border border-transparent"
                            value={email}
                            onChange={e => setEmail(e.target.value)}
                        />

                        {/* --- Campo de Senha (Login) --- */}
                        {viewMode === 'login' && (
                            <input type="password" placeholder="Senha" required className="w-full px-4 py-3 rounded-xl bg-j-fill border border-transparent" value={password} onChange={handlePasswordChange} />
                        )}

                        {/* --- Campos de Cadastro (Register) --- */}
                        {viewMode === 'register' && (
                            <>
                                {/* (O campo de Email já foi renderizado acima) */}
                                <input type="text" placeholder="Nome Completo" required className="w-full px-4 py-3 rounded-xl bg-j-fill border border-transparent" value={fullName} onChange={e => setFullName(e.target.value)} />
                                <select required className="w-full px-4 py-3 rounded-xl bg-j-fill border border-transparent bg-j-card " value={userType} onChange={e => setUserType(e.target.value)}>
                                    <option value="Pessoa Fisica">Eu sou Pessoa Física (CPF)</option>
                                    <option value="Empresa">Eu sou uma Empresa (CNPJ)</option>
                                </select>
                                {userType === 'Pessoa Fisica' ? (
                                    <input type="text" placeholder="CPF (Ex: 123.456.789-00)" required className="w-full px-4 py-3 rounded-xl bg-j-fill border border-transparent" value={cpf} onChange={handleCpfChange} maxLength="14" />
                                ) : (
                                    <input type="text" placeholder="CNPJ (Ex: 12.345.678/0001-99)" required className="w-full px-4 py-3 rounded-xl bg-j-fill border border-transparent" value={cnpj} onChange={handleCnpjChange} maxLength="18" />
                                )}
                                <input type="password" placeholder="Senha" required className="w-full px-4 py-3 rounded-xl bg-j-fill border border-transparent" value={password} onChange={handlePasswordChange} />
                                <PasswordValidator rules={passwordValidation} />
                                <input
                                    type="text"
                                    placeholder={isFetchingCep ? "Buscando CEP..." : "CEP (Ex: 12345-678)"}
                                    required
                                    className="w-full px-4 py-3 rounded-xl bg-j-fill border border-transparent"
                                    value={cep}
                                    onChange={handleCepChange}
                                    maxLength="9"
                                    disabled={isFetchingCep}
                                />
                                <input
                                    type="text"
                                    placeholder="Endereço (Rua, Bairro, Cidade)"
                                    required
                                    className="w-full px-4 py-3 rounded-xl bg-j-fill border border-transparent"
                                    value={address}
                                    onChange={e => setAddress(e.target.value)}
                                    disabled={isFetchingCep || !address}
                                />
                                <input
                                    type="text"
                                    placeholder="Número"
                                    required
                                    className="w-full px-4 py-3 rounded-xl bg-j-fill border border-transparent"
                                    value={number}
                                    onChange={e => setNumber(e.target.value)}
                                />
                            </>
                        )}
                    </div>

                    <button type="submit" disabled={isLoading || isFetchingCep} className="w-full mt-6 px-4 py-3 bg-j-tint text-j-tint-ink font-semibold rounded-xl disabled:opacity-40">
                        {isLoading ? 'Processando...' : buttonTexts[viewMode]}
                    </button>
                </form>

                <p className="text-sm text-center text-j-fg2 mt-6">
                    {viewMode === 'login' ? 'Ainda não tem conta?' : 'Já tem uma conta?'}
                    <a href="#" className="font-semibold text-j-tint hover:underline ml-1" onClick={toggleLoginRegister}>
                        {viewMode === 'login' ? 'Cadastre-se' : 'Faça login'}
                    </a>
                </p>
            </Card>
        </div>
    );
};
