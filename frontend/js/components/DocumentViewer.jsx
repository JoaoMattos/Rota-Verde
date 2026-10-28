// ============================
// VISUALIZADOR DE DOCUMENTOS
// ============================
const DocumentViewer = ({ doc, onClose }) => {
    return (
        <div className="fixed inset-0 bg-j-dim bg-opacity-70 z-[1100] flex items-center justify-center p-4">
            <div className="bg-j-card rounded-xl shadow-2xl w-full max-w-4xl h-[85vh] flex flex-col">
                <div className="flex justify-between items-center p-4 border-b">
                    <h3 className="font-bold text-lg text-j-fg truncate">
                        <i className="fas fa-file-pdf text-j-bad mr-2"></i>{doc.nome}
                    </h3>
                    <button onClick={onClose} className="text-j-fg2 hover:text-j-fg2 w-10 h-10 rounded-full hover:bg-j-fill flex items-center justify-center">
                        <i className="fas fa-times text-xl"></i>
                    </button>
                </div>
                <div className="flex-1 overflow-hidden">
                    <iframe src={doc.url} className="w-full h-full border-0" title={doc.nome}></iframe>
                </div>
            </div>
        </div>
    );
};
