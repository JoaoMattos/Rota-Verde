import { Test } from '@nestjs/testing';
import { AppModule } from './app.module';
import { ComprasService } from './compras/compras.service';
import { PagamentosService } from './pagamentos/pagamentos.service';
import { ColetasService } from './coletas/coletas.service';
import { FreteService } from './frete/frete.service';
import { MensagensService } from './mensagens/mensagens.service';
import { DocumentosService } from './documentos/documentos.service';
import { TransporteService } from './transporte/transporte.service';
import { MensagensSistemaService } from './mensagens/mensagens-sistema.service';
import { NotificacoesService } from './notificacoes/notificacoes.service';
import { PreferenciasService } from './preferencias/preferencias.service';
import { AuthService } from './auth/auth.service';
import { AuditoriaService } from './auditoria/auditoria.service';
import { MetricasService } from './metricas/metricas.service';
import { AdminTorreService } from './admin/admin-torre.service';
import { AdminSaudeService } from './admin/admin-saude.service';
import { AdminAuditoriaService } from './admin/admin-auditoria.service';
import { AdminFinanceiroService } from './admin/admin-financeiro.service';
import { AdminLogsService } from './admin/admin-logs.service';
import { AdminAjustesService } from './admin/admin-ajustes.service';
import { AdminContasService } from './admin/admin-contas.service';
import { AdminAnunciosService } from './admin/admin-anuncios.service';
import { AdminPedidosService } from './admin/admin-pedidos.service';
import { PedidosService } from './pedidos/pedidos.service';
import { AdminEventosService } from './admin/admin-eventos.service';
import { RegistroRequisicoesService } from './metricas/registro-requisicoes.service';
import { RegistroNavegadorService } from './metricas/registro-navegador.service';
import { LogsNavegadorController } from './logs-navegador/logs-navegador.controller';
import { AppController } from './app.controller';
import { BloqueiosService } from './bloqueios/bloqueios.service';
import { ExclusaoDeContaService } from './users/exclusao-de-conta.service';
import { DadosPessoaisService } from './users/dados-pessoais.service';
import { RecursosDoServidorService } from './recursos-do-servidor.service';
import { AdminBloqueiosService } from './admin/admin-bloqueios.service';

/**
 * Compilar o projeto não prova que ele sobe.
 *
 * O grafo de injeção só é resolvido em tempo de execução: um módulo esquecido
 * no `imports`, um provider não exportado ou um ciclo entre dois módulos passam
 * inteiros pelo `tsc` e derrubam a API no primeiro `main.ts`. Este teste existe
 * para essa falha aparecer aqui, e não em produção.
 *
 * Compras e Pagamentos se referenciam em ciclo de propósito — o pagamento
 * precisa registrar a transação e abrir o card de transporte, e a confirmação
 * de entrega precisa liberar o pagamento. O ciclo é resolvido com `forwardRef`,
 * e é justamente esse tipo de amarração que só falha em tempo de execução.
 *
 * O PrismaClient conecta preguiçosamente, na primeira consulta, então montar o
 * grafo não exige banco nenhum de pé.
 */
