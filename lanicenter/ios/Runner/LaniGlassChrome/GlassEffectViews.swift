import SwiftUI

#if LANI_LIQUID_GLASS_SDK
/// Real Apple Liquid Glass — Xcode 26+ / iOS 26+ (`LANI_LIQUID_GLASS_SDK`).
@available(iOS 26.0, *)
enum LiquidGlassViews {
  /// Thin seat under `.glassEffect` so the capsule stays readable on flat
  /// Profile canvas without killing the jelly translucency.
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
          // Near-clear silhouette — enough for empty Metal/white, not opaque.
          shape.fill(Color.primary.opacity(0.06))
          shape.fill(.ultraThinMaterial.opacity(0.55))
          shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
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
    .shadow(color: Color.black.opacity(0.10), radius: 16, y: 5)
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
          Capsule().fill(Color.primary.opacity(0.06))
          Capsule().fill(.ultraThinMaterial.opacity(0.7))
          Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        }
      }
      .shadow(color: Color.black.opacity(0.10), radius: 16, y: 5)
    case .circle:
      background {
        ZStack {
          Circle().fill(Color.primary.opacity(0.06))
          Circle().fill(.ultraThinMaterial.opacity(0.7))
          Circle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        }
      }
      .shadow(color: Color.black.opacity(0.10), radius: 16, y: 5)
    case .rounded(let r):
      background {
        ZStack {
          RoundedRectangle(cornerRadius: r, style: .continuous)
            .fill(Color.primary.opacity(0.06))
          RoundedRectangle(cornerRadius: r, style: .continuous)
            .fill(.ultraThinMaterial.opacity(0.7))
          RoundedRectangle(cornerRadius: r, style: .continuous)
            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        }
      }
      .shadow(color: Color.black.opacity(0.10), radius: 16, y: 5)
    }
  }
}

enum LaniChromeGlassShape {
  case capsule
  case circle
  case rounded(CGFloat)
}
