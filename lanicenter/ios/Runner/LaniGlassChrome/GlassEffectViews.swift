import SwiftUI

#if LANI_LIQUID_GLASS_SDK
/// Real Apple Liquid Glass surfaces — compile only with Xcode 26+ (`LANI_LIQUID_GLASS_SDK`).
///
/// API surface follows WWDC25 / iOS 26 SwiftUI:
/// `View.glassEffect(_:in:)` + `Glass.regular` / `.tint` / `.interactive`.
@available(iOS 26.0, *)
enum LiquidGlassViews {
  static func applyTab<V: View>(_ view: V) -> some View {
    // Untinted regular glass — heavy Ocean tint made the dock a solid blue
    // slab with unreadable selected icons. Selection color stays on labels.
    view.glassEffect(
      .regular.interactive(),
      in: .rect(cornerRadius: 28)
    )
  }

  static func applyCircle<V: View>(_ view: V) -> some View {
    view.glassEffect(.regular.interactive(), in: .circle)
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
