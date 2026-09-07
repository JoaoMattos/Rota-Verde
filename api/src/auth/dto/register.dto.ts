/**
 * Natureza jurídica do cadastro.
 */
export type UserType = 'Pessoa Fisica' | 'Empresa';

/**
 * Perfil de atuação do participante no marketplace.
 *
 * Os valores espelham o enum `EmpresaTipo` do schema Prisma, de modo que o
 * perfil escolhido no cadastro possa ser gravado diretamente em `Empresa.tipo`.
 */
export type PerfilOperacao =
  | 'geradora'
  | 'compradora'
  | 'transportadora'
  | 'cooperativa';

export const PERFIS_OPERACAO: PerfilOperacao[] = [
  'geradora',
  'compradora',
  'transportadora',
  'cooperativa',
];

/**
 * Papéis concedidos por perfil de atuação.
 *
 * A cooperativa recebe os papéis de compra e de transporte porque, segundo a
 * premissa do produto, ela participa do marketplace nessas duas posições.
 */
export const ROLES_POR_PERFIL: Record<PerfilOperacao, string[]> = {
  geradora: ['gerador'],
  compradora: ['comprador'],
  transportadora: ['transportadora'],
  cooperativa: ['cooperativa', 'comprador', 'transportadora'],
};

/**
 * Perfil assumido quando o cadastro não informa nenhum.
 *
 * Preserva o comportamento anterior à introdução do campo `perfis`, em que todo
 * cadastro resultava no papel de gerador.
 */
export const PERFIL_PADRAO: PerfilOperacao = 'geradora';

export class RegisterDto {
  nomeCompleto: string;
  email: string;
  password: string;
  cpf?: string;
  cnpj?: string;
  endereco: string;
  cep: string;
  numero: string;
  userType: UserType;

  /**
   * Perfis de atuação do participante. Opcional: quando ausente ou vazio,
   * assume-se `geradora`.
   */
  perfis?: PerfilOperacao[];

  /**
   * Razão social da empresa. Aplicável apenas quando `userType` é `Empresa`.
   * Ausente, usa-se `nomeCompleto`.
   */
  razaoSocial?: string;

  telefone?: string;
}
