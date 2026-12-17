import Flutter
import UIKit

/// Platform view `lani/native_glass` and method channel `lani/native_glass`.
final class LaniNativeBridge: NSObject, FlutterPlatformViewFactory {
  static let viewType = "lani/native_glass"
  static let channelName = "lani/native_glass"

  private static var retained: LaniNativeBridge?

  private let messenger: FlutterBinaryMessenger
  private let views = NSHashTable<LaniLiquidGlassView>.weakObjects()
  private let haptic = UIImpactFeedbackGenerator(style: .light)

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
    let channel = FlutterMethodChannel(name: LaniNativeBridge.channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    haptic.prepare()
  }

  static func register(engineBridge: FlutterImplicitEngineBridge) {
    let bridge = LaniNativeBridge(messenger: engineBridge.applicationRegistrar.messenger())
    engineBridge.applicationRegistrar.register(bridge, withId: viewType)
    retained = bridge
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    let glass = LaniLiquidGlassView(frame: frame, arguments: args)
    views.add(glass)
    return glass
  }

  private func handle(_ call: FlutterMethodCall, result: FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "setBrightness":
      let value = (args?["brightness"] as? NSNumber)?.doubleValue ?? 1
      eachGlass { $0.setBrightness(value) }
      result(nil)
    case "setDirection":
      let locale = args?["locale"] as? String ?? "en"
      eachGlass { $0.setLocale(locale) }
      result(nil)
    case "haptic":
      haptic.impactOccurred()
      haptic.prepare()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func eachGlass(_ body: (LaniLiquidGlassView) -> Void) {
    for glass in views.allObjects {
      body(glass)
    }
  }
}
