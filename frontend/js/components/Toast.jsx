// ===================================================================
// TOAST NOTIFICATIONS — Sistema de notificações bonitas
// ===================================================================
const ToastContainer = ({ toasts, onRemove }) => {
    return (
        <div className="fixed top-4 right-4 z-[9999] flex flex-col gap-3 max-w-sm w-full pointer-events-none">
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

    const typeStyles = {
        success: 'bg-green-600 border-green-700',
        error: 'bg-red-600 border-red-700',
        warning: 'bg-yellow-500 border-yellow-600',
        info: 'bg-blue-600 border-blue-700'
    };

    const typeIcons = {
        success: 'fa-check-circle',
        error: 'fa-exclamation-circle',
        warning: 'fa-exclamation-triangle',
        info: 'fa-info-circle'
    };

    const style = typeStyles[toast.type] || typeStyles.info;
    const icon = typeIcons[toast.type] || typeIcons.info;

    return (
        <div className={`pointer-events-auto ${style} text-white px-4 py-3 rounded-lg shadow-lg border-l-4 flex items-start gap-3 animate-slide-in`}>
            <i className={`fas ${icon} text-lg mt-0.5 flex-shrink-0`}></i>
            <div className="flex-1 min-w-0">
                {toast.title && <p className="font-semibold text-sm">{toast.title}</p>}
                <p className="text-sm opacity-95">{toast.message}</p>
            </div>
            <button onClick={() => onRemove(toast.id)} className="text-white opacity-70 hover:opacity-100 flex-shrink-0">
                <i className="fas fa-times text-sm"></i>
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
