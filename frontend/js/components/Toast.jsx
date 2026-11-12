// ===================================================================
// TOAST — o aviso flutuante do app (showJToast)
//
// Vidro, raio 18, cai do alto em 220 ms e fica 4 s, com ícone, título e
// texto. No celular aparece centralizado no topo; no computador, no canto
// superior direito. O tom fica no ícone (e no texto), nunca só na cor.
// A interface (useToast, window.showToast) é a mesma de antes.
// ===================================================================
const ToastContainer = ({ toasts, onRemove }) => {
    return (
        <div className="j-toasts" aria-live="polite">
            {toasts.map(toast => (
                <ToastItem key={toast.id} toast={toast} onRemove={onRemove} />
            ))}
        </div>
    );
};

const ToastItem = ({ toast, onRemove }) => {
    useEffect(() => {
        const timer = setTimeout(() => {
            onRemove(toast.id);
        }, toast.duration || 4000);
        return () => clearTimeout(timer);
    }, [toast.id, toast.duration, onRemove]);

    const tipos = {
        success: { icone: 'check_circle', cor: 'var(--j-tint)' },
        error: { icone: 'error', cor: 'var(--j-bad)' },
        warning: { icone: 'warning', cor: 'var(--j-warn)' },
        info: { icone: 'info', cor: 'var(--j-blue)' }
    };
    const tipo = tipos[toast.type] || tipos.info;

    return (
        <div className="j-toast" role={toast.type === 'error' ? 'alert' : 'status'}>
            <JIcon nome={tipo.icone} cheio style={{ color: tipo.cor }} />
            <div className="j-toast__txt">
                {toast.title && <p className="j-toast__titulo">{toast.title}</p>}
                <p>{toast.message}</p>
            </div>
            <button type="button" onClick={() => onRemove(toast.id)} className="j-toast__fechar" aria-label="Fechar aviso">
                <JIcon nome="close" />
            </button>
        </div>
    );
};

// Hook global para usar toast em qualquer componente
let globalAddToast = null;

const useToast = () => {
    return {
        success: (message, title) => globalAddToast && globalAddToast({ type: 'success', message, title }),
        error: (message, title) => globalAddToast && globalAddToast({ type: 'error', message, title }),
        warning: (message, title) => globalAddToast && globalAddToast({ type: 'warning', message, title }),
        info: (message, title) => globalAddToast && globalAddToast({ type: 'info', message, title }),
    };
};

const ToastProvider = ({ children }) => {
    const [toasts, setToasts] = useState([]);

    const addToast = (toast) => {
        const id = Date.now() + Math.random();
        setToasts(prev => [...prev, { ...toast, id }]);
    };

    const removeToast = (id) => {
        setToasts(prev => prev.filter(t => t.id !== id));
    };

    // Expor globalmente
    globalAddToast = addToast;

    // Também expor no window para uso fora de React
    window.showToast = addToast;

    return (
        <React.Fragment>
            {children}
            <ToastContainer toasts={toasts} onRemove={removeToast} />
        </React.Fragment>
    );
};
