import { Injectable } from '@nestjs/common';
import { LogAcao, Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { extrairRoles } from '../auth/roles';
import { ConsultarAuditoriaDto } from './dto/consultar-admin.dto';
import { montarCsv } from './csv';
import { contarPorFaixa, ultimasHoras } from './periodo';

const ACOES_VALIDAS = Object.values(LogAcao) as string[];

/** Teto de linhas por exportação. Passou disso, filtre por período. */
export const LIMITE_EXPORTACAO = 10_000;

const PAGINA_PADRAO = 1;
const TAMANHO_PADRAO = 50;

/**
 * Converte a lista `login,criar` em ações válidas. O que não for ação conhecida
 * é descartado: filtrar por uma ação que não existe devolveria tudo ou nada
 * conforme o operador, e nenhum dos dois é a intenção de quem digitou.
 */
export function lerAcoes(bruto?: string): LogAcao[] {
  if (!bruto) return [];
  return bruto
    .split(',')
    .map((a) => a.trim())
    .filter((a) => ACOES_VALIDAS.includes(a)) as LogAcao[];
}

/**
 * Consulta e exportação da trilha de auditoria.
 *
 * Só LÊ. Quem escreve na trilha é o AuditoriaService, nos pontos onde a ação
 * acontece; misturar leitura e escrita aqui faria a tela de consulta
 * depender das regras de gravação.
 */
@Injectable()
export class AdminAuditoriaService {
  constructor(private readonly prisma: PrismaService) {}

  /** Ids de quem tem o papel `admin`. Usado só pelo filtro "ações de administrador". */
  private async idsDeAdministradores(): Promise<number[]> {
    // `roles` é uma coluna Json que a aplicação grava como TEXTO JSON (veja
    // `extrairRoles`), então o filtro por conteúdo no banco não é confiável
    // entre os dois formatos que existem gravados. A lista de usuários com
    // papel é pequena; filtrar aqui é a escolha que não depende do formato.
    const candidatos = await this.prisma.usuario.findMany({
      where: { ativo: true },
      select: { id: true, roles: true },
    });
    return candidatos
      .filter((u) => extrairRoles(u.roles).includes('admin'))
      .map((u) => u.id);
  }

  private async montarFiltro(
    f: ConsultarAuditoriaDto,
    agora: Date,
  ): Promise<Prisma.LogAuditoriaWhereInput> {
    const desde = f.desde
      ? new Date(f.desde)
      : new Date(agora.getTime() - 24 * 3_600_000);
    const ate = f.ate ? new Date(f.ate) : agora;

    const e: Prisma.LogAuditoriaWhereInput[] = [
      { criadoEm: { gte: desde, lte: ate } },
    ];

    const acoes = lerAcoes(f.acoes);
    if (acoes.length > 0) e.push({ acao: { in: acoes } });
    if (f.entidade) e.push({ entidade: f.entidade });
    if (f.ip) e.push({ ipAddress: { contains: f.ip } });
    if (f.ator) {
      e.push({
        usuario: {
          OR: [
            { nomeCompleto: { contains: f.ator } },
            { email: { contains: f.ator } },
          ],
        },
      });
    }
    if (f.apenasFalhas) {
      e.push({
        dadosDepois: { path: '$.resultado', equals: 'falha' },
      });
    }
    if (f.apenasAdmin) {
      e.push({ usuarioId: { in: await this.idsDeAdministradores() } });
    }

    return { AND: e };
  }

  async listar(f: ConsultarAuditoriaDto, agora: Date = new Date()) {
    const pagina = f.pagina ?? PAGINA_PADRAO;
    const tamanho = f.tamanho ?? TAMANHO_PADRAO;
    const where = await this.montarFiltro(f, agora);

    const [total, itens] = await Promise.all([
      this.prisma.logAuditoria.count({ where }),
      this.prisma.logAuditoria.findMany({
        where,
        orderBy: { criadoEm: 'desc' },
        skip: (pagina - 1) * tamanho,
        take: tamanho,
        include: {
          usuario: { select: { id: true, nomeCompleto: true, email: true } },
        },
      }),
    ]);

    return {
      pagina,
      tamanho,
      total,
      itens: itens.map((l) => ({
        id: l.id,
        em: l.criadoEm.toISOString(),
        acao: l.acao,
        entidade: l.entidade,
        entidadeId: l.entidadeId,
        usuario: l.usuario
          ? {
              id: l.usuario.id,
              nome: l.usuario.nomeCompleto,
              email: l.usuario.email,
            }
          : null,
        ip: l.ipAddress,
        userAgent: l.userAgent,
        dadosAntes: l.dadosAntes,
        dadosDepois: l.dadosDepois,
        falha: resultadoDe(l.dadosDepois) === 'falha',
      })),
    };
  }

  /** Cabeçalho da tela: eventos por hora nas últimas 24 h e os totais do dia. */
  async resumo(agora: Date = new Date()) {
    const horas = ultimasHoras(24, agora);
    const desde = horas[0].inicio;

    const [registros, porAcao] = await Promise.all([
      this.prisma.logAuditoria.findMany({
        where: { criadoEm: { gte: desde } },
        select: {
          criadoEm: true,
          acao: true,
          dadosDepois: true,
          usuarioId: true,
        },
        take: 50_000,
      }),
      this.prisma.logAuditoria.groupBy({
        by: ['acao'],
        where: { criadoEm: { gte: desde } },
        _count: { _all: true },
      }),
    ]);

    const falhas = registros.filter(
      (r) => resultadoDe(r.dadosDepois) === 'falha',
    );
    const admins = new Set(await this.idsDeAdministradores());

    const contagemPorAcao: Record<string, number> = {};
    for (const a of ACOES_VALIDAS) contagemPorAcao[a] = 0;
    for (const linha of porAcao)
      contagemPorAcao[linha.acao] = linha._count._all;

    return {
      geradoEm: agora.toISOString(),
      horas: horas.map((h) => h.inicio.toISOString()),
      eventosPorHora: contarPorFaixa(
        registros.map((r) => r.criadoEm),
        horas,
      ),
      falhasPorHora: contarPorFaixa(
        falhas.map((r) => r.criadoEm),
        horas,
      ),
      totais: {
        eventos: registros.length,
        falhasDeSeguranca: falhas.length,
        acoesDeAdministrador: registros.filter(
          (r) => r.usuarioId !== null && admins.has(r.usuarioId),
        ).length,
      },
      porAcao: contagemPorAcao,
    };
  }

  /** CSV com as mesmas linhas da tela, até o teto de exportação. */
  async exportar(f: ConsultarAuditoriaDto, agora: Date = new Date()) {
    const where = await this.montarFiltro(f, agora);
    const itens = await this.prisma.logAuditoria.findMany({
      where,
      orderBy: { criadoEm: 'desc' },
      take: LIMITE_EXPORTACAO,
      include: { usuario: { select: { id: true, email: true } } },
    });

    const csv = montarCsv(
      [
        'id',
        'quando',
        'acao',
        'entidade',
        'entidade_id',
        'usuario_id',
        'usuario_email',
        'ip',
        'navegador',
        'resultado',
      ],
      itens.map((l) => [
        l.id,
        l.criadoEm,
        l.acao,
        l.entidade,
        l.entidadeId,
        l.usuarioId,
        l.usuario?.email ?? '',
        l.ipAddress ?? '',
        l.userAgent ?? '',
        resultadoDe(l.dadosDepois) ?? '',
      ]),
    );

    return {
      csv,
      linhas: itens.length,
      truncado: itens.length >= LIMITE_EXPORTACAO,
    };
  }
}

/** `dadosDepois.resultado`, quando o evento o informa (login, por exemplo). */
function resultadoDe(dados: unknown): string | null {
  if (dados && typeof dados === 'object' && 'resultado' in dados) {
    const r = (dados as { resultado?: unknown }).resultado;
    return typeof r === 'string' ? r : null;
  }
  return null;
}
