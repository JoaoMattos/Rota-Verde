import { IsIn, IsInt, IsOptional, Max, Min } from 'class-validator';
import {
  CARTOES_TESTE,
  CartaoTeste,
  MEIOS_PAGAMENTO,
  MeioPagamento,
} from '../provedores/provedor-pagamento';

/**
 * Abertura da cobrança.
 *
 * Não existe campo de cartão, e isso é requisito, não simplificação: esta API
 * não tem PCI-DSS e não pode receber nem guardar dígito de cartão. O que entra
 * é a chave de um cenário do catálogo que o provedor publica em
 * `GET /pagamentos/provedor`.
 *
 * `meio` e obrigatorio aqui, e nao no servico: validacao de corpo e trabalho do
 * DTO. Ele ja foi opcional para aceitar tambem o nome `metodo`, mas nada manda
 * esse nome - o cliente envia `meio` - e o efeito colateral era pior do que o
 * problema que resolvia: com os dois opcionais, corpo sem meio nenhum passava
 * pela validacao e so era barrado la adiante.
 */
export class CriarPagamentoDto {
  @IsIn(MEIOS_PAGAMENTO, {
    message: `informe o meio de pagamento: ${MEIOS_PAGAMENTO.join(', ')}`,
  })
  meio!: MeioPagamento;

  @IsOptional()
  @IsIn(CARTOES_TESTE, {
    message: `cartaoTeste deve ser um de: ${CARTOES_TESTE.join(', ')}`,
  })
  cartaoTeste?: CartaoTeste;

  @IsOptional()
  @IsInt({ message: 'parcelas deve ser um número inteiro' })
  @Min(1, { message: 'parcelas deve ser ao menos 1' })
  @Max(12, { message: 'parcelas deve ser no máximo 12' })
  parcelas?: number;
}

/**
 * Confirmação do Pix simulado.
 *
 * `resultado` é opcional e vale `aprovado` quando ausente: o botão da tela é o
 * comprador dizendo que pagou. A opção de recusar existe para a demonstração
 * conseguir mostrar também esse caminho — quem devolve a recusa continua sendo
 * o provedor, não este serviço.
 */
export class ConfirmarSimuladoDto {
  @IsOptional()
  @IsIn(['aprovado', 'recusado'], {
    message: 'resultado deve ser "aprovado" ou "recusado"',
  })
  resultado?: 'aprovado' | 'recusado';
}
