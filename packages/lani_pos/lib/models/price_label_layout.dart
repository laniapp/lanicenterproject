import 'dart:convert';

/// Layout + template for Price Label Studio.
class PriceLabelLayout {
  double widthMm;
  double heightMm;
  /// sticker = one label page; sheet = grid on A4
  bool sheetMode;
  int columns;
  double gapMm;
  double pageMarginMm;
  bool cropMarks;
  int dpi;

  bool showLogo;
  bool showShopName;
  bool showProductName;
  bool showBarcode;
  bool showBarcodeDigits;
  bool showPrice;
  bool showCurrency;
  bool showWholesale;
  bool boldPrice;
  bool priceCentered;

  double shopFontPt;
  double nameFontPt;
  double priceFontPt;
  double digitsFontPt;
  /// Logo height on the label (mm).
  double logoHeightMm;

  double marginMm;
  String shopName;
  String currencySuffix;
  /// Custom logo file path. Empty = fall back to company logo from Settings.
  String logoPath;

  /// Field order: logo, shop, name, barcode, price, wholesale
  List<String> fieldOrder;

  PriceLabelLayout({
    this.widthMm = 39,
    this.heightMm = 24,
    this.sheetMode = false,
    this.columns = 3,
    this.gapMm = 2,
    this.pageMarginMm = 8,
    this.cropMarks = false,
    this.dpi = 203,
    this.showLogo = false,
    this.showShopName = false,
    this.showProductName = true,
    this.showBarcode = true,
    this.showBarcodeDigits = false,
    this.showPrice = true,
    this.showCurrency = true,
    this.showWholesale = false,
    this.boldPrice = true,
    this.priceCentered = true,
    this.shopFontPt = 7,
    this.nameFontPt = 8,
    this.priceFontPt = 14,
    this.digitsFontPt = 7,
    this.logoHeightMm = 6,
    this.marginMm = 1.5,
    this.shopName = '',
    this.currencySuffix = 'IQD',
    this.logoPath = '',
    List<String>? fieldOrder,
  }) : fieldOrder = fieldOrder ??
            ['logo', 'shop', 'name', 'barcode', 'price', 'wholesale'];

  /// Prefer custom label logo; otherwise [companyLogoPath] (Settings).
  String resolvedLogoPath(String companyLogoPath) {
    if (logoPath.trim().isNotEmpty) return logoPath.trim();
    return companyLogoPath.trim();
  }

  static PriceLabelLayout preset39x24() => PriceLabelLayout();
  static PriceLabelLayout preset50x30() =>
      PriceLabelLayout(widthMm: 50, heightMm: 30, priceFontPt: 16, nameFontPt: 9, logoHeightMm: 7);
  static PriceLabelLayout preset60x40() =>
      PriceLabelLayout(widthMm: 60, heightMm: 40, priceFontPt: 18, nameFontPt: 10, shopFontPt: 8, logoHeightMm: 8);
  static PriceLabelLayout preset70x50() =>
      PriceLabelLayout(widthMm: 70, heightMm: 50, priceFontPt: 22, nameFontPt: 11, showShopName: true, logoHeightMm: 10);
  static PriceLabelLayout sheetA4() => PriceLabelLayout(
        widthMm: 50,
        heightMm: 30,
        sheetMode: true,
        columns: 3,
        gapMm: 3,
        pageMarginMm: 10,
        cropMarks: true,
        priceFontPt: 16,
        logoHeightMm: 7,
      );

  PriceLabelLayout copyWith({
    double? widthMm,
    double? heightMm,
    bool? sheetMode,
    int? columns,
    double? gapMm,
    double? pageMarginMm,
    bool? cropMarks,
    int? dpi,
    bool? showLogo,
    bool? showShopName,
    bool? showProductName,
    bool? showBarcode,
    bool? showBarcodeDigits,
    bool? showPrice,
    bool? showCurrency,
    bool? showWholesale,
    bool? boldPrice,
    bool? priceCentered,
    double? shopFontPt,
    double? nameFontPt,
    double? priceFontPt,
    double? digitsFontPt,
    double? logoHeightMm,
    double? marginMm,
    String? shopName,
    String? currencySuffix,
    String? logoPath,
    List<String>? fieldOrder,
  }) {
    return PriceLabelLayout(
      widthMm: widthMm ?? this.widthMm,
      heightMm: heightMm ?? this.heightMm,
      sheetMode: sheetMode ?? this.sheetMode,
      columns: columns ?? this.columns,
      gapMm: gapMm ?? this.gapMm,
      pageMarginMm: pageMarginMm ?? this.pageMarginMm,
      cropMarks: cropMarks ?? this.cropMarks,
      dpi: dpi ?? this.dpi,
      showLogo: showLogo ?? this.showLogo,
      showShopName: showShopName ?? this.showShopName,
      showProductName: showProductName ?? this.showProductName,
      showBarcode: showBarcode ?? this.showBarcode,
      showBarcodeDigits: showBarcodeDigits ?? this.showBarcodeDigits,
      showPrice: showPrice ?? this.showPrice,
      showCurrency: showCurrency ?? this.showCurrency,
      showWholesale: showWholesale ?? this.showWholesale,
      boldPrice: boldPrice ?? this.boldPrice,
      priceCentered: priceCentered ?? this.priceCentered,
      shopFontPt: shopFontPt ?? this.shopFontPt,
      nameFontPt: nameFontPt ?? this.nameFontPt,
      priceFontPt: priceFontPt ?? this.priceFontPt,
      digitsFontPt: digitsFontPt ?? this.digitsFontPt,
      logoHeightMm: logoHeightMm ?? this.logoHeightMm,
      marginMm: marginMm ?? this.marginMm,
      shopName: shopName ?? this.shopName,
      currencySuffix: currencySuffix ?? this.currencySuffix,
      logoPath: logoPath ?? this.logoPath,
      fieldOrder: fieldOrder ?? List<String>.from(this.fieldOrder),
    );
  }

