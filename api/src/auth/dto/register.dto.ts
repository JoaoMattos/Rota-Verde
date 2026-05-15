export class RegisterDto {
  nomeCompleto: string;
  email: string;
  password: string;
  cpf?: string;
  cnpj?: string;
  endereco: string;
  cep: string;
  numero: string;
  userType: 'Pessoa Fisica' | 'Empresa';
}
