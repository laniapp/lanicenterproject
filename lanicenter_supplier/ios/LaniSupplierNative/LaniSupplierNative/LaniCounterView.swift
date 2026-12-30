import SwiftUI
import UIKit

struct LaniCounterView: View {
  @EnvironmentObject private var model: LaniSupplierModel

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Button {
          model.showCounter = false
        } label: {
          Text(model.t("nav_dashboard"))
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(LaniColor.emerald)
        }
        Spacer()
      }
      .padding(.horizontal, 16)
      .padding(.top, 8)
      Text(model.t("counter_title"))
        .font(.system(size: 28, weight: .bold))
        .foregroundStyle(LaniColor.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 8)
      if !model.canSell {
        LaniMessage(text: model.t("counter_not_role"), action: model.t("nav_dashboard")) {
          model.showCounter = false
        }
        .padding(16)
        Spacer()
      } else if model.dayId == nil {
        openDay
      } else {
        till
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(LaniColor.canvas)
    .sheet(isPresented: $model.ticketOpen) {
      ticketSheet
        .environmentObject(model)
        .environment(\.layoutDirection, model.rtl ? .rightToLeft : .leftToRight)
    }
    .sheet(isPresented: $model.payOpen) {
      LaniPaySheet()
        .environmentObject(model)
        .environment(\.layoutDirection, model.rtl ? .rightToLeft : .leftToRight)
    }
    .task {
      model.refreshQueue()
      await model.loadCatalog()
    }
  }

  private var openDay: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(model.t("counter_open_body"))
          .font(.system(size: 15))
          .foregroundStyle(LaniColor.ink2)
        labeledField(model.t("counter_cash"), text: cashBinding, numberPad: true)
        if !model.openCash.isEmpty {
          Text(LaniMoney.phrase(Int(model.openCash) ?? 0, lang: model.lang))
            .font(.system(size: 16, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(LaniColor.emerald)
        }
        labeledField(model.t("counter_person"), text: $model.openPerson, numberPad: false)
        labeledField(model.t("counter_note"), text: $model.openNote, numberPad: false)
        if model.openError == "name" {
          Text(model.t("counter_person_needed"))
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(LaniColor.danger)
        }
        Button(model.t("counter_open")) { model.openDay() }
          .buttonStyle(LaniEmeraldButtonStyle())
          .padding(.top, 8)
      }
      .padding(16)
    }
  }

  private var cashBinding: Binding<String> {
    Binding(
      get: { model.openCash },
      set: { model.openCash = String($0.filter(\.isNumber)) }
    )
  }

  private var till: some View {
    VStack(spacing: 0) {
      searchField
        .padding(.horizontal, 16)
        .padding(.top, 12)
      ScrollView {
        VStack(alignment: .leading, spacing: 8) {
          if model.loadingCatalog && model.products.isEmpty {
            LaniSkeleton(rows: 3)
          } else if let key = model.catalogError, model.products.isEmpty {
            LaniMessage(text: model.t(key), action: model.t("retry")) {
              Task { await model.loadCatalog() }
            }
          } else if !model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && model.matches.isEmpty {
            Text(model.t("counter_search_empty"))
              .font(.system(size: 15, weight: .semibold))
              .foregroundStyle(LaniColor.ink2)
          } else {
            ForEach(model.matches) { product in
              Button {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                  model.add(product)
                }
              } label: {
                HStack {
                  VStack(alignment: .leading, spacing: 2) {
                    Text(product.name(lang: model.lang))
                      .font(.system(size: 16, weight: .bold))
                      .foregroundStyle(LaniColor.ink)
                      .lineLimit(1)
                    if !product.sku.isEmpty {
                      Text(product.sku)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(LaniColor.ink2)
                    }
                  }
                  Spacer(minLength: 8)
                  Text("+")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(LaniColor.emerald)
                    .frame(width: 36, height: 36)
                  Text(product.stock <= 0 ? model.t("counter_out") : LaniMoney.phrase(product.priceIqd, lang: model.lang))
                    .font(.system(size: 14, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(product.stock <= 0 ? LaniColor.danger : LaniColor.emerald)
                }
                .padding(.vertical, 10)
              }
              .buttonStyle(.plain)
            }
          }
          if model.lines.isEmpty {
            Text(model.t("counter_empty"))
              .font(.system(size: 15, weight: .semibold))
              .foregroundStyle(LaniColor.ink2)
          }
        }
        .padding(16)
        .animation(.spring(response: 0.32, dampingFraction: 0.78), value: model.lines.map(\.productId))
      }
      payBar
    }
  }

  private var searchField: some View {
    ZStack {
      LaniGlassField()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      TextField(model.t("counter_search"), text: $model.query)
        .textFieldStyle(.plain)
        .padding(.horizontal, 16)
        .accessibilityLabel(model.t("counter_search"))
    }
    .frame(height: 48)
  }

  private func ticket(_ line: LaniTicketLine) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(line.name)
        .font(.system(size: 16, weight: .bold))
        .foregroundStyle(LaniColor.ink)
        .lineLimit(2)
      Text(line.outOfStock ? model.t("counter_out") : LaniMoney.phrase(line.lineIqd, lang: model.lang))
        .font(.system(size: 15, weight: .bold))
        .monospacedDigit()
        .foregroundStyle(line.outOfStock ? LaniColor.danger : LaniColor.ink2)
      HStack(spacing: 12) {
        qtyButton("−") { model.setQty(line.productId, line.qty - 1) }
        Text("\(line.qty)")
          .font(.system(size: 18, weight: .bold))
          .monospacedDigit()
          .frame(minWidth: 24)
        qtyButton("+") { model.setQty(line.productId, line.qty + 1) }
          .disabled(line.outOfStock)
      }
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.white)
    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    .shadow(color: Color.black.opacity(0.05), radius: 8, y: 2)
  }

  private func qtyButton(_ title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 18, weight: .bold))
        .foregroundStyle(Color.white)
        .frame(width: 36, height: 36)
        .background(LaniColor.emerald)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
    .buttonStyle(.plain)
  }

  private var ticketSheet: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(model.t("counter_title"))
          .font(.system(size: 22, weight: .bold))
        if model.lines.isEmpty {
          Text(model.t("counter_empty"))
            .foregroundStyle(LaniColor.ink2)
        }
        ForEach(model.lines) { line in
          ticket(line)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.78), value: model.lines.map(\.productId))
        payBar
        Button(model.t("counter_pay")) { model.payOpen = true }
          .buttonStyle(LaniEmeraldButtonStyle())
          .disabled(model.payBlocked)
          .opacity(model.payBlocked ? 0.4 : 1)
          .padding(.horizontal, 16)
      }
      .padding(.top, 16)
    }
    .background(LaniColor.canvas)
  }

  private var payBar: some View {
    VStack(spacing: 8) {
      if model.pending > 0 || model.queuedNotice {
        HStack(spacing: 8) {
          Text("\(model.pending)")
            .font(.system(size: 22, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(LaniColor.emerald)
            .scaleEffect(model.pending > 0 ? 1 : 0.92)
            .animation(.spring(response: 0.36, dampingFraction: 0.68), value: model.pending)
          Text(model.t("counter_queued"))
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(LaniColor.ink2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      Text(LaniMoney.phrase(model.totalIqd, lang: model.lang))
        .font(.system(size: 32, weight: .bold))
        .monospacedDigit()
        .frame(maxWidth: .infinity)
      Button(model.t("counter_title")) { model.ticketOpen = true }
        .buttonStyle(LaniEmeraldButtonStyle())
        .disabled(model.payBlocked)
        .opacity(model.payBlocked ? 0.4 : 1)
    }
    .padding(16)
    .background(Color.white)
  }

  private func labeledField(_ label: String, text: Binding<String>, numberPad: Bool) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(label)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(LaniColor.ink2)
      TextField(label, text: text)
        .textFieldStyle(.plain)
        .keyboardType(numberPad ? .numberPad : .default)
        .padding(.horizontal, 12)
        .frame(height: 48)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
  }
}

struct LaniPaySheet: View {
  @EnvironmentObject private var model: LaniSupplierModel

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text(model.t("counter_pay"))
          .font(.system(size: 22, weight: .bold))
        Text(LaniMoney.phrase(model.totalIqd, lang: model.lang))
          .font(.system(size: 32, weight: .bold))
          .monospacedDigit()
          .frame(maxWidth: .infinity)
        HStack(spacing: 8) {
          method("cash", model.t("counter_method_cash"))
          method("card", model.t("counter_method_card"))
          method("debt", model.t("counter_method_debt"))
        }
        if model.payMethod == "debt" {
          Text(model.t("counter_customer"))
            .font(.system(size: 15, weight: .bold))
          if model.customerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Text(model.t("counter_customer_needed"))
              .font(.system(size: 14, weight: .bold))
              .foregroundStyle(LaniColor.danger)
          }
          TextField(model.t("counter_customer"), text: $model.customerName)
            .textFieldStyle(.plain)
            .padding(.horizontal, 12)
            .frame(height: 48)
            .background(LaniColor.canvas)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        Button(model.t("counter_confirm_pay")) { model.confirmPay() }
          .buttonStyle(LaniEmeraldButtonStyle())
          .disabled(!model.canConfirmPay)
          .opacity(model.canConfirmPay ? 1 : 0.4)
      }
      .padding(16)
    }
    .background(Color.white)
  }

  private func method(_ id: String, _ label: String) -> some View {
    let selected = model.payMethod == id
    return Button {
      model.payMethod = id
    } label: {
      Text(label)
        .font(.system(size: 14, weight: .bold))
        .foregroundStyle(selected ? Color.white : LaniColor.emerald)
        .frame(maxWidth: .infinity)
        .frame(height: 40)
        .background(selected ? LaniColor.emerald : LaniColor.canvas)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    .buttonStyle(.plain)
  }
}

struct LaniGlassField: UIViewRepresentable {
  func makeUIView(context: Context) -> UIVisualEffectView {
    let view = UIVisualEffectView()
    view.clipsToBounds = true
    view.layer.cornerRadius = 24
    view.isUserInteractionEnabled = false
    if #available(iOS 26.0, *) {
      let glass = UIGlassEffect(style: .regular)
      glass.isInteractive = true
      glass.tintColor = UIColor(red: 15 / 255, green: 118 / 255, blue: 110 / 255, alpha: 0.12)
      view.effect = glass
    } else {
      view.effect = UIBlurEffect(style: .systemUltraThinMaterialLight)
    }
    return view
  }

  func updateUIView(_ uiView: UIVisualEffectView, context: Context) {
    let rtl = context.environment.layoutDirection == .rightToLeft
    uiView.semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
    uiView.layer.cornerRadius = 24
  }
}
