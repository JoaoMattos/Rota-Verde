import { Global, Module } from '@nestjs/common';
import { CacheDaListaDeAnuncios } from './cache-da-lista';

/**
 * Global pelo mesmo motivo de PedidosModule: quem avisa o cache das escritas
 * é o middleware registrado em main.ts, fora de qualquer módulo, e a rota de
 * coletas lê a mesma instância. Módulo à parte, e não dentro de
 * ColetasModule, para quem mexe em anúncio fora daqui (compras, pagamentos)
 * poder pedir o cache sem importar ColetasModule — que já importa compras.
 */
@Global()
@Module({
  providers: [CacheDaListaDeAnuncios],
  exports: [CacheDaListaDeAnuncios],
})
export class CacheDaListaModule {}
