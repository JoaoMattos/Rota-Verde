import Flutter
import GoogleMaps
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // A chave do Maps SDK for iOS vem do build (ios/Flutter/Chaves.xcconfig, fora
    // do git) pelo Info.plist. Sem ela o valor chega vazio e o Maps SDK nem é
    // iniciado: o aplicativo usa o mapa desenhado (ver ChaveDoMapa, no Dart).
    if let chave = Bundle.main.object(forInfoDictionaryKey: "GMSApiKey") as? String,
      !chave.isEmpty
    {
      GMSServices.provideAPIKey(chave)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
