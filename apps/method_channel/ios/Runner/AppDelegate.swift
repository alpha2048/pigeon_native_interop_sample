import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "GreetingApiImpl") {
      GreetingApiImpl.register(with: registrar)
    }
  }
}

// Same behavior as apps/native_interop, so only the Pigeon transport differs.
final class GreetingApiImpl: NSObject, FlutterPlugin, GreetingApi {
  static func register(with registrar: FlutterPluginRegistrar) {
    let instance = GreetingApiImpl()
    GreetingApiSetup.setUp(binaryMessenger: registrar.messenger(), api: instance)
    // Required for Flutter to deliver detachFromEngine.
    registrar.publish(instance)
  }

  func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    GreetingApiSetup.setUp(binaryMessenger: registrar.messenger(), api: nil)
  }

  func saveDataSync(value: String) throws {
    UserDefaults.standard.set(value, forKey: "flutter.savedData")
  }

  func saveDataAsync(value: String) async throws {
    await Task.detached(priority: .utility) {
      UserDefaults.standard.set(value, forKey: "flutter.savedData")
    }.value
  }

  func getGreeting() throws -> String {
    let device = UIDevice.current
    let saved = UserDefaults.standard.string(forKey: "flutter.savedData") ?? ""
    return "Hello, \(device.systemName) \(device.systemVersion)! with data: \(saved)"
  }
}
