import Flutter
import UIKit

/// System `UITabBar` above Flutter — same chrome family as SwiftUI `TabView`
/// (Liquid Glass on iOS 26+). Avoids custom `.glassEffect` capsules that cannot
/// sample Flutter Metal (milky fake bars).
enum GlassTabBarOverlay {
  private static var bar: UITabBar?
  private static var model = GlassTabBarModel(from: nil)
  private static var onSelect: ((Int) -> Void)?
  private static weak var container: UIView?
  private static let bridge = GlassTabBarBridge()

  static func show(
    args: Any?,
    onSelect: @escaping (Int) -> Void
  ) {
    self.onSelect = onSelect
    bridge.onSelect = onSelect
    model = GlassTabBarModel(from: args)
    attachIfNeeded()
    refresh()
  }

  static func update(args: Any?) {
    model = GlassTabBarModel(from: args)
    refresh()
  }

  static func hide() {
    bar?.removeFromSuperview()
    bar = nil
    container = nil
    onSelect = nil
    bridge.onSelect = nil
  }

  private static func refresh() {
    guard let bar else {
      attachIfNeeded()
      guard self.bar != nil else { return }
      refresh()
      return
    }
    let items = makeItems(from: model)
    bar.items = items
    let idx = model.selectedIndex.clamped(to: 0...(max(items.count - 1, 0)))
    if idx < items.count {
      bar.selectedItem = items[idx]
    }
    bar.semanticContentAttribute = model.rtl
      ? .forceRightToLeft
      : .forceLeftToRight
    bar.tintColor = uiColor(argb: model.accentArgb)
    bar.unselectedItemTintColor = UIColor.label.withAlphaComponent(0.55)
    container?.bringSubviewToFront(bar)
  }

  private static func attachIfNeeded() {
    if bar != nil, bar?.superview != nil { return }
    guard let parent = flutterContentView() else { return }

    let tabBar = UITabBar()
    tabBar.delegate = bridge
    tabBar.translatesAutoresizingMaskIntoConstraints = false
    tabBar.isTranslucent = true
    // Leave system appearance alone so iOS 26+ Liquid Glass applies.

    parent.addSubview(tabBar)
    NSLayoutConstraint.activate([
      tabBar.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
      tabBar.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
      tabBar.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
    ])
    parent.bringSubviewToFront(tabBar)

    bar = tabBar
    container = parent
  }

  private static func makeItems(from model: GlassTabBarModel) -> [UITabBarItem] {
    let icons = [
      "house.fill",
      "square.grid.2x2.fill",
      "tag.fill",
      "cart.fill",
      "person.fill",
    ]
    var items: [UITabBarItem] = []
    for i in model.labels.indices {
      let title = model.labels[i]
      let symbol = i < icons.count ? icons[i] : "circle.fill"
      let item = UITabBarItem(
        title: title,
        image: UIImage(systemName: symbol),
        tag: i
      )
      let badge = i < model.badges.count ? model.badges[i] : 0
      item.badgeValue = badge > 0 ? (badge > 99 ? "99+" : "\(badge)") : nil
      items.append(item)
    }
    return items
  }

  private static func flutterContentView() -> UIView? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    for scene in scenes {
      for window in scene.windows where window.isKeyWindow {
        if let flutter = findFlutter(in: window.rootViewController) {
          return flutter.view
        }
        return window.rootViewController?.view
      }
    }
    return nil
  }

  private static func findFlutter(in vc: UIViewController?) -> FlutterViewController? {
    if let f = vc as? FlutterViewController { return f }
    if let presented = vc?.presentedViewController,
       let f = findFlutter(in: presented) {
      return f
    }
    for child in vc?.children ?? [] {
      if let f = findFlutter(in: child) { return f }
    }
    return nil
  }
}

private final class GlassTabBarBridge: NSObject, UITabBarDelegate {
  var onSelect: ((Int) -> Void)?

  func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
    UIImpactFeedbackGenerator(style: .light).impactOccurred()
    onSelect?(item.tag)
  }
}

private extension Int {
  func clamped(to range: ClosedRange<Int>) -> Int {
    Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
  }
}

private func uiColor(argb: UInt32) -> UIColor {
  let a = CGFloat((argb >> 24) & 0xFF) / 255
  let r = CGFloat((argb >> 16) & 0xFF) / 255
  let g = CGFloat((argb >> 8) & 0xFF) / 255
  let b = CGFloat(argb & 0xFF) / 255
  return UIColor(red: r, green: g, blue: b, alpha: a)
}
