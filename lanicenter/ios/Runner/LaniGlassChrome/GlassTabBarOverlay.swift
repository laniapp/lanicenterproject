import Flutter
import SwiftUI
import UIKit

/// Pins real SwiftUI Liquid Glass dock above Flutter — including Fresnel
/// `UiKitView` panes on Profile that otherwise cover a same-window overlay.
enum GlassTabBarOverlay {
  private static var host: UIHostingController<GlassTabBarRoot>?
  private static var model = GlassTabBarModel(from: nil)
  private static var onSelect: ((Int) -> Void)?
  private static var overlayWindow: PassThroughWindow?
  /// Dock band — keep tight so home-indicator + capsule sit low (not mid-air).
  private static let dockBandHeight: CGFloat = 92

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
    overlayWindow?.isHidden = true
    overlayWindow = nil
    onSelect = nil
  }

  private static func refresh() {
    guard let host else {
      attachIfNeeded()
      guard self.host != nil else { return }
      refresh()
      return
    }
    let select = onSelect
    host.rootView = GlassTabBarRoot(model: model) { index in
      select?(index)
    }
    if let view = host.view {
      view.isHidden = false
      view.alpha = 1
      view.superview?.bringSubviewToFront(view)
    }
    overlayWindow?.isHidden = false
    // Keep above any late-created Flutter hybrid platform-view windows.
    overlayWindow?.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue + 20)
  }

  private static func attachIfNeeded() {
    if let host, host.view.superview != nil {
      return
    }
    guard let window = ensureOverlayWindow() else { return }
    guard let root = window.rootViewController?.view else { return }

    let tabRoot = GlassTabBarRoot(model: model) { index in
      onSelect?(index)
    }
    let hc = UIHostingController(rootView: tabRoot)
    hc.view.backgroundColor = .clear
    hc.view.isOpaque = false
    hc.view.translatesAutoresizingMaskIntoConstraints = false
    hc.view.isUserInteractionEnabled = true

    root.addSubview(hc.view)
    NSLayoutConstraint.activate([
      hc.view.leadingAnchor.constraint(equalTo: root.leadingAnchor),
      hc.view.trailingAnchor.constraint(equalTo: root.trailingAnchor),
      hc.view.bottomAnchor.constraint(equalTo: root.bottomAnchor),
      hc.view.heightAnchor.constraint(equalToConstant: dockBandHeight),
    ])
    root.bringSubviewToFront(hc.view)
    host = hc
    window.isHidden = false
    window.makeKeyAndVisible()
    // Return key status to Flutter so text fields keep working.
    DispatchQueue.main.async {
      flutterKeyWindow()?.makeKey()
    }
  }

  private static func ensureOverlayWindow() -> PassThroughWindow? {
    if let overlayWindow { return overlayWindow }
    guard let scene = activeWindowScene() else { return nil }
    let window = PassThroughWindow(windowScene: scene)
    window.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue + 20)
    window.backgroundColor = .clear
    window.isOpaque = false
    let vc = UIViewController()
    vc.view.backgroundColor = .clear
    vc.view.isOpaque = false
    window.rootViewController = vc
    window.isHidden = false
    overlayWindow = window
    return window
  }

  private static func activeWindowScene() -> UIWindowScene? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
  }

  private static func flutterKeyWindow() -> UIWindow? {
    guard let scene = activeWindowScene() else { return nil }
    return scene.windows.first { $0 !== overlayWindow && $0.isKeyWindow }
      ?? scene.windows.first { $0 !== overlayWindow }
  }
}

/// Forwards hits outside the dock band to the Flutter window underneath.
private final class PassThroughWindow: UIWindow {
  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    guard let hit = super.hitTest(point, with: event) else { return nil }
    // Empty chrome — don't steal taps meant for Flutter content below.
    if hit === self || hit === rootViewController?.view {
      return nil
    }
    return hit
  }
}
