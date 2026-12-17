package com.lanicenter.pos

enum class PosPhrase {
    Till, Catalog, Ticket, CatalogAndTicket, Search, All, Retail, Wholesale, Wholesaler,
    Stock, NoPrice, NoProducts, CatalogClosed, TicketEmpty, Subtotal, Discount, Total,
    ClearTicket, ClearAsk, Yes, No, Remove, Cancel, Cash, Credit, Payment, CashOrCredit,
    AmountReceived, Change, QuickCash, CompleteSale, NotRecorded, RecordingUnavailable,
    Receipt, Close, SignIn, Username, Password, SignOut, FillFields, BadLogin, HashLogin,
    SaleSaved, CashCustomer,
    DbClosed, SyncWaiting, SyncEmpty, SyncClosed, Photo, Piece, Pack, UnitsInPack, Add,
    Percent, Money, Apply, ClearDiscount, Customer, NoCustomers, NewTicket, Cashier,
    Unnamed, LanguageName,
}

enum class PosLanguage {
    En, Ckb, Ar;

    val rtl: Boolean get() = this == Ckb || this == Ar

    fun title(): String = when (this) {
        En -> "EN"
        Ckb -> PosCopyCkb.text(PosPhrase.LanguageName)
        Ar -> "العربية"
    }
}

object PosCopy {
    fun text(phrase: PosPhrase, language: PosLanguage): String = when (language) {
        PosLanguage.Ckb -> PosCopyCkb.text(phrase)
        PosLanguage.Ar -> arabic(phrase)
        PosLanguage.En -> english(phrase)
    }

    private fun english(phrase: PosPhrase): String = when (phrase) {
        PosPhrase.Till -> "Till"
        PosPhrase.Catalog -> "Catalog"
        PosPhrase.Ticket -> "Ticket"
        PosPhrase.CatalogAndTicket -> "Catalog and ticket"
        PosPhrase.Search -> "Search for Product"
        PosPhrase.All -> "All"
        PosPhrase.Retail -> "Retail"
        PosPhrase.Wholesale -> "Wholesale"
        PosPhrase.Wholesaler -> "Wholesaler"
        PosPhrase.Stock -> "Stock"
        PosPhrase.NoPrice -> "No price"
        PosPhrase.NoProducts -> "No products found"
        PosPhrase.CatalogClosed -> "Catalog was not opened. The shop database was not read."
        PosPhrase.TicketEmpty -> "Ticket is empty."
        PosPhrase.Subtotal -> "Subtotal"
        PosPhrase.Discount -> "Discount"
        PosPhrase.Total -> "Total"
        PosPhrase.ClearTicket -> "Clear ticket"
        PosPhrase.ClearAsk -> "Clear all lines?"
        PosPhrase.Yes -> "Yes"
        PosPhrase.No -> "No"
        PosPhrase.Remove -> "Remove"
        PosPhrase.Cancel -> "Cancel"
        PosPhrase.Cash -> "Cash"
        PosPhrase.Credit -> "Credit"
        PosPhrase.Payment -> "Payment"
        PosPhrase.CashOrCredit -> "Is this sale cash or credit?"
        PosPhrase.AmountReceived -> "Amount received (IQD)"
        PosPhrase.Change -> "Change"
        PosPhrase.QuickCash -> "Quick cash"
        PosPhrase.CompleteSale -> "Complete sale"
        PosPhrase.NotRecorded -> "The sale was not written to the shop database."
        PosPhrase.RecordingUnavailable -> "Recording a sale is not available from this till."
        PosPhrase.SaleSaved -> "The sale was saved. It is waiting to sync."
        PosPhrase.CashCustomer -> "Cash customer"
        PosPhrase.Receipt -> "Receipt"
        PosPhrase.Close -> "Close"
        PosPhrase.SignIn -> "Sign in"
        PosPhrase.Username -> "Username"
        PosPhrase.Password -> "Password"
        PosPhrase.SignOut -> "Sign out"
        PosPhrase.FillFields -> "Enter a name and a password."
        PosPhrase.BadLogin -> "The name or password is wrong."
        PosPhrase.HashLogin -> "This password is stored as a hash this till cannot check."
        PosPhrase.DbClosed -> "The shop database was not read."
        PosPhrase.SyncWaiting -> "Waiting to sync"
        PosPhrase.SyncEmpty -> "Nothing is waiting to sync."
        PosPhrase.SyncClosed -> "The sync queue was not read."
        PosPhrase.Photo -> "Select photo / color"
        PosPhrase.Piece -> "Piece"
        PosPhrase.Pack -> "Pack"
        PosPhrase.UnitsInPack -> "Pieces in a pack"
        PosPhrase.Add -> "Add"
        PosPhrase.Percent -> "Percent"
        PosPhrase.Money -> "Amount"
        PosPhrase.Apply -> "Apply"
        PosPhrase.ClearDiscount -> "Clear discount"
        PosPhrase.Customer -> "Customer"
        PosPhrase.NoCustomers -> "No customers were read."
        PosPhrase.NewTicket -> "New ticket"
        PosPhrase.Cashier -> "Cashier"
        PosPhrase.Unnamed -> "Unnamed"
        PosPhrase.LanguageName -> "English"
    }

