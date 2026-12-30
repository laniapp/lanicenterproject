import DeviceCheck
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
    LaniNativeBridge.register(with: engineBridge.pluginRegistry)
    let attest = engineBridge.pluginRegistry.registrar(forPlugin: "LaniDeviceCheck")!
    let channel = FlutterMethodChannel(name: "lanicenter/device_check", binaryMessenger: attest.messenger())
    channel.setMethodCallHandler { call, result in
      if call.method != "token" {
        result(FlutterMethodNotImplemented)
        return
      }
      guard DCDevice.current.isSupported else {
        result(nil)
        return
      }
      DCDevice.current.generateToken { data, _ in
        result(data?.base64EncodedString())
      }
    }
  }
}
