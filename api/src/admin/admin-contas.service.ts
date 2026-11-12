import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { extrairRoles } from '../auth/roles';
import {
  AuditoriaService,
  OrigemRequisicao,
} from '../auditoria/auditoria.service';
import { PAPEL_ADMIN } from './papel-admin';

/** Os papéis de operação: o que a conta faz no marketplace. */
export const PAPEIS_OPERACAO = [
  'gerador',
  'comprador',
  'transportadora',
  'cooperativa',
  'empresa',
  'coordenador',
  'cooperado',
] as const;

/**
 * Papéis que o painel pode conceder ou retirar: todos os de operação e, desde
 * 24/10/2026 (pedido do João), também `admin`.
 *
 * Até então o admin só saía pelo script `npm run admin:criar`. Passou a ser
 * concedido pelo painel com quatro travas, todas em `alterarPapeis`: motivo
 * obrigatório e registrado na trilha, ninguém retira o próprio acesso, nunca
 * fica sem nenhum administrador ativo, e conta suspensa não recebe o papel.
 * O preço aceito é o risco de um administrador com a sessão roubada promover
 * outra conta — e a trilha mostra quem fez.
 */
export const PAPEIS_EDITAVEIS = [...PAPEIS_OPERACAO, PAPEL_ADMIN] as const;

export interface FiltroContas {
  busca?: string;
  papel?: string;
  situacao?: 'ativas' | 'suspensas' | 'todas';
  pagina?: number;
  tamanho?: number;
}

/** `123.456.789-00` vira `***.***.789-00`: o painel não precisa do CPF inteiro. */
export function mascararCpf(cpf: string | null | undefined): string | null {
  if (!cpf) return null;
  const digitos = cpf.replace(/\D/g, '');
  if (digitos.length !== 11) return '***';
  return `***.***.${digitos.slice(6, 9)}-${digitos.slice(9)}`;
}

/**
 * Os papéis gravados depois de uma edição pelo painel: os pedidos, sem
 * repetição, só entre os editáveis, com os de operação primeiro e `admin` no
 * fim. Pura, para ser testada sem banco.
 */
export function papeisAposEdicao(pedidos: string[]): string[] {
  const unicos = [...new Set(pedidos)];
  const operacao = unicos.filter((p) => (PAPEIS_OPERACAO as readonly string[]).includes(p));
  return unicos.includes(PAPEL_ADMIN) ? [...operacao, PAPEL_ADMIN] : operacao;
}

const SELECAO_CONTA = {
  id: true,
  nomeCompleto: true,
  email: true,
  cpf: true,
  cnpj: true,
  telefone: true,
  cidade: true,
  estado: true,
  roles: true,
  ativo: true,
  deletadoEm: true,
  criadoEm: true,
  empresa: {
    select: { id: true, razaoSocial: true, nomeFantasia: true, cnpj: true, tipo: true },
  },
  _count: {
    select: {
      coletasComoGerador: true,
      coletasComoComprador: true,
      coletasComoTransportadora: true,
    },
  },
} satisfies Prisma.UsuarioSelect;

type LinhaConta = Prisma.UsuarioGetPayload<{ select: typeof SELECAO_CONTA }>;

function resumoDaConta(u: LinhaConta) {
  return {
    id: u.id,
    nome: u.nomeCompleto,
    email: u.email,
    cpf: mascararCpf(u.cpf),
    cnpj: u.cnpj,
    telefone: u.telefone,
    cidade: u.cidade,
    estado: u.estado,
    papeis: extrairRoles(u.roles),
    ativo: u.ativo,
    excluida: u.deletadoEm !== null,
    criadoEm: u.criadoEm.toISOString(),
    empresa: u.empresa
      ? {
          id: u.empresa.id,
          nome: u.empresa.nomeFantasia || u.empresa.razaoSocial,
          cnpj: u.empresa.cnpj,
          tipo: u.empresa.tipo,
        }
      : null,
    vendas: u._count.coletasComoGerador,
    compras: u._count.coletasComoComprador,
    fretes: u._count.coletasComoTransportadora,
  };
}

/**
 * CONTAS — quem usa o sistema, com que papéis, e o que fez.
 *
 * Duas ações, e só duas: suspender/reativar e editar os papéis de operação.
 * Cada uma exige motivo ou deixa antes/depois na trilha de auditoria com o
 * nome de quem fez. Nada aqui apaga conta nem troca senha.
 */
