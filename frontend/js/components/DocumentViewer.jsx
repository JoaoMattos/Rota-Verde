// ============================
// VISUALIZADOR DE DOCUMENTOS
// ============================
const DocumentViewer = ({ doc, onClose }) => {
    return (
        <div className="fixed inset-0 bg-black bg-opacity-70 z-[1100] flex items-center justify-center p-4">
            <div className="bg-white dark:bg-gray-800 rounded-xl shadow-2xl w-full max-w-4xl h-[85vh] flex flex-col">
                <div className="flex justify-between items-center p-4 border-b">
                    <h3 className="font-bold text-lg text-gray-800 dark:text-gray-100 truncate">
                        <i className="fas fa-file-pdf text-red-500 mr-2"></i>{doc.nome}
                    </h3>
                    <button onClick={onClose} className="text-gray-400 dark:text-gray-500 hover:text-gray-600 w-10 h-10 rounded-full hover:bg-gray-100 dark:hover:bg-gray-700 flex items-center justify-center">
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
