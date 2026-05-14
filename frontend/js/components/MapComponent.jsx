// ===================================================================
// COMPONENTE DO MAPA (Leaflet)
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

                // Determinar cor do marcador baseado no estado
                let markerColor = '';
                if (hasMyProposal) {
                    markerColor = 'border: 3px solid #f59e0b;'; // amarelo - proposta pendente
                }

                // Botões de ação baseados no contexto
                let actionButtons = '';

                if (isOwnColeta) {
                    // É minha coleta - mostrar botão de aprovar (fluxo antigo)
                    actionButtons = `
                        <button 
                            class="approve-button w-full px-4 py-2 bg-green-600 text-white font-semibold rounded-lg text-sm hover:bg-green-700" 
                            data-collection-id="${coleta.collection_id}"
                        >
                            <i class="fas fa-check-circle mr-2"></i> Aprovar Coleta
                        </button>
                    `;
                } else if (hasMyProposal) {
                    // Já tenho proposta nessa coleta
                    actionButtons = `
                        <div class="text-center py-2 px-4 bg-yellow-50 border border-yellow-200 rounded-lg">
                            <p class="text-sm text-yellow-700 font-medium"><i class="fas fa-clock mr-1"></i> Proposta enviada</p>
                            <p class="text-xs text-yellow-600 mt-1">Aguardando resposta do vendedor</p>
                        </div>
                    `;
                } else {
                    // Posso comprar
                    const precoInfo = coleta.modelo_preco === 'fixo'
                        ? `<p class="text-lg font-bold text-green-700 mb-2">R$ ${Number(coleta.preco_sugerido || 0).toFixed(2).replace('.', ',')}</p>`
                        : coleta.modelo_preco === 'fixo_negociavel'
                            ? `<p class="text-lg font-bold text-green-700 mb-1">R$ ${Number(coleta.preco_sugerido || 0).toFixed(2).replace('.', ',')}</p><p class="text-xs text-gray-500 mb-2">Aceita outras propostas</p>`
                            : `<p class="text-sm text-blue-600 font-medium mb-2"><i class="fas fa-gavel mr-1"></i> Preço negociável</p>`;

                    const comprarBtn = coleta.modelo_preco === 'fixo'
                        ? `<button class="buy-button w-full px-4 py-2 bg-green-600 text-white font-semibold rounded-lg text-sm hover:bg-green-700 mb-2" data-collection-id="${coleta.collection_id}" data-action="aceitar"><i class="fas fa-shopping-cart mr-2"></i> Comprar</button>`
                        : coleta.modelo_preco === 'fixo_negociavel'
                            ? `<button class="buy-button w-full px-4 py-2 bg-green-600 text-white font-semibold rounded-lg text-sm hover:bg-green-700 mb-2" data-collection-id="${coleta.collection_id}" data-action="aceitar"><i class="fas fa-shopping-cart mr-2"></i> Comprar por R$ ${Number(coleta.preco_sugerido || 0).toFixed(2).replace('.', ',')}</button>
                               <button class="buy-button w-full px-4 py-2 border border-blue-500 text-blue-600 font-semibold rounded-lg text-sm hover:bg-blue-50" data-collection-id="${coleta.collection_id}" data-action="proposta"><i class="fas fa-hand-holding-usd mr-2"></i> Fazer outra proposta</button>`
                            : `<button class="buy-button w-full px-4 py-2 bg-blue-600 text-white font-semibold rounded-lg text-sm hover:bg-blue-700" data-collection-id="${coleta.collection_id}" data-action="proposta"><i class="fas fa-hand-holding-usd mr-2"></i> Enviar Proposta</button>`;

                    actionButtons = precoInfo + comprarBtn;
                }

                // Formas de pagamento
                let formasPagamentoHtml = '';
                if (coleta.formas_pagamento && !isOwnColeta) {
                    const formas = Array.isArray(coleta.formas_pagamento) ? coleta.formas_pagamento : JSON.parse(coleta.formas_pagamento || '[]');
                    if (formas.length > 0) {
                        const labels = { pix: 'PIX', transferencia: 'Transferência', boleto: 'Boleto', dinheiro: 'Dinheiro', cartao: 'Cartão' };
                        formasPagamentoHtml = `
                            <div class="popup-section">
                                <p class="popup-label">Pagamento aceito</p>
                                <p class="popup-value">${formas.map(f => labels[f] || f).join(', ')}</p>
                            </div>
                        `;
                    }
                }

                const popupContent = `
                    <div class="w-64 font-sans">
                        <div class="w-full h-24 bg-gradient-to-r from-green-100 to-green-200 rounded-t-lg flex items-center justify-center"><i class="fas fa-recycle text-green-500 text-3xl"></i></div>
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
                            ${formasPagamentoHtml}
                            
                            <div class="border-t border-gray-200 mt-3 pt-3">
                                ${actionButtons}
                            </div>
                        </div>
                    </div>
                `;

                const marker = L.marker([coleta.latitude, coleta.longitude]).addTo(mapRef.current);
                marker.bindPopup(popupContent);

                // Clique no marcador abre o painel lateral
                marker.on('click', () => {
                    if (onCardClick) onCardClick(coleta.collection_id);
                });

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

                    // Approve button (fluxo antigo)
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

                    // Buy buttons (novo fluxo de compra)
                    const buyButtons = popupElement.querySelectorAll('.buy-button');
                    buyButtons.forEach(btn => {
                        const newBtn = btn.cloneNode(true);
                        btn.parentNode.replaceChild(newBtn, btn);
                        newBtn.addEventListener('click', () => {
                            const collectionId = parseInt(newBtn.dataset.collectionId, 10);
                            const action = newBtn.dataset.action;
                            if (collectionId && onComprarColeta) {
                                onComprarColeta(collectionId, action);
                                mapRef.current.closePopup();
                            }
                        });
                    });
                });

            } else {
                console.warn(`Coleta ${coleta.collection_id} (${coleta.cliente}) sem lat/lng válidos. Não será exibida no mapa.`);
            }
        });
        setTimeout(() => mapRef.current?.invalidateSize(), 0);
    }, [coletas, onApproveCollection, onViewProfile, onComprarColeta, onCardClick]);

    return <div ref={mapContainerRef} style={{ height: '100%', width: '100%', borderRadius: '0.75rem' }} />;
};
