import { Test } from '@nestjs/testing';
import { AppModule } from './app.module';
import { ComprasService } from './compras/compras.service';
import { PagamentosService } from './pagamentos/pagamentos.service';
import { ColetasService } from './coletas/coletas.service';
import { FreteService } from './frete/frete.service';
import { MensagensService } from './mensagens/mensagens.service';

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
});
