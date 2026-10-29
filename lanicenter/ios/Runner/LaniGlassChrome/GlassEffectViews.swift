import SwiftUI

/// Shared Liquid Glass modifier for all LaniGlassChrome SwiftUI roots.
/// Matches `LaniSwiftUITest/LaniGlassCompat` — pure `.glassEffect` jelly, no
/// opaque underlay (that was painting a solid charcoal pill).
extension View {
  @ViewBuilder
  func laniChromeGlass(
    shape: LaniChromeGlassShape = .capsule,
    interactive: Bool = true,
    tint: Color? = nil
  ) -> some View {
    #if LANI_LIQUID_GLASS_SDK
    if #available(iOS 26.0, *) {
      switch shape {
      case .capsule:
        if let tint, interactive {
          self.glassEffect(.regular.tint(tint).interactive(), in: .capsule)
        } else if interactive {
          self.glassEffect(.regular.interactive(), in: .capsule)
        } else if let tint {
          self.glassEffect(.regular.tint(tint), in: .capsule)
        } else {
          self.glassEffect(.regular, in: .capsule)
        }
      case .circle:
        if interactive {
          self.glassEffect(.regular.interactive(), in: .circle)
        } else {
          self.glassEffect(.regular, in: .circle)
        }
      case .rounded(let r):
        if let tint, interactive {
          self.glassEffect(
            .regular.tint(tint).interactive(),
            in: .rect(cornerRadius: r)
          )
        } else if interactive {
          self.glassEffect(.regular.interactive(), in: .rect(cornerRadius: r))
        } else if let tint {
          self.glassEffect(.regular.tint(tint), in: .rect(cornerRadius: r))
        } else {
          self.glassEffect(.regular, in: .rect(cornerRadius: r))
        }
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
