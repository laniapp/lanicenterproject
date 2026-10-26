import Flutter
import SwiftUI
import UIKit

/// Pins a real SwiftUI Liquid Glass dock **above** the Flutter view.
///
/// `UiKitView` glass cannot sample Flutter’s Metal layer (looks like a fake
/// milky pill). An overlay sibling can refract the Flutter content underneath.
enum GlassTabBarOverlay {
  private static var host: UIHostingController<GlassTabBarRoot>?
  private static var model = GlassTabBarModel(from: nil)
  private static var onSelect: ((Int) -> Void)?
  private static weak var container: UIView?

  static func show(
    args: Any?,
    onSelect: @escaping (Int) -> Void
  ) {
    self.onSelect = onSelect
    model = GlassTabBarModel(from: args)
    attachIfNeeded()
    refresh()
  }

  static func update(args: Any?) {
    model = GlassTabBarModel(from: args)
    refresh()
  }

  static func hide() {
    host?.view.removeFromSuperview()
    host = nil
    container = nil
    onSelect = nil
  }

  private static func refresh() {
    guard let host else { return }
    let select = onSelect
    host.rootView = GlassTabBarRoot(model: model) { index in
      select?(index)
    }
  }

  private static func attachIfNeeded() {
    if host != nil, host?.view.superview != nil { return }
    guard let parent = flutterContentView() else { return }

    let root = GlassTabBarRoot(model: model) { index in
      onSelect?(index)
    }
    let hc = UIHostingController(rootView: root)
    hc.view.backgroundColor = .clear
    hc.view.isOpaque = false
    hc.view.translatesAutoresizingMaskIntoConstraints = false

    parent.addSubview(hc.view)
    NSLayoutConstraint.activate([
      hc.view.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
      hc.view.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
      hc.view.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
    ])
    // Intrinsic height from SwiftUI; keep above Flutter hit targets.
    parent.bringSubviewToFront(hc.view)
    host = hc
    container = parent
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
