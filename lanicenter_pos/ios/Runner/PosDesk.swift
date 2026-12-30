import SwiftUI

enum PosDesk: String {
  case till, menu, customers, debt, delivery, report, barcodes, settings
  case dashboard, products, inventory, categories, accountant, users, devices, server, labels, expenditures, bank
}

struct PosDeskView: View {
  @ObservedObject var model: PosTillModel
  @State private var name = ""
  @State private var phone = ""
  @State private var address = ""
  @State private var editingId: String?
  @State private var amount = ""
  @State private var deliveries: [PosDelivery] = []
  @State private var report = PosSaleReport(count: 0, cash: 0, credit: 0)
  @State private var barcodes: [PosBarcodeRow] = []
  @State private var barcodeQuery = ""
  @State private var pushResult = ""

  var body: some View {
    ZStack {
      PosInk.canvas.ignoresSafeArea()
      VStack(alignment: .leading, spacing: 12) {
        HStack {
          Button(model.say(.back)) { model.desk = model.desk == .menu ? .till : .menu }
            .foregroundStyle(PosInk.indigo)
          Spacer()
          Text(title)
            .font(.title3.weight(.semibold))
            .foregroundStyle(PosInk.ink)
        }
        content
      }
      .padding(16)
    }
    .onAppear(perform: reload)
  }

  private var title: String {
    switch model.desk {
    case .menu: return model.say(.menu)
    case .customers: return model.say(.customers)
    case .debt: return model.say(.credit)
    case .delivery: return model.say(.delivery)
    case .report: return model.say(.report)
    case .barcodes: return model.say(.barcodes)
    case .settings: return model.say(.settings)
    case .dashboard: return "Dashboard"
    case .products: return "Products"
    case .inventory: return "Inventory"
    case .categories: return "Categories"
    case .accountant: return "Accountant"
    case .users: return "Users"
    case .devices: return "Devices"
    case .server: return "Server"
    case .labels: return "Price labels"
    case .expenditures: return "Expenditures"
    case .bank: return "Bank"
    case .till: return model.say(.till)
    }
  }

  @ViewBuilder private var content: some View {
    switch model.desk {
    case .menu:
      menu
    case .customers:
      customers
    case .debt:
      debt
    case .delivery:
      delivery
    case .report:
      reportView
    case .barcodes:
      barcodeView
    case .settings:
      settings
    case .dashboard, .products, .inventory, .categories, .accountant, .users, .devices, .server, .labels, .expenditures, .bank:
      PosOfficePage(model: model)
    case .till:
      EmptyView()
    }
  }

  private var menu: some View {
    VStack(alignment: .leading, spacing: 8) {
      deskButton(.till, model.say(.till))
      deskButton(.customers, model.say(.customers))
      deskButton(.debt, model.say(.credit))
      deskButton(.delivery, model.say(.delivery))
      deskButton(.report, model.say(.report))
      deskButton(.barcodes, model.say(.barcodes))
      deskButton(.settings, model.say(.settings))
      deskButton(.dashboard, "Dashboard")
      deskButton(.products, "Products")
      deskButton(.inventory, "Inventory")
      deskButton(.categories, "Categories")
      deskButton(.accountant, "Accountant")
      deskButton(.users, "Users")
      deskButton(.devices, "Devices")
      deskButton(.server, "Server")
      deskButton(.labels, "Price labels")
      deskButton(.expenditures, "Expenditures")
      deskButton(.bank, "Bank")
    }
  }

