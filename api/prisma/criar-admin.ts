/**
 * Concede (ou retira) o papel `admin` de um usuário que JÁ EXISTE.
 *
 * É o único caminho para criar um administrador, e é assim de propósito:
 *
 *   - o cadastro (`POST /auth/register`) só aceita os perfis de operação;
 *   - o `PATCH /users/me` descarta `roles` (achado de segurança #1);
 *   - não há tela nem rota que promova alguém. Quem quiser virar
 *     administrador precisa de acesso ao banco, que é exatamente o nível de
 *     confiança que o papel exige.
 *
 * O usuário precisa existir e estar ativo: o script não cria conta, não toca
 * em senha e não imprime nenhum segredo.
 *
 * Uso:
 *   npm run admin:criar -- --email fulano@exemplo.com --dry-run   # só relata
 *   npm run admin:criar -- --email fulano@exemplo.com             # concede
 *   npm run admin:criar -- --email fulano@exemplo.com --revogar   # retira
 *
 * Retirar o ÚLTIMO administrador é recusado, a menos que se passe --forcar:
 * sem nenhum, só um acesso ao banco recoloca o papel.
 *
 * Cada mudança grava uma linha na trilha de auditoria (ação `atualizar`,
 * entidade `usuario`) com os papéis antes e depois.
 */
import { PrismaClient } from '@prisma/client';
import { extrairRoles } from '../src/auth/roles';
import { PAPEL_ADMIN, aplicarPapelAdmin } from '../src/admin/papel-admin';

const prisma = new PrismaClient();

function argumento(nome: string): string | undefined {
  const i = process.argv.indexOf(`--${nome}`);
  return i >= 0 ? process.argv[i + 1] : undefined;
}

const temFlag = (nome: string) => process.argv.includes(`--${nome}`);

async function main() {
  const email = argumento('email');
  const revogar = temFlag('revogar');
  const simular = temFlag('dry-run');
  const forcar = temFlag('forcar');

  if (!email || email.startsWith('--')) {
    console.error(
      'Informe o e-mail: npm run admin:criar -- --email fulano@exemplo.com',
    );
    process.exitCode = 1;
    return;
  }

  const usuario = await prisma.usuario.findUnique({ where: { email } });
  if (!usuario || !usuario.ativo) {
    console.error(
      `Nenhum usuário ativo com o e-mail ${email}. O script não cria contas.`,
    );
    process.exitCode = 1;
    return;
  }

  const mudanca = aplicarPapelAdmin(
    usuario.roles,
    revogar ? 'revogar' : 'conceder',
  );
  console.log(`Usuário #${usuario.id} (${usuario.nomeCompleto})`);
  console.log(`  papéis hoje:   ${mudanca.antes.join(', ') || '(nenhum)'}`);
  console.log(`  papéis depois: ${mudanca.depois.join(', ') || '(nenhum)'}`);

  if (!mudanca.mudou) {
    console.log(
      revogar
        ? 'Já não era administrador. Nada a fazer.'
        : 'Já é administrador. Nada a fazer.',
    );
    return;
  }

  if (revogar && !forcar) {
    const todos = await prisma.usuario.findMany({
      where: { ativo: true },
      select: { id: true, roles: true },
    });
    const admins = todos.filter((u) =>
      extrairRoles(u.roles).includes(PAPEL_ADMIN),
    );
    if (admins.length <= 1) {
      console.error(
        'Este é o ÚLTIMO administrador. Use --forcar se for isso mesmo que quer.',
      );
      process.exitCode = 1;
      return;
    }
  }

  if (simular) {
    console.log('--dry-run: nada foi gravado.');
    return;
  }

  // Mesmo formato do cadastro: JSON.stringify da lista.
  await prisma.usuario.update({
    where: { id: usuario.id },
    data: { roles: JSON.stringify(mudanca.depois) },
  });

  await prisma.logAuditoria.create({
    data: {
      usuarioId: null,
      acao: 'atualizar',
      entidade: 'usuario',
      entidadeId: usuario.id,
      dadosAntes: { roles: mudanca.antes },
      dadosDepois: { roles: mudanca.depois, origem: 'script admin:criar' },
    },
  });

  console.log(revogar ? 'Papel admin RETIRADO.' : 'Papel admin CONCEDIDO.');
  console.log('A pessoa precisa sair e entrar de novo para o painel aparecer.');
}

main()
  .catch((erro) => {
    console.error(erro);
    process.exitCode = 1;
  })
  .finally(() => prisma.$disconnect());
