// File: lib/l10n/ckb_widgets_localizations.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Flutter's [GlobalWidgetsLocalizations] does not treat `ckb` as RTL, so
/// MaterialApp falls through to [DefaultWidgetsLocalizations] (LTR). This
/// delegate restores correct directionality for Sorani / Badînî / Hawrami.
class LaniCkbWidgetsLocalizations extends DefaultWidgetsLocalizations {
  const LaniCkbWidgetsLocalizations();

  @override
  TextDirection get textDirection => TextDirection.rtl;
}

class LaniCkbWidgetsLocalizationsDelegate
    extends LocalizationsDelegate<WidgetsLocalizations> {
  const LaniCkbWidgetsLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) {
    final code = locale.languageCode.toLowerCase();
    return code == 'ckb' || code == 'bad' || code == 'hac';
  }

  @override
  Future<WidgetsLocalizations> load(Locale locale) {
    return SynchronousFuture<WidgetsLocalizations>(
      const LaniCkbWidgetsLocalizations(),
    );
  }

  @override
  bool shouldReload(
    covariant LocalizationsDelegate<WidgetsLocalizations> old,
  ) =>
      false;
}
