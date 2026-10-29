import CoreText
import Flutter
import SwiftUI
import UIKit

/// Kept for lab / spike embeds; production dock uses [GlassTabBarOverlay].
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
  var classified: Bool
  /// Matches Flutter Material brightness so glass isn't system-dark over a light canvas.
  var dark: Bool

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
    classified = (map["classified"] as? NSNumber)?.boolValue ?? false
    if let s = map["brightness"] as? String {
      dark = s == "dark"
    } else {
      dark = (map["dark"] as? NSNumber)?.boolValue ?? false
    }
  }

  var accent: Color {
    let a = Double((accentArgb >> 24) & 0xFF) / 255
    let r = Double((accentArgb >> 16) & 0xFF) / 255
    let g = Double((accentArgb >> 8) & 0xFF) / 255
    let b = Double(accentArgb & 0xFF) / 255
    return Color(.sRGB, red: r, green: g, blue: b, opacity: a)
  }

  var icons: [String] {
    if classified {
      return [
        "house.fill",
        "play.square.stack.fill",
        "tag.fill",
        "heart.fill",
        "person.fill",
      ]
    }
    return [
      "house.fill",
      "square.grid.2x2.fill",
      "tag.fill",
      "cart.fill",
      "person.fill",
    ]
  }
}

/// Native SwiftUI Liquid Glass dock — capsule + SF Symbols (tint-only selection).
struct GlassTabBarRoot: View {
  let model: GlassTabBarModel
  let onSelect: (Int) -> Void

  var body: some View {
    let indices = Array(model.labels.indices)
    let ordered = model.rtl ? Array(indices.reversed()) : indices

    // Pure interactive Liquid Glass capsule — same jelly as system TabView.
    Group {
      #if LANI_LIQUID_GLASS_SDK
      if #available(iOS 26.0, *) {
        GlassEffectContainer {
          tabRow(ordered: ordered)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
      } else {
        tabRow(ordered: ordered)
          .laniChromeGlass(shape: .capsule, interactive: true)
      }
      #else
      tabRow(ordered: ordered)
        .laniChromeGlass(shape: .capsule, interactive: true)
      #endif
    }
    .padding(.horizontal, 16)
    .padding(.bottom, 4)
    .padding(.top, 2)
    .environment(\.layoutDirection, model.rtl ? .rightToLeft : .leftToRight)
    .preferredColorScheme(model.dark ? .dark : .light)
  }

  private func tabRow(ordered: [Int]) -> some View {
    HStack(spacing: 0) {
      ForEach(ordered, id: \.self) { index in
        tabButton(index: index)
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
    .frame(maxWidth: .infinity)
    .frame(minHeight: 64)
  }

  private func tabButton(index: Int) -> some View {
    let selected = index == model.selectedIndex
    let label = index < model.labels.count ? model.labels[index] : ""
    let icons = model.icons
    let icon = index < icons.count ? icons[index] : "circle.fill"
    let badge = index < model.badges.count ? model.badges[index] : 0

    return Button {
      UIImpactFeedbackGenerator(style: .light).impactOccurred()
      onSelect(index)
    } label: {
      VStack(spacing: 4) {
        ZStack(alignment: .topTrailing) {
          Image(systemName: icon)
            .font(.system(size: 22, weight: .semibold))
            .symbolRenderingMode(.hierarchical)
            .frame(height: 26)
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
          // Bundled NRTReg — Kurdish nav labels must never fall back to system.
          .font(Self.tabLabelFont)
          .lineLimit(1)
          .minimumScaleFactor(0.55)
          .multilineTextAlignment(.center)
      }
      .foregroundStyle(selected ? model.accent : Color.primary.opacity(0.78))
      .frame(maxWidth: .infinity)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? [.isSelected] : [])
  }

  /// Prefer bundled NRT (PostScript `NRTReg`) so Kurdish nav labels are fonted.
  private static var tabLabelFont: Font {
    // Force-register once in case Info.plist load raced the first paint.
    _ = FontBootstrap.ensureRegistered
    if UIFont(name: "NRTReg", size: 11) != nil {
      return .custom("NRTReg", size: 11)
    }
    if UIFont(name: "NRT Reg", size: 11) != nil {
      return .custom("NRT Reg", size: 11)
    }
    if UIFont(name: "PeshangDes2", size: 11) != nil {
      return .custom("PeshangDes2", size: 11)
    }
    return .system(size: 11, weight: .semibold, design: .rounded)
  }
}

enum FontBootstrap {
  static let ensureRegistered: Bool = {
    let names = ["NRT-Reg", "Peshang"]
    for name in names {
      if let url = Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
        ?? Bundle.main.url(forResource: name, withExtension: "ttf")
      {
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
      }
    }
    return true
  }()
}
