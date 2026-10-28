import { Injectable } from '@nestjs/common';
import {
  CARTOES_TESTE,
  CartaoDeTeste,
  CartaoTeste,
  DescricaoProvedor,
  EntradaCobranca,
  EntradaConfirmacaoPix,
  EntradaMovimento,
  MEIOS_PAGAMENTO,
  ProvedorPagamento,
  ResultadoCobranca,
  SaidaCobranca,
  SaidaMovimento,
} from './provedor-pagamento';

/**
 * O adaptador de simulação.
 *
 * Nenhum dinheiro se move aqui, e o sistema inteiro precisa dizer isso o tempo
 * todo: a advertência sai deste arquivo, é gravada em cada linha de pagamento e
 * é a mesma que a tela exibe. Assim não existe a possibilidade de o banco dizer
 * uma coisa e a tela outra.
 *
 * Duas regras deste arquivo são de segurança, não de simplificação:
 *
 * 1. Nenhum número de cartão entra, sai ou fica guardado. O que a tela manda é
 *    a chave de um cenário do catálogo, e o que volta são quatro dígitos
 *    fictícios fixos. Aceitar dígitos reais numa tela sem PCI-DSS seria
 *    irresponsável, e guardá-los, ilegal.
 * 2. O copia-e-cola do Pix é propositalmente inválido e começa com
 *    `SIMULACAO-`. Um código Pix de verdade começa em `000201`; nenhum
 *    aplicativo de banco reconhece o que sai daqui.
 */

/** Cabe em VARCHAR(120), que é o tamanho da coluna `aviso`. */
const AVISO =
  'SIMULAÇÃO: nenhum pagamento real é processado e nenhum dinheiro é movimentado.';

export const VALIDADE_PIX_MINUTOS = 30;
const PARCELAS_MAXIMAS = 12;

/**
 * O catálogo publicado na rota pública.
 *
 * Cada item descreve um comportamento, não um cartão. Os dígitos ficam fora da
 * publicação de propósito: quem escolhe na tela escolhe o desfecho da
 * simulação, e não um cartão a digitar.
 */
const CATALOGO: CartaoDeTeste[] = [
  {
    id: 'aprovado',
    rotulo: 'Cartão aprovado',
    descricao: 'O provedor autoriza na hora e o valor entra em custódia.',
  },
  {
    id: 'recusado_saldo',
    rotulo: 'Recusado por saldo',
    descricao: 'O provedor recusa por limite insuficiente.',
  },
  {
    id: 'recusado_fraude',
    rotulo: 'Recusado por suspeita de fraude',
    descricao: 'O provedor recusa na análise antifraude.',
  },
  {
    id: 'sem_resposta',
    rotulo: 'Provedor não responde',
    descricao: 'A cobrança fica sem resposta e o comprador precisa tentar outro meio.',
  },
];

/** Quatro dígitos fictícios por cenário. Não existe cartão por trás deles. */
const FINAL_FICTICIO: Record<CartaoTeste, string> = {
  aprovado: '4242',
  recusado_saldo: '0002',
  recusado_fraude: '0003',
  sem_resposta: '0004',
};

const MOTIVO_RECUSA: Partial<Record<CartaoTeste, string>> = {
  recusado_saldo: 'Cartão recusado por saldo insuficiente (simulação).',
  recusado_fraude: 'Cartão recusado por suspeita de fraude (simulação).',
};

@Injectable()
export class ProvedorSimulado implements ProvedorPagamento {
  readonly nome = 'simulado';
  readonly rotulo = 'Provedor simulado';
  readonly simulado = true;
  readonly aviso = AVISO;
  readonly meios = MEIOS_PAGAMENTO;

  descrever(): DescricaoProvedor {
    return {
      provedor: this.nome,
      nome: this.rotulo,
      simulado: this.simulado,
      aviso: this.aviso,
      meios: this.meios,
      parcelasMaximas: PARCELAS_MAXIMAS,
      cartoesTeste: CATALOGO,
    };
  }

  async criarCobranca(entrada: EntradaCobranca): Promise<SaidaCobranca> {
    const idExterno = this.gerarId(entrada.referencia);

    if (entrada.meio === 'pix') {
      const expiraEm = new Date();
      expiraEm.setMinutes(
        expiraEm.getMinutes() + (entrada.validadeMinutos ?? VALIDADE_PIX_MINUTOS),
      );

      return {
        idExterno,
        // Pix não responde na hora: alguém precisa pagar. Quem fecha esse ciclo
        // na simulação é o botão da tela, porque não há banco para avisar.
        resultado: 'aguardando',
        pix: {
          copiaECola: `SIMULACAO-${entrada.referencia}-${this.sufixo()}`,
          expiraEm,
        },
      };
    }

    const cenario: CartaoTeste = CARTOES_TESTE.includes(entrada.cartaoTeste)
      ? entrada.cartaoTeste
      : 'aprovado';

    // Débito não parcela. Aceitar o número que veio da tela só criaria um
    // parcelamento que nenhuma bandeira honraria.
    const parcelas =
      entrada.meio === 'debito' ? 1 : Math.max(1, Math.min(entrada.parcelas || 1, PARCELAS_MAXIMAS));

    const resultado: ResultadoCobranca =
      cenario === 'aprovado'
        ? 'aprovado'
        : cenario === 'sem_resposta'
          ? 'sem_resposta'
          : 'recusado';

    return {
      idExterno,
      resultado,
      autorizacao: resultado === 'aprovado' ? this.autorizacao() : null,
      motivoRecusa: MOTIVO_RECUSA[cenario] ?? null,
      cartao: {
        bandeira: 'SIMULADO',
        final: FINAL_FICTICIO[cenario],
        parcelas,
      },
    };
  }

  async confirmarPix(entrada: EntradaConfirmacaoPix): Promise<SaidaCobranca> {
    if (entrada.cenarioSimulado === 'recusado') {
      return {
        idExterno: entrada.idExterno,
        resultado: 'recusado',
        motivoRecusa: 'Pix não compensado (simulação).',
      };
    }

    return {
      idExterno: entrada.idExterno,
      resultado: 'aprovado',
      autorizacao: this.autorizacao(),
    };
  }

  async liberar(entrada: EntradaMovimento): Promise<SaidaMovimento> {
    return {
      idExterno: entrada.idExterno,
      efetivadoEm: new Date(),
      comprovante: `SIMULACAO-LIB-${this.sufixo()}`,
    };
  }

  async estornar(entrada: EntradaMovimento): Promise<SaidaMovimento> {
    return {
      idExterno: entrada.idExterno,
      efetivadoEm: new Date(),
      comprovante: `SIMULACAO-EST-${this.sufixo()}`,
    };
  }

  /** Prefixado para que nenhum identificador daqui passe por real num extrato. */
  private gerarId(referencia: string): string {
    return `SIM-${referencia}-${this.sufixo()}`;
  }

  private autorizacao(): string {
    return `SIM-AUT-${this.sufixo()}`;
  }

  private sufixo(): string {
    return Math.random().toString(36).slice(2, 10).toUpperCase();
  }
}
