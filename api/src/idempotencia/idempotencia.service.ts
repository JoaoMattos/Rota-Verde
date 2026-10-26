import { Injectable, Logger } from '@nestjs/common';
import { createHash } from 'crypto';
import { PrismaService } from '../prisma/prisma.service';

/** Quanto tempo o servidor lembra de uma chave (e da resposta que deu a ela). */
export const VALIDADE_DA_CHAVE_MS = 24 * 60 * 60_000;

/**
 * Uma reserva `em_andamento` mais velha que isto é de uma requisição que
 * morreu no meio (o processo caiu, a hospedagem reiniciou): a chave é
 * liberada para a próxima tentativa, em vez de ficar travada por 24 horas.
 */
export const ABANDONO_EM_ANDAMENTO_MS = 5 * 60_000;

/** Resposta maior que isto não é guardada inteira (ver `guardavel`). */
export const LIMITE_DA_RESPOSTA = 200_000;

const FORMATO_DA_CHAVE = /^[A-Za-z0-9_-]{16,64}$/;

export type Reserva =
  /** Primeira vez que esta chave aparece: execute e depois `concluir`. */
  | { tipo: 'nova'; id: number }
  /** A operação já foi feita com esta chave: devolva o que foi devolvido. */
  | { tipo: 'repetida'; status: number; corpo: unknown }
  /** A original ainda está rodando: peça para tentar de novo em instantes. */
  | { tipo: 'em_andamento' }
  /** A chave já foi usada em OUTRA requisição: é erro do cliente. */
  | { tipo: 'conflito' }
  /**
   * Sem como lembrar (a tabela não existe ou o banco falhou): execute como se
   * não houvesse chave. Nunca derruba a requisição.
   */
  | { tipo: 'desligada' };

/**
 * Chave de idempotência das operações do aplicativo (issue #77).
 *
 * O aplicativo guarda numa fila o que a pessoa fez sem sinal e reenvia quando
 * a conexão volta. Se a conexão cair **depois** de o servidor executar e
 * **antes** de a resposta chegar, o reenvio repetiria a operação: uma mensagem
 * duplicada, uma proposta em dobro. Cada ação da fila leva um código único
 * (`Idempotency-Key`); o primeiro envio executa, e qualquer repetição recebe
 * **a mesma resposta**, sem executar de novo.
 *
 * A chave é **por usuário**: a mesma chave de duas pessoas não colide, e
 * ninguém lê a resposta guardada de outra. Só vale com a mesma requisição
 * (método, caminho e corpo): chave reaproveitada com outro corpo é recusada.
 *
 * SEM a tabela (migração ainda não rodada) o serviço se desliga em silêncio e
 * as requisições seguem como sempre; `disponivel()` conta isso ao aplicativo
 * pelo `GET /health`, que então não enfileira o que depende de chave.
 */
@Injectable()
export class IdempotenciaService {
  private readonly logger = new Logger(IdempotenciaService.name);
  private disponibilidade: { valor: boolean; em: number } | null = null;
  private ultimaLimpeza = 0;

  constructor(private readonly prisma: PrismaService) {}

  chaveValida(valor: unknown): valor is string {
    return typeof valor === 'string' && FORMATO_DA_CHAVE.test(valor);
  }

  /** Impressão digital do corpo: a mesma requisição dá sempre o mesmo valor. */
  impressao(corpo: unknown): string {
    let texto: string;
    try {
      texto = JSON.stringify(corpo ?? null) ?? 'null';
    } catch {
      texto = 'ilegivel';
    }
    return createHash('sha256').update(texto).digest('hex');
  }

  async reservar(
    usuarioId: number,
    chave: string,
    metodo: string,
    caminho: string,
    corpo: unknown,
    agora: Date = new Date(),
  ): Promise<Reserva> {
    const dados = {
      usuarioId,
      chave,
      metodo: metodo.toUpperCase().slice(0, 10),
      caminho: caminho.slice(0, 500),
      corpoHash: this.impressao(corpo),
    };
    try {
      for (let tentativa = 0; tentativa < 2; tentativa++) {
        const criada = await this.criar(dados, agora);
        if (criada !== null) {
          void this.limparVencidas(agora);
          return { tipo: 'nova', id: criada };
        }

        const existente = await this.prisma.chaveIdempotencia.findUnique({
          where: { usuarioId_chave: { usuarioId, chave } },
        });
        // Sumiu entre a colisão e a leitura (a limpeza passou): tenta de novo.
        if (!existente) continue;

        const vencida = existente.expiraEm.getTime() <= agora.getTime();
        const abandonada =
          existente.estado === 'em_andamento' &&
          agora.getTime() - existente.criadoEm.getTime() >
            ABANDONO_EM_ANDAMENTO_MS;
        if (vencida || abandonada) {
          await this.prisma.chaveIdempotencia.deleteMany({
            where: { id: existente.id },
          });
          continue;
        }

        if (
          existente.metodo !== dados.metodo ||
          existente.caminho !== dados.caminho ||
          existente.corpoHash !== dados.corpoHash
        ) {
          return { tipo: 'conflito' };
        }
        if (existente.estado === 'concluida' && existente.status !== null) {
          return {
            tipo: 'repetida',
            status: existente.status,
            corpo: this.lerResposta(existente.resposta),
          };
        }
        return { tipo: 'em_andamento' };
      }
      return { tipo: 'em_andamento' };
    } catch (erro) {
      this.avisarFalha('reservar', erro);
      return { tipo: 'desligada' };
    }
  }

