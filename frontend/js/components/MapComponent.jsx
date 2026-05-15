// ===================================================================
// COMPONENTE DO MAPA (Leaflet)
// Popup estilo QAS: card limpo com info + botão de ação
// Ao clicar em "Comprar", abre o CardFlutuanteCompra expandindo para o lado
// ===================================================================

const MapComponent = ({ coletas, onApproveCollection, onViewProfile, onComprarColeta, onCardClick }) => {
    const mapContainerRef = useRef(null);
    const mapRef = useRef(null);

    useEffect(() => {
        if (mapContainerRef.current && !mapRef.current) {
            mapRef.current = L.map(mapContainerRef.current, { zoomControl: false }).setView([-19.9167, -43.9345], 12);
            L.control.zoom({ position: 'topleft' }).addTo(mapRef.current);
            L.tileLayer('https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png', { attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors &copy; <a href="https://carto.com/attributions">CARTO</a>', maxZoom: 20 }).addTo(mapRef.current);
        }
        mapRef.current.eachLayer(layer => { if (layer instanceof L.Marker) mapRef.current.removeLayer(layer); });

        const currentUser = JSON.parse(localStorage.getItem('authUser') || '{}');

        coletas.filter(c => c.status.toLowerCase() === 'pendente').forEach(coleta => {
            if (coleta.latitude && coleta.longitude) {

                const isOwnColeta = coleta.user_id === currentUser.id;
                const hasMyProposal = coleta.comprador_id === currentUser.id;

                // Botão de ação baseado no contexto
                let actionButton = '';

                if (isOwnColeta) {
                    actionButton = `
                        <button 
                            class="approve-button w-full px-4 py-2 bg-green-600 text-white font-semibold rounded-lg text-sm hover:bg-green-700" 
                            data-collection-id="${coleta.collection_id}"
                        >
                            <i class="fas fa-check-circle mr-2"></i> Aprovar Coleta
                        </button>
                    `;
                } else if (hasMyProposal) {
                    actionButton = `
                        <div class="text-center py-2 px-4 bg-yellow-50 border border-yellow-200 rounded-lg">
                            <p class="text-sm text-yellow-700 font-medium"><i class="fas fa-clock mr-1"></i> Proposta enviada</p>
                            <p class="text-xs text-yellow-600 mt-1">Aguardando resposta do vendedor</p>
                        </div>
                    `;
                } else {
                    // Botão único "Comprar" ou "Enviar Proposta" que abre o card expandível
                    if (coleta.modelo_preco === 'fixo' || coleta.modelo_preco === 'fixo_negociavel') {
                        actionButton = `
                            <button class="open-compra-button w-full px-4 py-2 bg-green-600 text-white font-semibold rounded-lg text-sm hover:bg-green-700" data-collection-id="${coleta.collection_id}">
                                <i class="fas fa-shopping-cart mr-2"></i> Comprar Coleta
                            </button>
                        `;
                    } else {
                        actionButton = `
                            <button class="open-compra-button w-full px-4 py-2 bg-green-600 text-white font-semibold rounded-lg text-sm hover:bg-green-700" data-collection-id="${coleta.collection_id}">
                                <i class="fas fa-shopping-cart mr-2"></i> Comprar Coleta
                            </button>
                        `;
                    }
                }

                // Popup estilo QAS — limpo, com foto placeholder, info e botão
                const popupContent = `
                    <div class="w-64 font-sans">
                        <div class="w-full h-20 bg-gradient-to-r from-green-50 to-green-100 flex items-center justify-center">
                            <i class="fas fa-recycle text-green-400 text-2xl"></i>
                            <span class="ml-2 text-xs text-green-600">Foto do local da coleta</span>
                        </div>
                        <div class="p-3">
                            <h3 class="profile-link inline-flex items-center gap-1.5 text-base font-bold text-green-700 mb-1 cursor-pointer rounded-md px-1 py-0.5 -ml-1 transition-all duration-200 hover:bg-green-50 hover:text-green-800" style="text-decoration:none;" data-user-id="${coleta.user_id}">
                                <span>${coleta.empresa || coleta.company_name}</span>
                                <i class="fas fa-arrow-up-right-from-square text-xs opacity-60"></i>
                            </h3>
                            <p class="text-sm text-gray-600 mb-3">Contato: ${coleta.cliente}</p>
                            <div class="popup-section">
                                <p class="popup-label">MATERIAIS</p>
                                <p class="popup-value">${coleta.materiais ? coleta.materiais.join(', ') : 'N/D'}</p>
                            </div>
                            <div class="popup-section">
                                <p class="popup-label">QUANTIDADE APROXIMADA</p>
                                <p class="popup-value">${coleta.quantidade || 'N/D'}</p>
                            </div>
                            <div class="popup-section">
                                <p class="popup-label">ENDEREÇO</p>
                                <p class="popup-value">${coleta.address || 'N/D'}</p>
                            </div>
                            ${coleta.observacoes ? `
                            <div class="popup-section">
                                <p class="popup-label">OBSERVAÇÕES</p>
                                <p class="popup-value">${coleta.observacoes}</p>
                            </div>` : ''}
                            
                            <div class="mt-3 pt-3 border-t border-gray-200">
                                ${actionButton}
                            </div>
                        </div>
                    </div>
                `;

                const marker = L.marker([coleta.latitude, coleta.longitude]).addTo(mapRef.current);
                marker.bindPopup(popupContent, { maxWidth: 280 });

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

                    // Approve button (fluxo do gerador)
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

                    // Botão "Comprar Coleta" — abre o card flutuante expandível
                    const openCompraBtn = popupElement.querySelector('.open-compra-button');
                    if (openCompraBtn) {
                        const newBtn = openCompraBtn.cloneNode(true);
                        openCompraBtn.parentNode.replaceChild(newBtn, openCompraBtn);
                        newBtn.addEventListener('click', () => {
                            const collectionId = parseInt(newBtn.dataset.collectionId, 10);
                            if (collectionId && onCardClick) {
                                onCardClick(collectionId);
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
    }, [coletas, onApproveCollection, onViewProfile, onComprarColeta, onCardClick]);

    return <div ref={mapContainerRef} style={{ height: '100%', width: '100%', borderRadius: '0.75rem' }} />;
};
