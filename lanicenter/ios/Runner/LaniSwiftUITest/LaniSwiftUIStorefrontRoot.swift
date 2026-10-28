import SwiftUI

/// Pure SwiftUI Liquid Glass storefront **test** — not the production Flutter app.
/// System `TabView` gets real jelly Liquid Glass chrome on iOS 26+.
struct LaniSwiftUIStorefrontRoot: View {
  @State private var tab = 0

  var body: some View {
    Group {
      if #available(iOS 18.0, *) {
        modernTabView
      } else {
        legacyTabView
      }
    }
    .tint(LaniOcean.primary)
    .environment(\.layoutDirection, .rightToLeft)
  }

  @available(iOS 18.0, *)
  private var modernTabView: some View {
    TabView(selection: $tab) {
      Tab("سەرەتا", systemImage: "house.fill", value: 0) {
        nav { LaniSwiftUIHomeScreen() }
      }
      Tab("بەشەکان", systemImage: "square.grid.2x2.fill", value: 1) {
        nav { LaniSwiftUICategoriesScreen() }
      }
      Tab("ئۆفەرەکان", systemImage: "tag.fill", value: 2) {
        nav { LaniSwiftUIDealsScreen() }
      }
      Tab("سەبەتە", systemImage: "cart.fill", value: 3) {
        nav { LaniSwiftUICartScreen() }
      }
      Tab("پڕۆفایل", systemImage: "person.fill", value: 4) {
        nav { LaniSwiftUIProfileScreen() }
      }
    }
  }

  private var legacyTabView: some View {
    TabView(selection: $tab) {
      nav { LaniSwiftUIHomeScreen() }
        .tabItem { Label("سەرەتا", systemImage: "house.fill") }
        .tag(0)
      nav { LaniSwiftUICategoriesScreen() }
        .tabItem { Label("بەشەکان", systemImage: "square.grid.2x2.fill") }
        .tag(1)
      nav { LaniSwiftUIDealsScreen() }
        .tabItem { Label("ئۆفەرەکان", systemImage: "tag.fill") }
        .tag(2)
      nav { LaniSwiftUICartScreen() }
        .tabItem { Label("سەبەتە", systemImage: "cart.fill") }
        .tag(3)
      nav { LaniSwiftUIProfileScreen() }
        .tabItem { Label("پڕۆفایل", systemImage: "person.fill") }
        .tag(4)
    }
  }

  @ViewBuilder
  private func nav<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    if #available(iOS 16.0, *) {
      NavigationStack { content() }
    } else {
      NavigationView { content() }
        .navigationViewStyle(.stack)
    }
  }
}

#Preview("Lani SwiftUI test") {
  LaniSwiftUIStorefrontRoot()
}
