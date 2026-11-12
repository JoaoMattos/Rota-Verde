import { extrairRoles } from '../auth/roles';

/** O papel que dá acesso ao painel de administração. */
export const PAPEL_ADMIN = 'admin';

export interface MudancaDePapel {
  antes: string[];
  depois: string[];
  mudou: boolean;
}

/**
 * Calcula os papéis de um usuário depois de conceder ou retirar `admin`.
 *
 * Função pura, usada pelo script `admin:criar` e testada sem banco. Aceita o
 * valor cru da coluna (`extrairRoles` lê os dois formatos gravados) e devolve
 * a lista que o script grava de volta com `JSON.stringify`, que é como o
 * cadastro grava (`auth.service.ts`).
 *
 * Os outros papéis são preservados e a ordem não muda: administrador continua
 * sendo, por exemplo, também `gerador`.
 */
export function aplicarPapelAdmin(
  rolesAtuais: unknown,
  acao: 'conceder' | 'revogar',
): MudancaDePapel {
  const antes = extrairRoles(rolesAtuais);

  const depois =
    acao === 'conceder'
      ? antes.includes(PAPEL_ADMIN)
        ? antes
        : [...antes, PAPEL_ADMIN]
      : antes.filter((r) => r !== PAPEL_ADMIN);

  return {
    antes,
    depois,
    mudou: depois.length !== antes.length,
  };
}
