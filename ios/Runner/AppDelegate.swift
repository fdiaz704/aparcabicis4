import Flutter
import UIKit
import GoogleMaps
import UserNotifications

// Ciclo de vida por escenas (UIScene): Apple lo exige para que la app arranque
// cuando se compila con los SDK posteriores a iOS 26. Es la forma que deja la
// migración de Flutter: la escena la crea `FlutterSceneDelegate` (Info.plist)
// y los plugins se registran al crearse el motor, no al arrancar la app.
@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Read the Google Maps API key from Info.plist (injected from Secrets.xcconfig
    // at build time). Never hardcode the key in source.
    if let mapsApiKey = Bundle.main.object(forInfoDictionaryKey: "MapsApiKey") as? String,
       !mapsApiKey.isEmpty {
      GMSServices.provideAPIKey(mapsApiKey)
    } else {
      assertionFailure("MapsApiKey missing. Create ios/Flutter/Secrets.xcconfig from the .example file.")
    }
    // Necesario para que flutter_local_notifications muestre los avisos con la
    // app en primer plano (RF-3.3, RF-4.4).
    UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
