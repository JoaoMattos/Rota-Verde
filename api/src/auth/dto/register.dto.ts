import { IsArray, IsEmail, IsIn, IsNotEmpty, IsOptional, IsString, MaxLength, MinLength, Matches } from 'class-validator';

export const USER_TYPES = ['Pessoa Fisica', 'Empresa'] as const;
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
  @IsString({ message: 'nome completo é obrigatório' })
  @IsNotEmpty({ message: 'informe o nome completo' })
  @MaxLength(255)
  nomeCompleto: string;

  @IsEmail({}, { message: 'informe um e-mail válido' })
  email: string;

  // Espelha as regras já exibidas na tela de cadastro: 8 caracteres, uma
  // maiúscula, um número e um caractere especial. Antes eram verificadas
  // apenas no navegador, o que não impedia um cadastro feito direto na API.
  @IsString({ message: 'senha é obrigatória' })
  @MinLength(8, { message: 'a senha deve ter ao menos 8 caracteres' })
  @Matches(/[A-Z]/, { message: 'a senha deve conter ao menos uma letra maiúscula' })
  @Matches(/\d/, { message: 'a senha deve conter ao menos um número' })
  @Matches(/[^A-Za-z0-9]/, { message: 'a senha deve conter ao menos um caractere especial' })
  password: string;

  @IsOptional()
  @IsString()
  @MaxLength(14)
  cpf?: string;

  @IsOptional()
  @IsString()
  @MaxLength(18)
  cnpj?: string;

  @IsString({ message: 'endereço é obrigatório' })
  @IsNotEmpty({ message: 'informe o endereço' })
  @MaxLength(500)
  endereco: string;

  @IsString({ message: 'CEP é obrigatório' })
  @IsNotEmpty({ message: 'informe o CEP' })
  @MaxLength(10)
  cep: string;

  @IsString({ message: 'número é obrigatório' })
  @IsNotEmpty({ message: 'informe o número' })
  @MaxLength(20)
  numero: string;

  @IsIn(USER_TYPES, { message: `userType deve ser um de: ${USER_TYPES.join(', ')}` })
  userType: UserType;

  /**
   * Perfis de atuação do participante. Opcional: quando ausente ou vazio,
   * assume-se `geradora`.
   *
   * A validação contra o catálogo também acontece no serviço, que precisa dela
   * para montar os papéis; aqui ela impede que valor inválido chegue lá.
   */
  @IsOptional()
  @IsArray()
  @IsIn(PERFIS_OPERACAO, {
    each: true,
    message: `perfis aceita: ${PERFIS_OPERACAO.join(', ')}`,
  })
  perfis?: PerfilOperacao[];

  /**
   * Razão social da empresa. Aplicável apenas quando `userType` é `Empresa`.
   * Ausente, usa-se `nomeCompleto`.
   */
  @IsOptional()
  @IsString()
  @MaxLength(255)
  razaoSocial?: string;

  @IsOptional()
  @IsString()
  @MaxLength(20)
  telefone?: string;
}
