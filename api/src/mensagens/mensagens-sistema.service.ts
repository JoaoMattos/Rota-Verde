import { Injectable, Logger } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import type { MensagemEvento } from '@prisma/client';

/**
 * Escreve os marcos da transação DENTRO da conversa.
 *
 * É o critério "eventos da transação aparecem na conversa" da issue #40. A
 * ideia é que o comprador não precise sair do chat e abrir a tela de compras
 * para descobrir que o pagamento caiu, o frete foi contratado ou a nota saiu:
 * a linha do tempo da negociação e a linha do tempo da conversa são a mesma.
 *
 * Fica num serviço separado, e não dentro do MensagensService, porque quem
 * chama é outro mundo: pagamentos, transporte, documentos e compras. Eles
 * precisam de UM método que não pede nada e não devolve nada; não precisam —
 * e não devem — enxergar `create`, `findByColeta` nem a porta de participante.
 */
@Injectable()
export class MensagensSistemaService {
  private readonly logger = new Logger(MensagensSistemaService.name);

  constructor(private readonly prisma: PrismaService) {}

  /**
   * Grava a linha de evento na conversa da coleta.
   *
   * DUAS PROMESSAS, e as duas são o motivo de este método existir:
   *
   * 1. NÃO LANÇA, NUNCA. Quem chama está no meio de confirmar um pagamento,
   *    carimbar uma transportadora ou emitir uma nota. Derrubar qualquer uma
   *    dessas coisas porque não deu para escrever um recado é trocar um dano
   *    grande por um pequeno: o dinheiro já saiu da conta do comprador. É o
   *    mesmo raciocínio já escrito em documentos.service.ts, onde a emissão
   *    documental é inteira envolvida em try/catch pela mesma razão — lá está
   *    explicado com todas as letras que o comprador JÁ PAGOU. Aqui a aposta
   *    é ainda mais fácil de fazer: o que se perde é uma linha informativa,
   *    e o evento continua visível na tela da compra de qualquer jeito.
   *
   * 2. IDEMPOTENTE POR (coletaId, evento). Um webhook de pagamento chega duas
   *    vezes com frequência, e a conversa não pode ganhar dois "Pagamento
   *    confirmado" seguidos.
   *
   * COMO A IDEMPOTÊNCIA É RESOLVIDA, e por que não é perfeita:
   *
   * Por CONSULTA PRÉVIA (`findFirst`) e não por índice único no banco. Um
   * UNIQUE (coleta_id, evento) resolveria a corrida de verdade, mas foi
   * descartado por duas razões. A primeira é de domínio: nada garante que um
   * evento seja para sempre único por coleta — `documentos_emitidos` pode
   * repetir numa reemissão, e um índice único transformaria um evento
   * legítimo em erro de banco no meio de uma emissão. A segunda é que a
   * coluna `evento` é NULA em toda mensagem de usuário, e um único sobre
   * coluna nula tem semântica que vira armadilha para quem ler depois.
   *
   * A janela que sobra: duas entregas do MESMO webhook processadas em
   * paralelo, ambas consultando antes de qualquer uma gravar. O intervalo é
   * de milissegundos e o estrago é uma linha repetida na conversa — não um
   * pagamento a mais, não um documento a mais. Trocar isso por um índice
   * único que pode recusar uma reemissão legítima seria pagar caro por um
   * defeito cosmético. Se um dia a repetição incomodar, o caminho é o índice
   * único mais captura do erro P2002, não uma trava aqui no processo.
   */
  async registrar(
    coletaId: number,
    evento: MensagemEvento,
    texto: string,
    atorId?: number | null,
  ): Promise<void> {
    try {
      const jaExiste = await this.prisma.mensagem.findFirst({
        where: { coletaId, tipo: 'sistema', evento },
        select: { id: true },
      });

      if (jaExiste) {
        // Silêncio proposital: a segunda entrega do webhook é esperada, não é
        // defeito, e um aviso por ela encheria o log de ruído.
        return;
      }

      await this.prisma.mensagem.create({
        data: {
          coletaId,
          // `remetenteId` nulo quando não há ator humano — a coleta que
          // expira sozinha, por exemplo. Gravar o comprador ali diria que ele
          // escreveu uma frase que ele não escreveu.
          remetenteId: atorId ?? null,
          tipo: 'sistema',
          evento,
          texto,
        },
      });
    } catch (erro) {
      // A rede inteira. Coleta que não existe mais, banco fora do ar, corrida
      // perdida — tudo morre aqui, com registro para quem for investigar.
      this.logger.error(
        `Não foi possível registrar o evento '${evento}' na conversa da coleta ${coletaId}: ${
          erro instanceof Error ? erro.message : String(erro)
        }`,
      );
    }
  }
}
