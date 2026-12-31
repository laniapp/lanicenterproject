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
  bool showCategory;
  bool showSize;
  bool showBarcode;
  bool showBarcodeDigits;
  bool showPrice;
  bool showCurrency;
  bool showWholesale;
  bool showWholesaler;
  bool showStock;
  bool boldPrice;
  bool boldShop;
  bool boldName;
  bool priceCentered;
  bool showBorder;
  bool useQr;
  bool kurdishDigits;

  double shopFontPt;
  double nameFontPt;
  double priceFontPt;
  double digitsFontPt;
  /// Report/print face key from [KurdishPrintingHelper.reportFonts].
  String labelFont;
  /// Logo height on the label (mm).
  double logoHeightMm;
  /// Free logo placement from the inner left/top edge (mm).
  bool logoFreeMove;
  double logoXMm;
  double logoYMm;

  double marginMm;
  String shopName;
  String currencySuffix;
  /// Custom logo file path. Empty = fall back to company logo from Settings.
  String logoPath;

  /// Field order: logo, shop, name, category, size, barcode, price, wholesale, wholesaler, stock
  List<String> fieldOrder;

  static const defaultFieldOrder = <String>[
    'logo',
    'shop',
    'name',
    'category',
    'size',
    'barcode',
    'price',
    'wholesale',
    'wholesaler',
    'stock',
  ];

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
    this.showCategory = false,
    this.showSize = false,
    this.showBarcode = true,
    this.showBarcodeDigits = false,
    this.showPrice = true,
    this.showCurrency = true,
    this.showWholesale = false,
    this.showWholesaler = false,
    this.showStock = false,
    this.boldPrice = true,
    this.boldShop = true,
    this.boldName = false,
    this.priceCentered = true,
    this.showBorder = false,
    this.useQr = false,
    this.kurdishDigits = false,
    this.shopFontPt = 7,
    this.nameFontPt = 8,
    this.priceFontPt = 14,
    this.digitsFontPt = 7,
    this.labelFont = 'notoSansArabicUi',
    this.logoHeightMm = 6,
    this.logoFreeMove = false,
    this.logoXMm = 0,
    this.logoYMm = 0,
    this.marginMm = 1.5,
    this.shopName = '',
    this.currencySuffix = 'IQD',
    this.logoPath = '',
    List<String>? fieldOrder,
  }) : fieldOrder = fieldOrder ?? List<String>.from(defaultFieldOrder);

  /// Prefer custom label logo; otherwise [companyLogoPath] (Settings).
  String resolvedLogoPath(String companyLogoPath) {
    if (logoPath.trim().isNotEmpty) return logoPath.trim();
    return companyLogoPath.trim();
  }

  double get logoWidthMm => logoHeightMm * 2.2;

  /// PDF drops a line that is taller than the label. Keep preview and print on the same size.
  double fitFontPt(double requestedPt) {
    final innerMm = (heightMm - marginMm * 2).clamp(5.0, 200.0);
    final maxPt = innerMm * 1.25;
    if (requestedPt <= maxPt) return requestedPt;
    return maxPt;
  }

  double clampedLogoXMm() {
    final maxX = (widthMm - marginMm * 2 - logoWidthMm).clamp(0.0, widthMm);
    return logoXMm.clamp(0.0, maxX);
  }

  double clampedLogoYMm() {
    final maxY = (heightMm - marginMm * 2 - logoHeightMm).clamp(0.0, heightMm);
    return logoYMm.clamp(0.0, maxY);
  }

  /// Saved templates may miss newly added field keys.
  List<String> resolvedFieldOrder() {
    final order = <String>[];
    for (final key in fieldOrder) {
      if (!order.contains(key)) order.add(key);
    }
    for (final key in defaultFieldOrder) {
      if (!order.contains(key)) order.add(key);
    }
    return order;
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
    bool? showCategory,
    bool? showSize,
    bool? showBarcode,
    bool? showBarcodeDigits,
    bool? showPrice,
    bool? showCurrency,
    bool? showWholesale,
    bool? showWholesaler,
    bool? showStock,
    bool? boldPrice,
    bool? boldShop,
    bool? boldName,
    bool? priceCentered,
    bool? showBorder,
    bool? useQr,
    bool? kurdishDigits,
    double? shopFontPt,
    double? nameFontPt,
    double? priceFontPt,
    double? digitsFontPt,
    String? labelFont,
    double? logoHeightMm,
    bool? logoFreeMove,
    double? logoXMm,
    double? logoYMm,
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
      showCategory: showCategory ?? this.showCategory,
      showSize: showSize ?? this.showSize,
      showBarcode: showBarcode ?? this.showBarcode,
      showBarcodeDigits: showBarcodeDigits ?? this.showBarcodeDigits,
      showPrice: showPrice ?? this.showPrice,
      showCurrency: showCurrency ?? this.showCurrency,
      showWholesale: showWholesale ?? this.showWholesale,
      showWholesaler: showWholesaler ?? this.showWholesaler,
      showStock: showStock ?? this.showStock,
      boldPrice: boldPrice ?? this.boldPrice,
      boldShop: boldShop ?? this.boldShop,
      boldName: boldName ?? this.boldName,
      priceCentered: priceCentered ?? this.priceCentered,
      showBorder: showBorder ?? this.showBorder,
      useQr: useQr ?? this.useQr,
      kurdishDigits: kurdishDigits ?? this.kurdishDigits,
      shopFontPt: shopFontPt ?? this.shopFontPt,
      nameFontPt: nameFontPt ?? this.nameFontPt,
      priceFontPt: priceFontPt ?? this.priceFontPt,
      digitsFontPt: digitsFontPt ?? this.digitsFontPt,
      labelFont: labelFont ?? this.labelFont,
      logoHeightMm: logoHeightMm ?? this.logoHeightMm,
      logoFreeMove: logoFreeMove ?? this.logoFreeMove,
      logoXMm: logoXMm ?? this.logoXMm,
      logoYMm: logoYMm ?? this.logoYMm,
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
        'showCategory': showCategory,
        'showSize': showSize,
        'showBarcode': showBarcode,
        'showBarcodeDigits': showBarcodeDigits,
        'showPrice': showPrice,
        'showCurrency': showCurrency,
        'showWholesale': showWholesale,
        'showWholesaler': showWholesaler,
        'showStock': showStock,
        'boldPrice': boldPrice,
        'boldShop': boldShop,
        'boldName': boldName,
        'priceCentered': priceCentered,
        'showBorder': showBorder,
        'useQr': useQr,
        'kurdishDigits': kurdishDigits,
        'shopFontPt': shopFontPt,
        'nameFontPt': nameFontPt,
        'priceFontPt': priceFontPt,
        'digitsFontPt': digitsFontPt,
        'labelFont': labelFont,
        'logoHeightMm': logoHeightMm,
        'logoFreeMove': logoFreeMove,
        'logoXMm': logoXMm,
        'logoYMm': logoYMm,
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
        showCategory: j['showCategory'] as bool? ?? false,
        showSize: j['showSize'] as bool? ?? false,
        showBarcode: j['showBarcode'] as bool? ?? true,
        showBarcodeDigits: j['showBarcodeDigits'] as bool? ?? false,
        showPrice: j['showPrice'] as bool? ?? true,
        showCurrency: j['showCurrency'] as bool? ?? true,
        showWholesale: j['showWholesale'] as bool? ?? false,
        showWholesaler: j['showWholesaler'] as bool? ?? false,
        showStock: j['showStock'] as bool? ?? false,
        boldPrice: j['boldPrice'] as bool? ?? true,
        boldShop: j['boldShop'] as bool? ?? true,
        boldName: j['boldName'] as bool? ?? false,
        priceCentered: j['priceCentered'] as bool? ?? true,
        showBorder: j['showBorder'] as bool? ?? false,
        useQr: j['useQr'] as bool? ?? false,
        kurdishDigits: j['kurdishDigits'] as bool? ?? false,
        shopFontPt: (j['shopFontPt'] as num?)?.toDouble() ?? 7,
        nameFontPt: (j['nameFontPt'] as num?)?.toDouble() ?? 8,
        priceFontPt: (j['priceFontPt'] as num?)?.toDouble() ?? 14,
        digitsFontPt: (j['digitsFontPt'] as num?)?.toDouble() ?? 7,
        labelFont: j['labelFont'] as String? ?? 'notoSansArabicUi',
        logoHeightMm: (j['logoHeightMm'] as num?)?.toDouble() ?? 6,
        logoFreeMove: j['logoFreeMove'] as bool? ?? false,
        logoXMm: (j['logoXMm'] as num?)?.toDouble() ?? 0,
        logoYMm: (j['logoYMm'] as num?)?.toDouble() ?? 0,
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
  final String category;
  final String size;
  final int stock;
  double price;
  /// Unit wholesale price (editable). Pack line prints [wholesalePrice] × [packPcs].
  double? wholesalePrice;
  double? wholesalerPrice;
  /// Pieces per pack on the wholesale line (default 12; editable).
  int packPcs;
  int copies;

  PriceLabelItem({
    required this.productId,
    required this.name,
    required this.barcode,
    this.category = '',
    this.size = '',
    this.stock = 0,
    required this.price,
    this.wholesalePrice,
    this.wholesalerPrice,
    this.packPcs = 12,
    this.copies = 1,
  });

  /// Printed pack total = unit wholesale × pack pcs.
  double? get wholesalePackTotal {
    if (wholesalePrice == null) return null;
    final pcs = packPcs < 1 ? 1 : packPcs;
    return wholesalePrice! * pcs;
  }

  PriceLabelItem copyWith({
    double? price,
    double? wholesalePrice,
    double? wholesalerPrice,
    int? packPcs,
    int? copies,
  }) {
    return PriceLabelItem(
      productId: productId,
      name: name,
      barcode: barcode,
      category: category,
      size: size,
      stock: stock,
      price: price ?? this.price,
      wholesalePrice: wholesalePrice ?? this.wholesalePrice,
      wholesalerPrice: wholesalerPrice ?? this.wholesalerPrice,
      packPcs: packPcs ?? this.packPcs,
      copies: copies ?? this.copies,
    );
  }
}
