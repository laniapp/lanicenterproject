import SwiftUI

struct LaniHubView: View {
  @EnvironmentObject private var model: LaniSupplierModel

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(model.t("nav_dashboard"))
          .font(.system(size: 28, weight: .bold))
          .foregroundStyle(LaniColor.ink)
        if model.loadingHub && model.stats == nil {
          LaniSkeleton(rows: 4)
        } else if let key = model.hubError, model.stats == nil {
          LaniMessage(text: model.t(key), action: model.t("retry")) {
            Task { await model.loadHub() }
          }
          if key == "err_unauthorized" {
            Button(model.t("sign_in")) { model.flow = "login" }
              .buttonStyle(LaniEmeraldButtonStyle())
          }
        } else {
          Text("\(model.t("welcome")), \(model.name)")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(LaniColor.ink2)
          todayCard
          statsGrid
          Button {
            model.showCounter = true
          } label: {
            Text(model.t("counter_title"))
              .font(.system(size: 17, weight: .bold))
              .frame(maxWidth: .infinity)
              .frame(height: 48)
          }
          .buttonStyle(LaniEmeraldButtonStyle())
          flowButton("nav_orders", "orders")
          flowButton("nav_products", "catalog")
          flowButton("earnings", "finance")
          flowButton("account", "profile")
          flowButton("more", "more")
          if model.pending > 0 || model.queuedNotice {
            HStack(spacing: 8) {
              Text("\(model.pending)")
                .font(.system(size: 15, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(LaniColor.emerald)
                .animation(.spring(response: 0.36, dampingFraction: 0.7), value: model.pending)
              Text(model.t("counter_queued"))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(LaniColor.ink2)
            }
          }
        }
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 20)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .background(LaniColor.canvas)
    .task { await model.loadHub() }
  }

  @ViewBuilder
  private var todayCard: some View {
    if let today = model.today {
      VStack(alignment: .leading, spacing: 6) {
        Text(model.t("today_sales"))
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(LaniColor.ink2)
        Text(todayLine(today))
          .font(.system(size: 16, weight: .bold))
          .monospacedDigit()
          .foregroundStyle(LaniColor.ink)
      }
      .padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color.white)
      .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
      .shadow(color: Color.black.opacity(0.05), radius: 8, y: 2)
    } else if let key = model.todayError {
      LaniMessage(text: model.t(key), action: model.t("retry")) {
        Task { await model.loadHub() }
      }
    } else {
      LaniSkeleton(rows: 1)
    }
  }

  private func flowButton(_ key: String, _ flow: String) -> some View {
    Button(model.t(key)) { model.flow = flow }
      .buttonStyle(LaniEmeraldButtonStyle())
  }

  private func todayLine(_ today: LaniToday) -> String {
    var parts = [
      "\(model.t("orders_count")): \(today.orders)",
      LaniMoney.iqd(today.revenue),
    ]
    if today.pending > 0 {
      parts.append("\(model.t("status_PENDING")): \(today.pending)")
    }
    return parts.joined(separator: " · ")
  }

  private var statsGrid: some View {
    LazyVGrid(
      columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
      spacing: 8
    ) {
      stat(model.t("stat_revenue"), model.stats.map { LaniMoney.iqd($0.revenue) } ?? "0 IQD")
      stat(model.t("stat_products"), "\(model.stats?.products ?? 0)")
      stat(model.t("stat_orders"), "\(model.stats?.orders ?? 0)")
      stat(model.t("stat_customers"), "\(model.stats?.customers ?? 0)")
    }
  }

  private func stat(_ label: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(label)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(LaniColor.ink2)
        .lineLimit(2)
      Text(value)
        .font(.system(size: 18, weight: .bold))
        .monospacedDigit()
        .foregroundStyle(LaniColor.emerald)
        .lineLimit(2)
    }
    .padding(12)
    .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
    .background(Color.white)
    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    .shadow(color: Color.black.opacity(0.05), radius: 8, y: 2)
  }
}

struct LaniSkeleton: View {
  var rows: Int

  var body: some View {
    VStack(spacing: 8) {
      ForEach(0..<rows, id: \.self) { _ in
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(LaniColor.shimmer)
          .frame(height: 72)
      }
    }
  }
}

struct LaniMessage: View {
  var text: String
  var action: String
  var onAction: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(text)
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(LaniColor.ink)
      Button(action: onAction) {
        Text(action)
          .font(.system(size: 15, weight: .bold))
          .foregroundStyle(LaniColor.emerald)
      }
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.white)
    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
  }
}

struct LaniEmeraldButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 17, weight: .bold))
      .frame(maxWidth: .infinity)
      .frame(height: 48)
      .foregroundStyle(Color.white)
      .background(configuration.isPressed ? LaniColor.emeraldPressed : LaniColor.emerald)
      .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
      .scaleEffect(configuration.isPressed ? 0.98 : 1)
      .animation(.spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
  }
}
