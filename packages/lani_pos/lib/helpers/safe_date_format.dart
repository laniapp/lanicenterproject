import 'package:intl/intl.dart';

/// Consistent, easy-to-read date formatting for UI and reports.
/// Prefer [date] / [dateTime] / [short] / [range] over raw ISO strings.
class SafeDateFormat {
  /// Day/month/year — easiest to read for reports (e.g. 16/07/2026).
  static String date(DateTime dateTime) => format('dd/MM/yyyy', dateTime);

  /// Time only (e.g. 14:30).
  static String time(DateTime dateTime) => format('HH:mm', dateTime);

  /// Date with time (e.g. 16/07/2026 14:30).
  static String dateTime(DateTime dateTime) => format('dd/MM/yyyy HH:mm', dateTime);

  /// Short label for charts (e.g. 16/07).
  static String short(DateTime dateTime) => format('dd/MM', dateTime);

  /// Inclusive range label (e.g. 01/07/2026 - 16/07/2026).
  static String range(DateTime start, DateTime end) =>
      '${date(start)} - ${date(end)}';

  static String format(String pattern, DateTime dateTime) {
    // Try current/default locale first
    try {
      return DateFormat(pattern).format(dateTime);
    } catch (_) {
      // Try a known-good locale
      try {
        return DateFormat(pattern, 'en_US').format(dateTime);
      } catch (_) {
        // Minimal manual fallback for common patterns used in the app
        final y = dateTime.year.toString().padLeft(4, '0');
        final m2 = dateTime.month.toString().padLeft(2, '0');
        final d2 = dateTime.day.toString().padLeft(2, '0');
        final h2 = dateTime.hour.toString().padLeft(2, '0');
        final h12 = ((dateTime.hour % 12) == 0 ? 12 : (dateTime.hour % 12)).toString().padLeft(2, '0');
        final min2 = dateTime.minute.toString().padLeft(2, '0');
        final ampm = dateTime.hour >= 12 ? 'PM' : 'AM';

        switch (pattern) {
          case 'yyyy-MM-dd':
            return '$y-$m2-$d2';
          case 'yyyy/MM/dd':
            return '$y/$m2/$d2';
          case 'yyyy-MM-dd HH:mm':
            return '$y-$m2-$d2 $h2:$min2';
          case 'dd/MM':
            return '$d2/$m2';
          case 'dd/MM/yy':
            final y2 = (dateTime.year % 100).toString().padLeft(2, '0');
            return '$d2/$m2/$y2';
          case 'dd/MM/yyyy':
            return '$d2/$m2/$y';
          case 'dd/MM/yyyy HH:mm':
            return '$d2/$m2/$y $h2:$min2';
          case 'HH:mm':
            return '$h2:$min2';
          case 'dd/MM/yyyy, hh:mm a':
            return '$d2/$m2/$y, $h12:$min2 $ampm';
          default:
            // Readable fallback (not ISO)
            return '$d2/$m2/$y $h2:$min2';
        }
      }
    }
  }
}
