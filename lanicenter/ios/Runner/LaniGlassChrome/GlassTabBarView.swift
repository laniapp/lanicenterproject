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
  var rtl: Bool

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
    rtl = (map["rtl"] as? NSNumber)?.boolValue ?? false
  }

  var accent: Color {
    let a = Double((accentArgb >> 24) & 0xFF) / 255
    let r = Double((accentArgb >> 16) & 0xFF) / 255
    let g = Double((accentArgb >> 8) & 0xFF) / 255
    let b = Double(accentArgb & 0xFF) / 255
    return Color(.sRGB, red: r, green: g, blue: b, opacity: a)
  }
}

/// Native SwiftUI jelly dock — Apple Liquid Glass capsule + SF Symbols.
struct GlassTabBarRoot: View {
  let model: GlassTabBarModel
  let onSelect: (Int) -> Void

  private let icons = [
    "house.fill",
    "square.grid.2x2.fill",
    "tag.fill",
    "cart.fill",
    "person.fill",
  ]

  var body: some View {
    let indices = Array(model.labels.indices)
    let ordered = model.rtl ? Array(indices.reversed()) : indices

    HStack(spacing: 0) {
      ForEach(ordered, id: \.self) { index in
        tabButton(index: index)
      }
    }
    .padding(.horizontal, 6)
    .padding(.vertical, 6)
    .frame(maxWidth: .infinity)
    .frame(height: 62)
    .laniChromeGlass(shape: .capsule, interactive: true)
    .padding(.horizontal, 4)
    .environment(\.layoutDirection, model.rtl ? .rightToLeft : .leftToRight)
  }

  private func tabButton(index: Int) -> some View {
    let selected = index == model.selectedIndex
    let label = index < model.labels.count ? model.labels[index] : ""
    let icon = index < icons.count ? icons[index] : "circle.fill"
    let badge = index < model.badges.count ? model.badges[index] : 0

    return Button {
      onSelect(index)
    } label: {
      VStack(spacing: 2) {
        ZStack(alignment: .topTrailing) {
          Image(systemName: icon)
            .font(.system(size: 20, weight: .semibold))
            .symbolRenderingMode(.hierarchical)
            .frame(width: 28, height: 28)
          if badge > 0 {
            Text(badge > 99 ? "99+" : "\(badge)")
              .font(.system(size: 9, weight: .bold))
              .foregroundStyle(.white)
              .padding(.horizontal, 4)
              .padding(.vertical, 1)
              .background(Capsule().fill(model.accent))
              .offset(x: 10, y: -6)
          }
        }
        Text(label)
          .font(.system(size: 10, weight: .semibold))
          .lineLimit(1)
          .minimumScaleFactor(0.6)
      }
      .foregroundStyle(selected ? model.accent : Color.primary.opacity(0.78))
      .frame(maxWidth: .infinity)
      .padding(.vertical, 6)
      .padding(.horizontal, 2)
      .background {
        if selected {
          Capsule()
            .fill(model.accent.opacity(0.16))
            .padding(.horizontal, 2)
        }
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}
