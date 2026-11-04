import 'dart:convert';

import '../../../core/ui/feedback.dart';
import 'dados.dart';
import 'pagina.dart';

/// As ações que a trilha conhece, na ordem do filtro.
const acoesDeAuditoria = [
  'criar',
  'atualizar',
  'deletar',
  'login',
  'logout',
  'exportar',
  'agendar',
  'cancelar',
  'aprovar',
  'recusar',
];

/// Os períodos do filtro da trilha.
const periodosDeAuditoria = [
  ('24h', 'Últimas 24 horas', 24),
  ('7d', 'Últimos 7 dias', 24 * 7),
  ('30d', 'Últimos 30 dias', 24 * 30),
];

JTone tomDaAcao(String acao, {bool falha = false}) {
  if (falha) return JTone.bad;
  return switch (acao) {
    'criar' || 'login' || 'aprovar' => JTone.ok,
    'atualizar' || 'agendar' => JTone.info,
    'deletar' || 'recusar' || 'cancelar' => JTone.bad,
    'exportar' => JTone.warn,
    _ => JTone.neutral,
  };
}

/// Uma linha do antes/depois: só a que mudou fica marcada.
class LinhaDoDiff {
  const LinhaDoDiff(this.chave, this.valor, {required this.mudou});

  final String chave;
  final String valor;
  final bool mudou;
}

class DiffDeAuditoria {
  const DiffDeAuditoria({required this.antes, required this.depois});

  final List<LinhaDoDiff> antes;
  final List<LinhaDoDiff> depois;

  bool get vazio => antes.isEmpty && depois.isEmpty;

  /// Compara os dois objetos chave a chave. Os valores entram como TEXTO: o
  /// user-agent e o e-mail digitado vêm de quem controla o cliente.
  factory DiffDeAuditoria.de(Object? antes, Object? depois) {
    final a = antes is Map ? antes.cast<String, dynamic>() : null;
    final d = depois is Map ? depois.cast<String, dynamic>() : null;
    final chaves = <String>{...?a?.keys, ...?d?.keys};
    final linhasAntes = <LinhaDoDiff>[];
    final linhasDepois = <LinhaDoDiff>[];
    for (final k in chaves) {
      final sa = a != null && a.containsKey(k) ? jsonEncode(a[k]) : null;
      final sd = d != null && d.containsKey(k) ? jsonEncode(d[k]) : null;
      final igual = sa == sd;
      if (sa != null) linhasAntes.add(LinhaDoDiff(k, sa, mudou: !igual));
      if (sd != null) linhasDepois.add(LinhaDoDiff(k, sd, mudou: !igual));
    }
    return DiffDeAuditoria(antes: linhasAntes, depois: linhasDepois);
  }
}

class EventoDeAuditoria {
  const EventoDeAuditoria({
    required this.id,
    required this.em,
    required this.acao,
    required this.entidade,
    this.entidadeId,
    this.usuario,
    this.usuarioEmail,
    this.ip,
    this.navegador,
    this.dadosAntes,
    this.dadosDepois,
    this.falha = false,
  });

  final int id;
  final DateTime? em;
  final String acao;
  final String entidade;
  final int? entidadeId;
  final ParteAdmin? usuario;
  final String? usuarioEmail;
  final String? ip;
  final String? navegador;
  final Object? dadosAntes;
  final Object? dadosDepois;
  final bool falha;

  String get alvo => '$entidade${entidadeId == null ? '' : ' #$entidadeId'}';

  DiffDeAuditoria get diff => DiffDeAuditoria.de(dadosAntes, dadosDepois);

  /// Uma frase curta do que o evento fez. O detalhe está no antes/depois.
  String get resumo {
    final depois = dadosDepois is Map
        ? (dadosDepois as Map).cast<String, dynamic>()
        : null;
    final antes = dadosAntes is Map
        ? (dadosAntes as Map).cast<String, dynamic>()
        : null;
    final resultado = textoDe(depois?['resultado']);
    if (resultado != null) {
      if (resultado != 'falha') return resultado;
      final motivo = textoDe(depois?['motivo']);
      return motivo == null
          ? 'falha'
          : 'falha · ${motivo.replaceAll('_', ' ')}';
    }
    if (antes != null && depois != null) {
      for (final k in depois.keys) {
        if (jsonEncode(antes[k]) != jsonEncode(depois[k])) {
          return '$k: ${jsonEncode(antes[k])} → ${jsonEncode(depois[k])}';
        }
      }
    }
    if (depois != null && depois.isNotEmpty) {
      return depois.keys.take(3).join(', ');
    }
    return '—';
  }

  factory EventoDeAuditoria.fromJson(Map<String, dynamic> j) {
    final usuario = mapaDe(j['usuario']);
    return EventoDeAuditoria(
      id: inteiroDe(j['id']) ?? 0,
      em: dataDe(j['em']),
      acao: textoDe(j['acao']) ?? '',
      entidade: textoDe(j['entidade']) ?? '',
      entidadeId: inteiroDe(j['entidadeId']),
      usuario: ParteAdmin.de(usuario),
      usuarioEmail: textoDe(usuario['email']),
      ip: textoDe(j['ip']),
      navegador: textoDe(j['userAgent']),
      dadosAntes: j['dadosAntes'],
      dadosDepois: j['dadosDepois'],
      falha: j['falha'] == true,
    );
  }
}

PaginaAdmin<EventoDeAuditoria> paginaDeAuditoria(Object? resposta) =>
    PaginaAdmin.fromJson(resposta, EventoDeAuditoria.fromJson);

/// `GET /admin/auditoria/resumo`: o histograma das 24 h e os totais do dia.
class ResumoDaAuditoria {
  const ResumoDaAuditoria({
    required this.horas,
    required this.eventosPorHora,
    required this.falhasPorHora,
    required this.eventos,
    required this.falhasDeSeguranca,
    required this.acoesDeAdministrador,
    required this.porAcao,
  });

  final List<DateTime> horas;
  final List<double> eventosPorHora;
  final List<double> falhasPorHora;
  final int eventos;
  final int falhasDeSeguranca;
  final int acoesDeAdministrador;
  final Map<String, int> porAcao;

  factory ResumoDaAuditoria.fromJson(Object? resposta) {
    final j = mapaDe(resposta);
    final t = mapaDe(j['totais']);
    return ResumoDaAuditoria(
      horas: [
        for (final h in (j['horas'] is List ? j['horas'] as List : const []))
          ?dataDe(h),
      ],
      eventosPorHora: numerosDe(j['eventosPorHora']),
      falhasPorHora: numerosDe(j['falhasPorHora']),
      eventos: inteiroDe(t['eventos']) ?? 0,
      falhasDeSeguranca: inteiroDe(t['falhasDeSeguranca']) ?? 0,
      acoesDeAdministrador: inteiroDe(t['acoesDeAdministrador']) ?? 0,
      porAcao: contagens(j['porAcao']),
    );
  }
}
