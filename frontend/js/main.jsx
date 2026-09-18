// ===================================================================
// PONTO DE ENTRADA - Renderização do React
// ===================================================================
const container = document.getElementById('root');
const root = ReactDOM.createRoot(container);
root.render(
    <ToastProvider>
        <App />
    </ToastProvider>
);
