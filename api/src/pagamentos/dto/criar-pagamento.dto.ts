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
 * `meio`/`metodo` e `cartaoTeste`/`cartaoTesteId` são o mesmo campo com dois
 * nomes. O `ValidationPipe` global roda com `whitelist: true` e descarta em
 * silêncio o que não está declarado aqui — um cliente que mandasse `metodo`
 * receberia "informe o meio de pagamento" sem nenhuma pista do motivo. Aceitar
 * os dois nomes custa duas linhas e evita esse beco.
 */
export class CriarPagamentoDto {
  @IsOptional()
  @IsIn(MEIOS_PAGAMENTO, {
    message: `meio deve ser um de: ${MEIOS_PAGAMENTO.join(', ')}`,
  })
  meio?: MeioPagamento;

  @IsOptional()
  @IsIn(MEIOS_PAGAMENTO, {
    message: `metodo deve ser um de: ${MEIOS_PAGAMENTO.join(', ')}`,
  })
  metodo?: MeioPagamento;

  @IsOptional()
  @IsIn(CARTOES_TESTE, {
    message: `cartaoTeste deve ser um de: ${CARTOES_TESTE.join(', ')}`,
  })
  cartaoTeste?: CartaoTeste;

  @IsOptional()
  @IsIn(CARTOES_TESTE, {
    message: `cartaoTesteId deve ser um de: ${CARTOES_TESTE.join(', ')}`,
  })
  cartaoTesteId?: CartaoTeste;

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
