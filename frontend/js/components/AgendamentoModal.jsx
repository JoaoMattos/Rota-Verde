// ===================================================================
// MODAL DE AGENDAMENTO — Comprador escolhe data/hora
// ===================================================================
const AgendamentoModal = ({ isOpen, onClose, coletaId, onAgendado }) => {
    const [disponibilidades, setDisponibilidades] = useState([]);
    const [isLoading, setIsLoading] = useState(true);
    const [error, setError] = useState('');
    const [selectedSlot, setSelectedSlot] = useState(null);
    const [isSubmitting, setIsSubmitting] = useState(false);

    useEffect(() => {
        if (isOpen && coletaId) {
            setIsLoading(true);
            setError('');
            fakeApi.getDisponibilidades(coletaId)
                .then(data => {
                    setDisponibilidades(data.data || []);
                })
                .catch(err => setError(err.message))
                .finally(() => setIsLoading(false));
        }
    }, [isOpen, coletaId]);

    const handleAgendar = async () => {
        if (!selectedSlot) return;
        setIsSubmitting(true);
        setError('');

        try {
            const result = await fakeApi.agendarColeta(coletaId, selectedSlot.id);
            if (onAgendado) onAgendado(result);
            onClose();
        } catch (err) {
            setError(err.message);
        } finally {
            setIsSubmitting(false);
        }
    };

    const formatDate = (dateStr) => {
        const date = new Date(dateStr);
        return date.toLocaleDateString('pt-BR', { weekday: 'long', day: '2-digit', month: 'long' });
    };

    const formatTime = (timeStr) => {
        const date = new Date(timeStr);
        return date.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' });
    };

    const getLogisticaIcon = (tipo) => {
        const icons = {
            'retirada': '🚗',
            'entrega_gerador': '📦',
            'terceirizada': '🚚'
        };
        return icons[tipo] || '📋';
    };

    const getLogisticaLabel = (tipo) => {
        const labels = {
            'retirada': 'Retirada',
            'entrega_gerador': 'Entrega',
            'terceirizada': 'Transportadora'
        };
        return labels[tipo] || tipo;
    };

    // Agrupar disponibilidades por dia
    const groupedByDay = disponibilidades.reduce((acc, slot) => {
        const dayKey = new Date(slot.dia).toISOString().split('T')[0];
        if (!acc[dayKey]) acc[dayKey] = [];
        acc[dayKey].push(slot);
        return acc;
    }, {});

    if (!isOpen) return null;

    return (
        <div className="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center z-50 p-4">
            <div className="bg-white dark:bg-gray-800 rounded-xl max-w-lg w-full max-h-[80vh] overflow-y-auto">
                <div className="p-6">
                    <div className="flex justify-between items-center mb-4">
                        <h3 className="text-xl font-bold text-gray-800 dark:text-gray-100">Escolha a Data e Horário</h3>
                        <button onClick={onClose} className="text-gray-400 dark:text-gray-500 hover:text-gray-600 text-2xl">&times;</button>
                    </div>

                    <p className="text-sm text-gray-600 dark:text-gray-300 mb-4">
                        Selecione um horário disponível. Os ícones indicam o tipo de entrega aceito em cada slot.
                    </p>

                    {error && (
                        <div className="bg-red-100 dark:bg-red-900 text-red-700 dark:text-red-300 p-3 rounded-lg mb-4 text-sm">{error}</div>
                    )}

                    {isLoading ? (
                        <div className="text-center py-8 text-gray-500 dark:text-gray-400">Carregando horários...</div>
                    ) : disponibilidades.length === 0 ? (
                        <div className="text-center py-8 text-gray-500 dark:text-gray-400">
                            <p>Nenhum horário disponível.</p>
                            <p className="text-sm mt-2">O vendedor ainda não cadastrou disponibilidades.</p>
                        </div>
                    ) : (
                        <div className="space-y-4">
                            {Object.entries(groupedByDay).map(([dayKey, slots]) => (
                                <div key={dayKey}>
                                    <h4 className="font-semibold text-gray-700 dark:text-gray-300 mb-2 capitalize">
                                        {formatDate(dayKey)}
                                    </h4>
                                    <div className="space-y-2">
                                        {slots.map(slot => {
                                            const tiposLogistica = Array.isArray(slot.tiposLogistica)
                                                ? slot.tiposLogistica
                                                : JSON.parse(slot.tiposLogistica || '["retirada"]');
                                            const isSelected = selectedSlot?.id === slot.id;

                                            return (
                                                <button
                                                    key={slot.id}
                                                    onClick={() => setSelectedSlot(slot)}
                                                    className={`w-full p-3 border rounded-lg text-left transition-all ${
                                                        isSelected
                                                            ? 'border-green-500 bg-green-50 dark:bg-green-950 ring-2 ring-green-200'
                                                            : 'border-gray-200 dark:border-gray-700 hover:border-green-300 hover:bg-gray-50 dark:hover:bg-gray-700'
                                                    }`}
                                                >
                                                    <div className="flex justify-between items-center">
                                                        <span className="font-medium text-gray-800 dark:text-gray-100">
                                                            {formatTime(slot.horaInicio)} - {formatTime(slot.horaFim)}
                                                        </span>
                                                        <div className="flex gap-1">
                                                            {tiposLogistica.map(tipo => (
                                                                <span
                                                                    key={tipo}
                                                                    className="inline-flex items-center px-2 py-1 rounded-full text-xs bg-gray-100 dark:bg-gray-800"
                                                                    title={getLogisticaLabel(tipo)}
                                                                >
                                                                    {getLogisticaIcon(tipo)} {getLogisticaLabel(tipo)}
                                                                </span>
                                                            ))}
                                                        </div>
                                                    </div>
                                                </button>
                                            );
                                        })}
                                    </div>
                                </div>
                            ))}
                        </div>
                    )}

                    {selectedSlot && (
                        <div className="mt-6 pt-4 border-t">
                            <button
                                onClick={handleAgendar}
                                disabled={isSubmitting}
                                className="w-full py-3 bg-green-600 text-white font-semibold rounded-lg hover:bg-green-700 disabled:bg-gray-400 transition-colors"
                            >
                                {isSubmitting ? 'Agendando...' : 'Confirmar Agendamento'}
                            </button>
                        </div>
                    )}
                </div>
            </div>
        </div>
    );
};
