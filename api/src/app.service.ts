import { Injectable } from '@nestjs/common';

@Injectable()
export class AppService {
  /**
   * A Render expõe o commit publicado em RENDER_GIT_COMMIT. Devolvê-lo permite
   * responder de fora a pergunta que mais custou tempo neste projeto: o
   * servidor está executando o que foi mergeado?
   */
  private readonly iniciadoEm = new Date().toISOString();

  identificacao() {
    return {
      nome: 'rota-verde-api',
      commit:
        process.env.RENDER_GIT_COMMIT ??
        process.env.APP_VERSION ??
        'desconhecido',
      branch: process.env.RENDER_GIT_BRANCH ?? 'desconhecida',
      iniciadoEm: this.iniciadoEm,
    };
  }
}
