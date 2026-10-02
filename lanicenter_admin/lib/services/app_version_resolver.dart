import 'package:package_info_plus/package_info_plus.dart';

/// Resolves the running app version as `name+build` (e.g. `1.0.8+9`).
///
/// Android may use an epoch [versionCode] for installer uniqueness while
/// pubspec / [fallback] carries the marketing `1.0.0+N` used by soft-update.
class AppVersionResolver {
  AppVersionResolver._();

  /// Epoch-second versionCodes (≈2001+) — not pubspec build numbers.
  static const _timestampBuildFloor = 1000000000;

  static Future<String> resolve({required String fallback}) async {
    try {
      final info = await PackageInfo.fromPlatform();
      final name = info.version.trim();
      final build = info.buildNumber.trim();
      if (name.isEmpty) return fallback;
      // Prefer versionName when it already encodes `name+build`.
      if (name.contains('+')) return name;
      if (build.isEmpty) return name;
      final buildNum = int.tryParse(build);
      if (buildNum != null && buildNum >= _timestampBuildFloor) {
        return fallback;
      }
      return '$name+$build';
    } catch (_) {
      return fallback;
    }
  }
}
