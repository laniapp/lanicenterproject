import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:kurdish_pdf/pdf.dart';
import 'package:kurdish_pdf/widgets.dart' as pw;
import 'package:shared_preferences/shared_preferences.dart';

class KurdishPrintingHelper {
  static pw.Font? _kurdishFont;
  static pw.Font? _kurdishFontBold;
  static pw.Font? _latinFont;
  static pw.Font? _latinFontBold;
  static String? _loadedReportFont;
  static final Map<String, pw.Font> _labelFonts = {};
  static final Map<String, pw.Font> _labelBoldFonts = {};

  static const defaultReportFont = 'notoSansArabicUi';

  /// Report faces that keep shaped Kurdish letters in kurdish_pdf.
  static const reportFonts = <String, String>{
    'notoSansArabicUi': 'Noto Sans Arabic UI',
    'notoSansArabic': 'Noto Sans Arabic',
    'amiri': 'Amiri',
    'scheherazade': 'Scheherazade',
  };

  /// Flutter families registered from the same TTF files the PDF embeds.
  static const previewFamilies = <String, String>{
    'notoSansArabicUi': 'LaniSansUiKurdishPdf',
    'notoSansArabic': 'LaniSansKurdishPdf',
    'amiri': 'LaniAmiriKurdishPdf',
    'scheherazade': 'LaniScheherKurdishPdf',
  };

  static String resolveFontKey(String? key) {
    if (key != null && reportFonts.containsKey(key)) return key;
    return defaultReportFont;
  }

  static String previewFamily(String? key) =>
      previewFamilies[resolveFontKey(key)] ?? previewFamilies[defaultReportFont]!;

  static const _faces = <String, List<String>>{
    'notoSansArabic': <String>[
      'packages/lani_pos/assets/fonts/LaniSansKurdishPdf/LaniSansKurdishPdf-Regular.ttf',
      'assets/fonts/LaniSansKurdishPdf/LaniSansKurdishPdf-Regular.ttf',
    ],
    'notoSansArabicUi': <String>[
      'packages/lani_pos/assets/fonts/LaniPdf/LaniSansUiKurdishPdf-Regular.ttf',
      'assets/fonts/LaniPdf/LaniSansUiKurdishPdf-Regular.ttf',
    ],
    'amiri': <String>[
      'packages/lani_pos/assets/fonts/LaniPdf/LaniAmiriKurdishPdf-Regular.ttf',
      'assets/fonts/LaniPdf/LaniAmiriKurdishPdf-Regular.ttf',
    ],
    'scheherazade': <String>[
      'packages/lani_pos/assets/fonts/LaniPdf/LaniScheherKurdishPdf-Regular.ttf',
      'assets/fonts/LaniPdf/LaniScheherKurdishPdf-Regular.ttf',
    ],
  };

  static const _boldFaces = <String, List<String>>{
    'notoSansArabic': <String>[
      'packages/lani_pos/assets/fonts/LaniSansKurdishPdf/LaniSansKurdishPdf-Bold.ttf',
      'assets/fonts/LaniSansKurdishPdf/LaniSansKurdishPdf-Bold.ttf',
    ],
    'notoSansArabicUi': <String>[
      'packages/lani_pos/assets/fonts/LaniPdf/LaniSansUiKurdishPdf-Bold.ttf',
      'assets/fonts/LaniPdf/LaniSansUiKurdishPdf-Bold.ttf',
    ],
    'amiri': <String>[
      'packages/lani_pos/assets/fonts/LaniPdf/LaniAmiriKurdishPdf-Bold.ttf',
      'assets/fonts/LaniPdf/LaniAmiriKurdishPdf-Bold.ttf',
    ],
    'scheherazade': <String>[
      'packages/lani_pos/assets/fonts/LaniPdf/LaniScheherKurdishPdf-Bold.ttf',
      'assets/fonts/LaniPdf/LaniScheherKurdishPdf-Bold.ttf',
    ],
  };

  static const _latinCandidates = <String>[
    'packages/lani_pos/assets/fonts/NotoKufiArabic/NotoKufiArabic-Regular.ttf',
    'assets/fonts/NotoKufiArabic/NotoKufiArabic-Regular.ttf',
  ];

  static const _latinBoldCandidates = <String>[
    'packages/lani_pos/assets/fonts/NotoKufiArabic/NotoKufiArabic-Bold.ttf',
    'assets/fonts/NotoKufiArabic/NotoKufiArabic-Bold.ttf',
  ];

  static Future<ByteData?> _loadFirst(List<String> paths) async {
    for (final path in paths) {
      try {
        return await rootBundle.load(path);
      } catch (_) {
        // Try the next packaged path. App and package layouts differ.
      }
    }
    return null;
  }

