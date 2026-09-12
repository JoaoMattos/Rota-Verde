// ===================================================================
// COMPONENTE DO MAPA (Leaflet)
// Ao clicar no marcador, abre diretamente o CardFlutuanteCompra
// SEM popup nativo do Leaflet — o card flutuante É o popup
// ===================================================================

const MapComponent = ({ coletas, onViewProfile, onCardClick }) => {
    const mapContainerRef = useRef(null);
    const mapRef = useRef(null);

    useEffect(() => {
        if (mapContainerRef.current && !mapRef.current) {
            mapRef.current = L.map(mapContainerRef.current, { zoomControl: false }).setView([-19.9167, -43.9345], 12);
            L.control.zoom({ position: 'topleft' }).addTo(mapRef.current);
            // O basemap do CARTO passou a exigir chave e carimbava "API KEY REQUIRED"
            // sobre cada tile. O tile padrao do OpenStreetMap e livre e dispensa chave.
            L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', { attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors', maxZoom: 19 }).addTo(mapRef.current);
        }
        mapRef.current.eachLayer(layer => { if (layer instanceof L.Marker) mapRef.current.removeLayer(layer); });

        coletas.filter(c => c.status.toLowerCase() === 'pendente' || c.status.toLowerCase() === 'negociando').forEach(coleta => {
            if (coleta.latitude && coleta.longitude) {
                const marker = L.marker([coleta.latitude, coleta.longitude]).addTo(mapRef.current);

                // Ao clicar no marcador, abre direto o CardFlutuanteCompra (sem popup)
                marker.on('click', () => {
                    if (onCardClick) {
                        onCardClick(coleta.collection_id);
                    }
                });
            }
        });
        setTimeout(() => mapRef.current?.invalidateSize(), 0);
    }, [coletas, onViewProfile, onCardClick]);

    return <div ref={mapContainerRef} style={{ height: '100%', width: '100%', borderRadius: '0.75rem' }} />;
};
