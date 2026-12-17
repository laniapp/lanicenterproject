import Flutter
import SwiftUI
import UIKit

/// Native glass surface for `lani/native_glass`.
///
/// Before iOS 26 this is a `UIVisualEffectView` with system thin material in
/// light chrome and system chrome material in dark chrome. On iOS 26 the same
/// view uses `UIGlassEffect`. SwiftUI `glassEffect` stays compiled in
/// `LaniSdkGlassSurface` and is not stacked on top of that effect.
final class LaniLiquidGlassView: NSObject, FlutterPlatformView {
  private let host: LaniGlassContainer
  let viewId: Int64

  init(frame: CGRect, viewId: Int64, args: Any?) {
    self.viewId = viewId
    let map = args as? [String: Any] ?? [:]
    host = LaniGlassContainer(frame: frame)
    super.init()
    host.apply(
      radius: Self.cgFloat(map["cornerRadius"], fallback: 24),
      brightness: (map["brightness"] as? String) ?? "light",
      direction: (map["direction"] as? String) ?? "ltr"
    )
    LaniNativeBridge.track(self)
  }

  deinit {
    LaniNativeBridge.untrack(viewId)
  }

  func view() -> UIView { host }

  func setBrightness(_ value: String) {
    host.apply(
      radius: host.radius,
      brightness: value,
      direction: host.direction
    )
  }

  func setDirection(_ value: String) {
    host.apply(
      radius: host.radius,
      brightness: host.brightness,
      direction: value
    )
  }

  func performHaptic() {
    let generator = UIImpactFeedbackGenerator(style: .light)
    generator.prepare()
    generator.impactOccurred()
  }

  private static func cgFloat(_ value: Any?, fallback: CGFloat) -> CGFloat {
    if let number = value as? NSNumber {
      return CGFloat(truncating: number)
    }
    return fallback
  }
}

final class LaniGlassContainer: UIView {
  let effectView: UIVisualEffectView = {
    let view = UIVisualEffectView()
    view.isUserInteractionEnabled = false
    view.clipsToBounds = true
    view.backgroundColor = .clear
    view.isAccessibilityElement = false
    return view
  }()

  private(set) var radius: CGFloat = 24
  private(set) var brightness = "light"
  private(set) var direction = "ltr"
  private var glassController: UIViewController?

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    backgroundColor = .clear
    clipsToBounds = true
    isAccessibilityElement = false
    addSubview(effectView)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not used")
  }

  func apply(radius: CGFloat, brightness: String, direction: String) {
    self.radius = radius
    self.brightness = brightness == "dark" ? "dark" : "light"
    self.direction = direction == "rtl" ? "rtl" : "ltr"
    let dark = self.brightness == "dark"
    let rtl = self.direction == "rtl"
    semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
    overrideUserInterfaceStyle = dark ? .dark : .light
    layer.cornerRadius = radius
    layer.cornerCurve = .continuous
    effectView.layer.cornerRadius = radius
    effectView.layer.cornerCurve = .continuous
    effectView.overrideUserInterfaceStyle = dark ? .dark : .light
    effectView.semanticContentAttribute = semanticContentAttribute
    effectView.isOpaque = false
    effectView.backgroundColor = .clear
    effectView.contentView.isOpaque = false
    effectView.contentView.backgroundColor = .clear
    isOpaque = false
    backgroundColor = .clear

    if #available(iOS 26.0, *) {
      let glass = UIGlassEffect(style: .regular)
      effectView.effect = glass
      // Nothing sits in contentView or behind the effect. A second glass
      // (or its hosting view) is what the blur samples, so the pill goes flat.
      removeSwiftUIGlass()
    } else {
      removeSwiftUIGlass()
      let style: UIBlurEffect.Style = dark ? .systemChromeMaterialDark : .systemThinMaterial
      effectView.effect = UIBlurEffect(style: style)
    }
    setNeedsLayout()
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    guard window != nil, !appliedInWindow else { return }
    appliedInWindow = true
    apply(radius: radius, brightness: brightness, direction: direction)
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    effectView.frame = bounds
    effectView.layer.cornerRadius = radius
  }

  private var appliedInWindow = false

  private func removeSwiftUIGlass() {
    glassController?.view.removeFromSuperview()
    glassController = nil
  }
}

@available(iOS 26.0, *)
private struct LaniSdkGlassSurface: View {
  var radius: CGFloat
  var dark: Bool
  var rtl: Bool

  var body: some View {
    Color.clear
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .glassEffect(
        .regular,
        in: RoundedRectangle(cornerRadius: radius, style: .continuous)
      )
      .environment(\.colorScheme, dark ? .dark : .light)
      .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
  }
}
