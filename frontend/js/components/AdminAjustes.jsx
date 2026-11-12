// ===================================================================
// ADMINISTRAÇÃO — Ajustes
//
// A configuração que está VALENDO, lida da própria fonte (constantes do
// código e variáveis do ambiente). Somente leitura de propósito: nenhuma
// destas regras mora no banco, e um campo que "editasse" a taxa gravaria um
// número que o cálculo não lê. Ver admin-ajustes.service.ts.
// ===================================================================

const AdminListaDeRegras = ({ titulo, regras }) => (
    <section className="adm-p">
        <div className="adm-ph">{titulo}</div>
        <div className="adm-pad">
            {regras.map(r => (
                <div key={r.regra} className="adm-regra"><span>{r.regra}</span><b>{r.valor}</b></div>
            ))}
        </div>
    </section>
);

const AdminAjustes = ({ user, aoAbrirConta }) => {
    const estado = useAdminDados(() => fakeApi.getAdminAjustes(), 0, []);
    const pagamento = useAdminDados(() => fakeApi.getProvedorPagamento(), 0, []);
    const documentos = useAdminDados(() => fakeApi.getProvedorDocumentos(), 0, []);
    const d = estado.dados;
    const reg = d ? d.registroRequisicoes : null;

    return (
        <main className="adm-main">
            <AdminTopo titulo="Ajustes" user={user} estado={estado} />
            <AdminErro erro={estado.erro} />

            <div className="adm-banner" role="note"><div>
                <b>SOMENTE LEITURA.</b> Estes valores estão no código e nas variáveis do servidor, não no banco.
                Mudar um deles é uma alteração de código revisada e publicada pela Dev; esta tela mostra o que está valendo agora.
            </div></div>

            {!d ? <div className="adm-skel">{estado.erro ? 'Sem dados.' : 'Carregando…'}</div> : (
                <React.Fragment>
                    <section className="adm-two">
                        <div className="adm-stack">
                            <AdminListaDeRegras titulo="Comissões" regras={d.regrasFinanceiras} />
                            <AdminListaDeRegras titulo="Prazos" regras={d.prazos} />
                            <AdminListaDeRegras titulo="Limites" regras={d.limites} />
                        </div>
                        <div className="adm-stack">
                            <section className="adm-p">
                                <div className="adm-ph">Administradores <small>{d.administradores.length}</small></div>
                                <div className="adm-pad">
                                    {d.administradores.map(a => (
                                        <div key={a.id} className="adm-regra">
                                            <span><AdminPessoa pessoa={a} aoAbrir={aoAbrirConta} /><small className="t-m" style={{ display: 'block' }}>{a.email}</small></span>
                                            {a.ativo ? <span className="adm-tag g">ativa</span> : <span className="adm-tag r">suspensa</span>}
                                        </div>
                                    ))}
                                </div>
                                <p className="adm-src" style={{ padding: '0 16px 12px' }}>
                                    Para dar ou tirar acesso de administrador: tela Contas → a conta → "Acesso de administrador", com motivo.
                                    Sempre fica ao menos um administrador ativo, e ninguém retira o próprio acesso.
                                </p>
                            </section>
                            <section className="adm-p">
                                <div className="adm-ph">Segurança</div>
                                <div className="adm-pad">
                                    {d.seguranca.map(s => (
                                        <div key={s.item} className="adm-regra">
                                            <span>{s.item}<small className="t-m" style={{ display: 'block' }}>{s.detalhe}</small></span>
                                            {s.ok ? <span className="adm-tag g">ok</span> : <span className="adm-tag a">pendente</span>}
                                        </div>
                                    ))}
                                </div>
                            </section>
                        </div>
                    </section>

                    <section className="adm-two">
                        <section className="adm-p">
                            <div className="adm-ph">Registro de chamadas à API</div>
                            <div className="adm-pad">
                                <div className="adm-regra"><span>Situação</span>{reg && reg.ativo ? <span className="adm-tag g">gravando</span> : <span className="adm-tag r">pausado</span>}</div>
                                <div className="adm-regra"><span>O que entra</span><b className="texto">{reg ? reg.politica : '—'}</b></div>
                                <div className="adm-regra"><span>Guardado por</span><b>{reg ? `${reg.retencaoDias} dias` : '—'}</b></div>
                                <div className="adm-regra"><span>Variáveis</span><b style={{ whiteSpace: 'normal', textAlign: 'right' }}>LOG_REQUISICOES_TODAS, LOG_REQUISICOES_RETENCAO_DIAS</b></div>
                                {reg && reg.ultimoErro ? <div className="adm-regra"><span>Último erro</span><b className="texto t-r">{reg.ultimoErro}</b></div> : null}
                            </div>
                        </section>
                        <section className="adm-p">
                            <div className="adm-ph">Provedores</div>
                            <div className="adm-pad">
                                <div className="adm-regra">
                                    <span>Pagamento<small className="t-m" style={{ display: 'block' }}>{pagamento.dados ? pagamento.dados.aviso : ''}</small></span>
                                    {pagamento.dados ? <span className={`adm-tag ${pagamento.dados.simulado ? 'a' : 'g'}`}>{pagamento.dados.nome || pagamento.dados.provedor}</span> : <b>—</b>}
                                </div>
                                <div className="adm-regra">
                                    <span>Documentos fiscais (NF-e e MTR)<small className="t-m" style={{ display: 'block' }}>{documentos.dados ? documentos.dados.aviso : ''}</small></span>
                                    {documentos.dados ? <span className={`adm-tag ${documentos.dados.simulado ? 'a' : 'g'}`}>{documentos.dados.nome || documentos.dados.provedor}</span> : <b>—</b>}
                                </div>
                            </div>
                        </section>
                    </section>

                    <section className="adm-p">
                        <div className="adm-ph">Papéis que o painel pode dar ou tirar <small>o de administrador exige motivo</small></div>
                        <div className="adm-pad">
                            {d.papeisEditaveis.map(p => <span key={p} className="adm-tag x" style={{ marginRight: 6 }}>{ADM_PAPEIS[p] || p}</span>)}
                        </div>
                    </section>

                    <section className="adm-p">
                        <div className="adm-ph">Ambiente</div>
                        <div className="adm-kv">
                            <div><span>Site</span><b>{admAmbienteDoSite()}</b></div>
                            <div><span>NODE_ENV da API</span><b>{d.ambiente.nodeEnv}</b></div>
                            <div><span>Serviço no Render</span><b>{d.ambiente.servico || '—'}</b></div>
                            <div><span>Versão publicada (commit)</span><b>{d.ambiente.commit || '—'}</b></div>
                            <div><span>Endereço da API</span><b>{API_BASE_URL}</b></div>
                        </div>
                    </section>
                </React.Fragment>
            )}
        </main>
    );
};
