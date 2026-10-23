/**
 * Lê do caminho da requisição QUAL registro ela tocou.
 *
 * É o que liga uma chamada à API ao pedido do painel de administração:
 * `PATCH /api/compras/42/responder-compra` é uma ação sobre a coleta 42, e
 * `POST /api/pagamentos/7/confirmar-simulado` é sobre o pagamento 7 — que o
 * painel, por sua vez, sabe de qual coleta é.
 *
 * A tabela abaixo segue os controllers como estão em 22/10/2026. Rota nova
 * que não estiver aqui é gravada sem entidade (não se perde, só não aparece
 * na linha do tempo do pedido); quem acrescentar um controller com `:id`
 * deve acrescentar a linha correspondente e o caso no spec.
 */

export interface EntidadeDaRota {
  entidade: string | null;
  entidadeId: number | null;
}

const SEM_ENTIDADE: EntidadeDaRota = { entidade: null, entidadeId: null };

function inteiro(trecho?: string): number | null {
  return trecho && /^\d+$/.test(trecho) ? Number(trecho) : null;
}

function com(entidade: string, id: number | null): EntidadeDaRota {
  return id === null ? SEM_ENTIDADE : { entidade, entidadeId: id };
}

export function entidadeDaRota(caminho: string): EntidadeDaRota {
  const partes = caminho.split('?')[0].split('/').filter(Boolean);
  const inicio = partes[0] === 'api' ? 1 : 0;
  const [recurso, a, b] = partes.slice(inicio);

  switch (recurso) {
    case 'coletas':
      return com('coleta', inteiro(a));
    case 'compras':
      if (a === 'negociacao') return com('negociacao', inteiro(b));
      return com('coleta', inteiro(a));
    case 'pagamentos':
      // POST/GET /pagamentos/:coletaId; as ações sobre UMA cobrança usam o
      // id do pagamento: /pagamentos/:pagamentoId/confirmar-simulado|cancelar
      if (b === 'confirmar-simulado' || b === 'cancelar') {
        return com('pagamento', inteiro(a));
      }
      return com('coleta', inteiro(a));
    case 'documentos':
      if (a === 'item') return com('documento', inteiro(b));
      return com('coleta', inteiro(a));
    case 'mensagens':
      if (a === 'anexo') return com('mensagem', inteiro(b));
      return com('coleta', inteiro(a));
    case 'transporte':
      return com('proposta_transporte', inteiro(a));
    case 'users':
      return com('usuario', inteiro(a));
    case 'admin':
      if (a === 'contas') return com('usuario', inteiro(b));
      if (a === 'pedidos') return com('coleta', inteiro(b));
      return SEM_ENTIDADE;
    default:
      return SEM_ENTIDADE;
  }
}

/**
 * A mensagem que a API devolveu ao cliente numa resposta de erro.
 *
 * O Nest responde `{ statusCode, message, error }`, com `message` texto ou
 * lista (erros de validação). Corpo que não é JSON vira texto cru. Cortado
 * em 500 caracteres, o tamanho da coluna.
 */
export function mensagemDeErro(corpo: unknown): string | null {
  if (corpo === undefined || corpo === null) return null;

  let valor: unknown = corpo;
  if (Buffer.isBuffer(valor)) valor = valor.toString('utf8');
  if (typeof valor === 'string') {
    const texto = valor;
    try {
      valor = JSON.parse(texto);
    } catch {
      return texto.slice(0, 500) || null;
    }
  }

  if (valor && typeof valor === 'object') {
    const mensagem = (valor as { message?: unknown }).message;
    if (Array.isArray(mensagem)) return mensagem.join('; ').slice(0, 500);
    if (typeof mensagem === 'string') return mensagem.slice(0, 500);
    return JSON.stringify(valor).slice(0, 500);
  }
  return String(valor).slice(0, 500);
}
