import { Injectable, Logger, Optional } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { MetricasService } from '../metricas/metricas.service';
import { RegistroRequisicoesService } from '../metricas/registro-requisicoes.service';

export type EstadoServico = 'ok' | 'atencao' | 'erro' | 'simulado';

/** Acima disto o banco responde devagar o bastante para merecer atenção. */
const LIMITE_LATENCIA_BANCO_MS = 500;
/** Mais de 2% de 5xx na última hora é sinal, não ruído. */
const LIMITE_TAXA_ERROS = 0.02;

/** Tabelas onde o projeto grava arquivo como base64 (Pendências e Decisões). */
// `material` entrou com as fotos do anúncio (RF09), gravadas no mesmo formato.
const TABELAS_COM_BASE64 = ['mensagem', 'coleta', 'documento', 'material'];

/** `COUNT`/`SUM` do MySQL voltam como bigint ou Decimal conforme o driver. */
function numero(valor: unknown): number {
  const n = Number(valor ?? 0);
  return Number.isFinite(n) ? n : 0;
}

/**
 * A tela "Saúde": o que o sistema consegue dizer de si mesmo.
 *
 * REGRA: cada verificação falha sozinha. Um `SHOW STATUS` negado pela
 * hospedagem não pode derrubar a tela inteira — e uma tela de saúde que some
 * justamente quando algo está errado é pior do que não ter a tela. Cada bloco
 * devolve `{ estado: 'erro', detalhe }` em vez de lançar.
 *
 * O que NÃO está aqui, de propósito: disponibilidade de 30 dias, histórico de
 * latência e uso de CPU. A API não guarda nada disso (veja `MetricasService`),
 * e desenhar o número sem ter de onde tirá-lo seria mentir.
 */
@Injectable()
export class AdminSaudeService {
  private readonly logger = new Logger(AdminSaudeService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly metricas: MetricasService,
    // Opcional só para os testes antigos, que montam o serviço sem ele; no
    // grafo do Nest ele sempre chega (MetricasModule é global).
    @Optional() private readonly registro?: RegistroRequisicoesService,
  ) {}

  async verificar(agora: Date = new Date()) {
    const [banco, atividade] = await Promise.all([
      this.banco(),
      this.atividadeDasUltimas24h(agora),
    ]);

    const medidas = this.metricas.resumoUltimaHora();
    const api = {
      estado: (medidas.taxaErros > LIMITE_TAXA_ERROS
        ? 'atencao'
        : 'ok') as EstadoServico,
      iniciadoEm: this.metricas.iniciadoEm.toISOString(),
      uptimeSegundos: Math.round(process.uptime()),
      p95Ms: medidas.p95Ms === null ? null : Math.round(medidas.p95Ms),
      requisicoesNaHora: medidas.requisicoes,
      erros5xxNaHora: medidas.erros5xx,
      taxaErros5xx: medidas.taxaErros,
      versaoNode: process.version,
      memoriaMb: Math.round(process.memoryUsage().rss / 1_048_576),
      ambiente: process.env.NODE_ENV ?? 'desenvolvimento',
      servico: process.env.RENDER_SERVICE_NAME ?? null,
      commit: process.env.RENDER_GIT_COMMIT
        ? process.env.RENDER_GIT_COMMIT.slice(0, 7)
        : null,
    };

    return {
      geradoEm: agora.toISOString(),
      api,
      banco,
      provedores: atividade.provedores,
      documentos24h: atividade.documentos,
      pagamentos24h: atividade.pagamentos,
      rotasMaisLentas: this.metricas.rotasMaisLentas(8),
      registroRequisicoes: this.registro?.estado() ?? null,
      armazenamento: this.armazenamento(banco),
      // O front lê o endereço da API de uma constante (frontend/js/api.js) e é
      // ele quem sabe se os três ambientes apontam para o mesmo lugar. A API
      // só pode dizer quem ela é.
      observacoes: {
        metricasPorInstancia:
          'Medidas em memória: zeram a cada deploy ou hibernação e valem só para esta instância.',
      },
    };
  }

