import SwiftUI

struct LaniSwiftUISearchField: View {
  var placeholder: String
  @State private var query = ""

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: "magnifyingglass")
        .foregroundStyle(.secondary)
      TextField(placeholder, text: $query)
        .textInputAutocapitalization(.never)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 12)
    .laniGlass(interactive: true, in: .capsule)
  }
}

struct LaniSwiftUIHeroBanner: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("بەخێربێیت بۆ لانی سەنتەر")
        .font(.title2.weight(.bold))
        .foregroundStyle(.white)
      Text("تاقیکردنەوەی SwiftUI + Liquid Glass (iOS 26+)")
        .font(.subheadline)
        .foregroundStyle(.white.opacity(0.92))
      Button("دەستپێبکە") {}
        .buttonStyle(.borderedProminent)
        .tint(.white)
        .foregroundStyle(LaniOcean.primary)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(20)
    .background(
      RoundedRectangle(cornerRadius: 24, style: .continuous)
        .fill(
          LinearGradient(
            colors: [LaniOcean.primary, LaniOcean.primary.opacity(0.75)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          )
        )
    )
  }
}

struct LaniSwiftUIProductCard: View {
  var title: String
  var price: String
  var discount: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      ZStack(alignment: .topTrailing) {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(Color.secondary.opacity(0.12))
          .frame(height: 120)
          .overlay {
            Image(systemName: "photo")
              .font(.title)
              .foregroundStyle(.secondary)
          }
        if let discount {
          Text(discount)
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .laniGlass(tint: LaniOcean.primary, interactive: true, in: .capsule)
            .padding(8)
        }
      }
      Text(title)
        .font(.subheadline.weight(.semibold))
        .lineLimit(2)
      Text(price)
        .font(.footnote.weight(.bold))
        .foregroundStyle(LaniOcean.primary)
    }
    .padding(10)
    .laniGlass(interactive: true, in: .rounded(20))
  }
}
