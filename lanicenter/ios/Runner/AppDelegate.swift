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
    let ok = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    if let scene = window?.windowScene { installLaniHome(on: scene) }
    return ok
  }

  @discardableResult
  func installLaniHome(on windowScene: UIWindowScene) -> UIWindow {
    let window = self.window ?? UIWindow(windowScene: windowScene)
    window.backgroundColor = UIColor(red: 242 / 255, green: 242 / 255, blue: 247 / 255, alpha: 1)
    if !(window.rootViewController is LaniHomeHost) {
      window.rootViewController = LaniHomeHost()
    }
    window.makeKeyAndVisible()
    self.window = window
    return window
  }

  override func applicationDidBecomeActive(_ application: UIApplication) {
    super.applicationDidBecomeActive(application)
    for scene in application.connectedScenes {
      if let windowScene = scene as? UIWindowScene { installLaniHome(on: windowScene) }
    }
  }

  override func application(
    _ application: UIApplication,
    configurationForConnecting connectingSceneSession: UISceneSession,
    options: UIScene.ConnectionOptions
  ) -> UISceneConfiguration {
    let config = UISceneConfiguration(name: "flutter", sessionRole: connectingSceneSession.role)
    config.delegateClass = SceneDelegate.self
    config.storyboard = nil
    return config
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
    let nativeGlass = engineBridge.pluginRegistry.registrar(forPlugin: "LaniNativeGlass")!
    LaniNativeBridge.register(with: nativeGlass)
    let audio = engineBridge.pluginRegistry.registrar(forPlugin: "LaniPlayback")!
    let playback = FlutterMethodChannel(name: "lanicenter/playback", binaryMessenger: audio.messenger())
    playback.setMethodCallHandler { call, result in
      if call.method == "pcmStop" {
        LaniPcmOut.shared.stop()
        result(nil)
        return
      }
      if call.method == "playMp3", let data = call.arguments as? FlutterStandardTypedData {
        do {
          let seconds = try LaniPcmOut.shared.playMp3(data.data)
          result(seconds)
        } catch {
          result(FlutterError(code: "audio", message: "play", details: nil))
        }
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
  private var filePlayer: AVAudioPlayer?

  private init() {
    format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 24000, channels: 1, interleaved: false)!
  }

  /// هەڤین as a normal mp3. The streaming engine stays silent on the simulator.
  func playMp3(_ data: Data) throws -> Double {
    stop()
    let session = AVAudioSession.sharedInstance()
    try? session.setActive(false, options: [.notifyOthersOnDeactivation])
    try session.setCategory(.playback, mode: .default)
    try session.setActive(true)
    let player = try AVAudioPlayer(data: data)
    player.volume = 1
    filePlayer = player
    player.prepareToPlay()
    if !player.play() {
      throw NSError(domain: "lani", code: 1)
    }
    return player.duration
  }

  func start() throws {
    let session = AVAudioSession.sharedInstance()
    try session.setCategory(.playback, mode: .default)
    try session.setActive(true)
    if !wired {
      engine.attach(node)
      engine.connect(node, to: engine.mainMixerNode, format: format)
      wired = true
    }
    engine.mainMixerNode.outputVolume = 1
    node.volume = 1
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
          let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
          let channel = buffer.floatChannelData else {
      return
    }
    buffer.frameLength = AVAudioFrameCount(frames)
    let bytes = [UInt8](data.data)
    let dst = channel[0]
    let count = min(frames, bytes.count / 2)
    for i in 0..<count {
      let sample = Int16(bitPattern: UInt16(bytes[i * 2]) | (UInt16(bytes[i * 2 + 1]) << 8))
      dst[i] = Float(sample) / 32768
    }
    node.scheduleBuffer(buffer)
  }

  func stop() {
    filePlayer?.stop()
    filePlayer = nil
    node.stop()
    engine.pause()
  }
}
