import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart' as g;

/// Onde o aparelho está numa leitura do GPS.
class PosicaoDoAparelho {
  const PosicaoDoAparelho({
    required this.latitude,
    required this.longitude,
    required this.registradaEm,
    this.precisaoM,
  });

  final double latitude;
  final double longitude;

  /// O raio de incerteza que o aparelho informou, em metros.
  final double? precisaoM;

  /// Quando o aparelho fez a leitura (não quando o aplicativo a recebeu).
  final DateTime registradaEm;
}

/// A situação da permissão de localização, do jeito que a tela precisa dela.
enum EstadoDaPermissao {
  /// Dá para ler a posição (durante o uso: o aplicativo não pede "o tempo
  /// todo").
  concedida,

  /// Ainda não foi concedida; o sistema pode perguntar.
  negada,

  /// A pessoa recusou e pediu para não perguntar mais: só os ajustes do
  /// aparelho mudam isso.
  negadaParaSempre,

  /// A localização do aparelho está desligada nos ajustes.
  servicoDesligado,
}

/// A localização do aparelho. Os testes entregam uma de mentira.
///
/// O aplicativo só usa a localização para uma coisa: a transportadora
/// compartilhar a posição durante uma viagem, **por escolha dela, a cada
/// viagem**. Nada lê a posição fora disso.
abstract class Localizacao {
  /// A permissão de agora, sem perguntar nada.
  Future<EstadoDaPermissao> estado();

  /// Mostra o pedido do sistema, se ele ainda puder ser mostrado, e devolve
  /// como ficou.
  Future<EstadoDaPermissao> pedir();

  /// As leituras do GPS, uma depois da outra, enquanto alguém escutar. Em
  /// segundo plano o fluxo continua (um aviso do sistema diz que a localização
  /// está em uso). Exige a permissão concedida; sem ela o fluxo termina com
  /// erro.
  Stream<PosicaoDoAparelho> acompanhar();

  /// Abre os ajustes onde a pessoa liga a localização ou a permissão do
  /// aplicativo, conforme o [estado] que pediu isso.
  Future<void> abrirAjustes(EstadoDaPermissao estado);
}

/// A localização do aparelho (`geolocator`).
class LocalizacaoDoAparelho implements Localizacao {
  const LocalizacaoDoAparelho({
    this.tituloDoAviso = 'Rota Verde',
    this.textoDoAviso =
        'Compartilhando a posição da entrega com o comprador. Para parar, '
        'abra o aplicativo.',
  });

  /// O aviso fixo que o Android mostra enquanto o compartilhamento segue em
  /// segundo plano.
  final String tituloDoAviso;
  final String textoDoAviso;

  @override
  Future<EstadoDaPermissao> estado() async {
    if (!await g.Geolocator.isLocationServiceEnabled()) {
      return EstadoDaPermissao.servicoDesligado;
    }
    return _traduzir(await g.Geolocator.checkPermission());
  }

  @override
  Future<EstadoDaPermissao> pedir() async {
    if (!await g.Geolocator.isLocationServiceEnabled()) {
      return EstadoDaPermissao.servicoDesligado;
    }
    var p = await g.Geolocator.checkPermission();
    if (p == g.LocationPermission.denied) {
      p = await g.Geolocator.requestPermission();
    }
    return _traduzir(p);
  }

  @override
  Stream<PosicaoDoAparelho> acompanhar() =>
      g.Geolocator.getPositionStream(locationSettings: _ajustes()).map(
        (p) => PosicaoDoAparelho(
          latitude: p.latitude,
          longitude: p.longitude,
          precisaoM: p.accuracy > 0 ? p.accuracy : null,
          registradaEm: p.timestamp,
        ),
      );

  @override
  Future<void> abrirAjustes(EstadoDaPermissao estado) async {
    if (estado == EstadoDaPermissao.servicoDesligado) {
      await g.Geolocator.openLocationSettings();
    } else {
      await g.Geolocator.openAppSettings();
    }
  }

  g.LocationSettings _ajustes() {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return g.AndroidSettings(
          accuracy: g.LocationAccuracy.high,
          intervalDuration: const Duration(seconds: 10),
          // O serviço em primeiro plano é o que mantém o compartilhamento
          // vivo com o aplicativo em segundo plano, e o aviso é o que mostra
          // à pessoa que a localização está em uso (no Android 13 em diante,
          // se ela permitir as notificações do aplicativo).
          //
          // Sem trava de CPU (`enableWakeLock`): ela exigiria a permissão
          // WAKE_LOCK e gastaria bateria o tempo todo; as leituras do GPS já
          // acordam o aparelho para cada envio.
          foregroundNotificationConfig: g.ForegroundNotificationConfig(
            notificationTitle: tituloDoAviso,
            notificationText: textoDoAviso,
            notificationChannelName: 'Posição da entrega',
            setOngoing: true,
          ),
        );
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return g.AppleSettings(
          accuracy: g.LocationAccuracy.high,
          activityType: g.ActivityType.automotiveNavigation,
          distanceFilter: 5,
          pauseLocationUpdatesAutomatically: false,
          // A barra azul do sistema, que diz que a localização está em uso em
          // segundo plano; com "durante o uso" + o modo de fundo `location`,
          // o iOS mantém as leituras de quem começou com o app aberto.
          showBackgroundLocationIndicator: true,
          allowBackgroundLocationUpdates: true,
        );
      default:
        return const g.LocationSettings(accuracy: g.LocationAccuracy.high);
    }
  }

  static EstadoDaPermissao _traduzir(g.LocationPermission p) => switch (p) {
    g.LocationPermission.always ||
    g.LocationPermission.whileInUse => EstadoDaPermissao.concedida,
    g.LocationPermission.deniedForever => EstadoDaPermissao.negadaParaSempre,
    g.LocationPermission.denied ||
    g.LocationPermission.unableToDetermine => EstadoDaPermissao.negada,
  };
}
