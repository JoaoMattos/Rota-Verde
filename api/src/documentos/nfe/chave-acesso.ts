/**
 * A chave de acesso da NF-e — 44 posições, montada aqui do mesmo jeito que o
 * Portal da NF-e descreve (Manual de Orientação do Contribuinte / Nota
 * Técnica 2019.001): cUF(2) + AAMM(4) + CNPJ(14) + mod(2) + serie(3) +
 * nNF(9) + tpEmis(1) + cNF(8) + cDV(1) = 44 dígitos.
 *
 * Isto NÃO é o suficiente para uma chave válida perante a SEFAZ: a chave só
 * vale alguma coisa depois que a nota é autorizada, e autorização exige a
 * assinatura XMLDSig com certificado ICP-Brasil A1 e o TLS mútuo contra o
 * webservice — que é exatamente o que falta neste projeto (ver
 * `provedores/provedor-documentos.ts`). O que este arquivo garante é só a
 * MECÂNICA do dígito verificador e do formato, que não depende de
 * credenciamento nenhum e pode ser conferida deterministicamente.
 *
 * cUF de Minas Gerais é 31 (tabela do IBGE usada pela SEFAZ).
 */

/** Os campos que compõem o corpo de 43 dígitos, antes do DV. */
export interface ParametrosChaveAcesso {
  /** Código da UF do emitente (tabela IBGE). MG = 31. */
  cUF: number | string;
  /** Ano e mês de emissão, 4 dígitos, formato AAMM. */
  aamm: string;
  /** CNPJ do emitente, só dígitos, 14 posições. */
  cnpj: string;
  /** Modelo do documento fiscal. NF-e = '55'. */
  mod: number | string;
  /** Série da nota, até 3 dígitos. */
  serie: number | string;
  /** Número da nota, até 9 dígitos. */
  nNF: number | string;
  /** Forma de emissão. '1' = normal. */
  tpEmis: number | string;
  /** Código numérico aleatório, 8 dígitos — ver `gerarCNF`. */
  cNF: string;
}

/** Zero-preenche à esquerda depois de tirar tudo que não é dígito. */
function pad(valor: number | string, tamanho: number): string {
  return String(valor).replace(/\D/g, '').padStart(tamanho, '0');
}

/**
 * Dígito verificador módulo 11 da chave de acesso.
 *
 * Regra (NT 2019.001): soma os 43 dígitos multiplicados por pesos cíclicos
 * 2,3,4,5,6,7,8,9 aplicados da DIREITA para a ESQUERDA (reinicia em 2 depois
 * do 9); `resto = soma % 11`; `cDV = 0` quando o resto é 0 ou 1, senão
 * `cDV = 11 - resto`.
 *
 * @param chave43 os 43 primeiros dígitos da chave (sem o DV).
 */
export function digitoVerificador(chave43: string): string {
  if (!/^\d{43}$/.test(chave43)) {
    throw new Error(
      `digitoVerificador espera 43 dígitos numéricos, recebeu ${chave43.length} posições.`,
    );
  }

  let soma = 0;
  let peso = 2;
  for (let i = chave43.length - 1; i >= 0; i--) {
    soma += Number(chave43[i]) * peso;
    peso = peso === 9 ? 2 : peso + 1;
  }

  const resto = soma % 11;
  const dv = resto === 0 || resto === 1 ? 0 : 11 - resto;
  return String(dv);
}

/**
 * Monta a chave de acesso completa de 44 posições.
 *
 * Cada campo é zero-preenchido para o seu tamanho fixo; se algum campo
 * chegar maior que o esperado (ex.: CNPJ com mais de 14 dígitos por engano
 * de quem chamou), o corpo passa de 43 posições e a função lança em vez de
 * truncar em silêncio — truncar dígito de chave fiscal é o tipo de bug que
 * some sem ninguém perceber até o documento ser rejeitado.
 */
export function montarChaveAcesso(p: ParametrosChaveAcesso): string {
  const corpo =
    pad(p.cUF, 2) +
    pad(p.aamm, 4) +
    pad(p.cnpj, 14) +
    pad(p.mod, 2) +
    pad(p.serie, 3) +
    pad(p.nNF, 9) +
    pad(p.tpEmis, 1) +
    pad(p.cNF, 8);

  if (!/^\d{43}$/.test(corpo)) {
    throw new Error(
      `Parâmetros da chave de acesso resultaram em corpo de ${corpo.length} ` +
        'dígitos; esperado 43. Confira o tamanho de cada campo (ex.: CNPJ ' +
        'com mais de 14 dígitos).',
    );
  }

  return corpo + digitoVerificador(corpo);
}

/**
 * As sequências de código numérico (`cNF`) que a SEFAZ recusa com o erro
 * 897 — Rejeição: "Código Numérico inválido". Além destas dez sequências
 * crescentes de 8 dígitos, também são recusados cNF == nNF e cNF com todos
 * os dígitos iguais (ambos tratados à parte em `cNFValido`).
 */
export const SEQUENCIAS_CNF_PROIBIDAS: readonly string[] = [
  '12345678',
  '23456789',
  '34567890',
  '45678901',
  '56789012',
  '67890123',
  '78901234',
  '89012345',
  '90123456',
  '01234567',
];

/**
 * Confere se um `cNF` de 8 dígitos passaria pela rejeição 897 para o `nNF`
 * dado. Usado tanto por `gerarCNF` (para não sortear um valor proibido)
 * quanto pelos testes (para provar que o gerador nunca produz um).
 */
export function cNFValido(cNF: string, nNF: number | string): boolean {
  if (!/^\d{8}$/.test(cNF)) return false;
  if (Number(cNF) === Number(nNF)) return false;
  if (/^(\d)\1{7}$/.test(cNF)) return false;
  if (SEQUENCIAS_CNF_PROIBIDAS.includes(cNF)) return false;
  return true;
}

/**
 * Sorteia um `cNF` de 8 dígitos que respeita a rejeição 897 para o `nNF`
 * dado. O limite de tentativas é só uma rede de segurança contra bug de
 * lógica; na prática a chance de colidir com uma das onze combinações
 * proibidas em 10^8 possibilidades é desprezível.
 */
export function gerarCNF(nNF: number | string): string {
  for (let tentativa = 0; tentativa < 1000; tentativa++) {
    const cNF = String(Math.floor(Math.random() * 1e8)).padStart(8, '0');
    if (cNFValido(cNF, nNF)) return cNF;
  }
  throw new Error('Não foi possível gerar um cNF válido após 1000 tentativas.');
}
