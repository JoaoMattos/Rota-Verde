import 'package:flutter/material.dart';

import '../../../core/format/brl.dart';
import '../../../core/ui/feedback.dart';

/// Leitura tolerante do JSON do painel. O painel mostra o que o servidor mandou
/// e nunca quebra por um campo que veio de outro jeito: número como texto
/// (`Decimal` do Prisma), campo ausente, lista no lugar de objeto.

Map<String, dynamic> mapaDe(Object? v) =>
    v is Map ? v.cast<String, dynamic>() : const {};

List<Map<String, dynamic>> listaDe(Object? v) => [
  for (final item in (v is List ? v : const []))
    if (item is Map) item.cast<String, dynamic>(),
];

List<String> textosDe(Object? v) => [
  for (final item in (v is List ? v : const []))
    if (item != null) item.toString(),
];

String? textoDe(Object? v) {
  if (v == null) return null;
  final t = v.toString().trim();
  return t.isEmpty ? null : t;
}

double? numeroDe(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.trim());
  return null;
}

int? inteiroDe(Object? v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.trim());
  return null;
}

DateTime? dataDe(Object? v) =>
    v is String ? DateTime.tryParse(v)?.toLocal() : null;

List<double> numerosDe(Object? v) => [
  for (final item in (v is List ? v : const [])) numeroDe(item) ?? 0,
];

/// Uma pessoa citada numa tela (`{ id, nome }`), quando há para onde ir.
class ParteAdmin {
  const ParteAdmin({required this.id, required this.nome});

  final int id;
  final String nome;

  static ParteAdmin? de(Object? v) {
    final m = mapaDe(v);
    final id = inteiroDe(m['id']);
    if (id == null) return null;
    return ParteAdmin(id: id, nome: textoDe(m['nome']) ?? 'Conta #$id');
  }
}

// ===================== formatação =====================
// Só mostra: o painel nunca refaz conta de dinheiro (a regra mora no servidor).

/// `2220.5` vira `R$ 2.220,50`; sem valor, um travessão.
String reais(Object? v) {
  final n = numeroDe(v);
  if (n == null) return '—';
  return brl((n * 100).round());
}

/// `R$ 2.220` (sem centavos), para os totais do dinheiro.
String reaisInteiros(Object? v) {
  final n = numeroDe(v);
  if (n == null) return '—';
  // Arredonda para o real mais próximo: truncar 4.620,50 para 4.620 faria o
  // total de uma soma parecer menor do que é.
  return brl(n.round() * 100, comCentavos: false);
}

String numeroBr(Object? v) {
  final n = numeroDe(v);
  return n == null ? '—' : inteiroBr(n.round());
}

/// "1 estorno", "3 estornos": a conta com a palavra no singular ou no plural.
String contagemDe(Object? n, String singular, String plural) {
  final v = numeroDe(n) ?? 0;
  return '${numeroBr(v)} ${v == 1 ? singular : plural}';
}

/// `0.0153` vira `1,5%`.
String percentual(Object? fracao, {int casas = 1}) {
  final n = numeroDe(fracao);
  if (n == null) return '—';
  return '${(n * 100).toStringAsFixed(casas).replaceFirst('.', ',')}%';
}

String _dois(int n) => n.toString().padLeft(2, '0');

/// "25/10 14:32" no horário do aparelho.
String dataHora(Object? v) {
  final d = v is DateTime ? v.toLocal() : dataDe(v);
  if (d == null) return '—';
  return '${_dois(d.day)}/${_dois(d.month)} ${_dois(d.hour)}:${_dois(d.minute)}';
}

/// "14:32:10".
String horaCompleta(DateTime? d) =>
    d == null ? '—' : '${_dois(d.hour)}:${_dois(d.minute)}:${_dois(d.second)}';

/// "14:32" (a hora de um instante ISO).
String horaCurta(Object? v) {
  final d = v is DateTime ? v.toLocal() : dataDe(v);
  return d == null ? '—' : '${_dois(d.hour)}:${_dois(d.minute)}';
}

/// "2026-10-29" vira "29/10/2026".
String diaDaChave(Object? v) {
  final t = textoDe(v);
  if (t == null) return '—';
  final partes = t.split('T').first.split('-');
  return partes.length == 3 ? '${partes[2]}/${partes[1]}/${partes[0]}' : t;
}

String bytesBr(Object? v) {
  final n = numeroDe(v);
  if (n == null) return '—';
  if (n < 1024) return '${n.round()} B';
  const unidades = ['KB', 'MB', 'GB', 'TB'];
  var valor = n / 1024;
  var i = 0;
  while (valor >= 1024 && i < unidades.length - 1) {
    valor /= 1024;
    i++;
  }
  final casas = valor >= 100 ? 0 : 1;
  return '${valor.toStringAsFixed(casas).replaceFirst('.', ',')} ${unidades[i]}';
}

