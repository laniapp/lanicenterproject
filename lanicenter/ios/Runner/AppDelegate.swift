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
      if call.method == "pcmStop" {
        LaniPcmOut.shared.stop()
        result(nil)
        return
      }
      if call.method == "pcm", let data = call.arguments as? FlutterStandardTypedData {
        LaniPcmOut.shared.write(data)
        result(nil)
        return
      }
      if call.method != "playback" {
        result(FlutterMethodNotImplemented)
        return
      }
      do {
        try LaniPcmOut.shared.start()
        result(nil)
      } catch {
        result(FlutterError(code: "audio", message: "playback", details: nil))
      }
    }
  }
}

final class LaniPcmOut {
  static let shared = LaniPcmOut()
  private let engine = AVAudioEngine()
  private let node = AVAudioPlayerNode()
  private let format: AVAudioFormat
  private var wired = false

  private init() {
    format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 24000, channels: 1, interleaved: true)!
  }

  func start() throws {
    let session = AVAudioSession.sharedInstance()
    try session.setCategory(.playback, mode: .spokenAudio)
    try session.setActive(true)
    if !wired {
      engine.attach(node)
      engine.connect(node, to: engine.mainMixerNode, format: format)
      wired = true
    }
    if !engine.isRunning {
      try engine.start()
    }
    if !node.isPlaying {
      node.play()
    }
  }

  func write(_ data: FlutterStandardTypedData) {
    let frames = data.data.count / 2
    guard frames > 0,
          let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)) else {
      return
    }
    buffer.frameLength = AVAudioFrameCount(frames)
    data.data.withUnsafeBytes { raw in
      guard let base = raw.baseAddress else { return }
      memcpy(buffer.int16ChannelData![0], base, frames * 2)
    }
    node.scheduleBuffer(buffer)
  }

  func stop() {
    node.stop()
    engine.pause()
  }
}