  /** Guarda o resultado: de agora em diante a chave repete esta resposta. */
  async concluir(id: number, status: number, corpo: unknown): Promise<void> {
    try {
      await this.prisma.chaveIdempotencia.update({
        where: { id },
        data: {
          estado: 'concluida',
          status,
          resposta: this.guardavel(corpo),
        },
      });
    } catch (erro) {
      // A operação já foi feita: perder o registro só significa que uma
      // repetição vai executar de novo. Não se desfaz nada por isso.
      this.avisarFalha('concluir', erro);
    }
  }

  /**
   * A requisição falhou: a chave volta a ficar livre. Um erro não é lembrado,
   * porque o cliente repete justamente para tentar de novo, e o estado do
   * mundo pode ter mudado.
   */
  async liberar(id: number): Promise<void> {
    try {
      await this.prisma.chaveIdempotencia.deleteMany({ where: { id } });
    } catch (erro) {
      this.avisarFalha('liberar', erro);
    }
  }

  /**
   * O que o `GET /health` conta ao aplicativo: a tabela existe e responde.
   * Guardado por um minuto para o health não virar uma consulta por chamada.
   */
  async disponivel(agora: number = Date.now()): Promise<boolean> {
    const guardada = this.disponibilidade;
    if (guardada && agora - guardada.em < 60_000) return guardada.valor;
    let valor = false;
    try {
      await this.prisma.chaveIdempotencia.findFirst({ select: { id: true } });
      valor = true;
    } catch {
      valor = false;
    }
    this.disponibilidade = { valor, em: agora };
    return valor;
  }

  /** Apaga as chaves vencidas, no máximo a cada dez minutos. Nunca lança. */
  async limparVencidas(agora: Date = new Date()): Promise<void> {
    if (agora.getTime() - this.ultimaLimpeza < 10 * 60_000) return;
    this.ultimaLimpeza = agora.getTime();
    try {
      await this.prisma.chaveIdempotencia.deleteMany({
        where: { expiraEm: { lte: agora } },
      });
    } catch (erro) {
      this.avisarFalha('limpar', erro);
    }
  }

  /**
   * O que fica gravado como resposta. Resposta grande (a confirmação de
   * recebimento devolve a coleta inteira, com as fotos) não cabe no banco por
   * 24 horas: guarda-se um aviso no lugar, e o cliente, que só precisa saber
   * que deu certo, recebe o mesmo código de status.
   */
  guardavel(corpo: unknown): string {
    try {
      const texto = JSON.stringify(corpo ?? null) ?? 'null';
      if (texto.length <= LIMITE_DA_RESPOSTA) return texto;
    } catch {
      // cai no aviso abaixo
    }
    return JSON.stringify({
      repetida: true,
      message:
        'A operação já foi concluída antes. A resposta original era grande ' +
        'demais para ser guardada.',
    });
  }

  private lerResposta(texto: string | null): unknown {
    if (texto === null) return null;
    try {
      return JSON.parse(texto);
    } catch {
      return null;
    }
  }

  /** `id` da linha criada, ou `null` se a chave já existia. */
  private async criar(
    dados: {
      usuarioId: number;
      chave: string;
      metodo: string;
      caminho: string;
      corpoHash: string;
    },
    agora: Date,
  ): Promise<number | null> {
    try {
      const linha = await this.prisma.chaveIdempotencia.create({
        data: {
          ...dados,
          estado: 'em_andamento',
          criadoEm: agora,
          expiraEm: new Date(agora.getTime() + VALIDADE_DA_CHAVE_MS),
        },
        select: { id: true },
      });
      return linha.id;
    } catch (erro) {
      if ((erro as { code?: string })?.code === 'P2002') return null;
      throw erro;
    }
  }

  private avisarFalha(onde: string, erro: unknown): void {
    this.logger.warn(
      `Idempotência (${onde}) indisponível, seguindo sem ela: ${
        erro instanceof Error ? erro.message : String(erro)
      }`,
    );
  }
}
