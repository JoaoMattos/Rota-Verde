import { Injectable } from '@nestjs/common';
import type { NextFunction, Request, Response } from 'express';

/**
 * CACHE DA LISTA DE ANÚNCIOS (`GET /coletas`).
 *
 * A lista é a consulta mais repetida da API: o mapa a pede ao abrir, Minhas
 * Compras e Minhas Coletas a repetem a cada 20 s, no app e na web. Com 50
 * pessoas ao mesmo tempo, cada pedido era uma ida ao MySQL da HostGator — e a
 * mediana foi a 8 s. A mesma página pedida por cinquenta pessoas tem a mesma
 * resposta: quem chega depois leva a resposta pronta, em texto, sem consulta
 * e sem serializar de novo.
 *
 * NÃO DEPENDE DE QUEM PEDE. A rota é pública e não lê o token: a resposta é a
 * mesma para todo mundo, então a chave é só a consulta normalizada (status,
 * vendedor, página, tamanho). Se um dia a lista passar a variar por usuário,
 * a chave TEM de incluir o usuário — ou o cache entrega a lista de um a outro.
 *
 * NUNCA ENTREGA DADO VELHO A QUEM ACABOU DE ESCREVER. Três regras juntas:
 *   1. toda escrita que pode mexer num anúncio (ver `escritaMexeNaLista`)
 *      apaga o cache quando COMEÇA e de novo quando TERMINA;
 *   2. enquanto houver escrita em andamento, a lista vai direto ao banco e
 *      nada é guardado — a resposta da escrita pode chegar ao cliente antes
 *      do evento `finish`, e o pedido seguinte dele cai nesta janela;
 *   3. resposta calculada antes de uma escrita não é guardada depois dela (a
 *      `geracao` mudou no meio do caminho).
 * O que muda o anúncio sem escrita HTTP — a compra que expira ao ler o card —
 * chama `invalidar()` direto (`ColetasService.findById`).
 *
 * Pedidos iguais ao mesmo tempo esperam UMA consulta só (a que já está em
 * curso), em vez de cinquenta consultas iguais disputando as conexões.
 *
 * É memória desta instância: some a cada deploy ou hibernação da Render, e com
 * mais de uma instância cada uma teria o seu (a Render gratuita tem uma).
 */
@Injectable()
export class CacheDaListaDeAnuncios {
  /** Quanto tempo uma resposta vale sem escrita nenhuma no meio. */
  static readonly VALIDADE_MS = 20_000;

  /** Tetos de memória: a Render gratuita tem 512 MB para a API inteira. */
  static readonly MAXIMO_DE_RESPOSTAS = 40;
  static readonly MAXIMO_DE_CARACTERES = 24 * 1024 * 1024;

  private readonly respostas = new Map<
    string,
    { texto: string; geracao: number; validaAte: number }
  >();
  private readonly emCurso = new Map<
    string,
    { geracao: number; promessa: Promise<string> }
  >();
  private geracao = 0;
  private escritasEmAndamento = 0;
  private caracteres = 0;
  private acertos = 0;
  private faltas = 0;

  /** O relógio. Os testes o trocam; fora deles é `Date.now`. */
  agora: () => number = Date.now;

  /**
   * A resposta da `chave`: a guardada, a que já está sendo calculada, ou uma
   * nova, calculada por `calcular`. Erro não é guardado — o próximo pedido
   * tenta de novo.
   */
  async obter(chave: string, calcular: () => Promise<string>): Promise<string> {
    if (this.escritasEmAndamento > 0) {
      this.faltas += 1;
      return calcular();
    }

    const guardada = this.respostas.get(chave);
    if (
      guardada &&
      guardada.geracao === this.geracao &&
      guardada.validaAte > this.agora()
    ) {
      this.acertos += 1;
      return guardada.texto;
    }

    const pendente = this.emCurso.get(chave);
    if (pendente && pendente.geracao === this.geracao) {
      this.acertos += 1;
      return pendente.promessa;
    }

    this.faltas += 1;
    const geracao = this.geracao;
    const promessa = calcular().then((texto) => {
      if (geracao === this.geracao && this.escritasEmAndamento === 0) {
        this.guardar(chave, texto, geracao);
      }
      return texto;
    });
    this.emCurso.set(chave, { geracao, promessa });
    // `then` com as duas pontas, e não `finally`: o `finally` criaria uma
    // segunda promessa rejeitada que ninguém escuta quando o cálculo falha.
    const limpar = () => {
      if (this.emCurso.get(chave)?.promessa === promessa)
        this.emCurso.delete(chave);
    };
    promessa.then(limpar, limpar);
    return promessa;
  }

  /** Esquece tudo o que foi guardado. A próxima lista vem do banco. */
  invalidar(): void {
    this.geracao += 1;
    this.respostas.clear();
    this.caracteres = 0;
  }

