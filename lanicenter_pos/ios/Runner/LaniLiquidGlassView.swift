import Flutter
import UIKit

/// Real UIKit glass for the POS till search field.
/// iOS 26 uses UIGlassEffect. Older systems keep the same UIVisualEffectView
/// with a system blur. The view stays visible and does not take touches.
final class LaniLiquidGlassView: NSObject, FlutterPlatformView {
  private let root = UIView()
  private let effectView = UIVisualEffectView()
  private let wash = UIView()
  private var brightness: Double = 1
  private var locale = "en"

  init(frame: CGRect, arguments: Any?) {
    super.init()
    let args = arguments as? [String: Any]
    if let value = args?["brightness"] as? NSNumber {
      brightness = value.doubleValue
    }
    if let value = args?["locale"] as? String {
      locale = value
    }

    root.frame = frame
    root.backgroundColor = .clear
    root.clipsToBounds = true
    root.layer.cornerRadius = 12
    root.layer.cornerCurve = .continuous
    root.isUserInteractionEnabled = false
    root.isAccessibilityElement = false

    effectView.frame = root.bounds
    effectView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    effectView.clipsToBounds = true
    effectView.isUserInteractionEnabled = false

    wash.frame = effectView.contentView.bounds
    wash.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    wash.isUserInteractionEnabled = false
    wash.backgroundColor = .clear

    effectView.contentView.addSubview(wash)
    root.addSubview(effectView)
    applyEffect()
    applyDirection()
  }

  func view() -> UIView {
    root
  }

  func setBrightness(_ value: Double) {
    brightness = min(1, max(0, value))
    applyEffect()
  }

  func setLocale(_ value: String) {
    locale = value
    applyDirection()
  }

  private var light: Bool {
    brightness >= 0.5
  }

  private func applyEffect() {
    if #available(iOS 26.0, *) {
      let glass = UIGlassEffect(style: light ? .regular : .clear)
      glass.isInteractive = false
      let tint = UIColor(red: 79.0 / 255.0, green: 70.0 / 255.0, blue: 229.0 / 255.0, alpha: 1)
      glass.tintColor = tint.withAlphaComponent(light ? 0.12 : 0.22)
      effectView.effect = glass
    } else {
      effectView.effect = UIBlurEffect(
        style: light ? .systemUltraThinMaterialLight : .systemChromeMaterialDark
      )
    }
    wash.backgroundColor = UIColor.white.withAlphaComponent(light ? 0.28 : 0.06)
  }

  private func applyDirection() {
    let rtl = locale == "ckb" || locale == "ar"
    let attribute: UISemanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
    root.semanticContentAttribute = attribute
    effectView.semanticContentAttribute = attribute
  }
}
