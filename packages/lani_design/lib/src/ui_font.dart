/// UI typefaces bundled in this package (same ids as seller Appearance).
enum LaniUiFont {
  nunito('Nunito Sans'),
  ubuntu('Ubuntu'),
  nrt('NRT'),
  peshang('Peshang');

  const LaniUiFont(this.id);

  /// Website / settings id (`Ubuntu`, `NRT`, `Peshang`).
  final String id;

  /// Family name when this package is the asset owner.
  String get family => id;

  /// Family name for apps that depend on `lani_design`.
  String get packageFamily => 'packages/lani_design/$id';

  /// Settings chip label in the current UI language.
  String labelFor(String lang) {
    final l = lang.toLowerCase();
    switch (this) {
      case LaniUiFont.ubuntu:
        if (l == 'ckb') return 'ئوبونتو';
        if (l == 'ar') return 'أوبونتو';
        return 'Ubuntu';
      case LaniUiFont.nrt:
        return 'NRT';
      case LaniUiFont.peshang:
        if (l == 'ckb') return 'پێشەنگ';
        if (l == 'ar') return 'بيشانغ';
        return 'Peshang';
      case LaniUiFont.nunito:
        return 'Nunito Sans';
    }
  }

  bool get hasLatinCoverage => this == nunito || this == ubuntu;

  bool get hasArabicScriptCoverage => this == nrt || this == peshang;

  /// Resolve from package-qualified or bare family name.
  static LaniUiFont? tryParseFamily(String? raw) {
    final v = (raw ?? '').trim();
    if (v.isEmpty) return null;
    // Removed face — map legacy prefs to NRT.
    final lower = v.toLowerCase().replaceFirst(RegExp(r'^packages/lani_design/'), '');
    if (lower == 'k24kurdish' || lower == 'k24') return nrt;
    for (final f in values) {
      if (f.packageFamily == v || f.family == v || f.id == v) return f;
    }
    final bare = v.replaceFirst(RegExp(r'^packages/lani_design/'), '');
    for (final f in values) {
      if (f.id == bare || f.family == bare) return f;
    }
    return null;
  }

  /// Always provide both Latin + Arabic-script coverage.
  ///
  /// Without this, Nunito/Ubuntu leave Kurdish/Arabic on the **system** font
  /// (looks "unfonted"), and NRT/Peshang leave Latin digits/prices unfonted.
  List<String> fallbackFamilies({bool package = true}) {
    String p(LaniUiFont f) => package ? f.packageFamily : f.family;
    switch (this) {
      case LaniUiFont.nunito:
        return [p(ubuntu), p(nrt), p(peshang)];
      case LaniUiFont.ubuntu:
        return [p(nunito), p(nrt), p(peshang)];
      case LaniUiFont.nrt:
        return [p(peshang), p(nunito), p(ubuntu)];
      case LaniUiFont.peshang:
        return [p(nrt), p(nunito), p(ubuntu)];
    }
  }

  /// Fallbacks for any family string passed into [LaniAppShell].
  static List<String> fallbacksForFamily(String? family, {bool package = true}) {
    final parsed = tryParseFamily(family);
    if (parsed != null) return parsed.fallbackFamilies(package: package);
    // Unknown custom family — still cover Arabic + Latin with bundled fonts.
    final p = (LaniUiFont f) => package ? f.packageFamily : f.family;
    return [p(nunito), p(nrt), p(peshang)];
  }

  static const settingsChoices = [ubuntu, nrt, peshang];

  static LaniUiFont defaultForLang(String lang) {
    switch (lang.toLowerCase()) {
      case 'en':
        return ubuntu;
      case 'ar':
        return nrt;
      default:
        return nrt;
    }
  }

  static LaniUiFont fromSetting(String? raw, {required String lang}) {
    final v = (raw ?? '').trim().toLowerCase();
    if (v.isEmpty) return defaultForLang(lang);
    if (v == 'nunito' || v == 'nunito sans') return nunito;
    if (v == 'k24' || v == 'k24kurdish') return nrt;
    for (final f in values) {
      if (f.id.toLowerCase() == v) return f;
    }
    return defaultForLang(lang);
  }
}