  /**
   * Marca o começo de uma escrita e devolve a função que marca o fim. Chamar
   * o fim mais de uma vez não faz nada (o middleware o pendura em `finish` E
   * em `close`, porque conexão derrubada no meio só dispara o segundo).
   */
  inicioDeEscrita(): () => void {
    this.escritasEmAndamento += 1;
    this.invalidar();
    let terminou = false;
    return () => {
      if (terminou) return;
      terminou = true;
      this.escritasEmAndamento = Math.max(0, this.escritasEmAndamento - 1);
      this.invalidar();
    };
  }

  /** Para os testes e para quem investigar: o que o cache está fazendo. */
  estado() {
    return {
      respostas: this.respostas.size,
      caracteres: this.caracteres,
      escritasEmAndamento: this.escritasEmAndamento,
      acertos: this.acertos,
      faltas: this.faltas,
    };
  }

  private guardar(chave: string, texto: string, geracao: number) {
    // Resposta que sozinha passa do teto não entra: guardá-la esvaziaria o
    // cache inteiro para caber uma só.
    if (texto.length > CacheDaListaDeAnuncios.MAXIMO_DE_CARACTERES) return;

    const agora = this.agora();
    const anterior = this.respostas.get(chave);
    if (anterior) {
      this.respostas.delete(chave);
      this.caracteres -= anterior.texto.length;
    }
    for (const [k, r] of this.respostas) {
      if (r.validaAte <= agora) {
        this.respostas.delete(k);
        this.caracteres -= r.texto.length;
      }
    }
    while (
      this.respostas.size > 0 &&
      (this.respostas.size >= CacheDaListaDeAnuncios.MAXIMO_DE_RESPOSTAS ||
        this.caracteres + texto.length >
          CacheDaListaDeAnuncios.MAXIMO_DE_CARACTERES)
    ) {
      this.descartarAMaisAntiga();
    }

    this.respostas.set(chave, {
      texto,
      geracao,
      validaAte: agora + CacheDaListaDeAnuncios.VALIDADE_MS,
    });
    this.caracteres += texto.length;
  }

  /** O `Map` guarda a ordem de entrada: a primeira resposta é a mais antiga. */
  private descartarAMaisAntiga() {
    for (const [chave, resposta] of this.respostas) {
      this.caracteres -= resposta.texto.length;
      this.respostas.delete(chave);
      return;
    }
  }
}

/**
 * Rotas que escrevem sem mexer em anúncio nenhum. Só elas ficam de fora; toda
 * outra escrita apaga o cache — inclusive as que ninguém previu, que é o lado
 * seguro do erro. Uma lista de "o que apaga" deixaria de fora, em silêncio, a
 * próxima rota que alguém criar.
 *
 *   - `/api/logs/navegador`: erro de tela, vai para `log_navegador`;
 *   - `/api/notificacoes`: marcar como lida;
 *   - `/api/mensagens`: o chat e o recibo de leitura. A lista só carrega a
 *     contagem de mensagens do card (`_count`), que nenhuma tela lê;
 *   - `/api/preferencias`: tema e avisos da pessoa;
 *   - `/api/frete/sugestao`: é POST, mas só calcula;
 *   - `/api/auth`: login, cadastro e senha — nenhum muda anúncio.
 */
const ESCRITAS_QUE_NAO_MEXEM_NA_LISTA = [
  '/api/logs/navegador',
  '/api/notificacoes',
  '/api/mensagens',
  '/api/preferencias',
  '/api/frete/sugestao',
  '/api/auth/',
];

/** A requisição pode mudar o que `GET /coletas` devolve. */
export function escritaMexeNaLista(metodo: string, caminho: string): boolean {
  const m = (metodo || '').toUpperCase();
  if (m === 'GET' || m === 'HEAD' || m === 'OPTIONS') return false;
  const semQuery = (caminho || '').split('?')[0];
  return !ESCRITAS_QUE_NAO_MEXEM_NA_LISTA.some((prefixo) =>
    semQuery.startsWith(prefixo),
  );
}

/**
 * O middleware que avisa o cache de cada escrita. Fica no `main.ts`
 * (`app.use`), ao lado do das medidas e pelo mesmo motivo: um ponto só, antes
 * de qualquer rota, sem depender de cada serviço lembrar de avisar.
 */
export function criarMiddlewareDaLista(cache: CacheDaListaDeAnuncios) {
  return (req: Request, res: Response, next: NextFunction) => {
    if (escritaMexeNaLista(req.method, req.originalUrl || req.url || '')) {
      const fim = cache.inicioDeEscrita();
      res.on('finish', fim);
      res.on('close', fim);
    }
    next();
  };
}
