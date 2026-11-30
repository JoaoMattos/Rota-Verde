/// O estado da coleta em palavras ("Em trânsito"), para quem não é o dono dela
/// (a transportadora, a conversa). O servidor manda o código cru
/// (`em_transito`) e esse nome de coluna não vai para a tela.
String rotuloDaColeta(String? status) => switch (status) {
  'disponivel' => 'Disponível',
  'negociando' => 'Negociando',
  'agendada' => 'Agendada',
  'em_transito' => 'Em trânsito',
  'finalizada' => 'Finalizada',
  'cancelada' => 'Cancelada',
  final outro? => outro,
  null => 'Sem estado',
};
