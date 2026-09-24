/// Scanner conservador do subconjunto de TypeScript usado pelos serializers.
/// Não tenta inferir unidades: toda chamada numérica sem campo reconhecível
/// reprova, para que uma mudança na forma de serializar exija revisão do teste.
/// Comentários e strings não são código; .toFixed e emReais produzem texto.
class MoneyField {
  const MoneyField(this.name, this.inMemory);
  final String name;
  final bool inMemory;
}

class _Scope {
  _Scope(this.open, this.inMemory);
  final String open;
  final bool inMemory;
  String? field;
}

List<MoneyField> apiMoneyFields(String source) {
  final lexer = RegExp(
    r'''//[^\n]*|/\*[\s\S]*?\*/|'(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*"|`(?:\\.|[^`\\])*`|[A-Za-z_$][\w$]*|[^\s]''',
  );
  final matches = lexer
      .allMatches(source)
      .where((m) => !m[0]!.startsWith('//') && !m[0]!.startsWith('/*'))
      .toList();
  final tokens = matches.map((m) => m[0]!).toList();
  final scopes = <_Scope>[];
  final fields = <MoneyField>[];
  for (var i = 0; i < tokens.length; i++) {
    final token = tokens[i];
    if (['{', '[', '('].contains(token)) {
      final parentMemory =
          scopes.isNotEmpty &&
          (scopes.last.inMemory || scopes.last.field == 'memoria');
      // A API constrói a memória numa variável antes de inseri-la na resposta.
      final prefix = source.substring(0, matches[i].start);
      final assignedMemory =
          token == '{' &&
          RegExp(
            r'(?:const|let|var)\s+memoria\s*(?::\s*[\w<>]+)?\s*=\s*$',
          ).hasMatch(prefix);
      scopes.add(_Scope(token, parentMemory || assignedMemory));
      continue;
    }
    if (['}', ']', ')'].contains(token)) {
      if (scopes.isNotEmpty) scopes.removeLast();
      continue;
    }
    if (token == ',' && scopes.isNotEmpty && scopes.last.open == '{') {
      scopes.last.field = null;
    }
    if (i > 0 &&
        i + 1 < tokens.length &&
        tokens[i + 1] == ':' &&
        ['{', ','].contains(tokens[i - 1]) &&
        scopes.isNotEmpty &&
        scopes.last.open == '{') {
      scopes.last.field = token.replaceAll(RegExp(r'''^['"]|['"]$'''), '');
    }
    if (token != 'paraReais' ||
        i + 1 >= tokens.length ||
        tokens[i + 1] != '(') {
      continue;
    }
    if (i > 0 && tokens[i - 1] == 'function') continue;
    var depth = 0;
    var end = i + 1;
    for (; end < tokens.length; end++) {
      if (tokens[end] == '(') depth++;
      if (tokens[end] == ')' && --depth == 0) break;
    }
    final formatted =
        end + 2 < tokens.length &&
        tokens[end + 1] == '.' &&
        tokens[end + 2] == 'toFixed';
    final inTextFormatter =
        i >= 2 && tokens[i - 2] == 'emReais' && tokens[i - 1] == '(';
    final owners = scopes.where(
      (scope) => scope.open == '{' && scope.field != null,
    );
    if ((formatted && owners.isEmpty) || inTextFormatter) continue;
    if (owners.isEmpty) {
      final line =
          '\n'.allMatches(source.substring(0, matches[i].start)).length + 1;
      throw FormatException(
        'paraReais sem campo de saída reconhecido na linha $line',
      );
    }
    fields.add(MoneyField(owners.last.field!, scopes.last.inMemory));
  }
  return fields;
}
