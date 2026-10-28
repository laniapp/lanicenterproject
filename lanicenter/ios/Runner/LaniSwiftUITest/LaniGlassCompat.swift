import SwiftUI

/// Applies real Liquid Glass when SDK/OS allow; frost fallback otherwise.
extension View {
  @ViewBuilder
  func laniGlass(
    tint: Color? = nil,
    interactive: Bool = true,
    in shape: LaniGlassShape = .capsule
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
          self.glassEffect(.regular.tint(tint).interactive(), in: .rect(cornerRadius: r))
        } else if interactive {
          self.glassEffect(.regular.interactive(), in: .rect(cornerRadius: r))
        } else {
          self.glassEffect(.regular, in: .rect(cornerRadius: r))
        }
      }
    } else {
      frostFallback(shape: shape)
    }
    #else
    frostFallback(shape: shape)
    #endif
  }

  @ViewBuilder
  private func frostFallback(shape: LaniGlassShape) -> some View {
    switch shape {
    case .capsule:
      self.background(.ultraThinMaterial, in: Capsule())
    case .circle:
      self.background(.ultraThinMaterial, in: Circle())
    case .rounded(let r):
      self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: r, style: .continuous))
    }
  }
}

enum LaniGlassShape {
  case capsule
  case circle
  case rounded(CGFloat)
}
