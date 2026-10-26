import SwiftUI

#if LANI_LIQUID_GLASS_SDK
/// Real Apple Liquid Glass — Xcode 26+ / iOS 26+ (`LANI_LIQUID_GLASS_SDK`).
@available(iOS 26.0, *)
enum LiquidGlassViews {
  static func applyTab<V: View>(_ view: V) -> some View {
    view.glassEffect(.regular.interactive(), in: .capsule)
  }

  static func applyCapsule<V: View>(_ view: V, interactive: Bool = true) -> some View {
    if interactive {
      view.glassEffect(.regular.interactive(), in: .capsule)
    } else {
      view.glassEffect(.regular, in: .capsule)
    }
  }

  static func applyCircle<V: View>(_ view: V, interactive: Bool = true) -> some View {
    if interactive {
      view.glassEffect(.regular.interactive(), in: .circle)
    } else {
      view.glassEffect(.regular, in: .circle)
    }
  }

  static func applyRounded<V: View>(
    _ view: V,
    cornerRadius: CGFloat,
    interactive: Bool = true
  ) -> some View {
    if interactive {
      view.glassEffect(
        .regular.interactive(),
        in: .rect(cornerRadius: cornerRadius)
      )
    } else {
      view.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
    }
  }

  static func applySpike<V: View>(_ view: V) -> some View {
    view.glassEffect(
      .regular.tint(LaniGlassTokens.oceanSwift).interactive(),
      in: .capsule
    )
  }

  static func applySheet<V: View>(_ view: V) -> some View {
    view.glassEffect(.regular, in: .rect(cornerRadius: 28))
  }
}
#endif

/// Shared modifier used by all LaniGlassChrome SwiftUI roots.
extension View {
  @ViewBuilder
  func laniChromeGlass(
    shape: LaniChromeGlassShape = .capsule,
    interactive: Bool = true
  ) -> some View {
    #if LANI_LIQUID_GLASS_SDK
    if #available(iOS 26.0, *) {
      switch shape {
      case .capsule:
        LiquidGlassViews.applyCapsule(self, interactive: interactive)
      case .circle:
        LiquidGlassViews.applyCircle(self, interactive: interactive)
      case .rounded(let r):
        LiquidGlassViews.applyRounded(self, cornerRadius: r, interactive: interactive)
      }
    } else {
      frostChrome(shape: shape)
    }
    #else
    frostChrome(shape: shape)
    #endif
  }

  @ViewBuilder
  private func frostChrome(shape: LaniChromeGlassShape) -> some View {
    switch shape {
    case .capsule:
      background(.ultraThinMaterial, in: Capsule())
    case .circle:
      background(.ultraThinMaterial, in: Circle())
    case .rounded(let r):
      background(
        .ultraThinMaterial,
        in: RoundedRectangle(cornerRadius: r, style: .continuous)
      )
    }
  }
}

enum LaniChromeGlassShape {
  case capsule
  case circle
  case rounded(CGFloat)
}