/// "3 d 4 h", "2 h 10 min" ou "12 min".
String duracaoBr(Object? segundos) {
  final s = numeroDe(segundos);
  if (s == null) return '—';
  final total = s.floor();
  final d = total ~/ 86400;
  final h = (total % 86400) ~/ 3600;
  final m = (total % 3600) ~/ 60;
  if (d > 0) return '$d d $h h';
  if (h > 0) return '$h h $m min';
  return '$m min';
}

// ===================== rótulos e cores =====================

/// A situação de uma coleta, como o painel a escreve.
const statusDeColeta = {
  'disponivel': ('Disponível', JTone.ok),
  'negociando': ('Negociando', JTone.warn),
  'agendada': ('Agendada', JTone.info),
  'em_transito': ('Em trânsito', JTone.info),
  'finalizada': ('Finalizada', JTone.ok),
  'cancelada': ('Cancelada', JTone.bad),
};

/// O status do **pedido** (a compra), na ordem do fluxo.
const statusDoPedido = {
  'aguardando_agendamento': ('Aguardando agendamento', JTone.warn),
  'aguardando_aceite': ('Aguardando aceite do vendedor', JTone.warn),
  'aguardando_pagamento': ('Aguardando pagamento', JTone.warn),
  'aguardando_transportadora': ('Aguardando transportadora', JTone.warn),
  'pronto_para_coleta': ('Pronto para coleta', JTone.info),
  'em_transporte': ('Em transporte', JTone.info),
  'concluido': ('Concluído', JTone.ok),
  'cancelado': ('Cancelado', JTone.bad),
};

const modalidades = {
  'retirada': 'Retirada pelo comprador',
  'entrega_gerador': 'Vendedor entrega',
  'terceirizada': 'Transportadora',
};

/// A situação de um pagamento e o tom dela.
JTone tomDoPagamento(String? situacao) => switch (situacao) {
  'liberado' => JTone.ok,
  'em_custodia' => JTone.info,
  'aguardando' || 'expirado' => JTone.warn,
  'recusado' => JTone.bad,
  'estornado' => JTone.info,
  _ => JTone.neutral,
};

/// A situação de um pagamento, por extenso.
String rotuloDoPagamento(String? situacao) => switch (situacao) {
  'aguardando' => 'Aguardando',
  'em_custodia' => 'Em custódia',
  'liberado' => 'Liberado',
  'recusado' => 'Recusado',
  'expirado' => 'Expirado',
  'estornado' => 'Estornado',
  'cancelado' => 'Cancelado',
  _ => situacao ?? '—',
};

String rotuloDoMeio(String? meio) => switch (meio) {
  'pix' => 'Pix',
  'credito' => 'Crédito',
  'debito' => 'Débito',
  _ => meio ?? '—',
};

/// Dinheiro que não seguiu o caminho feliz.
const situacoesDeExcecao = ['recusado', 'expirado', 'estornado', 'cancelado'];

JTone tomDoDocumento(String? situacao) => switch (situacao) {
  'emitido' => JTone.ok,
  'pendente' => JTone.warn,
  _ => JTone.bad,
};

/// Verde 2xx, âmbar 4xx, vermelho 5xx. O texto mostra o código, então a cor
/// nunca é a única pista.
JTone tomDoStatusHttp(int? status) {
  final s = status ?? 0;
  if (s >= 500) return JTone.bad;
  if (s >= 400) return JTone.warn;
  if (s >= 300) return JTone.info;
  return JTone.ok;
}

/// Os papéis de uma conta, como a tela os escreve.
const papeisDaConta = {
  'gerador': 'Vendedor (gerador)',
  'comprador': 'Comprador',
  'transportadora': 'Transportadora',
  'cooperativa': 'Cooperativa',
  'empresa': 'Empresa',
  'coordenador': 'Coordenador',
  'cooperado': 'Cooperado',
  'admin': 'Administrador',
};

/// Os papéis que o painel edita à mão (o `admin` tem caixa própria, com motivo).
const papeisDeOperacao = [
  'gerador',
  'comprador',
  'transportadora',
  'cooperativa',
  'empresa',
  'coordenador',
  'cooperado',
];

String rotuloDoPapel(String papel) => papeisDaConta[papel] ?? papel;

/// O ícone do tom, para os avisos.
IconData iconeDoTom(JTone tom) => switch (tom) {
  JTone.ok => Icons.check_circle_rounded,
  JTone.warn => Icons.warning_amber_rounded,
  JTone.bad => Icons.error_rounded,
  JTone.info => Icons.info_rounded,
  JTone.neutral => Icons.info_outline_rounded,
};
