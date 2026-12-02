import {
  LIMITE_ANEXO_BYTES,
  TIPOS_ANEXO_ACEITOS,
} from '../mensagens/dto/enviar-mensagem.dto';

/**
 * AS FOTOS DO RESÍDUO NO ANÚNCIO (RF09).
 *
 * Moram em `material.fotos`, coluna JSON que existe desde o primeiro schema e
 * que nada gravava. Vão no mesmo formato da prova de recebimento e dos anexos
 * do chat: *data URL* de imagem dentro do banco, porque o disco da hospedagem
 * é efêmero e ainda não há provedor de armazenamento (issue #3). Os limites
 * também são os daqueles dois — tipos e 2 MB por imagem vêm do DTO do chat, o
 * precedente do projeto, e não de um número novo.
 *
 * A regra "ao menos uma foto" vale para o ANÚNCIO, não para cada material: o
 * vendedor que junta plástico e papelão no mesmo lote fotografa o lote, e
 * exigir uma foto por material o faria tirar a mesma foto duas vezes. As
 * telas mandam as fotos no primeiro material; quem lê procura em todos.
 *
 * FOTO E MINIATURA (02/12/2026). Com 50 pessoas ao mesmo tempo a lista do
 * mapa levava 8 s: cada card arrastava a foto inteira — centenas de KB — do
 * banco até a tela, só para virar um quadradinho de 72 px. Desde então a web
 * e o app geram, na hora em que a pessoa escolhe a foto, uma MINIATURA (lado
 * maior de 320 px, JPEG, alvo de 30 KB) e mandam as duas. Cada foto passou a
 * ser gravada como `{ foto, miniatura }`; as listas levam só a miniatura e a
 * foto inteira sai por `GET /coletas/:id/fotos/:indice`, uma de cada vez e com
 * cache no navegador. A coluna é a mesma — nada mudou no banco —, e quem lê
 * continua aceitando o formato antigo (o texto da foto, sem miniatura).
 */

/** Teto de fotos por anúncio. Cinco mostram o lote; mais que isso só pesa no banco. */
export const MAXIMO_FOTOS_POR_ANUNCIO = 5;

/**
 * Teto da miniatura, em bytes da imagem. As telas miram 30 KB; o dobro é a
 * folga para foto muito detalhada, e acima disso não é miniatura — é uma foto
 * inteira entrando pela porta da lista.
 */
export const LIMITE_MINIATURA_BYTES = 60 * 1024;

/** O mesmo teto em CARACTERES de base64, mais o prefixo (como `LIMITE_ANEXO_CARACTERES`). */
export const LIMITE_MINIATURA_CARACTERES =
  4 * Math.ceil(LIMITE_MINIATURA_BYTES / 3) + 64;

/** O começo que toda foto aceita tem: imagem que todo navegador desenha. */
export const PREFIXO_FOTO = new RegExp(
  `^data:(${TIPOS_ANEXO_ACEITOS.map((t) => t.replace('/', '\\/')).join('|')});base64,`,
);

export const AVISO_SEM_FOTO =
  'Anexe ao menos uma foto do resíduo: é por ela que o comprador confere o material antes de comprar.';

export const AVISO_FOTOS_DEMAIS = `Envie no máximo ${MAXIMO_FOTOS_POR_ANUNCIO} fotos do resíduo.`;

export const AVISO_FOTO_GRANDE =
  'Cada foto deve ter no máximo 2 MB. Reduza a resolução e tente novamente.';

export const AVISO_MINIATURA_GRANDE =
  'Cada miniatura deve ter no máximo 60 KB. Escolha a foto de novo para a miniatura ser refeita.';

export const AVISO_MINIATURAS_DEMAIS =
  'Há mais miniaturas que fotos no material: envie uma miniatura por foto, na mesma ordem.';

/**
 * Uma foto do anúncio como fica gravada: a imagem e a miniatura dela, se
 * houver. `type`, e não `interface`, para caber direto no JSON do Prisma.
 */
export type FotoGravada = {
  foto: string;
  miniatura: string | null;
};

/**
 * O que uma tela precisa saber das fotos de um material sem carregar as fotos
 * inteiras: quantas são e a miniatura de cada posição (nula quando a foto é do
 * formato antigo, sem miniatura). `fotos` vem junto só quando a coluna já foi
 * lida inteira — o caminho de reserva, sem as funções de JSON do banco.
 */
export interface ResumoDasFotos {
  total: number;
  miniaturas: Array<string | null>;
  fotos?: FotoGravada[];
}

/**
 * A coluna lida como lista, venha como vier.
 *
 * Linha antiga guardou o TEXTO `'[]'` (a criação gravava `m.fotos || '[]'`),
 * então o valor pode voltar lista ou texto com a lista.
 */