@Injectable()
export class AdminContasService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly auditoria: AuditoriaService,
  ) {}

  async listar(f: FiltroContas) {
    const pagina = f.pagina ?? 1;
    const tamanho = f.tamanho ?? 25;
    const e: Prisma.UsuarioWhereInput[] = [];

    if (f.situacao === 'ativas') e.push({ ativo: true });
    if (f.situacao === 'suspensas') e.push({ ativo: false });

    const busca = f.busca?.trim();
    if (busca) {
      const numero = busca.replace(/^#/, '');
      e.push(
        /^\d+$/.test(numero)
          ? { id: Number(numero) }
          : {
              OR: [
                { nomeCompleto: { contains: busca } },
                { email: { contains: busca } },
                { cnpj: { contains: busca } },
                { cidade: { contains: busca } },
                { empresa: { razaoSocial: { contains: busca } } },
              ],
            },
      );
    }

    // O filtro por papel é feito aqui, e não no banco: `roles` está gravado
    // em dois formatos (array e texto JSON) e o filtro por conteúdo de JSON
    // não acerta os dois. A base de contas é pequena o bastante para isso.
    const todas = await this.prisma.usuario.findMany({
      where: e.length > 0 ? { AND: e } : {},
      orderBy: { criadoEm: 'desc' },
      take: 5000,
      select: SELECAO_CONTA,
    });
    const filtradas = f.papel
      ? todas.filter((u) => extrairRoles(u.roles).includes(f.papel as string))
      : todas;

    const pagina_ = filtradas.slice((pagina - 1) * tamanho, pagina * tamanho);
    const ultimos = await this.ultimosAcessos(pagina_.map((u) => u.id));

    const contagemPapeis: Record<string, number> = {};
    for (const u of todas) {
      for (const p of extrairRoles(u.roles)) {
        contagemPapeis[p] = (contagemPapeis[p] ?? 0) + 1;
      }
    }

    return {
      pagina,
      tamanho,
      total: filtradas.length,
      totais: {
        contas: todas.length,
        ativas: todas.filter((u) => u.ativo).length,
        suspensas: todas.filter((u) => !u.ativo).length,
        porPapel: contagemPapeis,
      },
      itens: pagina_.map((u) => ({
        ...resumoDaConta(u),
        ultimoAcesso: ultimos.get(u.id) ?? null,
      })),
    };
  }

  async detalhar(id: number) {
    const u = await this.prisma.usuario.findUnique({
      where: { id },
      select: {
        ...SELECAO_CONTA,
        endereco: true,
        numero: true,
        cep: true,
        noAppDesde: true,
        consentimentosLgpd: {
          select: { tipo: true, versao: true, aceito: true, aceitoEm: true, revogadoEm: true },
        },
        avaliacoesRecebidas: { select: { nota: true } },
      },
    });
    if (!u) throw new NotFoundException(`Conta #${id} não encontrada`);

    const [pedidos, trilha, logins] = await Promise.all([
      this.prisma.coleta.findMany({
        where: { OR: [{ geradorId: id }, { compradorId: id }, { transportadoraId: id }] },
        orderBy: { criadoEm: 'desc' },
        take: 30,
        select: {
          id: true,
          status: true,
          criadoEm: true,
          geradorId: true,
          compradorId: true,
          transportadoraId: true,
          precoFinal: true,
          precoSugerido: true,
          materiais: { select: { descricao: true }, take: 2 },
        },
      }),
      this.prisma.logAuditoria.findMany({
        where: {
          OR: [{ usuarioId: id }, { entidade: 'usuario', entidadeId: id }],
          acao: { not: 'login' },
        },
        orderBy: { criadoEm: 'desc' },
        take: 30,
        select: {
          id: true,
          acao: true,
          entidade: true,
          entidadeId: true,
          usuarioId: true,
          dadosAntes: true,
          dadosDepois: true,
          criadoEm: true,
        },
      }),
      this.prisma.logAuditoria.findMany({
        where: { acao: 'login', entidade: 'usuario', entidadeId: id },
        orderBy: { criadoEm: 'desc' },
        take: 20,
        select: { id: true, criadoEm: true, dadosDepois: true, ipAddress: true, userAgent: true },
      }),
    ]);

    let requisicoes: { disponivel: boolean; itens: unknown[] } = {
      disponivel: true,
      itens: [],
    };
    try {
      const linhas = await this.prisma.logRequisicao.findMany({
        where: { usuarioId: id },
        orderBy: { criadoEm: 'desc' },
        take: 50,
      });
      requisicoes = {
        disponivel: true,
        itens: linhas.map((l) => ({
          id: l.id,
          em: l.criadoEm.toISOString(),
          metodo: l.metodo,
          caminho: l.caminho,
          status: l.status,
          duracaoMs: l.duracaoMs,
          erro: l.erro,
        })),
      };
    } catch {
      requisicoes = { disponivel: false, itens: [] };
    }

    const notas = u.avaliacoesRecebidas.map((a) => a.nota);
    const papelNaColeta = (c: (typeof pedidos)[number]) =>
      c.geradorId === id ? 'vendedor' : c.compradorId === id ? 'comprador' : 'transportadora';

    return {
      conta: {
        ...resumoDaConta(u),
        endereco: [u.endereco, u.numero].filter(Boolean).join(', ') || null,
        cep: u.cep,
        noAppDesde: u.noAppDesde.toISOString(),
        avaliacaoMedia:
          notas.length > 0
            ? Math.round((notas.reduce((s, n) => s + n, 0) / notas.length) * 10) / 10
            : null,
        avaliacoes: notas.length,
      },
      consentimentos: u.consentimentosLgpd.map((c) => ({
        ...c,
        aceitoEm: c.aceitoEm.toISOString(),
        revogadoEm: c.revogadoEm?.toISOString() ?? null,
      })),
      pedidos: pedidos.map((c) => ({
        id: c.id,
        status: c.status,
        papel: papelNaColeta(c),
        materiais: c.materiais.map((m) => m.descricao).join(', '),
        valor: Number(c.precoFinal ?? c.precoSugerido ?? 0),
        criadoEm: c.criadoEm.toISOString(),
      })),
      logins: logins.map((l) => {
        const d = (l.dadosDepois ?? {}) as { resultado?: string; motivo?: string };
        return {
          id: l.id,
          em: l.criadoEm.toISOString(),
          resultado: d.resultado ?? null,
          motivo: d.motivo ?? null,
          ip: l.ipAddress,
          navegador: l.userAgent,
        };
      }),
      trilha: trilha.map((t) => ({
        id: t.id,
        em: t.criadoEm.toISOString(),
        acao: t.acao,
        entidade: t.entidade,
        entidadeId: t.entidadeId,
        porEstaConta: t.usuarioId === id,
        dadosAntes: t.dadosAntes,
        dadosDepois: t.dadosDepois,
      })),
      requisicoes,
    };
  }

  /**
   * Suspende ou reativa a conta. A suspensão vale na próxima requisição:
   * a JwtStrategy recusa usuário com `ativo = false`.
   */
  async alterarSituacao(
    adminId: number,
    contaId: number,
    ativo: boolean,
    motivo: string,
    origem?: OrigemRequisicao,
  ) {
    if (adminId === contaId) {
      throw new ForbiddenException('Você não pode suspender ou reativar a própria conta.');
    }
    const conta = await this.prisma.usuario.findUnique({
      where: { id: contaId },
      select: { id: true, ativo: true, roles: true, nomeCompleto: true },
    });
    if (!conta) throw new NotFoundException(`Conta #${contaId} não encontrada`);
    if (conta.ativo === ativo) {
      return { id: contaId, ativo, alterado: false };
    }

    if (!ativo && extrairRoles(conta.roles).includes(PAPEL_ADMIN)) {
      const admins = await this.contarAdminsAtivos();
      if (admins <= 1) {
        throw new BadRequestException(
          'Esta é a única conta de administrador ativa. Conceda o papel a outra antes de suspendê-la.',
        );
      }
    }

    await this.prisma.usuario.update({ where: { id: contaId }, data: { ativo } });
    await this.auditoria.registrar({
      usuarioId: adminId,
      acao: 'atualizar',
      entidade: 'usuario',
      entidadeId: contaId,
      dadosAntes: { ativo: conta.ativo },
      dadosDepois: { ativo, motivo, origem: 'painel de administração' },
      ...origem,
    });
    return { id: contaId, ativo, alterado: true };
  }

  /**
   * Edita os papéis da conta, inclusive o de administrador.
   *
   * Conceder ou retirar `admin` exige motivo (vai para a trilha), e as
   * travas impedem que o painel tranque o sistema para fora: ninguém retira
   * o próprio acesso, e sempre sobra ao menos um administrador ativo.
   */
  async alterarPapeis(
    adminId: number,
    contaId: number,
    pedidos: string[],
    motivo?: string | null,
    origem?: OrigemRequisicao,
  ) {
    const conta = await this.prisma.usuario.findUnique({
      where: { id: contaId },
      select: { id: true, roles: true, ativo: true },
    });
    if (!conta) throw new NotFoundException(`Conta #${contaId} não encontrada`);

    const invalidos = pedidos.filter(
      (p) => !(PAPEIS_EDITAVEIS as readonly string[]).includes(p),
    );
    if (invalidos.length > 0) {
      throw new BadRequestException(`Papel desconhecido: ${invalidos.join(', ')}.`);
    }

    const antes = extrairRoles(conta.roles);
    const depois = papeisAposEdicao(pedidos);
    if (depois.filter((p) => p !== PAPEL_ADMIN).length === 0) {
      throw new BadRequestException('A conta precisa de pelo menos um papel de operação.');
    }

    const igual =
      antes.length === depois.length && antes.every((p) => depois.includes(p));
    if (igual) return { id: contaId, papeis: depois, alterado: false, acessoAdministrador: null };

    const eraAdmin = antes.includes(PAPEL_ADMIN);
    const seraAdmin = depois.includes(PAPEL_ADMIN);
    const acessoAdmin = eraAdmin === seraAdmin ? null : seraAdmin ? 'concedido' : 'retirado';
    const motivoLimpo = motivo?.trim() ?? '';
    if (acessoAdmin) {
      if (motivoLimpo.length < 5) {
        throw new BadRequestException(
          'Conceder ou retirar o acesso de administrador exige um motivo de pelo menos 5 caracteres.',
        );
      }
      if (acessoAdmin === 'retirado' && contaId === adminId) {
        throw new ForbiddenException('Você não pode retirar o seu próprio acesso de administrador.');
      }
      if (acessoAdmin === 'retirado' && conta.ativo && (await this.contarAdminsAtivos()) <= 1) {
        throw new BadRequestException(
          'Esta é a única conta de administrador ativa. Conceda o acesso a outra antes de retirá-lo desta.',
        );
      }
      if (acessoAdmin === 'concedido' && !conta.ativo) {
        throw new BadRequestException('Reative a conta antes de conceder acesso de administrador.');
      }
    }

    // Mesmo formato do cadastro (auth.service): JSON.stringify da lista.
    await this.prisma.usuario.update({
      where: { id: contaId },
      data: { roles: JSON.stringify(depois) },
    });
    await this.auditoria.registrar({
      usuarioId: adminId,
      acao: 'atualizar',
      entidade: 'usuario',
      entidadeId: contaId,
      dadosAntes: { papeis: antes },
      dadosDepois: {
        papeis: depois,
        origem: 'painel de administração',
        ...(acessoAdmin ? { acessoAdministrador: acessoAdmin } : {}),
        ...(motivoLimpo ? { motivo: motivoLimpo } : {}),
      },
      ...origem,
    });
    return { id: contaId, papeis: depois, alterado: true, acessoAdministrador: acessoAdmin };
  }

  async contarAdminsAtivos(): Promise<number> {
    const contas = await this.prisma.usuario.findMany({
      where: { ativo: true },
      select: { roles: true },
    });
    return contas.filter((c) => extrairRoles(c.roles).includes(PAPEL_ADMIN)).length;
  }

  /** Último login bem-sucedido de cada conta da página, numa consulta só. */
  private async ultimosAcessos(ids: number[]) {
    const mapa = new Map<number, string>();
    if (ids.length === 0) return mapa;
    const linhas = await this.prisma.logAuditoria.groupBy({
      by: ['entidadeId'],
      where: {
        acao: 'login',
        entidade: 'usuario',
        entidadeId: { in: ids },
        dadosDepois: { path: '$.resultado', equals: 'sucesso' },
      },
      _max: { criadoEm: true },
    });
    for (const l of linhas) {
      if (l.entidadeId && l._max.criadoEm) {
        mapa.set(l.entidadeId, l._max.criadoEm.toISOString());
      }
    }
    return mapa;
  }
}
