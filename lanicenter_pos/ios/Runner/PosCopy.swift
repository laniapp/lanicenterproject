import Foundation

extension PosPriceMode {
  var phrase: PosPhrase {
    switch self {
    case .retail: return .retail
    case .wholesale: return .wholesale
    case .wholesaler: return .wholesaler
    }
  }
}

enum PosPhrase: String {
  case till, catalog, ticket, catalogAndTicket, search, all, retail, wholesale, wholesaler
  case stock, noPrice, noProducts, catalogClosed, ticketEmpty, subtotal, discount, total
  case clearTicket, clearAsk, yes, no, remove, cancel, cash, credit, payment, cashOrCredit
  case amountReceived, change, quickCash, completeSale, notRecorded, recordingUnavailable, saleSaved, cashCustomer
  case receipt, close, signIn, username, password, signOut, fillFields, badLogin, hashLogin
  case dbClosed, syncWaiting, syncEmpty, syncClosed, photo, piece, pack, unitsInPack, add
  case percent, money, apply, clearDiscount, customer, noCustomers, newTicket, cashier
  case unnamed, languageName, menu, customers, delivery, report, barcodes, settings
  case addCustomer, save, phone, address, paymentReceived, newDebt, pushSync, supplier, authCode, back
}

enum PosLanguage: String, CaseIterable, Identifiable {
  case en, ckb, ar

  var id: String { rawValue }
  var rtl: Bool { self == .ckb || self == .ar }

  var title: String {
    switch self {
    case .en: return "EN"
    case .ckb: return PosCopyCkb.text(.languageName)
    case .ar: return "العربية"
    }
  }
}

enum PosCopy {
  static func text(_ phrase: PosPhrase, _ language: PosLanguage) -> String {
    switch language {
    case .ckb:
      return PosCopyCkb.text(phrase)
    case .ar:
      return arabic(phrase)
    case .en:
      return english(phrase)
    }
  }

  private static func english(_ phrase: PosPhrase) -> String {
    switch phrase {
    case .till: return "Till"
    case .catalog: return "Catalog"
    case .ticket: return "Ticket"
    case .catalogAndTicket: return "Catalog and ticket"
    case .search: return "Search for Product"
    case .all: return "All"
    case .retail: return "Retail"
    case .wholesale: return "Wholesale"
    case .wholesaler: return "Wholesaler"
    case .stock: return "Stock"
    case .noPrice: return "No price"
    case .noProducts: return "No products found"
    case .catalogClosed: return "Catalog was not opened. The shop database was not read."
    case .ticketEmpty: return "Ticket is empty."
    case .subtotal: return "Subtotal"
    case .discount: return "Discount"
    case .total: return "Total"
    case .clearTicket: return "Clear ticket"
    case .clearAsk: return "Clear all lines?"
    case .yes: return "Yes"
    case .no: return "No"
    case .remove: return "Remove"
    case .cancel: return "Cancel"
    case .cash: return "Cash"
    case .credit: return "Credit"
    case .payment: return "Payment"
    case .cashOrCredit: return "Is this sale cash or credit?"
    case .amountReceived: return "Amount received (IQD)"
    case .change: return "Change"
    case .quickCash: return "Quick cash"
    case .completeSale: return "Complete sale"
    case .notRecorded: return "The sale was not written to the shop database."
    case .recordingUnavailable: return "Recording a sale is not available from this till."
    case .saleSaved: return "The sale was saved. It is waiting to sync."
    case .cashCustomer: return "Cash customer"
    case .receipt: return "Receipt"
    case .close: return "Close"
    case .signIn: return "Sign in"
    case .username: return "Username"
    case .password: return "Password"
    case .signOut: return "Sign out"
    case .fillFields: return "Enter a name and a password."
    case .badLogin: return "The name or password is wrong."
    case .hashLogin: return "This password is stored as a hash this till cannot check."
    case .dbClosed: return "The shop database was not read."
    case .syncWaiting: return "Waiting to sync"
    case .syncEmpty: return "Nothing is waiting to sync."
    case .syncClosed: return "The sync queue was not read."
    case .photo: return "Select photo / color"
    case .piece: return "Piece"
    case .pack: return "Pack"
    case .unitsInPack: return "Pieces in a pack"
    case .add: return "Add"
    case .percent: return "Percent"
    case .money: return "Amount"
    case .apply: return "Apply"
    case .clearDiscount: return "Clear discount"
    case .customer: return "Customer"
    case .noCustomers: return "No customers were read."
    case .newTicket: return "New ticket"
    case .cashier: return "Cashier"
    case .unnamed: return "Unnamed"
    case .languageName: return "English"
    case .menu: return "Menu"
    case .customers: return "Customers"
    case .delivery: return "Delivery"
    case .report: return "Report"
    case .barcodes: return "Barcodes"
    case .settings: return "Settings"
    case .addCustomer: return "Add customer"
    case .save: return "Save"
    case .phone: return "Phone"
    case .address: return "Address"
    case .paymentReceived: return "Payment received"
    case .newDebt: return "New debt"
    case .pushSync: return "Push waiting changes"
    case .supplier: return "Supplier"
    case .authCode: return "Authenticator code"
    case .back: return "Back"
    }
  }

