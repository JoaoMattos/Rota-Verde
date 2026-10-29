import { Injectable } from '@nestjs/common';
import { BloqueiosService } from './bloqueios/bloqueios.service';

/** Três números separados por ponto: `1.2.3`. Qualquer outra coisa é ignorada. */
const FORMATO_DA_VERSAO = /^\d+\.\d+\.\d+$/;

/**
 * O que o servidor anuncia ao aplicativo no `GET /health`.
 *
 * O aplicativo só liga cada parte quando o servidor diz que a tem, e guarda a
 * última resposta por endereço. O contrato (nomes e formato) está em
 * `mobile/docs/lojas/contrato-do-servidor.md`.
 *
 * `bloqueio` só é verdadeiro quando a tabela existe (migração rodada). Os
 * outros dois não dependem de tabela nova.
 *
 * INTERRUPTOR: `APP_RECURSOS_DESLIGADOS` (nomes separados por vírgula, por
 * exemplo `exclusaoDeConta`) deixa de anunciar o recurso sem mexer no código
 * nem desfazer a rota. Serve para o caso de o texto da política de privacidade
 * publicada não bater com o que o servidor faz.
 */
@Injectable()
export class RecursosDoServidorService {
  constructor(private readonly bloqueios: BloqueiosService) {}

  private desligados(): Set<string> {
    return new Set(
      (process.env.APP_RECURSOS_DESLIGADOS ?? '')
        .split(',')
        .map((nome) => nome.trim())
        .filter((nome) => nome.length > 0),
    );
  }

  async anunciar(): Promise<Record<string, boolean>> {
    const desligados = this.desligados();
    const recursos: Record<string, boolean> = {
      exclusaoDeConta: true,
      bloqueio: await this.bloqueios.disponivel(),
      exportacaoDeDados: true,
    };
    for (const nome of Object.keys(recursos)) {
      if (desligados.has(nome)) recursos[nome] = false;
    }
    return recursos;
  }

  /**
   * `{ versaoMinima }` quando `APP_VERSAO_MINIMA` está definida e é uma
   * versão. Abaixo dela o aplicativo mostra "Atualização necessária" e não
   * deixa usar; sem a variável, nenhuma versão é barrada.
   */
  app(): { versaoMinima: string } | undefined {
    const bruta = (process.env.APP_VERSAO_MINIMA ?? '').trim();
    return FORMATO_DA_VERSAO.test(bruta) ? { versaoMinima: bruta } : undefined;
  }
}
