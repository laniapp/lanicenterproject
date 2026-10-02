/// Bundled brand images under `assets/brand/`.
///
/// Source of truth: `design/brand/logos/customer/mark-v1-exact.svg`
/// Rebuild with: `python3 design/brand/scripts/export-customer-production.py`
///
/// Current mark: Logo System v1 exact (ocean blue #2563EB + white L glyphs).
class BrandAssets {
  BrandAssets._();

  /// Transparent mark for light UI (home, etc.).
  static const String mark = 'assets/brand/logo-mark.png';

  /// Dense chrome mark (256px).
  static const String markSm = 'assets/brand/logo-mark-sm.png';

  /// Exact v1 app tile — launcher / splash / intro.
  static const String appIcon = 'assets/brand/logo-app-icon.png';

  /// Full “Lani Center” lockup — headers / auth (canonical SVG).
  static const String wordmark = 'assets/brand/logo-wordmark.svg';

  /// Light lockup for dark UI.
  static const String wordmarkOnDark = 'assets/brand/logo-wordmark-on-dark.svg';

  /// Light mark for dark UI.
  static const String markOnDark = 'assets/brand/logo-mark-on-dark.png';

  /// Dense light mark for dark UI.
  static const String markSmOnDark = 'assets/brand/logo-mark-sm-on-dark.png';

  /// Default guest profile picture (ink silhouette for light UI).
  static const String guestAvatarLm = 'assets/brand/guest-user-logo-LM.png';

  /// Default guest profile picture (light silhouette for dark UI).
  static const String guestAvatarDm = 'assets/brand/guest-user-logo-DM.png';
}
