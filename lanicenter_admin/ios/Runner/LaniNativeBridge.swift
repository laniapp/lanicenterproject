import Flutter
import UIKit

/// View type and channel are both `lani/native_glass`.
final class LaniNativeBridge: NSObject, FlutterPlugin {
  static let viewType = "lani/native_glass"
  static let channelName = "lani/native_glass"

  private let channel: FlutterMethodChannel
  private var views: [Int64: WeakGlass] = [:]

  private init(channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: registrar.messenger()
    )
    let bridge = LaniNativeBridge(channel: channel)
    registrar.addMethodCallDelegate(bridge, channel: channel)
    registrar.register(LaniLiquidGlassFactory(bridge: bridge), withId: viewType)
  }

  func track(_ view: LaniLiquidGlassView) {
    views[view.viewId] = WeakGlass(view)
    prune()
  }

  func emit(viewId: Int64, text: String, submitted: Bool) {
    channel.invokeMethod(
      submitted ? "onSubmitted" : "onChanged",
      arguments: ["viewId": viewId, "text": text]
    )
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "setBrightness":
      let value = brightness(from: call.arguments)
      each { $0.setBrightness(value) }
      result(nil)
    case "setDirection":
      let raw = call.arguments as? String ?? "ltr"
      each { $0.setDirection(raw) }
      result(nil)
    case "setText":
      let text = call.arguments as? String ?? ""
      each { $0.setText(text) }
      result(nil)
    case "setHint":
      let text = call.arguments as? String ?? ""
      each { $0.setHint(text) }
      result(nil)
    case "haptic":
      if let view = liveViews().last {
        view.playHaptic()
      } else {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func brightness(from args: Any?) -> CGFloat {
    if let number = args as? NSNumber {
      return CGFloat(truncating: number)
    }
    if let name = args as? String {
      if name == "dark" { return 0.35 }
      return 1
    }
    return 1
  }

  private func each(_ body: (LaniLiquidGlassView) -> Void) {
    for view in liveViews() {
      body(view)
    }
  }

  private func liveViews() -> [LaniLiquidGlassView] {
    prune()
    return views.values.compactMap { $0.view }
  }

  private func prune() {
    views = views.filter { $0.value.view != nil }
  }
}

private final class WeakGlass {
  weak var view: LaniLiquidGlassView?
  init(_ view: LaniLiquidGlassView) {
    self.view = view
  }
}
