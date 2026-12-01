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
 */

/** Teto de fotos por anúncio. Cinco mostram o lote; mais que isso só pesa no banco. */
export const MAXIMO_FOTOS_POR_ANUNCIO = 5;

/** O começo que toda foto aceita tem: imagem que todo navegador desenha. */
export const PREFIXO_FOTO = new RegExp(
  `^data:(${TIPOS_ANEXO_ACEITOS.map((t) => t.replace('/', '\\/')).join('|')});base64,`,
);

export const AVISO_SEM_FOTO =
  'Anexe ao menos uma foto do resíduo: é por ela que o comprador confere o material antes de comprar.';

export const AVISO_FOTOS_DEMAIS = `Envie no máximo ${MAXIMO_FOTOS_POR_ANUNCIO} fotos do resíduo.`;

export const AVISO_FOTO_GRANDE =
  'Cada foto deve ter no máximo 2 MB. Reduza a resolução e tente novamente.';

/**
 * As fotos gravadas num material, venha a coluna como vier.
 *
 * Linha antiga guardou o TEXTO `'[]'` (a criação gravava `m.fotos || '[]'`),
 * então o valor pode voltar lista ou texto com a lista. Item que não é texto
 * nem objeto com `url`/`src` fica de fora — é o mesmo critério da web
 * (`fotoDoResiduo`) e do app (`fotosDosMateriais`).
 */
export function fotosDoMaterial(valor: unknown): unknown[] {
  let bruto = valor;
  if (typeof bruto === 'string') {
    try {
      bruto = JSON.parse(bruto);
    } catch {
      return [];
    }
  }
  if (!Array.isArray(bruto)) return [];
  return bruto.filter((item) => {
    if (typeof item === 'string') return item.trim().length > 0;
    if (item && typeof item === 'object') {
      const { url, src } = item as { url?: unknown; src?: unknown };
      return typeof url === 'string' || typeof src === 'string';
    }
    return false;
  });
}

/** Quantas fotos o anúncio tem, somando todos os materiais. */
export function contarFotosDoAnuncio(materiais: unknown): number {
  if (!Array.isArray(materiais)) return 0;
  return materiais.reduce<number>(
    (soma, m) => soma + fotosDoMaterial((m as { fotos?: unknown })?.fotos).length,
    0,
  );
}

/**
 * O motivo de a foto ser recusada, ou `null` se ela serve.
 *
 * Conferência EXATA, a mesma do anexo do chat (`MensagensService.validarAnexo`):
 * prefixo de imagem aceita, base64 canônico e tamanho em bytes CALCULADO a
 * partir do comprimento — sem `Buffer.from`, que alocaria os megabytes só
 * para medir. O DTO já peneirou o grosso; esta é a que vale para qualquer
 * caminho que chame `ColetasService.create`, inclusive os que não passam pela
 * rota HTTP.
 */
export function problemaDaFoto(foto: unknown): string | null {
  if (typeof foto !== 'string') {
    return 'Cada foto do resíduo deve ser uma imagem JPEG, PNG ou WebP.';
  }

  const texto = foto.trim();
  const prefixo = texto.match(PREFIXO_FOTO);
  if (!prefixo) {
    return 'Cada foto do resíduo deve ser uma imagem JPEG, PNG ou WebP.';
  }

  const base64 = texto.slice(prefixo[0].length);
  if (
    base64.length === 0 ||
    base64.length % 4 !== 0 ||
    !/^[A-Za-z0-9+/]+={0,2}$/.test(base64)
  ) {
    return 'Uma das fotos do resíduo não é uma imagem válida. Escolha a foto de novo.';
  }

  const preenchimento = base64.endsWith('==') ? 2 : base64.endsWith('=') ? 1 : 0;
  const bytes = (base64.length / 4) * 3 - preenchimento;
  if (bytes > LIMITE_ANEXO_BYTES) return AVISO_FOTO_GRANDE;

  return null;
}

/**
 * Os materiais como a LISTA de anúncios os devolve: só a primeira foto do
 * anúncio inteiro, e o total ao lado.
 *
 * `GET /coletas` é público e o app pede até cem cards de uma vez. Com as fotos
 * inteiras, cada card carregaria até cinco imagens de centenas de KB — uma
 * página do mapa passaria de dezenas de MB para mostrar uma miniatura por
 * card. A primeira foto basta para a miniatura (é a que `fotoDoResiduo`, na
 * web, e `fotosDosMateriais`, no app, mostram); as outras vêm na leitura do
 * card, `GET /coletas/:id`, que continua devolvendo todas.
 *
 * Anúncio sem foto nenhuma — os publicados antes do RF09 — sai com as listas
 * vazias e `totalDeFotos` zero, e as telas mostram o ícone do material.
 */
export function resumirFotosParaLista<M extends { fotos?: unknown }>(
  materiais: M[] | null | undefined,
): { materiais: Array<M & { fotos: unknown[] }>; totalDeFotos: number } {
  let jaTemMiniatura = false;
  let totalDeFotos = 0;

  const resumidos = (Array.isArray(materiais) ? materiais : []).map((m) => {
    const fotos = fotosDoMaterial(m?.fotos);
    totalDeFotos += fotos.length;
    if (!jaTemMiniatura && fotos.length > 0) {
      jaTemMiniatura = true;
      return { ...m, fotos: [fotos[0]] };
    }
    return { ...m, fotos: [] };
  });

  return { materiais: resumidos, totalDeFotos };
}
