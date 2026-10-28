import SwiftUI

// MARK: - Home

struct LaniSwiftUIHomeScreen: View {
  private let products: [(name: String, price: String, discount: String?)] = [
    ("هێدفۆن وایەرلێس", "١٩٬٩٠٠ د.ع", "-٢٠٪"),
    ("کەیس ئايفۆن", "١٢٬٥٠٠ د.ع", nil),
    ("شارژەری خێرا", "٨٬٧٥٠ د.ع", "-١٥٪"),
    ("سماعة بلوتوث", "٢٢٬٠٠٠ د.ع", nil),
  ]

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        LaniSwiftUISearchField(placeholder: "گەڕان لە لانی سەنتەر…")

        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 10) {
            ForEach(["لانی", "دیاری", "کارتی دیجیتاڵ", "یاری"], id: \.self) { chip in
              Text(chip)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .laniGlass(interactive: true, in: .capsule)
            }
          }
          .padding(.horizontal, 2)
        }

        LaniSwiftUIHeroBanner()

        Text("داشکاندن و ئۆفەرەکان")
          .font(.title3.weight(.bold))
          .padding(.top, 4)

        LazyVGrid(
          columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
          spacing: 12
        ) {
          ForEach(Array(products.enumerated()), id: \.offset) { _, p in
            LaniSwiftUIProductCard(
              title: p.name,
              price: p.price,
              discount: p.discount
            )
          }
        }
      }
      .padding(16)
      .padding(.bottom, 28)
    }
    .background(LaniOcean.canvas.ignoresSafeArea())
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .principal) {
        Text("Lani Center")
          .font(.headline.weight(.bold))
          .foregroundStyle(LaniOcean.primary)
      }
    }
  }
}

// MARK: - Categories

struct LaniSwiftUICategoriesScreen: View {
  private let cats: [(String, String)] = [
    ("ئەلیکترۆنیات", "cpu"),
    ("جوانکاری", "sparkles"),
    ("ماڵ", "sofa.fill"),
    ("منداڵان", "figure.and.child.holdinghands"),
    ("وەرزش", "figure.run"),
    ("خۆراک", "fork.knife"),
  ]

  var body: some View {
    ScrollView {
      LazyVGrid(
        columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
        spacing: 16
      ) {
        ForEach(cats, id: \.0) { name, symbol in
          VStack(spacing: 10) {
            Image(systemName: symbol)
              .font(.system(size: 28, weight: .semibold))
              .foregroundStyle(LaniOcean.primary)
              .frame(width: 72, height: 72)
              .laniGlass(interactive: true, in: .circle)
            Text(name)
              .font(.caption.weight(.semibold))
              .multilineTextAlignment(.center)
          }
        }
      }
      .padding(16)
    }
    .background(LaniOcean.canvas.ignoresSafeArea())
    .navigationTitle("بەشەکان")
  }
}

// MARK: - Deals

struct LaniSwiftUIDealsScreen: View {
  var body: some View {
    ScrollView {
      VStack(spacing: 14) {
        ForEach(0..<6, id: \.self) { i in
          HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
              .fill(LaniOcean.primary.opacity(0.15))
              .frame(width: 88, height: 88)
              .overlay {
                Image(systemName: "tag.fill")
                  .foregroundStyle(LaniOcean.primary)
              }
            VStack(alignment: .leading, spacing: 6) {
              Text("ئۆفەری \(i + 1)")
                .font(.headline)
              Text("داشکاندنی تایبەت بۆ ئەم هەفتەیە")
                .font(.subheadline)
                .foregroundStyle(.secondary)
              Text("لە ١٥٬٠٠٠ د.ع")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(LaniOcean.primary)
            }
            Spacer(minLength: 0)
          }
          .padding(12)
          .laniGlass(interactive: true, in: .rounded(22))
        }
      }
      .padding(16)
    }
    .background(LaniOcean.canvas.ignoresSafeArea())
    .navigationTitle("ئۆفەرەکان")
  }
}

// MARK: - Cart

struct LaniSwiftUICartScreen: View {
  var body: some View {
    Group {
      if #available(iOS 17.0, *) {
        ContentUnavailableView {
          Label("سەبەتە بەتاڵە", systemImage: "cart")
        } description: {
          Text("کاڵاکان لە سەرەتا زیاد بکە بۆ تاقیکردنەوەی SwiftUI.")
        } actions: {
          Button("بڕۆ سەرەتا") {}
            .buttonStyle(.borderedProminent)
            .tint(LaniOcean.primary)
        }
      } else {
        VStack(spacing: 14) {
          Image(systemName: "cart")
            .font(.system(size: 48))
            .foregroundStyle(.secondary)
          Text("سەبەتە بەتاڵە")
            .font(.title3.weight(.bold))
          Text("کاڵاکان لە سەرەتا زیاد بکە بۆ تاقیکردنەوەی SwiftUI.")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
          Button("بڕۆ سەرەتا") {}
            .buttonStyle(.borderedProminent)
            .tint(LaniOcean.primary)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .background(LaniOcean.canvas.ignoresSafeArea())
    .navigationTitle("سەبەتە")
  }
}

// MARK: - Profile

struct LaniSwiftUIProfileScreen: View {
  private let rows: [(String, String)] = [
    ("فرۆشتن لە لانی", "storefront"),
    ("هاوبەشکردنی ئەپ", "square.and.arrow.up"),
    ("سەبەتە", "bag"),
    ("دڵخوازەکان", "heart"),
    ("خاڵەکان", "gift"),
    ("داواکارییەکان", "doc.text"),
    ("ڕێکخستنەکان", "gearshape"),
  ]

  var body: some View {
    ScrollView {
      VStack(spacing: 16) {
        VStack(spacing: 10) {
          Image(systemName: "person.crop.circle.fill")
            .font(.system(size: 72))
            .foregroundStyle(LaniOcean.primary.opacity(0.85))
          Text("میوان")
            .font(.title2.weight(.bold))
          Text("بچۆ ژوورەوە بۆ هەژمارەکەت")
            .font(.subheadline)
            .foregroundStyle(.secondary)
          Button("چوونەژوورەوە / تۆمارکردنی هەژمار") {}
            .buttonStyle(.borderedProminent)
            .tint(LaniOcean.primary)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)

        VStack(spacing: 0) {
          ForEach(Array(rows.enumerated()), id: \.offset) { idx, row in
            HStack(spacing: 12) {
              Image(systemName: row.1)
                .foregroundStyle(LaniOcean.primary)
                .frame(width: 28)
              Text(row.0)
                .font(.body.weight(.semibold))
              Spacer()
              Image(systemName: "chevron.left")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            if idx < rows.count - 1 {
              Divider().padding(.leading, 56)
            }
          }
        }
        .laniGlass(interactive: false, in: .rounded(26))
      }
      .padding(16)
    }
    .background(LaniOcean.canvas.ignoresSafeArea())
    .navigationTitle("پڕۆفایل")
  }
}