function listaDaColuna(valor: unknown): unknown[] {
  let bruto = valor;
  if (typeof bruto === 'string') {
    try {
      bruto = JSON.parse(bruto);
    } catch {
      return [];
    }
  }
  return Array.isArray(bruto) ? bruto : [];
}

/** Texto não vazio, já aparado; o resto vira `null`. */
function textoOuNulo(valor: unknown): string | null {
  if (typeof valor !== 'string') return null;
  const limpo = valor.trim();
  return limpo.length > 0 ? limpo : null;
}

/**
 * Uma foto gravada, no formato de hoje, ou `null` se o item não é foto.
 *
 * Aceita os três formatos que a coluna já viu: o de hoje (`{ foto,
 * miniatura }`), o texto da foto (de 30/11 a 02/12, sem miniatura) e o objeto
 * com `url`/`src` que a web e o app sempre souberam ler.
 */
export function lerFoto(item: unknown): FotoGravada | null {
  const comoTexto = textoOuNulo(item);
  if (comoTexto) return { foto: comoTexto, miniatura: null };
  if (!item || typeof item !== 'object') return null;

  const { foto, miniatura, url, src } = item as Record<string, unknown>;
  const imagem = textoOuNulo(foto) ?? textoOuNulo(url) ?? textoOuNulo(src);
  if (!imagem) return null;
  const pequena = textoOuNulo(miniatura);
  return {
    foto: imagem,
    miniatura: pequena && PREFIXO_FOTO.test(pequena) ? pequena : null,
  };
}

/**
 * As fotos gravadas num material, como itens crus (o que o corpo da criação
 * manda e o que a coluna guarda). Item que não é foto fica de fora — é o mesmo
 * critério da web (`fotoDoResiduo`) e do app (`fotosDosMateriais`).
 */
export function fotosDoMaterial(valor: unknown): unknown[] {
  return listaDaColuna(valor).filter((item) => lerFoto(item) !== null);
}

/** As fotos de um material já no formato de hoje, na ordem em que foram gravadas. */
export function lerFotosDoMaterial(valor: unknown): FotoGravada[] {
  const fotos: FotoGravada[] = [];
  for (const item of listaDaColuna(valor)) {
    const foto = lerFoto(item);
    if (foto) fotos.push(foto);
  }
  return fotos;
}

/** O resumo de um material a partir da coluna inteira (o caminho de reserva). */
export function resumirFotosGravadas(valor: unknown): ResumoDasFotos {
  const fotos = lerFotosDoMaterial(valor);
  return {
    total: fotos.length,
    miniaturas: fotos.map((f) => f.miniatura),
    fotos,
  };
}

/** Quantas fotos o anúncio tem, somando todos os materiais. */
export function contarFotosDoAnuncio(materiais: unknown): number {
  if (!Array.isArray(materiais)) return 0;
  return materiais.reduce<number>(
    (soma, m) =>
      soma + fotosDoMaterial((m as { fotos?: unknown })?.fotos).length,
    0,
  );
}

/**
 * O motivo de a imagem ser recusada, ou `null` se ela serve.
 *
 * Conferência EXATA, a mesma do anexo do chat (`MensagensService.validarAnexo`):
 * prefixo de imagem aceita, base64 canônico e tamanho em bytes CALCULADO a
 * partir do comprimento — sem `Buffer.from`, que alocaria os megabytes só
 * para medir.
 */
function problemaDaImagem(
  valor: unknown,
  limiteBytes: number,
  textos: { tipo: string; invalida: string; grande: string },
): string | null {
  if (typeof valor !== 'string') return textos.tipo;

  const texto = valor.trim();
  const prefixo = texto.match(PREFIXO_FOTO);
  if (!prefixo) return textos.tipo;

  const base64 = texto.slice(prefixo[0].length);
  if (
    base64.length === 0 ||
    base64.length % 4 !== 0 ||
    !/^[A-Za-z0-9+/]+={0,2}$/.test(base64)
  ) {
    return textos.invalida;
  }

  const preenchimento = base64.endsWith('==')
    ? 2
    : base64.endsWith('=')
      ? 1
      : 0;
  const bytes = (base64.length / 4) * 3 - preenchimento;
  if (bytes > limiteBytes) return textos.grande;

  return null;
}

/**
 * O motivo de a foto ser recusada, ou `null` se ela serve.
 *
 * O DTO já peneirou o grosso; esta é a que vale para qualquer caminho que
 * chame `ColetasService.create`, inclusive os que não passam pela rota HTTP.
 */
