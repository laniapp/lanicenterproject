import SwiftUI

#if LANI_LIQUID_GLASS_SDK
/// Real Apple Liquid Glass — Xcode 26+ / iOS 26+ (`LANI_LIQUID_GLASS_SDK`).
@available(iOS 26.0, *)
enum LiquidGlassViews {
  /// Glass over Flutter Metal / white Profile canvas often samples nothing
  /// (invisible dock). Always seat an opaque-enough material under
  /// `.glassEffect` so chrome stays visible on every tab.
  @ViewBuilder
  private static func seated<V: View, S: InsettableShape>(
    _ view: V,
    shape: S,
    interactive: Bool,
    tint: Color? = nil
  ) -> some View {
    let base = view
      .background {
        ZStack {
          // Guaranteed silhouette on flat white Profile / sheets.
          shape.fill(Color.white.opacity(0.72))
          shape.fill(.regularMaterial)
        }
      }
    Group {
      if let tint {
        if interactive {
          base.glassEffect(.regular.tint(tint).interactive(), in: shape)
        } else {
          base.glassEffect(.regular.tint(tint), in: shape)
        }
      } else if interactive {
        base.glassEffect(.regular.interactive(), in: shape)
      } else {
        base.glassEffect(.regular, in: shape)
      }
    }
    .shadow(color: Color.black.opacity(0.12), radius: 18, y: 6)
  }

  static func applyTab<V: View>(_ view: V) -> some View {
    seated(view, shape: Capsule(), interactive: true)
  }

  static func applyCapsule<V: View>(_ view: V, interactive: Bool = true) -> some View {
    seated(view, shape: Capsule(), interactive: interactive)
  }

  static func applyCircle<V: View>(_ view: V, interactive: Bool = true) -> some View {
    seated(view, shape: Circle(), interactive: interactive)
  }

  static func applyRounded<V: View>(
    _ view: V,
    cornerRadius: CGFloat,
    interactive: Bool = true
  ) -> some View {
    seated(
      view,
      shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
      interactive: interactive
    )
  }

  static func applySpike<V: View>(_ view: V) -> some View {
    seated(
      view,
      shape: Capsule(),
      interactive: true,
      tint: LaniGlassTokens.oceanSwift
    )
  }

  static func applySheet<V: View>(_ view: V) -> some View {
    seated(
      view,
      shape: RoundedRectangle(cornerRadius: 28, style: .continuous),
      interactive: false
    )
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
      background {
        ZStack {
          Capsule().fill(Color.white.opacity(0.72))
          Capsule().fill(.regularMaterial)
        }
      }
      .shadow(color: Color.black.opacity(0.12), radius: 18, y: 6)
    case .circle:
      background {
        ZStack {
          Circle().fill(Color.white.opacity(0.72))
          Circle().fill(.regularMaterial)
        }
      }
      .shadow(color: Color.black.opacity(0.12), radius: 18, y: 6)
    case .rounded(let r):
      background {
        ZStack {
          RoundedRectangle(cornerRadius: r, style: .continuous)
            .fill(Color.white.opacity(0.72))
          RoundedRectangle(cornerRadius: r, style: .continuous)
            .fill(.regularMaterial)
        }
      }
      .shadow(color: Color.black.opacity(0.12), radius: 18, y: 6)
    }
  }
}

enum LaniChromeGlassShape {
  case capsule
  case circle
  case rounded(CGFloat)
}
