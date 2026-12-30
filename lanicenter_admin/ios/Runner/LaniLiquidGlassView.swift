import Flutter
import UIKit

/// Real UIKit glass for the OPS search bar.
///
/// The iPhoneSimulator SDK exports `UIGlassEffect` (UIKit) and SwiftUI
/// `glassEffect`. This host is a `UIVisualEffectView`, so the compiled glass
/// API is `UIGlassEffect` on iOS 26+. Older OS versions keep the same view
/// with `UIBlurEffect`.
final class LaniLiquidGlassFactory: NSObject, FlutterPlatformViewFactory {
  private weak var bridge: LaniNativeBridge?

  init(bridge: LaniNativeBridge) {
    self.bridge = bridge
    super.init()
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    let view = LaniLiquidGlassView(frame: frame, viewId: viewId, args: args, bridge: bridge)
    bridge?.track(view)
    return view
  }
}

final class LaniLiquidGlassView: NSObject, FlutterPlatformView, UITextFieldDelegate {
  let viewId: Int64
  private weak var bridge: LaniNativeBridge?
  private let root = LaniGlassCanvas()
  private let field = UITextField()
  private let icon = UIImageView()
  private var suppress = false

  init(frame: CGRect, viewId: Int64, args: Any?, bridge: LaniNativeBridge?) {
    self.viewId = viewId
    self.bridge = bridge
    super.init()
    root.frame = frame
    let map = args as? [String: Any] ?? [:]
    let hint = map["hint"] as? String ?? ""
    let text = map["text"] as? String ?? ""
    let locale = map["locale"] as? String ?? "ltr"
    let brightness = CGFloat(truncating: (map["brightness"] as? NSNumber) ?? 1)
    configureField(hint: hint, text: text)
    setDirection(locale)
    setBrightness(brightness)
    field.addTarget(self, action: #selector(edited), for: .editingChanged)
  }

  func view() -> UIView { root }

  func setBrightness(_ value: CGFloat) {
    root.apply(brightness: value)
  }

  /// `ckb` and `ar` are RTL. `bad` follows the same app direction.
  func setDirection(_ raw: String) {
    let token = raw.lowercased()
    let rtl = token == "rtl" || token == "ckb" || token == "ar" || token == "bad" || token == "ku"
    let attr: UISemanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
    root.semanticContentAttribute = attr
    root.effectView.semanticContentAttribute = attr
    field.semanticContentAttribute = attr
    field.textAlignment = rtl ? .right : .left
  }

  func setText(_ text: String) {
    if field.text == text { return }
    suppress = true
    field.text = text
    suppress = false
  }

  func setHint(_ hint: String) {
    field.attributedPlaceholder = NSAttributedString(
      string: hint,
      attributes: [
        .foregroundColor: UIColor(red: 87.0 / 255.0, green: 83.0 / 255.0, blue: 78.0 / 255.0, alpha: 1),
      ]
    )
    field.accessibilityLabel = hint
  }

  func playHaptic() {
    let generator = UIImpactFeedbackGenerator(style: .light)
    generator.prepare()
    generator.impactOccurred()
  }

  @objc private func edited() {
    if suppress { return }
    bridge?.emit(viewId: viewId, text: field.text ?? "", submitted: false)
  }

  func textFieldShouldReturn(_ textField: UITextField) -> Bool {
    bridge?.emit(viewId: viewId, text: textField.text ?? "", submitted: true)
    return true
  }

  private func configureField(hint: String, text: String) {
    let rose = UIColor(red: 225.0 / 255.0, green: 29.0 / 255.0, blue: 72.0 / 255.0, alpha: 1)
    icon.translatesAutoresizingMaskIntoConstraints = false
    icon.image = UIImage(systemName: "magnifyingglass")
    icon.tintColor = rose
    icon.contentMode = .scaleAspectFit
    icon.isAccessibilityElement = false

    field.translatesAutoresizingMaskIntoConstraints = false
    field.delegate = self
    field.borderStyle = .none
    field.backgroundColor = .clear
    field.font = .systemFont(ofSize: 16, weight: .medium)
    field.textColor = UIColor(red: 28.0 / 255.0, green: 25.0 / 255.0, blue: 23.0 / 255.0, alpha: 1)
    field.tintColor = rose
    field.returnKeyType = .search
    field.autocorrectionType = .no
    field.autocapitalizationType = .none
    field.clearButtonMode = .whileEditing
    field.text = text
    setHint(hint)

    let content = root.effectView.contentView
    content.addSubview(icon)
    content.addSubview(field)
    NSLayoutConstraint.activate([
      icon.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
      icon.centerYAnchor.constraint(equalTo: content.centerYAnchor),
      icon.widthAnchor.constraint(equalToConstant: 18),
      icon.heightAnchor.constraint(equalToConstant: 18),
      field.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
      field.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
      field.topAnchor.constraint(equalTo: content.topAnchor),
      field.bottomAnchor.constraint(equalTo: content.bottomAnchor),
    ])
  }
}

/// Light capsule. The white wash sits inside the glass, lighter than the rose tint.
final class LaniGlassCanvas: UIView {
  let effectView = UIVisualEffectView()
  private let wash = UIView()

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = .clear
    isOpaque = false
    effectView.clipsToBounds = true
    effectView.translatesAutoresizingMaskIntoConstraints = false
    wash.translatesAutoresizingMaskIntoConstraints = false
    wash.isUserInteractionEnabled = false
    wash.backgroundColor = UIColor(white: 1, alpha: 0.28)
    addSubview(effectView)
    effectView.contentView.addSubview(wash)
    NSLayoutConstraint.activate([
      effectView.leadingAnchor.constraint(equalTo: leadingAnchor),
      effectView.trailingAnchor.constraint(equalTo: trailingAnchor),
      effectView.topAnchor.constraint(equalTo: topAnchor),
      effectView.bottomAnchor.constraint(equalTo: bottomAnchor),
      wash.leadingAnchor.constraint(equalTo: effectView.contentView.leadingAnchor),
      wash.trailingAnchor.constraint(equalTo: effectView.contentView.trailingAnchor),
      wash.topAnchor.constraint(equalTo: effectView.contentView.topAnchor),
      wash.bottomAnchor.constraint(equalTo: effectView.contentView.bottomAnchor),
    ])
    apply(brightness: 1)
  }

  required init?(coder: NSCoder) {
    return nil
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    let radius = bounds.height / 2
    effectView.layer.cornerRadius = radius
    if #available(iOS 13.0, *) {
      effectView.layer.cornerCurve = .continuous
    }
  }

  func apply(brightness: CGFloat) {
    let clamped = min(1, max(0, brightness))
    let rose = UIColor(red: 225.0 / 255.0, green: 29.0 / 255.0, blue: 72.0 / 255.0, alpha: 1)
    let tintAlpha = 0.18 - (0.08 * clamped)
    if #available(iOS 26.0, *) {
      let glass = UIGlassEffect(style: .regular)
      glass.tintColor = rose.withAlphaComponent(tintAlpha)
      glass.isInteractive = false
      effectView.effect = glass
    } else {
      effectView.effect = UIBlurEffect(style: .systemUltraThinMaterialLight)
    }
    wash.backgroundColor = UIColor(white: 1, alpha: 0.18 + (0.16 * clamped))
  }
}
