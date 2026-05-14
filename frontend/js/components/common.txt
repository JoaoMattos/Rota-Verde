// ============================
// COMPONENTES DA UI (Comuns)
// ============================
const Card = ({ children, className = '' }) => (
    <div className={`bg-white p-6 rounded-xl shadow-md ${className}`}>{children}</div>
);

const StatusBadge = ({ status }) => {
    const styles = {
        Recolhida: "bg-green-100 text-green-800",
        Agendada: "bg-blue-100 text-blue-800",
        Pendente: "bg-yellow-100 text-yellow-800"
    };
    const statusText = status.charAt(0).toUpperCase() + status.slice(1);
    return (
        <span className={`px-3 py-1 text-sm font-medium rounded-full ${styles[statusText] || 'bg-gray-100 text-gray-800'}`}>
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
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-x-4 gap-y-1 text-xs text-gray-600 mt-2 mb-2">
            {ruleItems.map(rule => (
                <span key={rule.id} className={rule.met ? 'text-green-600 font-medium' : 'text-gray-500'}>
                    <i className={`fas ${rule.met ? 'fa-check-circle' : 'fa-times-circle'} mr-1.5`}></i>
                    {rule.text}
                </span>
            ))}
        </div>
    );
};
