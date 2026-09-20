// ============================
// COMPONENTES DA UI (Comuns)
// ============================
const Card = ({ children, className = '' }) => (
    <div className={`bg-white dark:bg-gray-800 p-6 rounded-xl shadow-md ${className}`}>{children}</div>
);

const StatusBadge = ({ status }) => {
    // Fundo claro + texto escuro no tema claro; no escuro invertemos para fundo escuro do
    // proprio tom (ex.: green-900) com texto claro (ex.: green-300), senao o texto some.
    const styles = {
        Recolhida: "bg-green-100 text-green-800 dark:bg-green-900 dark:text-green-300",
        Agendada: "bg-blue-100 text-blue-800 dark:bg-blue-900 dark:text-blue-300",
        Pendente: "bg-yellow-100 text-yellow-800 dark:bg-yellow-900 dark:text-yellow-300"
    };
    const statusText = status.charAt(0).toUpperCase() + status.slice(1);
    return (
        <span className={`px-3 py-1 text-sm font-medium rounded-full ${styles[statusText] || 'bg-gray-100 text-gray-800 dark:bg-gray-700 dark:text-gray-200'}`}>
            {statusText}
        </span>
    );
};

const PasswordValidator = ({ rules }) => {
    const ruleItems = [
        { id: 'minLength', text: 'Pelo menos 8 caracteres', met: rules.minLength },
        { id: 'hasUpper', text: 'Uma letra maiúscula', met: rules.hasUpper },
        { id: 'hasNumber', text: 'Pelo menos 1 número', met: rules.hasNumber },
        { id: 'hasSpecial', text: 'Um caractere especial (!@#...)', met: rules.hasSpecial }
    ];
    return (
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-x-4 gap-y-1 text-xs text-gray-600 dark:text-gray-300 mt-2 mb-2">
            {ruleItems.map(rule => (
                <span key={rule.id} className={rule.met ? 'text-green-600 dark:text-green-400 font-medium' : 'text-gray-500 dark:text-gray-400'}>
                    <i className={`fas ${rule.met ? 'fa-check-circle' : 'fa-times-circle'} mr-1.5`}></i>
                    {rule.text}
                </span>
            ))}
        </div>
    );
};
