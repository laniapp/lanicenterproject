import 'dart:io';
import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';
import '../helpers/kurdish_printing_helper.dart';
import '../helpers/price_label_digits.dart';
import '../models/price_label_layout.dart';

/// Live WYSIWYG preview of one price label (mm-accurate aspect ratio).
class PriceLabelPreview extends StatelessWidget {
  final PriceLabelLayout layout;
  final PriceLabelItem item;
  final double maxWidth;
  final double maxHeight;
  final bool showBorder;
  /// Company logo from Settings (used when layout.logoPath is empty).
  final String companyLogoPath;

  const PriceLabelPreview({
    super.key,
    required this.layout,
    required this.item,
    this.maxWidth = 280,
    this.maxHeight = 200,
    this.showBorder = true,
    this.companyLogoPath = '',
  });

  /// PDF points to preview pixels. 1 pt = 25.4/72 mm.
  static double previewFontPx(double pt, double pxPerMm) => pt * pxPerMm * 25.4 / 72.0;

  String _formatPrice(double price) {
    return PriceLabelDigits.formatPrice(
      price,
      kurdishDigits: layout.kurdishDigits,
      showCurrency: layout.showCurrency,
      currencySuffix: layout.currencySuffix,
    );
  }

  TextStyle _style(double pt, double pxPerMm, {required bool bold}) {
    return TextStyle(
      fontFamily: KurdishPrintingHelper.previewFamily(layout.labelFont),
      package: 'lani_pos',
      fontSize: previewFontPx(pt, pxPerMm),
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
      height: 1.0,
      color: Colors.black,
    );
  }

  static final Map<String, ImageProvider> _logoCache = {};

  static ImageProvider? _logoProvider(String path) {
    final cached = _logoCache[path];
    if (cached != null) return cached;
    ImageProvider? provider;
    if (path.startsWith('assets/')) {
      provider = AssetImage(path, package: 'lani_pos');
    } else if (File(path).existsSync()) {
      provider = FileImage(File(path));
    }
    if (provider != null) _logoCache[path] = provider;
    return provider;
  }

  Widget? _logoWidget(double mm, double maxW) {
    if (!layout.showLogo) return null;
    final path = layout.resolvedLogoPath(companyLogoPath);
    if (path.isEmpty) return null;
    final h = layout.logoHeightMm * mm;
    final w = (h * 2.2).clamp(h, maxW);
    final provider = _logoProvider(path);
    if (provider == null) return null;
    return Padding(
      padding: EdgeInsets.only(bottom: 2 * mm / 3),
      child: Center(
        child: Image(
          image: provider,
          height: h,
          width: w,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final aspect = layout.widthMm / layout.heightMm;
    var w = maxWidth;
    var h = w / aspect;
    if (h > maxHeight) {
      h = maxHeight;
      w = h * aspect;
    }
    final mm = w / layout.widthMm;
    final pad = layout.marginMm * mm;

    final children = <Widget>[];
    for (final key in layout.resolvedFieldOrder()) {
      switch (key) {
        case 'logo':
          if (layout.logoFreeMove) break;
          final logo = _logoWidget(mm, w - pad * 2);
          if (logo != null) children.add(logo);
          break;
        case 'shop':
          if (layout.showShopName && layout.shopName.trim().isNotEmpty) {
            children.add(Text(
              layout.shopName,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _style(layout.fitFontPt(layout.shopFontPt), mm, bold: layout.boldShop),
            ));
          }
          break;
        case 'name':
          if (layout.showProductName) {
            children.add(Text(
              item.name,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: _style(layout.fitFontPt(layout.nameFontPt), mm, bold: layout.boldName),
            ));
          }
          break;
        case 'category':
          if (layout.showCategory && item.category.trim().isNotEmpty) {
            children.add(Text(
              item.category,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _style(layout.fitFontPt(layout.digitsFontPt), mm, bold: false),
            ));
          }
          break;
        case 'size':
          if (layout.showSize && item.size.trim().isNotEmpty) {
            children.add(Text(
              item.size,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _style(layout.fitFontPt(layout.digitsFontPt), mm, bold: false),
            ));
          }
          break;
        case 'barcode':
          if (layout.showBarcode && item.barcode.trim().isNotEmpty) {
            final codeH = layout.useQr
                ? (layout.heightMm * 0.34) * mm
                : (layout.heightMm * 0.28) * mm;
            children.add(Padding(
              padding: EdgeInsets.symmetric(vertical: 2 * mm / 3),
              child: BarcodeWidget(
                barcode: layout.useQr ? Barcode.qrCode() : Barcode.code128(),
                data: item.barcode,
                width: layout.useQr ? codeH : w - pad * 2,
                height: codeH,
                drawText: false,
              ),
            ));
            if (layout.showBarcodeDigits) {
              children.add(Text(
                item.barcode,
                textAlign: TextAlign.center,
                style: _style(layout.fitFontPt(layout.digitsFontPt), mm, bold: false),
              ));
            }
          }
          break;
        case 'price':
          if (layout.showPrice) {
            children.add(Text(
              _formatPrice(item.price),
              textDirection: TextDirection.rtl,
              textAlign: layout.priceCentered ? TextAlign.center : TextAlign.right,
              maxLines: 1,
              style: _style(layout.fitFontPt(layout.priceFontPt), mm, bold: layout.boldPrice),
            ));
          }
          break;
        case 'wholesale':
          if (layout.showWholesale && item.wholesalePackTotal != null) {
            final pcs = item.packPcs < 1 ? 1 : item.packPcs;
            children.add(Text(
              '×$pcs: ${_formatPrice(item.wholesalePackTotal!)}',
              textAlign: TextAlign.center,
              maxLines: 1,
              style: _style(layout.fitFontPt(layout.digitsFontPt), mm, bold: false),
            ));
          }
          break;
        case 'wholesaler':
          if (layout.showWholesaler && (item.wholesalerPrice ?? 0) > 0) {
            children.add(Text(
              _formatPrice(item.wholesalerPrice!),
              textAlign: TextAlign.center,
              maxLines: 1,
              style: _style(layout.fitFontPt(layout.digitsFontPt), mm, bold: false),
            ));
          }
          break;
        case 'stock':
          if (layout.showStock) {
            children.add(Text(
              '${item.stock}',
              textAlign: TextAlign.center,
              maxLines: 1,
              style: _style(layout.fitFontPt(layout.digitsFontPt), mm, bold: false),
            ));
          }
          break;
      }
    }

    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: Colors.white,
            border: (showBorder || layout.showBorder) ? Border.all(color: Colors.black26) : null,
            boxShadow: showBorder
                ? [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 8, offset: const Offset(0, 2))]
                : null,
          ),
          padding: EdgeInsets.all(pad),
          clipBehavior: Clip.hardEdge,
          child: Stack(
            children: [
              Center(
                child: SizedBox(
                  width: w - pad * 2,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
              if (layout.showLogo && layout.logoFreeMove)
                Positioned(
                  left: layout.clampedLogoXMm() * mm,
                  top: layout.clampedLogoYMm() * mm,
                  child: _logoWidget(mm, w - pad * 2) ?? const SizedBox.shrink(),
                ),
            ],
          ),
        ),
    );
  }
}