  private func deskButton(_ desk: PosDesk, _ label: String) -> some View {
    Button {
      withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
        model.desk = desk
        reload()
      }
    } label: {
      Text(label)
        .font(.body.weight(.semibold))
        .foregroundStyle(PosInk.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    .buttonStyle(.plain)
  }

  private var customers: some View {
    VStack(alignment: .leading, spacing: 8) {
      TextField(model.say(.customers), text: $name)
      TextField(model.say(.phone), text: $phone)
      TextField(model.say(.address), text: $address)
      PosPrimaryButton(title: model.say(.save), enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty && !phone.trimmingCharacters(in: .whitespaces).isEmpty) {
        if PosShopDatabase.saveCustomer(id: editingId, name: name, phone: phone, address: address, totalDebt: model.catalog.customers.first { $0.id == editingId }?.totalDebt ?? 0) {
          model.catalog = PosShopDatabase.load()
          name = ""
          phone = ""
          address = ""
          editingId = nil
        }
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 8) {
          ForEach(model.catalog.customers) { customer in
            Button {
              editingId = customer.id
              name = customer.name
              phone = customer.phone
              address = customer.address
            } label: {
              VStack(alignment: .leading, spacing: 2) {
                Text(customer.name).font(.body.weight(.semibold)).foregroundStyle(PosInk.ink)
                Text(customer.phone).font(.footnote).foregroundStyle(PosInk.secondary)
                Text("\(PosMoney.text(customer.totalDebt)) IQD")
                  .font(.footnote.monospacedDigit())
                  .foregroundStyle(PosInk.indigo)
              }
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(12)
              .background(Color.white)
              .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
          }
        }
      }
    }
  }

  private var debt: some View {
    VStack(alignment: .leading, spacing: 8) {
      TextField("0", text: $amount)
        .keyboardType(.numberPad)
        .font(.title3.weight(.semibold).monospacedDigit())
        .padding(12)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      ScrollView {
        VStack(alignment: .leading, spacing: 8) {
          ForEach(model.catalog.customers) { customer in
            VStack(alignment: .leading, spacing: 6) {
              Text(customer.name).font(.body.weight(.semibold))
              Text("\(PosMoney.text(customer.totalDebt)) IQD").font(.body.monospacedDigit()).foregroundStyle(PosInk.indigo)
              HStack {
                Button(model.say(.paymentReceived)) { apply(customer, payment: true) }
                Button(model.say(.newDebt)) { apply(customer, payment: false) }
              }
              .foregroundStyle(PosInk.indigo)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
          }
        }
      }
    }
  }

  private var delivery: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        if deliveries.isEmpty {
          Text(model.say(.noProducts)).foregroundStyle(PosInk.secondary)
        }
        ForEach(deliveries) { row in
          VStack(alignment: .leading, spacing: 2) {
            Text(row.customerName).font(.body.weight(.semibold))
            Text(row.status).font(.footnote).foregroundStyle(PosInk.secondary)
            Text("\(PosMoney.text(row.total)) IQD").font(.body.monospacedDigit()).foregroundStyle(PosInk.indigo)
          }
          .padding(12)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(Color.white)
          .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
      }
    }
  }

  private var reportView: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("\(report.count)").font(.largeTitle.weight(.semibold).monospacedDigit())
      Text("\(model.say(.cash)) \(PosMoney.text(report.cash)) IQD").font(.title3.monospacedDigit())
      Text("\(model.say(.credit)) \(PosMoney.text(report.credit)) IQD").font(.title3.monospacedDigit())
    }
  }

  private var barcodeView: some View {
    VStack(alignment: .leading, spacing: 8) {
      TextField(model.say(.search), text: $barcodeQuery)
        .padding(12)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      ScrollView {
        VStack(alignment: .leading, spacing: 8) {
          ForEach(filteredBarcodes) { row in
            VStack(alignment: .leading, spacing: 2) {
              Text(row.name.isEmpty ? model.say(.unnamed) : row.name).font(.body.weight(.semibold))
              Text(row.barcode.isEmpty ? model.say(.noPrice) : row.barcode)
                .font(.body.monospacedDigit())
                .foregroundStyle(PosInk.indigo)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
          }
        }
      }
    }
  }

  private var settings: some View {
    VStack(alignment: .leading, spacing: 12) {
      PosSyncLine(model: model)
      PosPrimaryButton(title: model.say(.pushSync), enabled: true) {
        pushResult = PosShopDatabase.pushOutbox()
        model.catalog = PosShopDatabase.load()
      }
      if !pushResult.isEmpty {
        Text(pushResult).font(.footnote).foregroundStyle(PosInk.secondary)
      }
      Text(model.say(.settings))
        .font(.footnote)
        .foregroundStyle(PosInk.secondary)
    }
  }

  private var filteredBarcodes: [PosBarcodeRow] {
    let q = barcodeQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if q.isEmpty { return barcodes }
    return barcodes.filter { $0.name.lowercased().contains(q) || $0.barcode.lowercased().contains(q) }
  }

  private func apply(_ customer: PosCustomer, payment: Bool) {
    let value = Double(amount.filter(\.isNumber)) ?? 0
    if PosShopDatabase.adjustDebt(customerId: customer.id, amount: value, payment: payment) {
      model.catalog = PosShopDatabase.load()
      amount = ""
    }
  }

  private func reload() {
    deliveries = PosShopDatabase.loadDeliveries()
    report = PosShopDatabase.loadReport()
    barcodes = PosShopDatabase.loadBarcodes()
    model.catalog = PosShopDatabase.load()
  }
}
