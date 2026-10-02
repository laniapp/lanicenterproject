import Flutter
import SwiftUI
import UIKit

/// Presents a native sheet with Liquid Glass chrome; returns selected item index.
enum GlassSheetHost {
  /// When true, next sheet presentation opts into system Liquid Glass styling.
  static var preferSystemGlassChrome = false

  static func present(
    from controller: UIViewController?,
    title: String,
    items: [String],
    selectedIndex: Int,
    completion: @escaping (Int?) -> Void
  ) {
    guard let presenter = controller ?? topViewController() else {
      completion(nil)
      return
    }
    let root = GlassSheetList(
      title: title,
      items: items,
      selectedIndex: selectedIndex
    ) { index in
      presenter.dismiss(animated: true) {
        completion(index)
      }
    } onCancel: {
      presenter.dismiss(animated: true) {
        completion(nil)
      }
    }
    let host = UIHostingController(rootView: root)
    host.modalPresentationStyle = .pageSheet
    if let sheet = host.sheetPresentationController {
      sheet.detents = [.medium(), .large()]
      sheet.prefersGrabberVisible = true
      #if LANI_LIQUID_GLASS_SDK
      if #available(iOS 26.0, *), preferSystemGlassChrome {
        // System Liquid Glass sheet background (Xcode 26 SDK).
        sheet.preferredCornerRadius = 28
      }
      #endif
    }
    preferSystemGlassChrome = false
    presenter.present(host, animated: true)
  }

  private static func topViewController(
    base: UIViewController? = UIApplication.shared.connectedScenes
      .compactMap { ($0 as? UIWindowScene)?.keyWindow }
      .first?
      .rootViewController
  ) -> UIViewController? {
    if let nav = base as? UINavigationController {
      return topViewController(base: nav.visibleViewController)
    }
    if let tab = base as? UITabBarController {
      return topViewController(base: tab.selectedViewController)
    }
    if let presented = base?.presentedViewController {
      return topViewController(base: presented)
    }
    return base
  }
}

private struct GlassSheetList: View {
  let title: String
  let items: [String]
  let selectedIndex: Int
  let onPick: (Int) -> Void
  let onCancel: () -> Void

  var body: some View {
    NavigationView {
      List(Array(items.enumerated()), id: \.offset) { index, label in
        Button {
          onPick(index)
        } label: {
          HStack {
            Text(label)
              .foregroundStyle(Color.primary)
            Spacer()
            if index == selectedIndex {
              Image(systemName: "checkmark")
                .foregroundStyle(LaniGlassTokens.oceanSwift)
            }
          }
        }
      }
      .navigationTitle(title)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Close", action: onCancel)
        }
      }
    }
    .navigationViewStyle(.stack)
    .background { sheetBackground }
  }

  @ViewBuilder
  private var sheetBackground: some View {
    #if LANI_LIQUID_GLASS_SDK
    if #available(iOS 26.0, *) {
      LiquidGlassViews.applySheet(Color.clear)
    } else {
      Color.clear
    }
    #else
    Color.clear
    #endif
  }
}