  static Future<String> _selectedReportFont() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('reportFont');
    if (saved != null && reportFonts.containsKey(saved)) return saved;
    return defaultReportFont;
  }

  /// Drop the cached PDF faces so the next print loads the settings choice.
  static void reset() {
    _kurdishFont = null;
    _kurdishFontBold = null;
    _latinFont = null;
    _latinFontBold = null;
    _loadedReportFont = null;
    _labelFonts.clear();
    _labelBoldFonts.clear();
  }

  /// Load one label/report face without changing the Settings report font cache.
  static Future<void> ensureLabelFont(String? key) async {
    final selected = resolveFontKey(key);
    if (_labelFonts[selected] != null) return;
    final fontData = await _loadFirst(_faces[selected] ?? _faces[defaultReportFont]!);
    if (fontData == null) {
      debugPrint('Error loading label PDF font: no packaged font found');
      return;
    }
    _labelFonts[selected] = pw.Font.ttf(fontData);
    final boldData = await _loadFirst(_boldFaces[selected] ?? _boldFaces[defaultReportFont]!);
    _labelBoldFonts[selected] =
        boldData == null ? _labelFonts[selected]! : pw.Font.ttf(boldData);
  }

  static pw.Font? labelFont(String? key, {bool bold = false}) {
    final selected = resolveFontKey(key);
    if (bold) return _labelBoldFonts[selected] ?? _labelFonts[selected];
    return _labelFonts[selected];
  }

  /// Load the report font chosen in settings.
  static Future<void> initialize() async {
    final selected = await _selectedReportFont();
    if (_kurdishFont != null && _loadedReportFont == selected) return;
    reset();
    try {
      final fontData = await _loadFirst(_faces[selected] ?? _faces[defaultReportFont]!);
      if (fontData == null) {
        debugPrint('Error loading Kurdish PDF font: no packaged font found');
        return;
      }
      _kurdishFont = pw.Font.ttf(fontData);
      final boldData = await _loadFirst(_boldFaces[selected] ?? _boldFaces[defaultReportFont]!);
      _kurdishFontBold = boldData == null ? _kurdishFont : pw.Font.ttf(boldData);
      final latinData = await _loadFirst(_latinCandidates);
      if (latinData != null) {
        _latinFont = pw.Font.ttf(latinData);
      }
      final latinBoldData = await _loadFirst(_latinBoldCandidates);
      _latinFontBold = latinBoldData == null ? _latinFont : pw.Font.ttf(latinBoldData);
      _loadedReportFont = selected;
    } catch (e) {
      debugPrint('Error loading Kurdish PDF font: $e');
    }
  }

  static pw.Font? get kurdishFont => _kurdishFont;
  static pw.Font? get kurdishFontBold => _kurdishFontBold ?? _kurdishFont;

  static List<pw.Font> get fontFallback {
    final fonts = <pw.Font>[];
    if (_latinFont != null) fonts.add(_latinFont!);
    if (_latinFontBold != null && _latinFontBold != _latinFont) {
      fonts.add(_latinFontBold!);
    }
    return fonts;
  }

  static pw.ThemeData pdfTheme() {
    return pw.ThemeData.withFont(
      base: _kurdishFont,
      bold: kurdishFontBold,
      fontFallback: fontFallback,
    );
  }

  static pw.Widget kurdishText(
    String text, {
    double fontSize = 12,
    pw.FontWeight fontWeight = pw.FontWeight.normal,
    PdfColor? color,
    pw.TextAlign textAlign = pw.TextAlign.right,
  }) {
    return pw.Text(
      text,
      style: pw.TextStyle(
        font: fontWeight == pw.FontWeight.bold ? kurdishFontBold : _kurdishFont,
        fontFallback: fontFallback,
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
      ),
      textAlign: textAlign,
      textDirection: pw.TextDirection.rtl,
    );
  }

  static pw.Widget arabicText(
    String text, {
    double fontSize = 12,
    pw.FontWeight fontWeight = pw.FontWeight.normal,
    PdfColor? color,
    pw.TextAlign textAlign = pw.TextAlign.right,
  }) {
    return kurdishText(
      text,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      textAlign: textAlign,
    );
  }

  static bool isKurdishText(String text) {
    final kurdishChars = RegExp(r'[ڤگیۆێەئحھۊؤړپژٱٻټځچډکڻݬډغړ]');
    return kurdishChars.hasMatch(text);
  }

  static pw.Widget smartText(
    String text, {
    double fontSize = 12,
    pw.FontWeight fontWeight = pw.FontWeight.normal,
    PdfColor? color,
    pw.TextAlign textAlign = pw.TextAlign.right,
  }) {
    return kurdishText(
      text,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      textAlign: textAlign,
    );
  }
}
