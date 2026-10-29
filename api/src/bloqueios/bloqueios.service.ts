import {
  BadRequestException,
  Injectable,
  Logger,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import {
  AuditoriaService,
  type OrigemRequisicao,
} from '../auditoria/auditoria.service';
import { BloquearDto } from './dto/bloquear.dto';

/** Quanto tempo a resposta "a tabela existe?" vale antes de ser refeita. */
const VALIDADE_DA_CONSULTA_MS = 60_000;

/**
 * Bloqueio de pessoas (diretriz 1.2 da Apple).
 *
 * O bloqueio é SÓ DE MENSAGEM. As mensagens novas da pessoa bloqueada não
 * chegam a quem bloqueou (ver MensagensService), compras e entregas em
 * andamento seguem como estão, e a pessoa bloqueada não é avisada.
 *
 * SEM A TABELA, NADA QUEBRA. Esta entrega traz a tabela `bloqueio_usuario`
 * (backend/db/migration-bloqueio.sql), e o código pode subir antes de a
 * migração rodar. Enquanto ela não existe, `disponivel()` é falso: o chat
 * ignora o bloqueio em silêncio, as rotas respondem 503 e o `GET /health` não
 * anuncia `recursos.bloqueio`, que é o que mantém o recurso desligado no
 * aplicativo. Mesmo padrão da chave de idempotência.
 */
@Injectable()
export class BloqueiosService {
  private readonly logger = new Logger(BloqueiosService.name);
  private disponibilidade: { valor: boolean; em: number } | null = null;

  constructor(
    private readonly prisma: PrismaService,
    private readonly auditoria: AuditoriaService,
  ) {}

  /**
   * A tabela existe e responde? Guarda o resultado por um minuto: o `/health`
   * é consultado o tempo todo, e o chat consulta isto a cada leitura.
   */
  async disponivel(agora: number = Date.now()): Promise<boolean> {
    const guardada = this.disponibilidade;
    if (guardada && agora - guardada.em < VALIDADE_DA_CONSULTA_MS) {
      return guardada.valor;
    }
    let valor = false;
    try {
      await this.prisma.bloqueioUsuario.findFirst({ select: { id: true } });
      valor = true;
    } catch {
      valor = false;
    }
    this.disponibilidade = { valor, em: agora };
    return valor;
  }

  private async exigirDisponivel() {
    if (!(await this.disponivel())) {
      throw new ServiceUnavailableException(
        'O bloqueio de pessoas ainda não está disponível.',
      );
    }
  }

  /**
   * Quem esta pessoa bloqueou. NUNCA LANÇA e devolve `[]` quando a tabela não
   * existe: o chat chama isto em toda leitura, e um bloqueio sem migração não
   * pode derrubar a conversa.
   */
  async idsBloqueadosPor(usuarioId: number): Promise<number[]> {
    if (!(await this.disponivel())) return [];
    try {
      const linhas = await this.prisma.bloqueioUsuario.findMany({
        where: { bloqueadorId: usuarioId },
        select: { bloqueadoId: true },
      });
      return linhas.map((linha) => linha.bloqueadoId);
    } catch (erro) {
      this.logger.warn(
        `Falha ao ler os bloqueios do usuário ${usuarioId}: ${
          erro instanceof Error ? erro.message : String(erro)
        }`,
      );
      return [];
    }
  }

  /** `GET /bloqueios`: só os bloqueios de quem chama. */
  async listar(usuarioId: number) {
    await this.exigirDisponivel();
    const linhas = await this.prisma.bloqueioUsuario.findMany({
      where: { bloqueadorId: usuarioId },
      orderBy: { id: 'desc' },
      select: {
        bloqueadoId: true,
        criadoEm: true,
        bloqueado: { select: { nomeCompleto: true } },
      },
    });
    return {
      data: linhas.map((linha) => ({
        usuarioId: linha.bloqueadoId,
        nome: linha.bloqueado?.nomeCompleto ?? 'Usuário removido',
        bloqueadoEm: linha.criadoEm,
      })),
    };
  }

  /**
   * `POST /bloqueios`. Bloquear quem já está bloqueado responde sucesso do
   * mesmo jeito (o aplicativo pode reenviar a ação), e só a primeira vez vai
   * para a trilha.
   */
  async bloquear(
    bloqueadorId: number,
    dto: BloquearDto,
    origem?: OrigemRequisicao,
  ) {
    await this.exigirDisponivel();

    if (dto.usuarioId === bloqueadorId) {
      throw new BadRequestException('Você não pode bloquear a si mesmo.');
    }

    const alvo = await this.prisma.usuario.findUnique({
      where: { id: dto.usuarioId },
      select: { id: true, ativo: true },
    });
    if (!alvo || !alvo.ativo) {
      throw new NotFoundException('Usuário não encontrado');
    }

    // O contexto só vale se a pessoa estava de fato naquela conversa. Aceitar
    // um id qualquer deixaria quem bloqueia apontar a equipe para a conversa
    // de terceiros.
    let coletaId: number | null = null;
    if (dto.coletaId !== undefined) {
      const coleta = await this.prisma.coleta.findUnique({
        where: { id: dto.coletaId },
        select: { geradorId: true, compradorId: true, transportadoraId: true },
      });
      const participa =
        coleta &&
        [coleta.geradorId, coleta.compradorId, coleta.transportadoraId].includes(
          bloqueadorId,
        );
      if (!participa) {
        throw new BadRequestException('coletaId inválido');
      }
      coletaId = dto.coletaId;
    }

    const existente = await this.prisma.bloqueioUsuario.findUnique({
      where: {
        bloqueadorId_bloqueadoId: { bloqueadorId, bloqueadoId: alvo.id },
      },
      select: { id: true },
    });
    if (existente) {
      return { usuarioId: alvo.id, bloqueado: true };
    }

    let criado: { id: number };
    try {
      criado = await this.prisma.bloqueioUsuario.create({
        data: { bloqueadorId, bloqueadoId: alvo.id, coletaId },
        select: { id: true },
      });
    } catch (erro: any) {
      // Duas requisições juntas: a outra criou a linha entre a consulta e o
      // insert, que é o resultado desejado. Quem garante é o índice único.
      if (erro?.code === 'P2002') {
        return { usuarioId: alvo.id, bloqueado: true };
      }
      throw erro;
    }

    await this.auditoria.registrar({
      usuarioId: bloqueadorId,
      acao: 'criar',
      entidade: 'bloqueio_usuario',
      entidadeId: criado.id,
      dadosDepois: { bloqueadoId: alvo.id, coletaId },
      ...origem,
    });

    return { usuarioId: alvo.id, bloqueado: true };
  }

  /** `DELETE /bloqueios/:usuarioId`. Desbloquear quem não está bloqueado é ok. */
  async desbloquear(
    bloqueadorId: number,
    bloqueadoId: number,
    origem?: OrigemRequisicao,
  ) {
    await this.exigirDisponivel();

    const { count } = await this.prisma.bloqueioUsuario.deleteMany({
      where: { bloqueadorId, bloqueadoId },
    });

    if (count > 0) {
      await this.auditoria.registrar({
        usuarioId: bloqueadorId,
        acao: 'deletar',
        entidade: 'bloqueio_usuario',
        entidadeId: bloqueadoId,
        dadosAntes: { bloqueadoId },
        ...origem,
      });
    }
  }
}
