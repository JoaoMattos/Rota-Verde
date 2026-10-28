// ===================================================================
// SELETOR DE LOCAL — pino arrastável para confirmar onde a coleta fica
//
// Nenhum serviço gratuito de CEP acerta o número do imóvel. Em vez de trocar
// de provedor indefinidamente, adotamos o que Uber e iFood fazem: posicionar o
// pino pelo melhor palpite disponível e deixar o usuário corrigir arrastando.
// O último metro é resolvido por quem conhece o endereço.
//
// A consulta roda no NAVEGADOR, não no servidor. A AwesomeAPI responde com
// access-control-allow-origin: *, e isso tira a hospedagem da API do caminho —
// que é justamente onde a geocodificação vinha falhando.
// ===================================================================
const SeletorDeLocal = ({ cep, onConfirmar, valorInicial }) => {
    const containerRef = useRef(null);
    const mapaRef = useRef(null);
    const marcadorRef = useRef(null);

    const [posicao, setPosicao] = useState(valorInicial || null);
    const [carregando, setCarregando] = useState(false);
    const [aviso, setAviso] = useState('');
    const [confirmado, setConfirmado] = useState(false);

    // Mantém a posição acessível ao callback do Leaflet sem recriar o mapa.
    const posicaoRef = useRef(posicao);
    posicaoRef.current = posicao;

    const PADRAO = [-19.9167, -43.9345]; // centro de BH, só enquanto nada foi resolvido

    // ---------- monta o mapa uma única vez ----------
    useEffect(() => {
        if (!containerRef.current || mapaRef.current) return;

        const inicio = posicao ? [posicao.lat, posicao.lng] : PADRAO;
        mapaRef.current = L.map(containerRef.current).setView(inicio, posicao ? 17 : 12);
        L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', {
            attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors',
            maxZoom: 19,
        }).addTo(mapaRef.current);

        marcadorRef.current = L.marker(inicio, { draggable: true }).addTo(mapaRef.current);
        marcadorRef.current.on('dragend', () => {
            const p = marcadorRef.current.getLatLng();
            setPosicao({ lat: p.lat, lng: p.lng });
            setConfirmado(false);
            setAviso('');
        });

        // O contêiner ganha altura depois da montagem; sem isto o Leaflet
        // calcula tamanho zero e desenha os tiles cortados.
        setTimeout(() => mapaRef.current && mapaRef.current.invalidateSize(), 0);
    }, []);

    // ---------- move o pino quando a posição muda por fora do arraste ----------
    useEffect(() => {
        if (!mapaRef.current || !marcadorRef.current || !posicao) return;
        marcadorRef.current.setLatLng([posicao.lat, posicao.lng]);
        mapaRef.current.setView([posicao.lat, posicao.lng], 17);
        setTimeout(() => mapaRef.current && mapaRef.current.invalidateSize(), 0);
    }, [posicao && posicao.lat, posicao && posicao.lng]);

    // ---------- pré-posiciona pelo CEP ----------
    useEffect(() => {
        const digitos = (cep || '').replace(/\D/g, '');
        if (digitos.length !== 8 || confirmado) return;

        let cancelado = false;
        setCarregando(true);
        setAviso('');

        fetch(`https://cep.awesomeapi.com.br/json/${digitos}`)
            .then(r => (r.ok ? r.json() : null))
            .then(d => {
                if (cancelado) return;
                // lat e lng chegam como texto. CEP que a AwesomeAPI não conhece
                // volta 404 e chega aqui como null; o isFinite global converte
                // null em 0 e aprovava {lat: null}, que derrubava a tela inteira
                // no toFixed abaixo. Number.isFinite não converte nada.
                const lat = d ? parseFloat(d.lat) : NaN;
                const lng = d ? parseFloat(d.lng) : NaN;
                if (Number.isFinite(lat) && Number.isFinite(lng)) {
                    setPosicao({ lat, lng });
                    setAviso('Confira se o pino está no lugar certo e arraste se precisar.');
                } else {
                    setAviso('Não localizamos o CEP no mapa. Arraste o pino até o endereço.');
                }
            })
            .catch(() => {
                if (!cancelado) setAviso('Busca pelo CEP indisponível. Arraste o pino até o endereço.');
            })
            .finally(() => { if (!cancelado) setCarregando(false); });

        return () => { cancelado = true; };
    }, [cep]);

    const usarMinhaLocalizacao = () => {
        if (!navigator.geolocation) {
            setAviso('Seu navegador não oferece localização.');
            return;
        }
        setCarregando(true);
        navigator.geolocation.getCurrentPosition(
            p => {
                setPosicao({ lat: p.coords.latitude, lng: p.coords.longitude });
                setConfirmado(false);
                setAviso('Posição do aparelho aplicada. Ajuste o pino se precisar.');
                setCarregando(false);
            },
            () => {
                setAviso('Não foi possível obter sua localização.');
                setCarregando(false);
            },
            { enableHighAccuracy: true, timeout: 10000 },
        );
    };

    const confirmar = () => {
        const p = posicaoRef.current;
        if (!p) return;
        setConfirmado(true);
        setAviso('Localização confirmada.');
        if (onConfirmar) onConfirmar(p);
    };

    return (
        <div className="border rounded-lg overflow-hidden">
            <div ref={containerRef} style={{ height: '280px', width: '100%' }} />

            <div className="p-3 bg-gray-50 dark:bg-gray-900 border-t space-y-2">
                {carregando && <p className="text-xs text-gray-500 dark:text-gray-400">Localizando...</p>}
                {aviso && (
                    <p className={`text-xs ${confirmado ? 'text-green-700 dark:text-green-300' : 'text-gray-600 dark:text-gray-300'}`}>{aviso}</p>
                )}

                <div className="flex gap-2 flex-wrap">
                    <button type="button" onClick={usarMinhaLocalizacao}
                        className="px-3 py-2 text-xs border border-gray-300 dark:border-gray-600 rounded-lg hover:bg-white dark:hover:bg-gray-700">
                        Usar minha localização
                    </button>
                    <button type="button" onClick={confirmar} disabled={!posicao || confirmado}
                        className={`px-3 py-2 text-xs rounded-lg font-semibold ${
                            confirmado
                                ? 'bg-green-100 dark:bg-green-900 text-green-800 dark:text-green-300 border border-green-300'
                                : posicao
                                    ? 'bg-green-600 text-white hover:bg-green-700'
                                    : 'bg-gray-200 dark:bg-gray-700 text-gray-400 dark:text-gray-500'
                        }`}>
                        {confirmado ? 'Localização confirmada' : 'Confirmar esta localização'}
                    </button>
                </div>

                {posicao && (
                    <p className="text-xs text-gray-400 dark:text-gray-500">
                        {posicao.lat.toFixed(5)}, {posicao.lng.toFixed(5)}
                    </p>
                )}
            </div>
        </div>
    );
};
