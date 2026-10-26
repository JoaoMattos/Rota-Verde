import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { ColetaStatus } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import {
  AuditoriaService,
  type OrigemRequisicao,
} from '../auditoria/auditoria.service';
import { RegistrarPosicaoDto } from './dto/registrar-posicao.dto';

/**
 * Passado este tempo sem posição nova, o comprador recebe a última com o aviso
 * de que está desatualizada, em vez de um caminhão parado que parece andar.
 */
export const VALIDADE_MS = 10 * 60_000;

/**
 * Envio que chega antes disto do anterior não é gravado (e não é erro). O
 * aplicativo manda de 15 em 15 segundos; um cliente em laço ou duas
 * instâncias não podem transformar a linha única em uma escrita por
 * milissegundo.
 */
export const INTERVALO_MINIMO_MS = 3_000;

/** O horário que o aparelho informa pode ter este atraso, e este adianto. */
const ATRASO_ACEITO_MS = 10 * 60_000;
const ADIANTO_ACEITO_MS = 60_000;

export interface PosicaoDaCarga {
  compartilhando: boolean;
  latitude?: number;
  longitude?: number;
  precisaoM?: number | null;
  registradaEm?: Date;
  atualizadoEm?: Date;
  /** Passou de [VALIDADE_MS] sem posição nova. */
  desatualizada?: boolean;
}

/**
 * A posição da carga em trânsito (issue #75).
 *
 * QUEM ESCREVE: só a transportadora **desta** coleta, e só com a coleta
 * `em_transito`. QUEM LÊ: o comprador da coleta e a própria transportadora.
 * O vendedor não: a carga já não é dele, e dado de localização de uma pessoa
 * só vai a quem precisa dele. Nenhuma rota devolve a posição de coleta alheia,
 * nem para confirmar que ela existe: quem não participa recebe 403.
 *
 * Todas as regras de privacidade (uma linha por coleta, sobrescrita, sem
 * histórico, apagada ao sair de trânsito) estão explicadas no cabeçalho do
 * modelo `ColetaPosicao` em schema.prisma.
 */
@Injectable()
export class PosicaoService {
  private readonly logger = new Logger(PosicaoService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly auditoria: AuditoriaService,
  ) {}

  /**
   * Guarda a posição. Devolve `gravada: false` quando o envio chegou antes do
   * intervalo mínimo (nada foi escrito, e isso não é falha).
   */
  async registrar(
    usuarioId: number,
    coletaId: number,
    dto: RegistrarPosicaoDto,
    origem?: OrigemRequisicao,
  ): Promise<{ gravada: boolean }> {
    const coleta = await this.buscarColeta(coletaId);

    if (coleta.transportadoraId !== usuarioId) {
      throw new ForbiddenException(
        'Só a transportadora desta carga envia a posição.',
      );
    }
    if (coleta.status !== ColetaStatus.em_transito) {
      // A linha de uma coleta que já saiu de trânsito não deve nascer nem
      // sobreviver: aproveita para varrer.
      await this.varrer();
      throw new ConflictException(
        'A posição só é enviada com a carga em trânsito.',
      );
    }

    const agora = new Date();
    const registradaEm = this.lerHorario(dto.registradaEm, agora);

    const atual = await this.prisma.coletaPosicao.findUnique({
      where: { coletaId },
    });
    if (
      atual &&
      atual.transportadoraId === usuarioId &&
      agora.getTime() - atual.atualizadoEm.getTime() < INTERVALO_MINIMO_MS
    ) {
      return { gravada: false };
    }

    await this.prisma.coletaPosicao.upsert({
      where: { coletaId },
      create: {
        coletaId,
        transportadoraId: usuarioId,
        latitude: dto.latitude,
        longitude: dto.longitude,
        precisaoM: dto.precisaoM ?? null,
        registradaEm,
        consentimentoVersao: dto.consentimento,
      },
      update: {
        transportadoraId: usuarioId,
        latitude: dto.latitude,
        longitude: dto.longitude,
        precisaoM: dto.precisaoM ?? null,
        registradaEm,
        consentimentoVersao: dto.consentimento,
      },
    });

    // O começo do compartilhamento entra na trilha, **sem coordenada**: o
    // aceite (quem, quando, qual texto) precisa sobreviver à linha, que é
    // apagada ao fim da viagem.
    if (!atual) {
      await this.auditoria.registrar({
        usuarioId,
        acao: 'criar',
        entidade: 'posicao_coleta',
        entidadeId: coletaId,
        dadosDepois: { consentimento: dto.consentimento },
        ...origem,
      });
    }

    await this.varrer();
    return { gravada: true };
  }

