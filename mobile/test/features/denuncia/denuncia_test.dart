import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/features/denuncia/data/denuncia.dart';

void main() {
  Denuncia nova({
    TipoDeDenuncia tipo = TipoDeDenuncia.mensagem,
    MotivoDaDenuncia motivo = MotivoDaDenuncia.golpe,
    String? trecho,
    String? detalhes,
  }) => Denuncia(
    tipo: tipo,
    motivo: motivo,
    referencia: 'Coleta #11 · mensagem #5 · de Plasmar Embalagens',
    trecho: trecho,
    detalhes: detalhes,
    denuncianteId: 9,
    denuncianteNome: 'Coop. Recicla Norte',
    versaoDoApp: '1.0.0',
  );

  test('o assunto diz o tipo e o motivo', () {
    expect(nova().assunto, 'Denúncia de mensagem: Golpe, fraude ou spam');
    expect(
      nova(
        tipo: TipoDeDenuncia.empresa,
        motivo: MotivoDaDenuncia.falso,
      ).assunto,
      'Denúncia de empresa: Anúncio ou perfil falso',
    );
  });

  test('o texto traz o que a equipe precisa para achar o conteúdo', () {
    final corpo = nova(
      trecho: 'Faça um Pix antes da retirada.',
      detalhes: 'Pediu dinheiro adiantado.',
    ).corpo;

    expect(corpo, contains('Tipo: mensagem'));
    expect(corpo, contains('Motivo: Golpe, fraude ou spam'));
    expect(
      corpo,
      contains('O que foi denunciado: Coleta #11 · mensagem #5 · de Plasmar'),
    );
    expect(corpo, contains('Trecho: "Faça um Pix antes da retirada."'));
    expect(corpo, contains('Detalhes: Pediu dinheiro adiantado.'));
    expect(
      corpo,
      contains('Conta de quem denuncia: Coop. Recicla Norte (conta #9)'),
    );
    expect(corpo, contains('Versão do aplicativo: 1.0.0'));
  });

  test('sem trecho nem detalhes, essas linhas não aparecem', () {
    final corpo = nova(trecho: '   ', detalhes: '').corpo;
    expect(corpo, isNot(contains('Trecho:')));
    expect(corpo, isNot(contains('Detalhes:')));
  });

  test('o trecho longo é cortado, para o e-mail não virar um texto enorme', () {
    final corpo = nova(trecho: 'a' * 1000).corpo;
    final linha = corpo.split('\n').firstWhere((l) => l.startsWith('Trecho:'));
    expect(linha, 'Trecho: "${'a' * Denuncia.limiteDoTrecho}…"');
  });

  test(
    'o mailto vai para a equipe e escreve o espaço como %20, não como +',
    () {
      final uri = nova(detalhes: 'duas palavras').mailto;

      expect(uri.scheme, 'mailto');
      expect(uri.path, 'contato@rotaverde.com.br');
      final texto = uri.toString();
      expect(texto, contains('subject=Den%C3%BAncia%20de%20mensagem'));
      expect(texto, isNot(contains('+')));
      // Quem lê o e-mail recebe o texto de volta, inteiro.
      expect(uri.queryParameters['subject'], nova().assunto);
      expect(
        uri.queryParameters['body'],
        nova(detalhes: 'duas palavras').corpo,
      );
    },
  );

  test(
    'o texto completo (sem aplicativo de e-mail) traz destinatário e assunto',
    () {
      final texto = nova().textoCompleto;
      expect(
        texto,
        startsWith('Para: contato@rotaverde.com.br\nAssunto: Denúncia'),
      );
      expect(texto, contains(nova().corpo));
    },
  );
}
