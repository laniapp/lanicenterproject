import 'package:flutter/material.dart';
import '../helpers/price_label_pdf_helper.dart';
import '../models/price_label_layout.dart';
import 'price_label_preview.dart';

/// A4 sheet preview: repeats the queued labels the same way print will.
/// Drawn with widgets so the till stays light. No PDF raster on every change.
class PriceLabelSheetPreview extends StatelessWidget {
  final PriceLabelLayout layout;
  final List<PriceLabelItem> items;
  final String companyLogoPath;
  final double maxWidth;
  final double maxHeight;

  const PriceLabelSheetPreview({
    super.key,
    required this.layout,
    required this.items,
    this.companyLogoPath = '',
    this.maxWidth = 420,
    this.maxHeight = 560,
  });

  @override
  Widget build(BuildContext context) {
    const pageWmm = 210.0;
    const pageHmm = 297.0;
    var w = maxWidth;
    var h = w * pageHmm / pageWmm;
    if (h > maxHeight) {
      h = maxHeight;
      w = h * pageWmm / pageHmm;
    }
    final mm = w / pageWmm;
    final fit = PriceLabelPdfHelper.sheetFit(layout);
    final expanded = PriceLabelPdfHelper.expandCopies(items);
    final pageItems = expanded.take(fit.perPage).toList();
    final margin = layout.pageMarginMm * mm;
    final gap = layout.gapMm * mm;
    final labelW = layout.widthMm * mm;
    final labelH = layout.heightMm * mm;

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.black26),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: EdgeInsets.all(margin),
      child: Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final item in pageItems)
            PriceLabelPreview(
              layout: layout,
              item: item,
              maxWidth: labelW,
              maxHeight: labelH,
              showBorder: layout.cropMarks || layout.showBorder,
              companyLogoPath: companyLogoPath,
            ),
        ],
      ),
    ),
    );
  }
}
