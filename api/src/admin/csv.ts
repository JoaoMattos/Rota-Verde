/**
 * CSV para planilha em português: separador `;` (é o que o Excel brasileiro
 * abre sem pedir assistente de importação) e BOM UTF-8 (sem ele a acentuação
 * sai quebrada).
 */

const BOM = '﻿';

/**
 * Uma célula, com a defesa contra injeção de fórmula.
 *
 * Texto que começa com `=`, `+`, `-`, `@`, tabulação ou retorno de carro é
 * lido como FÓRMULA pelo Excel e pelo Sheets. A trilha de auditoria guarda
 * texto que veio de usuário (user-agent, e-mail digitado no login), então um
 * atacante poderia plantar uma fórmula que executa na máquina de quem exporta.
 * O apóstrofo à frente a torna texto.
 *
 * Números nunca recebem o prefixo: `-5` como número é legítimo.
 */
export function celulaCsv(valor: unknown): string {
  if (valor === null || valor === undefined) return '';

  let texto: string;
  if (typeof valor === 'number' || typeof valor === 'boolean') {
    return String(valor);
  } else if (valor instanceof Date) {
    texto = valor.toISOString();
  } else if (typeof valor === 'object') {
    texto = JSON.stringify(valor);
  } else {
    texto = String(valor);
  }

  if (/^[=+\-@\t\r]/.test(texto)) texto = `'${texto}`;

  if (/[";\n\r]/.test(texto)) texto = `"${texto.replace(/"/g, '""')}"`;
  return texto;
}

export function montarCsv(colunas: string[], linhas: unknown[][]): string {
  const cabecalho = colunas.map(celulaCsv).join(';');
  const corpo = linhas.map((linha) => linha.map(celulaCsv).join(';'));
  return BOM + [cabecalho, ...corpo].join('\r\n') + '\r\n';
}
