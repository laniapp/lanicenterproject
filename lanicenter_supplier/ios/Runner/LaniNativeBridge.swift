import Flutter
import UIKit

enum LaniNativeBridge {
  static let viewType = "lani/native_glass"

  static func register(with registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "LaniNativeGlass") else { return }
    registrar.register(LaniNativeGlassFactory(), withId: viewType)
    let channel = FlutterMethodChannel(name: viewType, binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "setBrightness":
        LaniNativeGlassHub.shared.setBrightness(brightness(from: call.arguments))
        result(nil)
      case "setDirection":
        LaniNativeGlassHub.shared.setRtl(isRtl(from: call.arguments))
        result(nil)
      case "haptic":
        LaniNativeGlassHub.shared.haptic()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  static func brightness(from args: Any?) -> CGFloat {
    let raw: Any?
    if let map = args as? [String: Any] {
      raw = map["brightness"]
    } else {
      raw = args
    }
    guard let number = raw as? NSNumber else { return 0.92 }
    return CGFloat(min(1, max(0, number.doubleValue)))
  }

  static func isRtl(from args: Any?) -> Bool {
    if let text = args as? String {
      return text.lowercased() == "rtl" || localeIsRtl(text)
    }
    guard let map = args as? [String: Any] else { return false }
    if let direction = map["direction"] as? String {
      return direction.lowercased() == "rtl"
    }
    if let locale = map["locale"] as? String {
      return localeIsRtl(locale)
    }
    return false
  }

  private static func localeIsRtl(_ locale: String) -> Bool {
    let code = locale.lowercased()
    return code == "ckb" || code == "ar" || code.hasPrefix("ar-") || code.hasPrefix("ar_")
  }
}

final class LaniNativeGlassFactory: NSObject, FlutterPlatformViewFactory {
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier _: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    let glass = LaniLiquidGlassView(frame: frame)
    glass.apply(args: args)
    LaniNativeGlassHub.shared.track(glass)
    return glass
  }
}

final class LaniNativeGlassHub {
  static let shared = LaniNativeGlassHub()

  private let views = NSHashTable<LaniLiquidGlassView>.weakObjects()
  private let hapticGenerator = UIImpactFeedbackGenerator(style: .light)

  func track(_ view: LaniLiquidGlassView) {
    views.add(view)
  }

  func setBrightness(_ value: CGFloat) {
    for view in views.allObjects {
      view.setBrightness(value)
    }
  }

  func setRtl(_ rtl: Bool) {
    for view in views.allObjects {
      view.setRtl(rtl)
    }
  }

  func haptic() {
    hapticGenerator.prepare()
    hapticGenerator.impactOccurred()
  }
}
