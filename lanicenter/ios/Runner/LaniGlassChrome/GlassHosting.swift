import Flutter
import SwiftUI
import UIKit

/// Shared Ocean brand + helpers for glass chrome platform views.
enum LaniGlassTokens {
  static let ocean = UIColor(red: 37 / 255, green: 99 / 255, blue: 235 / 255, alpha: 1)
  static let oceanSwift = Color(red: 37 / 255, green: 99 / 255, blue: 235 / 255)
}

/// Hosts a SwiftUI root in a UIKit view for Flutter UiKitView.
final class GlassHostingView<Content: View>: UIView {
  private let hosting: UIHostingController<Content>

  init(rootView: Content) {
    hosting = UIHostingController(rootView: rootView)
    super.init(frame: .zero)
    backgroundColor = .clear
    hosting.view.backgroundColor = .clear
    hosting.view.translatesAutoresizingMaskIntoConstraints = false
    addSubview(hosting.view)
    NSLayoutConstraint.activate([
      hosting.view.leadingAnchor.constraint(equalTo: leadingAnchor),
      hosting.view.trailingAnchor.constraint(equalTo: trailingAnchor),
      hosting.view.topAnchor.constraint(equalTo: topAnchor),
      hosting.view.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  func setRootView(_ rootView: Content) {
    hosting.rootView = rootView
  }
}

/// Frosted fallback when Liquid Glass SDK / OS is unavailable.
struct FallbackFrostBar: View {
  var body: some View {
    RoundedRectangle(cornerRadius: 24, style: .continuous)
      .fill(.ultraThinMaterial)
      .overlay(
        RoundedRectangle(cornerRadius: 24, style: .continuous)
          .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5)
      )
  }
}

struct FallbackFrostCircle: View {
  var body: some View {
    Circle()
      .fill(.ultraThinMaterial)
      .overlay(Circle().strokeBorder(Color.white.opacity(0.4), lineWidth: 0.5))
  }
}