    private fun arabic(phrase: PosPhrase): String = when (phrase) {
        PosPhrase.Till -> "الصندوق"
        PosPhrase.Catalog -> "الكتالوج"
        PosPhrase.Ticket -> "الوصل"
        PosPhrase.CatalogAndTicket -> "الكتالوج والوصل"
        PosPhrase.Search -> "ابحث عن منتج"
        PosPhrase.All -> "الكل"
        PosPhrase.Retail -> "سعر المفرد"
        PosPhrase.Wholesale -> "سعر الجملة"
        PosPhrase.Wholesaler -> "سعر تاجر الجملة"
        PosPhrase.Stock -> "المخزون"
        PosPhrase.NoPrice -> "لا يوجد سعر"
        PosPhrase.NoProducts -> "لا توجد منتجات"
        PosPhrase.CatalogClosed -> "لم يُفتح الكتالوج. لم تُقرأ قاعدة المتجر."
        PosPhrase.TicketEmpty -> "الوصل فارغ."
        PosPhrase.Subtotal -> "المجموع قبل الخصم"
        PosPhrase.Discount -> "الخصم"
        PosPhrase.Total -> "المجموع"
        PosPhrase.ClearTicket -> "امسح الوصل"
        PosPhrase.ClearAsk -> "تمسح كل البنود؟"
        PosPhrase.Yes -> "نعم"
        PosPhrase.No -> "لا"
        PosPhrase.Remove -> "حذف"
        PosPhrase.Cancel -> "إلغاء"
        PosPhrase.Cash -> "نقد"
        PosPhrase.Credit -> "آجل"
        PosPhrase.Payment -> "طريقة الدفع"
        PosPhrase.CashOrCredit -> "هل البيع نقد أم آجل؟"
        PosPhrase.AmountReceived -> "المبلغ المستلم (IQD)"
        PosPhrase.Change -> "الباقي"
        PosPhrase.QuickCash -> "نقد سريع"
        PosPhrase.CompleteSale -> "إتمام البيع"
        PosPhrase.NotRecorded -> "لم يُكتب البيع في قاعدة المتجر."
        PosPhrase.RecordingUnavailable -> "تسجيل البيع غير متاح من هذا الصندوق."
        PosPhrase.SaleSaved -> "تم حفظ البيع وهو بانتظار المزامنة."
        PosPhrase.CashCustomer -> "عميل نقدي"
        PosPhrase.Receipt -> "الوصل"
        PosPhrase.Close -> "إغلاق"
        PosPhrase.SignIn -> "دخول"
        PosPhrase.Username -> "اسم المستخدم"
        PosPhrase.Password -> "كلمة السر"
        PosPhrase.SignOut -> "خروج"
        PosPhrase.FillFields -> "اكتب الاسم وكلمة السر."
        PosPhrase.BadLogin -> "الاسم أو كلمة السر غير صحيحة."
        PosPhrase.HashLogin -> "كلمة السر محفوظة بصورة لا يستطيع هذا الصندوق فحصها."
        PosPhrase.DbClosed -> "لم تُقرأ قاعدة المتجر."
        PosPhrase.SyncWaiting -> "بانتظار المزامنة"
        PosPhrase.SyncEmpty -> "لا شيء بانتظار المزامنة."
        PosPhrase.SyncClosed -> "لم يُقرأ صف المزامنة."
        PosPhrase.Photo -> "اختر الصورة أو اللون"
        PosPhrase.Piece -> "قطعة"
        PosPhrase.Pack -> "رزمة"
        PosPhrase.UnitsInPack -> "قطع في الرزمة"
        PosPhrase.Add -> "إضافة"
        PosPhrase.Percent -> "نسبة"
        PosPhrase.Money -> "مبلغ"
        PosPhrase.Apply -> "تطبيق"
        PosPhrase.ClearDiscount -> "امسح الخصم"
        PosPhrase.Customer -> "الزبون"
        PosPhrase.NoCustomers -> "لم يُقرأ أي زبون."
        PosPhrase.NewTicket -> "وصل جديد"
        PosPhrase.Cashier -> "الكاشير"
        PosPhrase.Unnamed -> "بدون اسم"
        PosPhrase.LanguageName -> "العربية"
    }
}