  private async banco() {
    try {
      const t0 = Date.now();
      await this.prisma.$queryRaw`SELECT 1`;
      const latenciaMs = Date.now() - t0;

      const tabelas = await this.prisma.$queryRaw<
        Array<{ tabela: string; bytes: unknown; linhas: unknown }>
      >(Prisma.sql`
        SELECT table_name AS tabela,
               (data_length + index_length) AS bytes,
               table_rows AS linhas
        FROM information_schema.tables
        WHERE table_schema = DATABASE()
        ORDER BY (data_length + index_length) DESC
      `);

      const lista = tabelas.map((t) => ({
        tabela: String(t.tabela).toLowerCase(),
        bytes: numero(t.bytes),
        linhas: numero(t.linhas),
      }));

      const conexoes = await this.conexoes();

      return {
        estado: (latenciaMs > LIMITE_LATENCIA_BANCO_MS
          ? 'atencao'
          : 'ok') as EstadoServico,
        latenciaMs,
        tamanhoBytes: lista.reduce((soma, t) => soma + t.bytes, 0),
        tabelas: lista.length,
        maioresTabelas: lista.slice(0, 5),
        conexoes,
      };
    } catch (erro) {
      this.logger.warn(
        `Verificação do banco falhou: ${(erro as Error).message}`,
      );
      return {
        estado: 'erro' as EstadoServico,
        detalhe: 'Não foi possível consultar o banco.',
        latenciaMs: null,
        tamanhoBytes: 0,
        tabelas: 0,
        maioresTabelas: [] as Array<{
          tabela: string;
          bytes: number;
          linhas: number;
        }>,
        conexoes: null,
      };
    }
  }

  /** Hospedagem compartilhada costuma negar SHOW STATUS; nesse caso, sem número. */
  private async conexoes(): Promise<{
    abertas: number;
    maximo: number | null;
  } | null> {
    try {
      const abertas = await this.prisma.$queryRaw<Array<{ Value: unknown }>>(
        Prisma.sql`SHOW STATUS LIKE 'Threads_connected'`,
      );
      const maximo = await this.prisma.$queryRaw<Array<{ Value: unknown }>>(
        Prisma.sql`SHOW VARIABLES LIKE 'max_connections'`,
      );
      return {
        abertas: numero(abertas[0]?.Value),
        maximo: maximo[0] ? numero(maximo[0].Value) : null,
      };
    } catch {
      return null;
    }
  }

  private armazenamento(
    banco: Awaited<ReturnType<AdminSaudeService['banco']>>,
  ) {
    const tabelas = banco.maioresTabelas;
    // `maioresTabelas` só tem as 5 maiores; para o somatório das três tabelas
    // de base64 usa-se o que veio, e a tela mostra "pelo menos". Se uma delas
    // não estiver entre as cinco maiores, é porque pesa pouco.
    const comBase64 = tabelas.filter((t) =>
      TABELAS_COM_BASE64.includes(t.tabela),
    );
    return {
      tabelasComBase64: comBase64,
      bytesComBase64: comBase64.reduce((soma, t) => soma + t.bytes, 0),
      tamanhoTotalBytes: banco.tamanhoBytes,
    };
  }

  private async atividadeDasUltimas24h(agora: Date) {
    const desde = new Date(agora.getTime() - 24 * 3_600_000);

    try {
      const [pagamentos, documentos, ultimoPagamento, ultimoDocumento] =
        await Promise.all([
          this.prisma.pagamento.groupBy({
            by: ['situacao'],
            where: { criadoEm: { gte: desde } },
            _count: { _all: true },
          }),
          this.prisma.documento.groupBy({
            by: ['situacao'],
            where: { criadoEm: { gte: desde } },
            _count: { _all: true },
          }),
          // O provedor "ligado" é o que gravou por último: a API não expõe a
          // instância injetada, e o que está no dado é o que de fato aconteceu.
          this.prisma.pagamento.findFirst({
            orderBy: { id: 'desc' },
            select: { provedor: true, simulado: true, aviso: true },
          }),
          this.prisma.documento.findFirst({
            orderBy: { id: 'desc' },
            select: {
              provedor: true,
              simulado: true,
              aviso: true,
              ambiente: true,
            },
          }),
        ]);

      const contar = (
        linhas: Array<{ situacao: string; _count: { _all: number } }>,
      ) => {
        const m: Record<string, number> = {};
        for (const l of linhas) m[l.situacao] = l._count._all;
        return m;
      };

      return {
        pagamentos: contar(pagamentos),
        documentos: contar(documentos),
        provedores: {
          pagamento: ultimoPagamento
            ? {
                ...ultimoPagamento,
                estado: estadoDoProvedor(ultimoPagamento.simulado),
              }
            : null,
          documento: ultimoDocumento
            ? {
                ...ultimoDocumento,
                estado: estadoDoProvedor(ultimoDocumento.simulado),
              }
            : null,
        },
      };
    } catch (erro) {
      this.logger.warn(
        `Leitura de atividade falhou: ${(erro as Error).message}`,
      );
      return {
        pagamentos: {} as Record<string, number>,
        documentos: {} as Record<string, number>,
        provedores: { pagamento: null, documento: null },
      };
    }
  }
}

function estadoDoProvedor(simulado: boolean): EstadoServico {
  return simulado ? 'simulado' : 'ok';
}
