/// A versão do texto abaixo. **Muda junto com o texto**: o servidor guarda, a
/// cada viagem, qual versão a pessoa aceitou, e uma versão que não diz o que o
/// texto dizia vira prova de outra coisa. Um teste confere que o texto não
/// mudou sem esta data mudar.
const versaoDoConsentimentoDePosicao = '2026-10-26';

/// Um item do consentimento: o que a pessoa precisa saber antes de aceitar.
class ItemDoConsentimento {
  const ItemDoConsentimento(this.titulo, this.texto);

  final String titulo;
  final String texto;
}

/// O que a transportadora lê antes de compartilhar a posição (tela 7.9).
///
/// É dado de localização de uma pessoa trabalhando: cada frase aqui **tem de
/// ser verdade no servidor** (`PosicaoService`): só a última posição fica, sem
/// histórico; só o comprador vê; some quando a entrega termina ou quando ela
/// para. Se o servidor mudar, o texto muda e a versão com ele.
const itensDoConsentimentoDePosicao = [
  ItemDoConsentimento(
    'O que é compartilhado',
    'A posição do seu aparelho (latitude e longitude), a cada cerca de 15 '
        'segundos. Nada além disso: nem o trajeto, nem seus contatos, nem '
        'outros aplicativos.',
  ),
  ItemDoConsentimento(
    'Com quem',
    'Só com o comprador desta entrega, para ele saber quando a carga '
        'chega. O vendedor e as outras pessoas não veem.',
  ),
  ItemDoConsentimento(
    'Por quanto tempo',
    'Só enquanto a carga estiver em trânsito e você mantiver o '
        'compartilhamento ligado. O Rota Verde guarda apenas a última posição, '
        'sem histórico do trajeto, e a apaga quando você para ou a entrega '
        'termina.',
  ),
  ItemDoConsentimento(
    'Com o aplicativo em segundo plano',
    'O compartilhamento continua com a tela bloqueada ou com outro '
        'aplicativo aberto. No iPhone, a barra azul do sistema mostra que a '
        'localização está em uso; no Android, um aviso fixo nas notificações '
        'faz o mesmo, se as notificações do aplicativo estiverem permitidas.',
  ),
  ItemDoConsentimento(
    'Parar quando quiser',
    'Em "Parar de compartilhar", na viagem. A posição guardada é apagada na '
        'hora. Vale só para esta viagem: na próxima, o aplicativo pergunta de '
        'novo.',
  ),
];

/// O texto inteiro, em uma peça só (para conferir se mudou).
String textoCompletoDoConsentimentoDePosicao() => [
  for (final i in itensDoConsentimentoDePosicao) '${i.titulo}: ${i.texto}',
].join('\n');
