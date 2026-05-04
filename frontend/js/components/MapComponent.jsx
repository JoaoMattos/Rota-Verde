// ===================================================================
// COMPONENTE DO MAPA (Leaflet)
// ===================================================================

const MapComponent = ({ coletas, onApproveCollection, onViewProfile }) => {
    const mapContainerRef = useRef(null);
    const mapRef = useRef(null);

    useEffect(() => {
        if (mapContainerRef.current && !mapRef.current) {
            mapRef.current = L.map(mapContainerRef.current, { zoomControl: false }).setView([-19.9167, -43.9345], 12);
            L.control.zoom({ position: 'topleft' }).addTo(mapRef.current);
            L.tileLayer('https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png', { attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors &copy; <a href="https://carto.com/attributions">CARTO</a>', maxZoom: 20 }).addTo(mapRef.current);
        }
        mapRef.current.eachLayer(layer => { if (layer instanceof L.Marker) mapRef.current.removeLayer(layer); });

        coletas.filter(c => c.status.toLowerCase() === 'pendente').forEach(coleta => {
            if (coleta.latitude && coleta.longitude) {

                const popupContent = `
                    <div class="w-64 font-sans">
                        <img src="./img/aço_img.png" alt="Foto do local de coleta" class="w-full h-24 object-cover rounded-t-lg" />
                        <div class="p-3">
                            <h3 class="profile-link inline-flex items-center gap-1.5 text-base font-bold text-green-700 mb-2 cursor-pointer rounded-md px-1.5 py-0.5 -ml-1.5 transition-all duration-200 hover:bg-green-50 hover:text-green-800" style="text-decoration:none;" data-user-id="${coleta.user_id}"><span>${coleta.empresa || coleta.company_name}</span><i class="fas fa-arrow-up-right-from-square text-xs opacity-60"></i></h3>
                            <p class="text-sm text-gray-600 mb-3">Contato: ${coleta.cliente}</p>
                            <div class="border-t border-gray-200 mb-3"></div>
                            <div class="popup-section">
                                <p class="popup-label">Materiais</p>
                                <p class="popup-value">${coleta.materiais ? coleta.materiais.join(', ') : 'N/D'}</p>
                            </div>
                            <div class="popup-section">
                                <p class="popup-label">Quantidade Aproximada</p>
                                <p class="popup-value">${coleta.quantidade || 'N/D'}</p>
                            </div>
                            <div class="popup-section">
                                <p class="popup-label">Endereço</p>
                                <p class="popup-value">${coleta.address || 'N/D'}</p>
                            </div>
                            ${coleta.observacoes ? `
                            <div class="popup-section">
                                <p class="popup-label">Observações</p>
                                <p class="popup-value">${coleta.observacoes}</p>
                            </div>` : ''}
                            
                            <div class="border-t border-gray-200 mt-3 pt-3">
                                <button 
                                    class="approve-button w-full px-4 py-2 bg-green-600 text-white font-semibold rounded-lg text-sm hover:bg-green-700" 
                                    data-collection-id="${coleta.collection_id}"
                                >
                                    <i class="fas fa-check-circle mr-2"></i> Aprovar Coleta
                                </button>
                            </div>
                        </div>
                    </div>
                `;

                const marker = L.marker([coleta.latitude, coleta.longitude]).addTo(mapRef.current);
                marker.bindPopup(popupContent);

                marker.on('popupopen', (e) => {
                    const popupElement = e.popup.getElement();
                    if (!popupElement) return;

                    // Profile link handler
                    const profileLink = popupElement.querySelector('.profile-link');
                    if (profileLink) {
                        const newLink = profileLink.cloneNode(true);
                        profileLink.parentNode.replaceChild(newLink, profileLink);
                        newLink.addEventListener('click', () => {
                            const userId = parseInt(newLink.dataset.userId, 10);
                            if (userId && onViewProfile) {
                                onViewProfile(userId);
                            }
                        });
                    }

                    const approveButton = popupElement.querySelector('.approve-button');
                    if (approveButton) {
                        const newButton = approveButton.cloneNode(true);
                        approveButton.parentNode.replaceChild(newButton, approveButton);

                        newButton.addEventListener('click', () => {
                            const collectionId = newButton.dataset.collectionId;
                            if (collectionId && onApproveCollection) {
                                onApproveCollection(parseInt(collectionId, 10));
                                mapRef.current.closePopup();
                            }
                        });
                    }
                });

            } else {
                console.warn(`Coleta ${coleta.collection_id} (${coleta.cliente}) sem lat/lng válidos. Não será exibida no mapa.`);
            }
        });
        setTimeout(() => mapRef.current?.invalidateSize(), 0);
    }, [coletas, onApproveCollection, onViewProfile]);

    return <div ref={mapContainerRef} style={{ height: '100%', width: '100%', borderRadius: '0.75rem' }} />;
};