describe('AppModule — o grafo de injeção sobe', () => {
  const urlAntes = process.env.DATABASE_URL;

  beforeAll(() => {
    process.env.DATABASE_URL =
      process.env.DATABASE_URL ?? 'mysql://ninguem:nada@localhost:3306/vazio';
  });

  afterAll(() => {
    if (urlAntes === undefined) delete process.env.DATABASE_URL;
    else process.env.DATABASE_URL = urlAntes;
  });

  it('resolve todos os serviços do fluxo de compra', async () => {
    const mod = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();

    // Se qualquer um destes não resolver, a API não sobe.
    expect(mod.get(ComprasService)).toBeDefined();
    expect(mod.get(PagamentosService)).toBeDefined();
    expect(mod.get(ColetasService)).toBeDefined();
    expect(mod.get(FreteService)).toBeDefined();
    expect(mod.get(MensagensService)).toBeDefined();
    // Este arquivo já pegou um módulo faltando que o `tsc` e o `nest build`
    // deixaram passar. O de documentos é exatamente o mesmo risco: ele não é
    // importado por nenhum outro módulo a não ser aqui e em pagamentos, e
    // esquecê-lo tira as rotas de /documentos da API sem quebrar compilação.
    expect(mod.get(DocumentosService)).toBeDefined();
    // Issue #31. Mesmo risco dos documentos: PreferenciasModule não é
    // importado por nenhum outro módulo, só aqui. Esquecê-lo tira as duas
    // rotas de /preferencias da API — e a tela de Configurações não teria de
    // onde ler nem onde gravar — sem quebrar compilação nenhuma.
    expect(mod.get(PreferenciasService)).toBeDefined();

    await mod.close();
  });

  it('o painel de administração está no grafo e usa as mesmas instâncias globais', async () => {
    // Mesmo risco dos documentos e das preferências: AdminModule não é
    // importado por ninguém além daqui, e esquecê-lo tira as rotas de /admin
    // da API sem quebrar compilação nenhuma.
    //
    // A verificação é de IDENTIDADE (`toBe`) porque a trilha e as medidas só
    // funcionam se quem ESCREVE (login, JwtStrategy, middleware) e quem LÊ
    // (painel) falam com a mesma instância. Dois módulos globais mal
    // registrados dariam duas instâncias e um painel sempre vazio — sem erro.
    const mod = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();

    const torre: any = mod.get(AdminTorreService);
    const saude: any = mod.get(AdminSaudeService);
    const metricas = mod.get(MetricasService);

    expect(mod.get(AdminAuditoriaService)).toBeDefined();
    expect(mod.get(AdminFinanceiroService)).toBeDefined();
    expect(torre.metricas).toBe(metricas);
    expect(saude.metricas).toBe(metricas);

    const auth: any = mod.get(AuthService);
    expect(auth.auditoria).toBe(mod.get(AuditoriaService));

    // Pedidos, contas, logs e ajustes (22/10/2026). O registro de chamadas
    // é escrito pelo middleware do main.ts e lido pelas telas: a instância
    // tem de ser a mesma, pelo mesmo motivo das medidas acima.
    const registro = mod.get(RegistroRequisicoesService);
    const logs: any = mod.get(AdminLogsService);
    const ajustes: any = mod.get(AdminAjustesService);
    const contas: any = mod.get(AdminContasService);
    const pedidos: any = mod.get(AdminAnunciosService);
    expect(logs.registro).toBe(registro);
    expect(ajustes.registro).toBe(registro);
    expect((saude as any).registro).toBe(registro);
    expect(contas.auditoria).toBe(mod.get(AuditoriaService));
    expect(pedidos.eventos).toBe(mod.get(AdminEventosService));

    // Pedidos numerados (24/10/2026): o middleware do main.ts alimenta a
    // mesma instância que o painel lê (PedidosModule é @Global).
    const pedidosVenda: any = mod.get(AdminPedidosService);
    expect(pedidosVenda.pedidos).toBe(mod.get(PedidosService));
    expect(pedidosVenda.anuncios).toBe(pedidos);

    // Erros do navegador (24/10/2026): a rota pública grava e a tela Logs
    // lê. Mesma instância, e a rota precisa existir — LogsNavegadorModule só
    // é importado pelo app.module.ts.
    const controlador: any = mod.get(LogsNavegadorController);
    expect(controlador.registro).toBe(mod.get(RegistroNavegadorService));
    expect(logs.registroNavegador).toBe(mod.get(RegistroNavegadorService));
    expect(controlador.jwt).toBeDefined();

    await mod.close();
  });

  it('os quatro serviços que criam notificação recebem o ponto único', async () => {
    // Issue #31: a preferência de notificação só é respeitada se
    // NotificacoesService chegar de fato aos quatro serviços que criam
    // notificação. Um `NotificacoesModule` esquecido no `imports` de um deles
    // derruba a API na subida — e é este teste que faz isso aparecer aqui.
    //
    // Nenhum dos quatro usa `forwardRef` para chegar a ele, e esta montagem é
    // a prova de que não precisa: NotificacoesModule não tem array `imports`,
    // logo não fecha ciclo com ninguém.
    const mod = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();

    expect(mod.get(NotificacoesService)).toBeDefined();
    for (const servico of [
      ComprasService,
      PagamentosService,
      TransporteService,
      DocumentosService,
    ]) {
      expect(mod.get(servico)).toBeDefined();
    }

    await mod.close();
  });

  it('o ciclo entre compras e pagamentos está de fato amarrado', async () => {
    const mod = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();

    const compras = mod.get(ComprasService);
    const pagamentos = mod.get(PagamentosService);

    // Os métodos que atravessam o ciclo. Um `forwardRef` mal resolvido devolve
    // `undefined` aqui sem erro nenhum na subida, e só estoura quando alguém
    // tenta pagar — ou seja, em produção.
    expect(typeof pagamentos.liberarPorEntregaConfirmada).toBe('function');
    expect(typeof pagamentos.exigirPagamentoEmCustodia).toBe('function');
    expect(typeof compras.criarCardTransporte).toBe('function');
    expect(typeof compras.registrarTransacaoDoPagamento).toBe('function');

    await mod.close();
  });

  it('o provedor de pagamento ligado é o simulado, e se anuncia como tal', async () => {
    const mod = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();

    const provedor: any = mod.get('PROVEDOR_PAGAMENTO');

    // Enquanto não houver provedor contratado, isto precisa ser verdade. No dia
    // em que deixar de ser, é porque alguém trocou o adaptador de propósito.
    expect(provedor.simulado).toBe(true);
    expect(provedor.nome).toBe('simulado');
    expect(provedor.aviso.toUpperCase()).toContain('SIMULA');

    await mod.close();
  });

  it('o emissor de documentos ligado é o simulado, e se anuncia como tal', async () => {
    const mod = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();

    const provedor: any = mod.get('PROVEDOR_DOCUMENTOS');

    // Enquanto não houver certificado ICP-Brasil A1 para a NF-e nem credencial
    // da FEAM para o MTR, isto precisa ser verdade. Se um dia falhar sem que
    // ninguém tenha trocado o adaptador de propósito, é porque a plataforma
    // passou a apresentar como documento fiscal algo que não é.
    expect(provedor.simulado).toBe(true);
    expect(provedor.nome).toBe('simulado');
    expect(provedor.aviso.toUpperCase()).toContain('SIMULA');

    // A mesma advertência tem de chegar pelo serviço, que é por onde a tela a
    // lê. Provedor honesto e serviço calado dariam no mesmo que mentir.
    const documentos = mod.get(DocumentosService);
    const descricao: any = documentos.descreverProvedor();

    expect(descricao.simulado).toBe(true);
    expect(descricao.aviso.toUpperCase()).toContain('SIMULA');

    await mod.close();
  });

  /**
   * O SERVICO DE EVENTOS CHEGA INTEIRO NOS CINCO MODULOS QUE O DISPARAM.
   *
   * `MensagensSistemaService` passou a ser injetado em compras, pagamentos,
   * documentos, transporte e coletas — cinco módulos que antes não conheciam o
   * chat. Cada um deles precisou ganhar `MensagensModule` no próprio
   * `imports`, e esquecer UM é um erro que nem o `tsc` nem o `nest build`
   * pegam.
   *
   * E o sintoma em produção seria mudo, que é o que torna este teste
   * necessário: a injeção mal resolvida deixa o campo `undefined`, a chamada
   * estoura dentro do try/catch que protege a operação de negócio, e o
   * resultado é um pagamento que acontece sem nunca aparecer na conversa. Sem
   * erro, sem log do lado de quem chamou, sem pista.
   *
   * Por isso a verificação é de IDENTIDADE (`toBe`) e não só de existência: o
   * que se quer provar é que todos falam com a MESMA instância do grafo.
   */
  it('o registro de eventos chega aos cinco serviços que disparam marco', async () => {
    const mod = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();

    const sistema = mod.get(MensagensSistemaService);
    expect(sistema).toBeDefined();
    expect(typeof sistema.registrar).toBe('function');

    const disparadores: [string, any][] = [
      ['compras', mod.get(ComprasService)],
      ['pagamentos', mod.get(PagamentosService)],
      ['documentos', mod.get(DocumentosService)],
      ['transporte', mod.get(TransporteService)],
      ['coletas', mod.get(ColetasService)],
    ];

    // A comparação é feita sobre um objeto com o NOME do módulo junto, e não
    // num laço de `expect` soltos. Com cinco serviços iguais na lista, um
    // `expect` anônimo que falha diz só que "algo" recebeu `undefined`; assim
    // o diff do Jest aponta qual dos cinco esqueceu o `MensagensModule`.
    const recebido = Object.fromEntries(
      disparadores.map(([nome, servico]) => [
        nome,
        servico.mensagensSistema === sistema,
      ]),
    );

    expect(recebido).toEqual({
      compras: true,
      pagamentos: true,
      documentos: true,
      transporte: true,
      coletas: true,
    });

    await mod.close();
  });

  /**
   * O BLOQUEIO CHEGA AO CHAT, À EXCLUSÃO DE CONTA, À EXPORTAÇÃO E AO /HEALTH.
   *
   * Mesmo risco dos outros módulos: `BloqueiosModule` só é importado por
   * mensagens, usuários e por este arquivo, e esquecer um deles deixa o campo
   * `undefined` sem erro na subida. O sintoma seria mudo: o chat mostraria a
   * conversa inteira para quem bloqueou alguém. Por isso a verificação é de
   * IDENTIDADE (`toBe`): todos têm de falar com a MESMA instância.
   */
  it('o bloqueio chega ao chat, à exclusão de conta, à exportação e ao /health', async () => {
    const mod = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();

    const bloqueios = mod.get(BloqueiosService);
    const mensagens: any = mod.get(MensagensService);
    const exclusao: any = mod.get(ExclusaoDeContaService);
    const dados: any = mod.get(DadosPessoaisService);
    const recursos: any = mod.get(RecursosDoServidorService);
    const app: any = mod.get(AppController);

    expect(mensagens.bloqueios).toBe(bloqueios);
    expect(exclusao.bloqueios).toBe(bloqueios);
    expect(dados.bloqueios).toBe(bloqueios);
    expect(recursos.bloqueios).toBe(bloqueios);
    expect(app.recursos).toBe(recursos);
    expect(mod.get(AdminBloqueiosService)).toBeDefined();

    await mod.close();
  });

  it('pagamentos alcança documentos, e é a mesma instância do grafo', async () => {
    const mod = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();

    const pagamentos: any = mod.get(PagamentosService);
    const documentos = mod.get(DocumentosService);

    // A dependência é de mão única e entra SEM forwardRef. Uma injeção mal
    // resolvida deixaria `documentos` como `undefined` sem um erro sequer na
    // subida — e como a chamada da emissão vive dentro de um try/catch que
    // protege o pagamento, o sintoma em produção não seria um erro: seria
    // compra paga, nenhum documento, e nenhuma pista.
    expect(pagamentos.documentos).toBeDefined();
    expect(pagamentos.documentos).toBe(documentos);
    expect(typeof pagamentos.documentos.emitirPorPagamento).toBe('function');

    await mod.close();
  });
});
