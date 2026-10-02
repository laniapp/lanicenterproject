import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:kurdish_pdf/pdf.dart';
import 'package:kurdish_pdf/widgets.dart' as pw;

class KurdishPrintingHelper {
  // Helper class for Kurdish/Arabic text rendering in PDFs using hamreen_printing
  // This provides proper right-to-left (RTL) text support for Kurdish and Arabic
  
  static pw.Font? _kurdishFont;
  
  // Initialize fonts for Kurdish and Arabic text
  static Future<void> initialize() async {
    try {
      // Load Rudaw font for Kurdish text as requested
      final fontData = await rootBundle.load('assets/fonts/Rudaw-Regular.ttf');
      _kurdishFont = pw.Font.ttf(fontData);
    } catch (e) {
      debugPrint('Error loading Rudaw font: $e');
    }
  }
  
  // Get the Kurdish font
  static pw.Font? get kurdishFont => _kurdishFont;
  
  // Create a text widget with proper RTL support for Kurdish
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
        font: _kurdishFont,
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
      ),
      textAlign: textAlign,
      textDirection: pw.TextDirection.rtl,
    );
  }
  
  // Create a text widget with proper RTL support for Arabic
  static pw.Widget arabicText(
    String text, {
    double fontSize = 12,
    pw.FontWeight fontWeight = pw.FontWeight.normal,
    PdfColor? color,
    pw.TextAlign textAlign = pw.TextAlign.right,
  }) {
    return pw.Text(
      text,
      style: pw.TextStyle(
        font: _kurdishFont,
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
      ),
      textAlign: textAlign,
      textDirection: pw.TextDirection.rtl,
    );
  }
  
  // Detect if text is Kurdish (contains Kurdish-specific characters)
  static bool isKurdishText(String text) {
    // Kurdish-specific characters that are not in Arabic
    final kurdishChars = RegExp(r'[ڤگیۆێەئحھۊؤړپژٱٻټځچډکڻݬډغړ]');
    return kurdishChars.hasMatch(text);
  }
  
  // Create appropriate text widget based on language detection
  static pw.Widget smartText(
    String text, {
    double fontSize = 12,
    pw.FontWeight fontWeight = pw.FontWeight.normal,
    PdfColor? color,
    pw.TextAlign textAlign = pw.TextAlign.right,
  }) {
    // Use Rudaw-Regular.ttf font for both Kurdish and Arabic reports
    return pw.Text(
      text,
      style: pw.TextStyle(
        font: _kurdishFont,
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
      ),
      textAlign: textAlign,
      textDirection: pw.TextDirection.rtl,
    );
  }
}