  private static func arabic(_ phrase: PosPhrase) -> String {
    switch phrase {
    case .till: return "الصندوق"
    case .catalog: return "الكتالوج"
    case .ticket: return "الوصل"
    case .catalogAndTicket: return "الكتالوج والوصل"
    case .search: return "ابحث عن منتج"
    case .all: return "الكل"
    case .retail: return "سعر المفرد"
    case .wholesale: return "سعر الجملة"
    case .wholesaler: return "سعر تاجر الجملة"
    case .stock: return "المخزون"
    case .noPrice: return "لا يوجد سعر"
    case .noProducts: return "لا توجد منتجات"
    case .catalogClosed: return "لم يُفتح الكتالوج. لم تُقرأ قاعدة المتجر."
    case .ticketEmpty: return "الوصل فارغ."
    case .subtotal: return "المجموع قبل الخصم"
    case .discount: return "الخصم"
    case .total: return "المجموع"
    case .clearTicket: return "امسح الوصل"
    case .clearAsk: return "تمسح كل البنود؟"
    case .yes: return "نعم"
    case .no: return "لا"
    case .remove: return "حذف"
    case .cancel: return "إلغاء"
    case .cash: return "نقد"
    case .credit: return "آجل"
    case .payment: return "طريقة الدفع"
    case .cashOrCredit: return "هل البيع نقد أم آجل؟"
    case .amountReceived: return "المبلغ المستلم (IQD)"
    case .change: return "الباقي"
    case .quickCash: return "نقد سريع"
    case .completeSale: return "إتمام البيع"
    case .notRecorded: return "لم يُكتب البيع في قاعدة المتجر."
    case .recordingUnavailable: return "تسجيل البيع غير متاح من هذا الصندوق."
    case .saleSaved: return "تم حفظ البيع وهو بانتظار المزامنة."
    case .cashCustomer: return "عميل نقدي"
    case .receipt: return "الوصل"
    case .close: return "إغلاق"
    case .signIn: return "دخول"
    case .username: return "اسم المستخدم"
    case .password: return "كلمة السر"
    case .signOut: return "خروج"
    case .fillFields: return "اكتب الاسم وكلمة السر."
    case .badLogin: return "الاسم أو كلمة السر غير صحيحة."
    case .hashLogin: return "كلمة السر محفوظة بصورة لا يستطيع هذا الصندوق فحصها."
    case .dbClosed: return "لم تُقرأ قاعدة المتجر."
    case .syncWaiting: return "بانتظار المزامنة"
    case .syncEmpty: return "لا شيء بانتظار المزامنة."
    case .syncClosed: return "لم يُقرأ صف المزامنة."
    case .photo: return "اختر الصورة أو اللون"
    case .piece: return "قطعة"
    case .pack: return "رزمة"
    case .unitsInPack: return "قطع في الرزمة"
    case .add: return "إضافة"
    case .percent: return "نسبة"
    case .money: return "مبلغ"
    case .apply: return "تطبيق"
    case .clearDiscount: return "امسح الخصم"
    case .customer: return "الزبون"
    case .noCustomers: return "لم يُقرأ أي زبون."
    case .newTicket: return "وصل جديد"
    case .cashier: return "الكاشير"
    case .unnamed: return "بدون اسم"
    case .languageName: return "العربية"
    case .menu: return "القائمة"
    case .customers: return "الزبائن"
    case .delivery: return "التوصيل"
    case .report: return "التقرير"
    case .barcodes: return "الباركود"
    case .settings: return "الإعدادات"
    case .addCustomer: return "زبون جديد"
    case .save: return "حفظ"
    case .phone: return "الهاتف"
    case .address: return "العنوان"
    case .paymentReceived: return "تم استلام الدفعة"
    case .newDebt: return "دين جديد"
    case .pushSync: return "إرسال التغييرات المنتظرة"
    case .supplier: return "المورد"
    case .authCode: return "رمز التحقق"
    case .back: return "رجوع"
    }
  }
}
