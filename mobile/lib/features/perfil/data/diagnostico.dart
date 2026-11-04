/// O texto de "Copiar informações de diagnóstico" (tela 11.9): o que o suporte
/// pede para entender um problema. **Sem dado da pessoa**: nada de e-mail,
/// nome, token ou endereço; só o aplicativo, o servidor e o aparelho.
String textoDeDiagnostico({
  required String versao,
  required String ambiente,
  required String apiUrl,
  required String servidor,
  required String sistema,
  required DateTime geradoEm,
}) {
  String dois(int n) => n.toString().padLeft(2, '0');
  final quando =
      '${dois(geradoEm.day)}/${dois(geradoEm.month)}/${geradoEm.year} '
      '${dois(geradoEm.hour)}:${dois(geradoEm.minute)}';
  return [
    'Rota Verde — diagnóstico',
    'Versão do aplicativo: $versao',
    'Ambiente: $ambiente',
    'API: $apiUrl',
    'Servidor: $servidor',
    'Aparelho: $sistema',
    'Gerado em: $quando',
  ].join('\n');
}
