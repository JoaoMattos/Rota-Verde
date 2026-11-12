// ============================
// TELA DE AUTENTICAÇÃO
// ============================
const AuthPage = ({ onLoginSuccess, initialViewMode = 'login', onBackClick }) => {
    // viewMode controla 'login', 'register', 'forgot', 'verifyCode', 'resetPassword'
    const [viewMode, setViewMode] = useState(initialViewMode);
    const [error, setError] = useState('');

    const [successMessage, setSuccessMessage] = useState('');
    const [isLoading, setIsLoading] = useState(false);
    const [isFetchingCep, setIsFetchingCep] = useState(false);

    // Estados do formulário
    const [fullName, setFullName] = useState('');
    const [email, setEmail] = useState(''); // Usado para login, cadastro E recuperação
    const [password, setPassword] = useState('');
    const [code, setCode] = useState('');
    const [newPassword, setNewPassword] = useState('');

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
        setSuccessMessage('');
        setFullName('');
        setEmail('');
        setPassword('');
        setCode('');
        setNewPassword('');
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

    const handleNewPasswordChange = (e) => {
        const newPw = e.target.value;
        setNewPassword(newPw);
        validatePassword(newPw);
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

    // handleAuth usa 'email' para recuperação
    const handleAuth = async (e) => {
        e.preventDefault();
        setError('');
        setSuccessMessage('');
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

            } else if (viewMode === 'forgot') {
                if (!email) throw new Error('Por favor, insira seu email.');

                // *** CHAMA A API COM EMAIL ***
                await fakeApi.requestPasswordReset(email);

                setSuccessMessage('Código enviado! Verifique o console do navegador.');
                setPassword('');
                setViewMode('verifyCode');

            } else if (viewMode === 'verifyCode') {
                if (!code) throw new Error('Por favor, insira o código.');

                // *** VERIFICA COM EMAIL ***
                await fakeApi.verifyRecoveryCode(email, code);
                setSuccessMessage('Código verificado! Defina sua nova senha.');
                setViewMode('resetPassword');

            } else if (viewMode === 'resetPassword') {
                if (!newPassword) throw new Error('Por favor, insira a nova senha.');
                const isPasswordValid = validatePassword(newPassword);
                if (!isPasswordValid) {
                    throw new Error('A sua senha não cumpre todos os requisitos.');
                }

                // *** RESETA COM EMAIL ***
                await fakeApi.resetPassword(email, code, newPassword);

                window.showToast && window.showToast({ type: 'success', title: 'Senha redefinida!', message: 'Pode fazer o login.' });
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
    const showForgotView = (e) => {
        e.preventDefault();
        resetFormState();
        setViewMode('forgot');
    };
    const showLoginView = (e) => {
        e.preventDefault();
        resetFormState();
        setViewMode('login');
    };

    // Textos dinâmicos baseados no modo
    const titles = {
        login: 'Aceda à sua conta',
        register: 'Crie uma nova conta',
        forgot: 'Recuperar Senha',
        verifyCode: 'Verificar Código',
        resetPassword: 'Definir Nova Senha'
    };
    const subtitles = {
        login: 'Bem-vindo de volta!',
        register: 'Preencha seus dados para começar',
        forgot: 'Insira seu email para redefinir sua senha',
        verifyCode: `Enviamos um código de 6 dígitos para ${email || 'seu email'}.`, // Atualizado
        resetPassword: 'Crie uma senha forte e segura.'
    };
    const buttonTexts = {
        login: 'Entrar',
        register: 'Cadastrar',
        forgot: 'Enviar Código', // Atualizado
        verifyCode: 'Verificar Código',
        resetPassword: 'Redefinir Senha'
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
                {successMessage && <p className="bg-j-tint-bg text-j-tint p-3 rounded-xl mb-4 text-center">{successMessage}</p>}

                <form onSubmit={handleAuth}>
                    <div className="space-y-4">

                        {/* --- Campos de Email (Usado em todos os modos agora) --- */}
                        {(viewMode === 'login' || viewMode === 'register' || viewMode === 'forgot') && (
                            <input
                                type="email"
                                placeholder="Email"
                                required
                                className="w-full px-4 py-3 rounded-xl bg-j-fill border border-transparent"
                                value={email}
                                onChange={e => setEmail(e.target.value)}
                            />
                        )}
                        {(viewMode === 'verifyCode' || viewMode === 'resetPassword') && (
                            <div>
                                <label className="block text-sm font-medium text-j-fg mb-1">Email</label>
                                <input
                                    type="email"
                                    className="w-full px-4 py-3 rounded-xl bg-j-fill border border-transparent bg-j-fill text-j-fg2 "
                                    value={email}
                                    disabled
                                    readOnly
                                />
                            </div>
                        )}

                        {/* --- Campos de Senha (Login) --- */}
                        {viewMode === 'login' && (
                            <>
                                <input type="password" placeholder="Senha" required className="w-full px-4 py-3 rounded-xl bg-j-fill border border-transparent" value={password} onChange={handlePasswordChange} />
                                <div className="text-right text-sm">
                                    <a href="#" className="font-semibold text-j-tint hover:underline" onClick={showForgotView}>
                                        Esqueceu sua senha?
                                    </a>
                                </div>
                            </>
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

                        {/* --- Campo de Código (verifyCode) --- */}
                        {viewMode === 'verifyCode' && (
                            <input
                                type="text"
                                placeholder="Código de 6 dígitos"
                                required
                                className="w-full px-4 py-3 rounded-xl bg-j-fill border border-transparent"
                                value={code}
                                onChange={e => setCode(e.target.value)}
                                maxLength="6"
                            />
                        )}

                        {/* --- Campos de Nova Senha (resetPassword) --- */}
                        {viewMode === 'resetPassword' && (
                            <>
                                <input
                                    type="password"
                                    placeholder="Nova Senha"
                                    required
                                    className="w-full px-4 py-3 rounded-xl bg-j-fill border border-transparent"
                                    value={newPassword}
                                    onChange={handleNewPasswordChange}
                                />
                                <PasswordValidator rules={passwordValidation} />
                            </>
                        )}
                    </div>

                    <button type="submit" disabled={isLoading || isFetchingCep} className="w-full mt-6 px-4 py-3 bg-j-tint text-j-tint-ink font-semibold rounded-xl disabled:opacity-40">
                        {isLoading ? 'Processando...' : buttonTexts[viewMode]}
                    </button>
                </form>

                <p className="text-sm text-center text-j-fg2 mt-6">
                    {(viewMode === 'forgot' || viewMode === 'verifyCode' || viewMode === 'resetPassword') ? (
                        <a href="#" className="font-semibold text-j-tint hover:underline" onClick={showLoginView}>
                            &larr; Voltar para o Login
                        </a>
                    ) : (
                        <>
                            {viewMode === 'login' ? 'Ainda não tem conta?' : 'Já tem uma conta?'}
                            <a href="#" className="font-semibold text-j-tint hover:underline ml-1" onClick={toggleLoginRegister}>
                                {viewMode === 'login' ? 'Cadastre-se' : 'Faça login'}
                            </a>
                        </>
                    )}
                </p>
            </Card>
        </div>
    );
};
