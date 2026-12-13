import AVFoundation
import DeviceCheck
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    _ = FontBootstrap.ensureRegistered
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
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
    let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LaniGlassChrome")!
    GlassChromePlugin.register(with: registrar)
    let audio = engineBridge.pluginRegistry.registrar(forPlugin: "LaniPlayback")!
    let playback = FlutterMethodChannel(name: "lanicenter/playback", binaryMessenger: audio.messenger())
    playback.setMethodCallHandler { call, result in
      if call.method != "playback" {
        result(FlutterMethodNotImplemented)
        return
      }
      let session = AVAudioSession.sharedInstance()
      do {
        try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try session.setActive(true)
        result(nil)
      } catch {
        result(FlutterError(code: "audio", message: "playback", details: nil))
      }
    }
  }
}