export function problemaDaFoto(foto: unknown): string | null {
  return problemaDaImagem(foto, LIMITE_ANEXO_BYTES, {
    tipo: 'Cada foto do resíduo deve ser uma imagem JPEG, PNG ou WebP.',
    invalida:
      'Uma das fotos do resíduo não é uma imagem válida. Escolha a foto de novo.',
    grande: AVISO_FOTO_GRANDE,
  });
}

/** A mesma conferência da foto, com o teto da miniatura. */
export function problemaDaMiniatura(miniatura: unknown): string | null {
  return problemaDaImagem(miniatura, LIMITE_MINIATURA_BYTES, {
    tipo: 'Cada miniatura do resíduo deve ser uma imagem JPEG, PNG ou WebP.',
    invalida:
      'Uma das miniaturas do resíduo não é uma imagem válida. Escolha a foto de novo.',
    grande: AVISO_MINIATURA_GRANDE,
  });
}

/**
 * O endereço da foto inteira, RELATIVO ao endereço da API (sem o `/api`): a
 * web e o app juntam com o endereço que já usam para todo o resto. O índice
 * conta as fotos do anúncio inteiro, material a material, na ordem gravada.
 */
export function caminhoDaFoto(coletaId: number, indice: number): string {
  return `/coletas/${coletaId}/fotos/${indice}`;
}

/**
 * Os materiais como a LISTA de anúncios os devolve: só a MINIATURA da primeira
 * foto do anúncio inteiro, e o total ao lado.
 *
 * `GET /coletas` é público e o app pede até cem cards de uma vez. A miniatura
 * sai como TEXTO dentro de `fotos`, no mesmo lugar em que a foto inteira saía
 * até 02/12/2026 — é o que `fotoDoResiduo` (web) e `fotosDosMateriais` (app)
 * já leem, então as versões publicadas continuam mostrando a capa, agora leve.
 *
 * Foto sem miniatura (as publicadas antes dela) não vira capa: a lista NUNCA
 * leva a foto inteira. O card mostra o ícone do material, e a foto continua a
 * um toque, na leitura do card.
 */
export function fotosDaLista<M extends { id: number }>(
  materiais: M[] | null | undefined,
  resumos: Map<number, ResumoDasFotos>,
): { materiais: Array<M & { fotos: string[] }>; totalDeFotos: number } {
  let jaTemCapa = false;
  let totalDeFotos = 0;

  const resumidos = (Array.isArray(materiais) ? materiais : []).map((m) => {
    const resumo = resumos.get(m.id);
    const total = resumo?.total ?? 0;
    totalDeFotos += total;
    if (!jaTemCapa && total > 0) {
      jaTemCapa = true;
      const capa = resumo?.miniaturas[0] ?? null;
      return { ...m, fotos: capa ? [capa] : [] };
    }
    return { ...m, fotos: [] as string[] };
  });

  return { materiais: resumidos, totalDeFotos };
}

/** Uma foto como a leitura do card a devolve. */
export interface FotoNaLeitura {
  miniatura: string | null;
  url: string;
}

/**
 * Os materiais como a LEITURA do card (`GET /coletas/:id`) e a criação os
 * devolvem: cada foto com a miniatura e o endereço da foto inteira, sem a foto
 * em base64 — que saía inteira, até cinco de 2 MB, a cada card aberto.
 */
export function fotosDaLeitura<M extends { id: number }>(
  coletaId: number,
  materiais: M[] | null | undefined,
  resumos: Map<number, ResumoDasFotos>,
): { materiais: Array<M & { fotos: FotoNaLeitura[] }>; totalDeFotos: number } {
  let indice = 0;

  const lidos = (Array.isArray(materiais) ? materiais : []).map((m) => {
    const resumo = resumos.get(m.id);
    const total = resumo?.total ?? 0;
    const fotos: FotoNaLeitura[] = [];
    for (let k = 0; k < total; k++) {
      fotos.push({
        miniatura: resumo?.miniaturas[k] ?? null,
        url: caminhoDaFoto(coletaId, indice + k),
      });
    }
    indice += total;
    return { ...m, fotos };
  });

  return { materiais: lidos, totalDeFotos: indice };
}

/** O tipo e os bytes de uma foto em data URL, ou `null` se o texto não é uma. */
export function decodificarFoto(
  texto: string | null | undefined,
): { tipo: string; bytes: Buffer; base64: string } | null {
  if (typeof texto !== 'string') return null;
  const limpo = texto.trim();
  const prefixo = limpo.match(PREFIXO_FOTO);
  if (!prefixo) return null;
  const base64 = limpo.slice(prefixo[0].length);
  if (base64.length === 0) return null;
  return { tipo: prefixo[1], bytes: Buffer.from(base64, 'base64'), base64 };
}
