import Flutter
import UIKit

/// Platform view whose visible surface is a real `UIVisualEffectView`.
/// On iOS 26 the effect is `UIGlassEffect`. Older systems use a light blur.
final class LaniLiquidGlassView: UIView, FlutterPlatformView {
  private let effectView = UIVisualEffectView()
  private let veil = UIView()
  private var cornerRadius: CGFloat = 26
  private var brightness: CGFloat = 0.92

  func view() -> UIView { self }

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    isAccessibilityElement = false
    backgroundColor = .clear
    effectView.isUserInteractionEnabled = false
    effectView.isAccessibilityElement = false
    effectView.clipsToBounds = true
    effectView.backgroundColor = .clear
    addSubview(effectView)
    veil.isUserInteractionEnabled = false
    veil.isAccessibilityElement = false
    effectView.contentView.addSubview(veil)
    applyChrome()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("LaniLiquidGlassView is created by Flutter")
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    effectView.frame = bounds
    veil.frame = effectView.bounds
    effectView.layer.cornerRadius = cornerRadius
    veil.layer.cornerRadius = cornerRadius
  }

  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    nil
  }

  func apply(args: Any?) {
    setBrightness(LaniNativeBridge.brightness(from: args))
    setRtl(LaniNativeBridge.isRtl(from: args))
    if let map = args as? [String: Any],
      let radius = map["radius"] as? NSNumber,
      radius.doubleValue > 0
    {
      cornerRadius = CGFloat(truncating: radius)
    }
    setNeedsLayout()
  }

  func setBrightness(_ value: CGFloat) {
    brightness = min(1, max(0, value))
    applyChrome()
  }

  func setRtl(_ rtl: Bool) {
    let attribute: UISemanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
    semanticContentAttribute = attribute
    effectView.semanticContentAttribute = attribute
    veil.semanticContentAttribute = attribute
  }

  private func applyChrome() {
    let emerald = UIColor(red: 15.0 / 255.0, green: 118.0 / 255.0, blue: 110.0 / 255.0, alpha: 1)
    let whiteAlpha = 0.62 + (0.26 * brightness)
    let emeraldAlpha = 0.06 + (0.08 * (1 - brightness))
    if #available(iOS 26.0, *) {
      let glass = UIGlassEffect(style: .regular)
      glass.isInteractive = false
      glass.tintColor = emerald.withAlphaComponent(emeraldAlpha)
      effectView.effect = glass
    } else {
      effectView.effect = UIBlurEffect(style: .systemUltraThinMaterialLight)
    }
    veil.backgroundColor = mixedVeil(whiteAlpha: whiteAlpha, emerald: emerald, emeraldAlpha: emeraldAlpha)
  }

  private func mixedVeil(whiteAlpha: CGFloat, emerald: UIColor, emeraldAlpha: CGFloat) -> UIColor {
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    emerald.getRed(&red, green: &green, blue: &blue, alpha: nil)
    let alpha = min(1, whiteAlpha + emeraldAlpha)
    guard alpha > 0 else { return UIColor.white.withAlphaComponent(0.72) }
    return UIColor(
      red: (whiteAlpha + (red * emeraldAlpha)) / alpha,
      green: (whiteAlpha + (green * emeraldAlpha)) / alpha,
      blue: (whiteAlpha + (blue * emeraldAlpha)) / alpha,
      alpha: alpha
    )
  }
}
