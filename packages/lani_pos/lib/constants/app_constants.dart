// lib/constants/app_constants.dart

class AppConstants {
  // This is the single source of truth for the default logo path.
  static const String defaultLogoPath = 'assets/images/logo.png';

  /// Host apps load POS assets with `package: lani_pos`.
  static const String assetPackage = 'lani_pos';

  /// Keep in sync with `lanicenter_pos/pubspec.yaml` and `packages/lani_pos/pubspec.yaml`
  /// (semver before `+build`). Device Security / sync heartbeat use this string.
  static const String appVersion = '2.0.1';

  /// True when [remote] is a newer semver than [local] (ignores `+build`).
  static bool isRemoteVersionNewer(String remote, String local) {
    List<int> parts(String v) {
      final core = v.split('+').first.trim();
      return core
          .split('.')
          .map((p) => int.tryParse(p.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
          .toList();
    }

    final a = parts(remote);
    final b = parts(local);
    final n = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < n; i++) {
      final ai = i < a.length ? a[i] : 0;
      final bi = i < b.length ? b[i] : 0;
      if (ai != bi) return ai > bi;
    }
    return false;
  }
}