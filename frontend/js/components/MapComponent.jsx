// ===================================================================
// COMPONENTE DO MAPA (Leaflet)
//
// UM MARCADOR POR EMPRESA, e não um por resíduo (issue #35).
//
// O card de resíduo usa a localização da empresa, então os resíduos de uma
// mesma empresa caíam todos no mesmo ponto: um marcador em cima do outro, e
// só o de cima respondia ao clique. Agora as coletas são agrupadas por quem
// vende; o marcador mostra quantas ofertas há ali, e o clique entrega o grupo
// inteiro para a tela decidir o que abrir.
//
// Chave do grupo: o id de quem vende. A coleta não traz a organização
// (`company_id` chega sempre nulo: o `GET /coletas` não seleciona
// `empresaId` do gerador), e hoje cada empresa é uma conta. Quando
// Organizações existir (#33), a chave passa a ser a organização.
//
// Sem id de vendedor, o agrupamento cai para a coordenada: é o mesmo
// problema de empilhamento, e a mesma solução resolve.
// ===================================================================

const chaveDoGrupo = (coleta) => {
    if (coleta.user_id) return `vendedor:${coleta.user_id}`;
    return `ponto:${Number(coleta.latitude).toFixed(5)},${Number(coleta.longitude).toFixed(5)}`;
};

// Usado também pela GestaoDeRotas, para a lista do painel ser exatamente o
// grupo que o marcador contou.
const agruparColetasPorVendedor = (coletas) => {
    const grupos = new Map();
    coletas.forEach(coleta => {
        if (!coleta.latitude || !coleta.longitude) return;
        const chave = chaveDoGrupo(coleta);
        if (!grupos.has(chave)) grupos.set(chave, []);
        grupos.get(chave).push(coleta);
    });
    return grupos;
};

// Pino do design J (JPin do app): círculo verde da marca com borda branca de
// 3 px e o número de ofertas da empresa — ou, quando há uma só, o ícone do
// material dela. O selecionado cresce para 48 px e ganha o halo. Substitui o
// pino azul padrão do Leaflet e o contador em tooltip (rv-contador-ofertas).
//
// É um divIcon: HTML puro, pintado pelos tokens (css/j-componentes.css), e
// fica no painel de marcadores, fora do filtro de inversão do tema escuro.
const iconeDoPino = (grupo, selecionado) => {
    const tamanho = selecionado ? 48 : 38;
    const conteudo = grupo.length > 1
        ? String(grupo.length > 99 ? '99+' : grupo.length)
        : `<span class="j-ico">${materialJ((grupo[0].materiais || [])[0]).icone}</span>`;
    return L.divIcon({
        className: 'j-pin-icone',
        html: `<div class="j-pin ${selecionado ? 'j-pin--sel' : ''}">${conteudo}</div>`,
        iconSize: [tamanho, tamanho],
        iconAnchor: [tamanho / 2, tamanho / 2]
    });
};

const MapComponent = ({ coletas, onGrupoClick, grupoSelecionado }) => {
    const mapContainerRef = useRef(null);
    const mapRef = useRef(null);

    useEffect(() => {
        if (mapContainerRef.current && !mapRef.current) {
            mapRef.current = L.map(mapContainerRef.current, { zoomControl: false }).setView([-19.9167, -43.9345], 12);
            // Zoom no canto direito: o canto esquerdo é do painel de ofertas.
            L.control.zoom({ position: 'topright' }).addTo(mapRef.current);
            // O basemap do CARTO passou a exigir chave e carimbava "API KEY REQUIRED"
            // sobre cada tile. O tile padrao do OpenStreetMap e livre e dispensa chave.
            L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', { attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors', maxZoom: 19 }).addTo(mapRef.current);
        }
        mapRef.current.eachLayer(layer => { if (layer instanceof L.Marker) mapRef.current.removeLayer(layer); });

        const disponiveis = coletas.filter(c => {
            const status = (c.status || '').toLowerCase();
            return status === 'pendente' || status === 'negociando';
        });

        agruparColetasPorVendedor(disponiveis).forEach((grupo, chave) => {
            // O ponto do grupo é o da primeira oferta: todas usam o endereço
            // da empresa. Se uma empresa tiver ofertas em endereços diferentes,
            // todas continuam alcançáveis pela lista, cada uma com o próprio
            // endereço escrito.
            const { latitude, longitude } = grupo[0];
            const selecionado = chave === grupoSelecionado;
            const marker = L.marker([latitude, longitude], {
                icon: iconeDoPino(grupo, selecionado),
                zIndexOffset: selecionado ? 1000 : 0,
                title: grupo.length > 1
                    ? `${grupo[0].company_name || 'Empresa'} — ${grupo.length} ofertas`
                    : (grupo[0].company_name || 'Oferta'),
                alt: grupo.length > 1
                    ? `${grupo[0].company_name || 'Empresa'}, ${grupo.length} ofertas`
                    : `${grupo[0].company_name || 'Empresa'}, 1 oferta`,
                keyboard: true
            }).addTo(mapRef.current);

            marker.on('click', () => { if (onGrupoClick) onGrupoClick(chave); });
        });
        setTimeout(() => mapRef.current?.invalidateSize(), 0);
    }, [coletas, onGrupoClick, grupoSelecionado]);

    // O mapa ocupa a área toda, sem cantos: no app ele é a "casa", e o
    // conteúdo aparece em painéis de vidro por cima dele.
    return <div ref={mapContainerRef} style={{ height: '100%', width: '100%' }} />;
};
