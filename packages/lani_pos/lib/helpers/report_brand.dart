import 'package:kurdish_pdf/pdf.dart';
import 'package:kurdish_pdf/widgets.dart' as pw;

import '../providers/settings_provider.dart';
import 'app_localizations.dart';

/// Shop name on printed reports, plus a tiny system credit.
class ReportBrand {
  static String businessName(SettingsProvider settings) {
    final name = settings.businessName.trim();
    return name.isEmpty ? 'Lani POS' : name;
  }

  static String madeBy(AppLocalizations loc) {
    final value = loc.translate('made_by_lani_pos');
    return value == 'made_by_lani_pos' ? 'Made by Lani POS' : value;
  }

  /// Very small footer credit. Keep it out of the header and table.
  static pw.Widget madeByFooter(AppLocalizations loc, pw.Font? font) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 3),
      child: pw.Align(
        alignment: pw.Alignment.center,
        child: pw.Text(
          madeBy(loc),
          style: pw.TextStyle(
            font: font,
            fontSize: 6,
            color: PdfColors.grey500,
          ),
        ),
      ),
    );
  }
}
