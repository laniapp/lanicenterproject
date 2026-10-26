import Flutter
import SwiftUI
import UIKit

final class GlassTabBarFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    GlassTabBarPlatformView(frame: frame, viewId: viewId, args: args, messenger: messenger)
  }
}

final class GlassTabBarPlatformView: NSObject, FlutterPlatformView {
  private let host: GlassHostingView<GlassTabBarRoot>
  private let channel: FlutterMethodChannel
  private var model: GlassTabBarModel

  init(frame: CGRect, viewId: Int64, args: Any?, messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.lanicenter.app/liquid_glass_tab_\(viewId)",
      binaryMessenger: messenger
    )
    model = GlassTabBarModel(from: args)
    let ch = channel
    host = GlassHostingView(
      rootView: GlassTabBarRoot(model: model) { index in
        ch.invokeMethod("onSelect", arguments: ["index": index])
      }
    )
    host.frame = frame
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterMethodNotImplemented)
        return
      }
      switch call.method {
      case "update":
        self.model = GlassTabBarModel(from: call.arguments)
        self.host.setRootView(
          GlassTabBarRoot(model: self.model) { index in
            ch.invokeMethod("onSelect", arguments: ["index": index])
          }
        )
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func view() -> UIView { host }
}

struct GlassTabBarModel {
  var selectedIndex: Int
  var labels: [String]
  var badges: [Int]
  var accentArgb: UInt32

  init(from args: Any?) {
    let map = args as? [String: Any] ?? [:]
    selectedIndex = (map["selectedIndex"] as? NSNumber)?.intValue ?? 0
    labels = (map["labels"] as? [String]) ?? ["Home", "Categories", "Deals", "Cart", "Profile"]
    badges = ((map["badges"] as? [NSNumber]) ?? []).map { $0.intValue }
    while badges.count < labels.count { badges.append(0) }
    if let n = map["accent"] as? NSNumber {
      accentArgb = n.uint32Value
    } else {
      accentArgb = 0xFF2563EB
    }
  }

  var accent: Color {
    let a = Double((accentArgb >> 24) & 0xFF) / 255
    let r = Double((accentArgb >> 16) & 0xFF) / 255
    let g = Double((accentArgb >> 8) & 0xFF) / 255
    let b = Double(accentArgb & 0xFF) / 255
    return Color(.sRGB, red: r, green: g, blue: b, opacity: a)
  }
}

struct GlassTabBarRoot: View {
  let model: GlassTabBarModel
  let onSelect: (Int) -> Void

  var body: some View {
    // System-like SwiftUI dock: glass capsule + SF Symbols + selection tint.
    HStack(spacing: 0) {
      ForEach(Array(model.labels.enumerated()), id: \.offset) { index, label in
        Button {
          onSelect(index)
        } label: {
          VStack(spacing: 3) {
            ZStack(alignment: .topTrailing) {
              Image(systemName: iconName(for: index))
                .font(.system(size: 20, weight: .semibold))
                .symbolRenderingMode(.hierarchical)
              if index < model.badges.count, model.badges[index] > 0 {
                Text(badgeText(model.badges[index]))
                  .font(.system(size: 9, weight: .bold))
                  .foregroundStyle(.white)
                  .padding(.horizontal, 4)
                  .padding(.vertical, 1)
                  .background(Capsule().fill(model.accent))
                  .offset(x: 10, y: -8)
              }
            }
            Text(label)
              .font(.system(size: 10, weight: .semibold))
              .lineLimit(1)
              .minimumScaleFactor(0.65)
          }
          .foregroundStyle(
            index == model.selectedIndex
              ? model.accent
              : Color.primary.opacity(0.78)
          )
          .frame(maxWidth: .infinity)
          .padding(.vertical, 8)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 4)
    .background { tabBackground }
    .padding(.horizontal, 12)
  }

  @ViewBuilder
  private var tabBackground: some View {
    #if LANI_LIQUID_GLASS_SDK
    if #available(iOS 26.0, *) {
      LiquidGlassViews.applyTab(Color.clear)
    } else {
      FallbackFrostBar()
    }
    #else
    FallbackFrostBar()
    #endif
  }

  private func iconName(for index: Int) -> String {
    switch index {
    case 0: return "house.fill"
    case 1: return "square.grid.2x2.fill"
    case 2: return "tag.fill"
    case 3: return "cart.fill"
    case 4: return "person.fill"
    default: return "circle.fill"
    }
  }

  private func badgeText(_ n: Int) -> String {
    n > 99 ? "99+" : "\(n)"
  }
}