  /**
   * A posição que o comprador (ou a transportadora) vê. Nunca lança por falta
   * de posição: "não está compartilhando" é uma resposta, e o comprador a
   * consulta de tempos em tempos.
   */
  async consultar(usuarioId: number, coletaId: number): Promise<PosicaoDaCarga> {
    const coleta = await this.buscarColeta(coletaId);

    if (
      coleta.compradorId !== usuarioId &&
      coleta.transportadoraId !== usuarioId
    ) {
      throw new ForbiddenException(
        'Só o comprador e a transportadora desta carga veem a posição.',
      );
    }

    if (coleta.status !== ColetaStatus.em_transito) {
      await this.varrer();
      return { compartilhando: false };
    }

    const linha = await this.prisma.coletaPosicao.findUnique({
      where: { coletaId },
    });
    if (!linha) return { compartilhando: false };

    // A coleta trocou de transportadora (a anterior foi recusada e outra
    // aceitou): a posição é de quem já não leva a carga.
    if (linha.transportadoraId !== coleta.transportadoraId) {
      await this.prisma.coletaPosicao.deleteMany({ where: { coletaId } });
      return { compartilhando: false };
    }

    const agora = Date.now();
    return {
      compartilhando: true,
      latitude: linha.latitude,
      longitude: linha.longitude,
      precisaoM: linha.precisaoM,
      registradaEm: linha.registradaEm,
      atualizadoEm: linha.atualizadoEm,
      desatualizada: agora - linha.atualizadoEm.getTime() > VALIDADE_MS,
    };
  }

  /**
   * A transportadora para de compartilhar: a posição é apagada na hora. Pode
   * ser chamada de novo sem erro (parar o que já parou).
   */
  async parar(
    usuarioId: number,
    coletaId: number,
    origem?: OrigemRequisicao,
  ): Promise<{ ok: true }> {
    const coleta = await this.buscarColeta(coletaId);

    if (coleta.transportadoraId !== usuarioId) {
      throw new ForbiddenException(
        'Só a transportadora desta carga para o compartilhamento.',
      );
    }

    const { count } = await this.prisma.coletaPosicao.deleteMany({
      where: { coletaId },
    });
    if (count > 0) {
      await this.auditoria.registrar({
        usuarioId,
        acao: 'deletar',
        entidade: 'posicao_coleta',
        entidadeId: coletaId,
        dadosDepois: { motivo: 'a transportadora parou de compartilhar' },
        ...origem,
      });
    }
    return { ok: true };
  }

  private async buscarColeta(coletaId: number) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
      select: {
        ativo: true,
        status: true,
        compradorId: true,
        transportadoraId: true,
      },
    });
    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }
    return coleta;
  }

  /**
   * O horário do aparelho, se for plausível. Sem horário vale o de agora; com
   * horário fora do prazo, **recusa**: aceitar uma leitura velha como se fosse
   * de agora mostraria ao comprador um caminhão onde ele já não está.
   */
  private lerHorario(valor: string | undefined, agora: Date): Date {
    if (!valor) return agora;
    const lido = new Date(valor);
    const t = lido.getTime();
    if (
      Number.isNaN(t) ||
      t > agora.getTime() + ADIANTO_ACEITO_MS ||
      t < agora.getTime() - ATRASO_ACEITO_MS
    ) {
      throw new BadRequestException(
        'O horário da posição está fora do prazo aceito (até 10 minutos atrás).',
      );
    }
    return lido;
  }

  /**
   * Apaga a posição de toda coleta que já não está em trânsito. NUNCA LANÇA:
   * é limpeza, e uma falha aqui não pode derrubar o envio nem a consulta que a
   * chamou. A falha vai ao log, que é como se descobre que a limpeza tem furo.
   */
  async varrer(): Promise<void> {
    try {
      await this.prisma.coletaPosicao.deleteMany({
        where: { coleta: { is: { status: { not: ColetaStatus.em_transito } } } },
      });
    } catch (erro) {
      this.logger.warn(
        `Falha ao varrer posições de coletas fora de trânsito: ${
          erro instanceof Error ? erro.message : String(erro)
        }`,
      );
    }
  }
}