  Map<String, dynamic> toJson() => {
        'widthMm': widthMm,
        'heightMm': heightMm,
        'sheetMode': sheetMode,
        'columns': columns,
        'gapMm': gapMm,
        'pageMarginMm': pageMarginMm,
        'cropMarks': cropMarks,
        'dpi': dpi,
        'showLogo': showLogo,
        'showShopName': showShopName,
        'showProductName': showProductName,
        'showBarcode': showBarcode,
        'showBarcodeDigits': showBarcodeDigits,
        'showPrice': showPrice,
        'showCurrency': showCurrency,
        'showWholesale': showWholesale,
        'boldPrice': boldPrice,
        'priceCentered': priceCentered,
        'shopFontPt': shopFontPt,
        'nameFontPt': nameFontPt,
        'priceFontPt': priceFontPt,
        'digitsFontPt': digitsFontPt,
        'logoHeightMm': logoHeightMm,
        'marginMm': marginMm,
        'shopName': shopName,
        'currencySuffix': currencySuffix,
        'logoPath': logoPath,
        'fieldOrder': fieldOrder,
      };

  factory PriceLabelLayout.fromJson(Map<String, dynamic> j) => PriceLabelLayout(
        widthMm: (j['widthMm'] as num?)?.toDouble() ?? 39,
        heightMm: (j['heightMm'] as num?)?.toDouble() ?? 24,
        sheetMode: j['sheetMode'] as bool? ?? false,
        columns: (j['columns'] as num?)?.toInt() ?? 3,
        gapMm: (j['gapMm'] as num?)?.toDouble() ?? 2,
        pageMarginMm: (j['pageMarginMm'] as num?)?.toDouble() ?? 8,
        cropMarks: j['cropMarks'] as bool? ?? false,
        dpi: (j['dpi'] as num?)?.toInt() ?? 203,
        showLogo: j['showLogo'] as bool? ?? false,
        showShopName: j['showShopName'] as bool? ?? false,
        showProductName: j['showProductName'] as bool? ?? true,
        showBarcode: j['showBarcode'] as bool? ?? true,
        showBarcodeDigits: j['showBarcodeDigits'] as bool? ?? false,
        showPrice: j['showPrice'] as bool? ?? true,
        showCurrency: j['showCurrency'] as bool? ?? true,
        showWholesale: j['showWholesale'] as bool? ?? false,
        boldPrice: j['boldPrice'] as bool? ?? true,
        priceCentered: j['priceCentered'] as bool? ?? true,
        shopFontPt: (j['shopFontPt'] as num?)?.toDouble() ?? 7,
        nameFontPt: (j['nameFontPt'] as num?)?.toDouble() ?? 8,
        priceFontPt: (j['priceFontPt'] as num?)?.toDouble() ?? 14,
        digitsFontPt: (j['digitsFontPt'] as num?)?.toDouble() ?? 7,
        logoHeightMm: (j['logoHeightMm'] as num?)?.toDouble() ?? 6,
        marginMm: (j['marginMm'] as num?)?.toDouble() ?? 1.5,
        shopName: j['shopName'] as String? ?? '',
        currencySuffix: j['currencySuffix'] as String? ?? 'IQD',
        logoPath: j['logoPath'] as String? ?? '',
        fieldOrder: (j['fieldOrder'] as List?)?.map((e) => e.toString()).toList(),
      );

  String encode() => jsonEncode(toJson());
  static PriceLabelLayout decode(String raw) =>
      PriceLabelLayout.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}

class PriceLabelItem {
  final String productId;
  final String name;
  final String barcode;
  double price;
  /// Unit wholesale price (editable). Pack line prints [wholesalePrice] × [packPcs].
  double? wholesalePrice;
  /// Pieces per pack on the wholesale line (default 12; editable).
  int packPcs;
  int copies;

  PriceLabelItem({
    required this.productId,
    required this.name,
    required this.barcode,
    required this.price,
    this.wholesalePrice,
    this.packPcs = 12,
    this.copies = 1,
  });

  /// Printed pack total = unit wholesale × pack pcs.
  double? get wholesalePackTotal {
    if (wholesalePrice == null) return null;
    final pcs = packPcs < 1 ? 1 : packPcs;
    return wholesalePrice! * pcs;
  }
}
