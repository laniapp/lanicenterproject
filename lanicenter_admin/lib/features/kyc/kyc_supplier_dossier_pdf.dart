import 'package:flutter/material.dart' show Color, FontWeight;
import 'package:flutter/services.dart' show rootBundle, Uint8List;
import 'package:intl/intl.dart';
import 'package:lanicenter_admin/features/kyc/pdf_shaped_text.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Bank-style A4 supplier KYC dossier for platform operators.
class KycSupplierDossierPdf {
  KycSupplierDossierPdf._();

  static const _navy = PdfColor.fromInt(0xFF0B1F3A);
  static const _rose = PdfColor.fromInt(0xFFE11D48);
  static const _slate = PdfColor.fromInt(0xFF334155);
  static const _muted = PdfColor.fromInt(0xFF64748B);
  static const _line = PdfColor.fromInt(0xFFCBD5E1);
  static const _panel = PdfColor.fromInt(0xFFF8FAFC);
  static const _stampOk = PdfColor.fromInt(0xFF0F766E);
  static const _stampWarn = PdfColor.fromInt(0xFFB45309);
  static const _stampDanger = PdfColor.fromInt(0xFFB91C1C);

  static Future<Uint8List> build(
    Map<String, dynamic> payload, {
    Future<Uint8List?> Function(String docId)? fetchDocumentBytes,
  }) async {
    final fonts = await _loadFonts();
    final logo = await _loadLogo();
    final seller = Map<String, dynamic>.from(payload['seller'] as Map? ?? {});
    final profile = Map<String, dynamic>.from(payload['profile'] as Map? ?? {});
    final docs = (payload['documents'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final legal = (payload['legalAcceptances'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final docImages = <String, pw.ImageProvider?>{};
    for (final d in docs) {
      final kind = '${d['kind'] ?? ''}';
      final docId = '${d['id'] ?? ''}'.trim();
      if (kind.isEmpty || docId.isEmpty || fetchDocumentBytes == null) continue;
      final bytes = await fetchDocumentBytes(docId);
      if (bytes == null || bytes.isEmpty) continue;
      docImages[kind] = pw.MemoryImage(bytes);
    }

    final now = DateTime.now().toUtc();
    final printedAt = DateFormat('yyyy-MM-dd HH:mm').format(now.toLocal());
    final sellerId = '${seller['id'] ?? ''}';
    final shortId = sellerId.length >= 8
        ? sellerId.substring(0, 8).toUpperCase()
        : sellerId.toUpperCase();
    final ref =
        'LC-KYC-$shortId-${DateFormat('yyyyMMdd').format(now.toLocal())}';
    final status = '${seller['verificationStatus'] ?? '—'}';
    final legalName = '${profile['legalFullName'] ?? seller['name'] ?? '—'}';
    final storeName = '${seller['name'] ?? '—'}';

    final doc = pw.Document(
      title: 'Lani Center — Supplier KYC Dossier',
      author: 'Lani Center Platform',
      subject: 'KYC verification pack for $legalName',
      keywords: 'KYC, supplier, Lani Center, $ref',
    );

    final t = fonts.regular;
    final tb = fonts.bold;
    final ar = fonts.arabic;
    final arb = fonts.arabicBold;

    const slateUi = Color(0xFF334155);
    const mutedUi = Color(0xFF64748B);
    const navyUi = Color(0xFF0B1F3A);
    const dangerUi = Color(0xFFB91C1C);

    // Skia-shape every ckb/ar string — pdf package cannot join Arabic glyphs.
    final rtlWarm = <String>[
      'پەڕەی پشتڕاستکردنەوەی فرۆشیار',
      '١. ناسنامە',
      '٢. ناونیشان و دووکان',
      '٣. بەڵگەنامەکان',
      '٤. وێنەی بەڵگەنامەکان',
      '٥. ڕەزامەندی یاسایی',
      'ناوی یاسایی',
      'ناوی فرۆشگا',
      'جۆری هەژمار',
      'ژمارەی ناسنامە',
      'بەرواری لەدایکبوون',
      'ژمارەی مۆبایل',
      'جزدان',
      'پارێزگا',
      'شار',
      'ناوچە',
      'ناونیشان',
      'ناوی بازرگانی',
      'ناونیشانی دووکان',
      'کۆئۆردینات',
      'پشتڕاستکردنەوە',
      legalName,
      storeName,
      '${profile['governorate'] ?? ''}',
      '${profile['city'] ?? ''}',
      '${profile['district'] ?? ''}',
      '${profile['addressDetail'] ?? ''}',
      '${profile['tradeName'] ?? ''}',
      '${profile['storeAddress'] ?? ''}',
      '${seller['rejectionReason'] ?? ''}',
    ];
    await PdfShapedText.warm(rtlWarm, fontSize: 10, color: slateUi);
    await PdfShapedText.warm(rtlWarm, fontSize: 7.5, color: mutedUi);
    await PdfShapedText.warm(rtlWarm, fontSize: 9, color: mutedUi);
    await PdfShapedText.warm(
      [legalName, '${seller['rejectionReason'] ?? ''}'],
      fontSize: 16,
      weight: FontWeight.w700,
      color: navyUi,
    );
    await PdfShapedText.warm(
      ['${seller['rejectionReason'] ?? ''}'],
      fontSize: 9,
      color: dangerUi,
    );
    await PdfShapedText.warm(
      ['پەڕەی پشتڕاستکردنەوەی فرۆشیار'],
      fontSize: 9,
      color: mutedUi,
    );
    await PdfShapedText.warm(
      [
        '١. ناسنامە',
        '٢. ناونیشان و دووکان',
        '٣. بەڵگەنامەکان',
        '٤. وێنەی بەڵگەنامەکان',
        '٥. ڕەزامەندی یاسایی',
        'پشتڕاستکردنەوە',
      ],
      fontSize: 10,
      color: mutedUi,
    );
    await PdfShapedText.warm(
      ['پشتڕاستکردنەوە'],
      fontSize: 9,
      weight: FontWeight.w700,
      color: navyUi,
    );

    pw.Widget shaped(
      String text, {
      double fontSize = 10,
      FontWeight weight = FontWeight.w400,
      Color color = slateUi,
      double? width,
    }) {
      final trimmed = text.trim();
      if (trimmed.isEmpty) {
        return pw.Text(
          '—',
          style: pw.TextStyle(font: t, fontSize: fontSize, color: _slate),
        );
      }
      if (!PdfShapedText.needsShaping(trimmed)) {
        return pw.Text(
          trimmed,
          style: pw.TextStyle(
            font: weight == FontWeight.w700 ? tb : t,
            fontSize: fontSize,
            color: PdfColor(color.r, color.g, color.b, color.a),
          ),
        );
      }
      return PdfShapedText.widget(
        trimmed,
        fontSize: fontSize,
        weight: weight,
        color: color,
        width: width,
      );
    }

    pw.Widget sectionTitle(String en, String kuLabel) {
      return pw.Container(
        margin: const pw.EdgeInsets.only(top: 14, bottom: 8),
        padding: const pw.EdgeInsets.only(bottom: 4),
        decoration: const pw.BoxDecoration(
          border: pw.Border(
            bottom: pw.BorderSide(color: _rose, width: 1.2),
          ),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              en.toUpperCase(),
              style: pw.TextStyle(
                font: tb,
                fontSize: 10,
                letterSpacing: 1.1,
                color: _navy,
              ),
            ),
            shaped(kuLabel, fontSize: 10, color: mutedUi, width: 220),
          ],
        ),
      );
    }

    pw.Widget kv(String label, String? value, {String? kuLabel}) {
      final v = (value ?? '').trim();
      return pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 5),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 128,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    label,
                    style: pw.TextStyle(font: tb, fontSize: 8.5, color: _muted),
                  ),
                  if (kuLabel != null)
                    shaped(
                      kuLabel,
                      fontSize: 7.5,
                      color: mutedUi,
                      width: 120,
                    ),
                ],
              ),
            ),
            pw.Expanded(
              child: v.isEmpty
                  ? pw.Text(
                      '—',
                      style: pw.TextStyle(font: t, fontSize: 10, color: _slate),
                    )
                  : shaped(v, fontSize: 10, color: slateUi),
            ),
          ],
        ),
      );
    }

    pw.Widget statusChip() {
      final color = switch (status) {
        'APPROVED' => _stampOk,
        'PENDING_REVIEW' => _stampWarn,
        'REJECTED' || 'SUSPENDED' => _stampDanger,
        _ => _muted,
      };
      return pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: color, width: 1.4),
          borderRadius: pw.BorderRadius.circular(2),
        ),
        child: pw.Text(
          status,
          style: pw.TextStyle(
            font: tb,
            fontSize: 9,
            letterSpacing: 0.8,
            color: color,
          ),
        ),
      );
    }

    final identityRows = <pw.Widget>[
      kv('Legal full name', legalName, kuLabel: 'ناوی یاسایی'),
      kv('Store / seller name', storeName, kuLabel: 'ناوی فرۆشگا'),
      kv('Account type', '${profile['accountType'] ?? ''}',
          kuLabel: 'جۆری هەژمار'),
      kv('National ID', '${profile['nationalIdNumber'] ?? ''}',
          kuLabel: 'ژمارەی ناسنامە'),
      kv('Date of birth', _dateOnly(profile['dateOfBirth']),
          kuLabel: 'بەرواری لەدایکبوون'),
      kv('Verified phone', '${profile['phoneE164'] ?? seller['phone'] ?? ''}',
          kuLabel: 'ژمارەی مۆبایل'),
      kv('Wallet', _walletLine(profile), kuLabel: 'جزدان'),
    ];

    final addressRows = <pw.Widget>[
      kv('Governorate', '${profile['governorate'] ?? ''}', kuLabel: 'پارێزگا'),
      kv('City', '${profile['city'] ?? ''}', kuLabel: 'شار'),
      kv('District', '${profile['district'] ?? ''}', kuLabel: 'ناوچە'),
      kv('Address detail', '${profile['addressDetail'] ?? ''}',
          kuLabel: 'ناونیشان'),
      if ('${profile['tradeName'] ?? ''}'.trim().isNotEmpty)
        kv('Trade name', '${profile['tradeName']}', kuLabel: 'ناوی بازرگانی'),
      if ('${profile['storeAddress'] ?? ''}'.trim().isNotEmpty)
        kv('Store address', '${profile['storeAddress']}',
            kuLabel: 'ناونیشانی دووکان'),
      if (profile['storeLat'] != null)
        kv(
          'GPS',
          '${profile['storeLat']}, ${profile['storeLng']}',
          kuLabel: 'کۆئۆردینات',
        ),
    ];

    doc.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(36, 40, 36, 42),
          theme: pw.ThemeData.withFont(
            base: t,
            bold: tb,
            fontFallback: [ar, arb],
          ),
          buildBackground: (context) => pw.FullPage(
            ignoreMargins: true,
            child: pw.Stack(
              children: [
                pw.Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: pw.Container(width: 8, color: _navy),
                ),
                pw.Positioned(
                  right: 28,
                  top: 280,
                  child: pw.Transform.rotate(
                    angle: -0.55,
                    child: pw.Opacity(
                      opacity: 0.05,
                      child: pw.Text(
                        'CONFIDENTIAL',
                        style: pw.TextStyle(
                          font: tb,
                          fontSize: 48,
                          color: _navy,
                          letterSpacing: 4,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        header: (context) => pw.Column(
          children: [
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                if (logo != null) ...[
                  pw.Container(
                    width: 42,
                    height: 42,
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: _line),
                      borderRadius: pw.BorderRadius.circular(6),
                    ),
                    padding: const pw.EdgeInsets.all(4),
                    child: pw.Image(logo, fit: pw.BoxFit.contain),
                  ),
                  pw.SizedBox(width: 12),
                ],
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'LANI CENTER',
                        style: pw.TextStyle(
                          font: tb,
                          fontSize: 14,
                          color: _navy,
                          letterSpacing: 1.4,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Supplier KYC Verification Dossier',
                        style: pw.TextStyle(
                          font: t,
                          fontSize: 11,
                          color: _slate,
                        ),
                      ),
                      shaped(
                        'پەڕەی پشتڕاستکردنەوەی فرۆشیار',
                        fontSize: 9,
                        color: mutedUi,
                        width: 280,
                      ),
                    ],
                  ),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    statusChip(),
                    pw.SizedBox(height: 6),
                    pw.Text(
                      ref,
                      style: pw.TextStyle(
                        font: tb,
                        fontSize: 8,
                        color: _navy,
                      ),
                    ),
                    pw.Text(
                      'Printed $printedAt',
                      style: pw.TextStyle(
                        font: t,
                        fontSize: 7.5,
                        color: _muted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Container(height: 1.5, color: _navy),
            pw.Container(height: 2, color: _rose),
            pw.SizedBox(height: 8),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 7,
              ),
              color: _panel,
              child: pw.Text(
                'CONFIDENTIAL — For banking / compliance review only. '
                'Do not redistribute without Lani Center authorization.',
                style: pw.TextStyle(font: t, fontSize: 7.5, color: _slate),
              ),
            ),
            pw.SizedBox(height: 6),
          ],
        ),
        footer: (context) => pw.Column(
          children: [
            pw.Container(height: 1, color: _line),
            pw.SizedBox(height: 6),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Lani Center · lanicenter.com · Ref $ref',
                  style: pw.TextStyle(font: t, fontSize: 7.5, color: _muted),
                ),
                pw.Text(
                  'Page ${context.pageNumber} / ${context.pagesCount}',
                  style: pw.TextStyle(font: t, fontSize: 7.5, color: _muted),
                ),
              ],
            ),
          ],
        ),
        build: (context) => [
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: _line),
              borderRadius: pw.BorderRadius.circular(4),
              color: _panel,
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                shaped(
                  legalName,
                  fontSize: 16,
                  weight: FontWeight.w700,
                  color: navyUi,
                  width: 480,
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'Seller ID: $sellerId',
                  style: pw.TextStyle(font: t, fontSize: 8, color: _muted),
                ),
                if ('${seller['verifiedAt'] ?? ''}'.isNotEmpty)
                  pw.Text(
                    'Verified at: ${_dateOnly(seller['verifiedAt'])}',
                    style: pw.TextStyle(font: t, fontSize: 8, color: _muted),
                  ),
                if ('${seller['rejectionReason'] ?? ''}'.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 6),
                  pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Review note: ',
                        style: pw.TextStyle(
                          font: tb,
                          fontSize: 9,
                          color: _stampDanger,
                        ),
                      ),
                      pw.Expanded(
                        child: shaped(
                          '${seller['rejectionReason']}',
                          fontSize: 9,
                          color: dangerUi,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          sectionTitle('1. Identity', '١. ناسنامە'),
          ...identityRows,
          sectionTitle('2. Address & store', '٢. ناونیشان و دووکان'),
          ...addressRows,
          sectionTitle('3. Submitted documents', '٣. بەڵگەنامەکان'),
          if (docs.isEmpty)
            pw.Text(
              'No documents on file.',
              style: pw.TextStyle(font: t, fontSize: 9, color: _muted),
            )
          else
            pw.Table(
              border: pw.TableBorder.all(color: _line, width: 0.6),
              columnWidths: {
                0: const pw.FlexColumnWidth(2.4),
                1: const pw.FlexColumnWidth(1.2),
                2: const pw.FlexColumnWidth(1.4),
              },
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: _panel),
                  children: [
                    _th('Document', tb),
                    _th('Status', tb),
                    _th('Doc ID', tb),
                  ],
                ),
                for (final d in docs)
                  pw.TableRow(
                    children: [
                      _td(_docLabel('${d['kind']}'), t),
                      _td('${d['status'] ?? ''}', t),
                      _td(_shortId('${d['id']}'), t),
                    ],
                  ),
              ],
            ),
          if (docImages.values.any((e) => e != null)) ...[
            sectionTitle('4. Document images', '٤. وێنەی بەڵگەنامەکان'),
            pw.Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final entry in docImages.entries)
                  if (entry.value != null)
                    pw.Container(
                      width: 240,
                      padding: const pw.EdgeInsets.all(6),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: _line),
                        borderRadius: pw.BorderRadius.circular(3),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            _docLabel(entry.key),
                            style: pw.TextStyle(
                              font: tb,
                              fontSize: 8,
                              color: _navy,
                            ),
                          ),
                          pw.SizedBox(height: 4),
                          pw.ClipRRect(
                            horizontalRadius: 2,
                            verticalRadius: 2,
                            child: pw.Image(
                              entry.value!,
                              height: 118,
                              fit: pw.BoxFit.cover,
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ],
          if (legal.isNotEmpty) ...[
            sectionTitle('5. Legal acceptances', '٥. ڕەزامەندی یاسایی'),
            for (final row in legal.take(6))
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 4),
                child: pw.Text(
                  '${row['termsVersion']} · ${row['locale']} · '
                  '${row['acceptedAt']} · IP ${row['ipAddress'] ?? '—'}',
                  style: pw.TextStyle(font: t, fontSize: 8, color: _slate),
                ),
              ),
          ],
          pw.SizedBox(height: 18),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: _navy, width: 1),
              borderRadius: pw.BorderRadius.circular(3),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  children: [
                    pw.Text(
                      'ATTESTATION / ',
                      style: pw.TextStyle(
                        font: tb,
                        fontSize: 9,
                        color: _navy,
                        letterSpacing: 0.6,
                      ),
                    ),
                    shaped(
                      'پشتڕاستکردنەوە',
                      fontSize: 9,
                      weight: FontWeight.w700,
                      color: navyUi,
                      width: 200,
                    ),
                  ],
                ),
                pw.SizedBox(height: 6),
                pw.Text(
                  'This dossier summarizes seller KYC data held by Lani Center '
                  'at the time of printing. Document images are copies of '
                  'files submitted by the seller. Banks and partners must '
                  'perform their own independent verification before opening '
                  'accounts or extending credit.',
                  style: pw.TextStyle(
                    font: t,
                    fontSize: 8,
                    color: _slate,
                    lineSpacing: 1.3,
                  ),
                ),
                pw.SizedBox(height: 16),
                pw.Row(
                  children: [
                    pw.Expanded(child: _signLine('Platform reviewer', t, tb)),
                    pw.SizedBox(width: 24),
                    pw.Expanded(child: _signLine('Date / stamp', t, tb)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return doc.save();
  }

  static Future<void> printOrShare(
    Map<String, dynamic> payload, {
    Future<Uint8List?> Function(String docId)? fetchDocumentBytes,
  }) async {
    final bytes = await build(payload, fetchDocumentBytes: fetchDocumentBytes);
    final seller = Map<String, dynamic>.from(payload['seller'] as Map? ?? {});
    final profile = Map<String, dynamic>.from(payload['profile'] as Map? ?? {});
    final name = '${profile['legalFullName'] ?? seller['name'] ?? 'supplier'}'
        .replaceAll(RegExp(r'[^\w\-]+'), '_');
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: 'Lani_KYC_$name',
    );
  }

  static Future<void> share(
    Map<String, dynamic> payload, {
    Future<Uint8List?> Function(String docId)? fetchDocumentBytes,
  }) async {
    final bytes = await build(payload, fetchDocumentBytes: fetchDocumentBytes);
    final seller = Map<String, dynamic>.from(payload['seller'] as Map? ?? {});
    final profile = Map<String, dynamic>.from(payload['profile'] as Map? ?? {});
    final name = '${profile['legalFullName'] ?? seller['name'] ?? 'supplier'}'
        .replaceAll(RegExp(r'[^\w\-]+'), '_');
    await Printing.sharePdf(bytes: bytes, filename: 'Lani_KYC_$name.pdf');
  }

  static pw.Widget _th(String text, pw.Font font) => pw.Padding(
        padding: const pw.EdgeInsets.all(5),
        child: pw.Text(
          text,
          style: pw.TextStyle(font: font, fontSize: 8, color: _navy),
        ),
      );

  static pw.Widget _td(String text, pw.Font font) => pw.Padding(
        padding: const pw.EdgeInsets.all(5),
        child: pw.Text(
          text,
          style: pw.TextStyle(font: font, fontSize: 8, color: _slate),
        ),
      );

  static pw.Widget _signLine(String label, pw.Font t, pw.Font tb) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          width: double.infinity,
          height: 28,
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: _line)),
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          label,
          style: pw.TextStyle(font: tb, fontSize: 7.5, color: _muted),
        ),
      ],
    );
  }

  static String _docLabel(String kind) {
    return switch (kind) {
      'NATIONAL_ID_FRONT' => 'National ID — front',
      'NATIONAL_ID_BACK' => 'National ID — back',
      'RESIDENCE_CARD_FRONT' => 'Residence card — front',
      'RESIDENCE_CARD_BACK' => 'Residence card — back',
      'SELFIE_WITH_ID' => 'Selfie with ID',
      'COMPANY_INCORPORATION' => 'Company incorporation',
      'COMMERCIAL_LICENSE' => 'Commercial license',
      _ => kind,
    };
  }

  static String _walletLine(Map<String, dynamic> profile) {
    final rail = '${profile['walletRail'] ?? ''}'.trim();
    final num = '${profile['walletNumber'] ?? ''}'.trim();
    if (rail.isEmpty && num.isEmpty) return '';
    if (rail.isEmpty) return num;
    if (num.isEmpty) return rail;
    return '$rail · $num';
  }

  static String _dateOnly(dynamic raw) {
    final s = '${raw ?? ''}'.trim();
    if (s.isEmpty) return '';
    return s.split('T').first;
  }

  static String _shortId(String id) {
    if (id.length <= 10) return id;
    return '${id.substring(0, 8)}…';
  }

  static Future<_Fonts> _loadFonts() async {
    final regular =
        pw.Font.ttf(await rootBundle.load('assets/fonts/Ubuntu-R.ttf'));
    final bold =
        pw.Font.ttf(await rootBundle.load('assets/fonts/Ubuntu-B.ttf'));
    final arabic = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoNaskhArabic-Regular.ttf'),
    );
    final arabicBold = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoNaskhArabic-Bold.ttf'),
    );
    return _Fonts(
      regular: regular,
      bold: bold,
      arabic: arabic,
      arabicBold: arabicBold,
    );
  }

  static Future<pw.ImageProvider?> _loadLogo() async {
    try {
      final data = await rootBundle.load('assets/brand/logo-mark.png');
      return pw.MemoryImage(data.buffer.asUint8List());
    } catch (_) {
      return null;
    }
  }

}

class _Fonts {
  const _Fonts({
    required this.regular,
    required this.bold,
    required this.arabic,
    required this.arabicBold,
  });

  final pw.Font regular;
  final pw.Font bold;
  final pw.Font arabic;
  final pw.Font arabicBold;
}
