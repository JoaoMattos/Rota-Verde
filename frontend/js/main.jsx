// ===================================================================
// PONTO DE ENTRADA - Renderização do React
// ===================================================================
const container = document.getElementById('root');
const root = ReactDOM.createRoot(container);
// O limite de fora é o último recurso (landing, login, a própria moldura):
// cada tela do app e do painel já tem o seu, que mantém o menu de pé.
root.render(
    <LimiteDeErro variante="pagina" tela="app">
        <ToastProvider>
            <App />
        </ToastProvider>
    </LimiteDeErro>
);
