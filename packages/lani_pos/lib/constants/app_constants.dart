// lib/constants/app_constants.dart

class AppConstants {
  // This is the single source of truth for the default logo path.
  static const String defaultLogoPath = 'assets/images/logo.png';

  /// Host apps load POS assets with `package: lani_pos`.
  static const String assetPackage = 'lani_pos';

  /// Keep in sync with pubspec.yaml `version:` (before +build).
  static const String appVersion = '2.0.1';
}