import Flutter
import UIKit

/// Factory and `lani/native_glass` channel for the buyer Runner.
enum LaniNativeBridge {
  static let viewType = "lani/native_glass"
  static let channelName = "lani/native_glass"

  private static var views: [Int64: LaniLiquidGlassView] = [:]

  static func register(with registrar: FlutterPluginRegistrar) {
    registrar.register(LaniNativeGlassFactory(), withId: viewType)
    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "setBrightness":
        let value = stringArg(call.arguments, fallback: "light")
        views.values.forEach { $0.setBrightness(value) }
        result(nil)
      case "setDirection":
        let value = stringArg(call.arguments, fallback: "ltr")
        views.values.forEach { $0.setDirection(value) }
        result(nil)
      case "haptic":
        let viewId = intArg(call.arguments)
        if let viewId, let view = views[viewId] {
          view.performHaptic()
        } else {
          views.values.first?.performHaptic()
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  static func track(_ view: LaniLiquidGlassView) {
    views[view.viewId] = view
  }

  static func untrack(_ viewId: Int64) {
    views.removeValue(forKey: viewId)
  }

  private static func stringArg(_ args: Any?, fallback: String) -> String {
    if let value = args as? String, !value.isEmpty {
      return value
    }
    if let map = args as? [String: Any] {
      if let value = map["brightness"] as? String, !value.isEmpty {
        return value
      }
      if let value = map["direction"] as? String, !value.isEmpty {
        return value
      }
    }
    return fallback
  }

  private static func intArg(_ args: Any?) -> Int64? {
    if let number = args as? NSNumber {
      return number.int64Value
    }
    if let map = args as? [String: Any] {
      if let number = map["viewId"] as? NSNumber {
        return number.int64Value
      }
    }
    return nil
  }
}

final class LaniNativeGlassFactory: NSObject, FlutterPlatformViewFactory {
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    LaniLiquidGlassView(frame: frame, viewId: viewId, args: args)
  }
}
