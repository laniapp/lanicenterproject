import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:permission_handler/permission_handler.dart';

import 'geo_point.dart';

/// Localized copy for phone-location flows.
class LaniLocationLabels {
  const LaniLocationLabels({
    this.permissionRequired = 'Location permission is required',
    this.openSettings = 'Open Settings',
    this.locationDisabled = 'Please enable location services',
    this.enableLocation = 'Enable',
    this.locationFailed = 'Could not get current location',
    this.locating = 'Getting your location…',
  });

  final String permissionRequired;
  final String openSettings;
  final String locationDisabled;
  final String enableLocation;
  final String locationFailed;
  final String locating;
}

/// Result of resolving the device GPS fix.
enum LaniLocationOutcome {
  success,
  permissionDenied,
  permissionPermanentlyDenied,
  serviceDisabled,
  failed,
}

class LaniLocationResult {
  const LaniLocationResult._({
    required this.outcome,
    this.point,
    this.accuracyMeters,
  });

  factory LaniLocationResult.success(GeoPoint point, {double? accuracyMeters}) =>
      LaniLocationResult._(
        outcome: LaniLocationOutcome.success,
        point: point,
        accuracyMeters: accuracyMeters,
      );

  factory LaniLocationResult.denied({required bool permanent}) =>
      LaniLocationResult._(
        outcome: permanent
            ? LaniLocationOutcome.permissionPermanentlyDenied
            : LaniLocationOutcome.permissionDenied,
      );

  factory LaniLocationResult.disabled() => const LaniLocationResult._(
        outcome: LaniLocationOutcome.serviceDisabled,
      );

  factory LaniLocationResult.failed() => const LaniLocationResult._(
        outcome: LaniLocationOutcome.failed,
      );

  final LaniLocationOutcome outcome;
  final GeoPoint? point;
  final double? accuracyMeters;
}

/// One-shot phone location with permission + services handling.
class LaniLocationService {
  LaniLocationService._();

  static LocationSettings _settings({
    required LocationAccuracy accuracy,
    required Duration timeLimit,
  }) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: accuracy,
        timeLimit: timeLimit,
        // Prefer fused provider (GPS + network) for faster accurate fixes.
        forceLocationManager: false,
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      return AppleSettings(
        accuracy: accuracy,
        timeLimit: timeLimit,
        activityType: ActivityType.other,
        pauseLocationUpdatesAutomatically: false,
      );
    }
    return LocationSettings(accuracy: accuracy, timeLimit: timeLimit);
  }

  static bool _isBetter(Position a, Position b) {
    // Prefer newer + more accurate.
    final accA = a.accuracy.isFinite ? a.accuracy : 9999.0;
    final accB = b.accuracy.isFinite ? b.accuracy : 9999.0;
    if ((accA - accB).abs() > 15) return accA < accB;
    return !a.timestamp.isBefore(b.timestamp);
  }

  /// Fresh high-accuracy fix. Falls back to a recent last-known only.
  static Future<LaniLocationResult> getCurrentFix({
    Duration timeout = const Duration(seconds: 12),
  }) async {
    try {
      final serviceOn = await Geolocator.isLocationServiceEnabled();
      if (!serviceOn) return LaniLocationResult.disabled();

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        return LaniLocationResult.denied(permanent: false);
      }
      if (permission == LocationPermission.deniedForever) {
        return LaniLocationResult.denied(permanent: true);
      }
      // Also sync permission_handler so openAppSettings works on all platforms.
      final ph = await Permission.locationWhenInUse.status;
      if (ph.isPermanentlyDenied) {
        return LaniLocationResult.denied(permanent: true);
      }
      if (!ph.isGranted && !ph.isLimited) {
        final requested = await Permission.locationWhenInUse.request();
        if (requested.isPermanentlyDenied) {
          return LaniLocationResult.denied(permanent: true);
        }
        if (!requested.isGranted && !requested.isLimited) {
          return LaniLocationResult.denied(permanent: false);
        }
      }

      Position? best;

      // 1) Quick high-accuracy attempt.
      try {
        best = await Geolocator.getCurrentPosition(
          locationSettings: _settings(
            accuracy: LocationAccuracy.high,
            timeLimit: timeout,
          ),
        );
      } catch (_) {
        best = null;
      }

      // 2) If still coarse, try bestForNavigation briefly.
      if (best == null || best.accuracy > 40) {
        try {
          final finer = await Geolocator.getCurrentPosition(
            locationSettings: _settings(
              accuracy: LocationAccuracy.best,
              timeLimit: const Duration(seconds: 8),
            ),
          );
          if (best == null || _isBetter(finer, best)) best = finer;
        } catch (_) {}
      }

      // 3) Recent last-known only (avoid stale pins from hours ago).
      if (best == null || best.accuracy > 80) {
        try {
          final lastKnown = await Geolocator.getLastKnownPosition();
          if (lastKnown != null) {
            final age = DateTime.now().difference(lastKnown.timestamp);
            final usable = age <= const Duration(minutes: 3) &&
                lastKnown.accuracy.isFinite &&
                lastKnown.accuracy <= 100;
            if (usable && (best == null || _isBetter(lastKnown, best))) {
              best = lastKnown;
            }
          }
        } catch (_) {}
      }

      if (best == null) return LaniLocationResult.failed();

      final point = GeoPoint(
        latitude: best.latitude,
        longitude: best.longitude,
      );
      if (!point.isValid) return LaniLocationResult.failed();

      return LaniLocationResult.success(
        point,
        accuracyMeters: best.accuracy.isFinite ? best.accuracy : null,
      );
    } catch (_) {
      return LaniLocationResult.failed();
    }
  }

  static Future<bool> openAppSettingsPage() => openAppSettings();

  static Future<bool> openLocationSettingsPage() =>
      Geolocator.openLocationSettings();

  /// Shows the right snackbar / settings CTA for a failed outcome.
  static void showOutcomeFeedback(
    BuildContext context, {
    required LaniLocationResult result,
    required LaniLocationLabels labels,
  }) {
    if (result.outcome == LaniLocationOutcome.success) return;
    final messenger = ScaffoldMessenger.of(context);

    switch (result.outcome) {
      case LaniLocationOutcome.permissionPermanentlyDenied:
        messenger.showSnackBar(
          SnackBar(
            content: Text(labels.permissionRequired),
            action: SnackBarAction(
              label: labels.openSettings,
              onPressed: () {
                openAppSettingsPage();
              },
            ),
            duration: const Duration(seconds: 6),
          ),
        );
      case LaniLocationOutcome.permissionDenied:
        messenger.showSnackBar(
          SnackBar(
            content: Text(labels.permissionRequired),
            action: SnackBarAction(
              label: labels.openSettings,
              onPressed: () {
                openAppSettingsPage();
              },
            ),
            duration: const Duration(seconds: 5),
          ),
        );
      case LaniLocationOutcome.serviceDisabled:
        messenger.showSnackBar(
          SnackBar(
            content: Text(labels.locationDisabled),
            action: SnackBarAction(
              label: labels.enableLocation,
              onPressed: () {
                openLocationSettingsPage();
              },
            ),
            duration: const Duration(seconds: 6),
          ),
        );
      case LaniLocationOutcome.failed:
        messenger.showSnackBar(
          SnackBar(content: Text(labels.locationFailed)),
        );
      case LaniLocationOutcome.success:
        break;
    }
  }

  /// Debug helper — unused in production UI.
  static String describe(LaniLocationResult r) {
    if (kDebugMode) {
      return '${r.outcome} ${r.point?.latitude},${r.point?.longitude} ±${r.accuracyMeters}';
    }
    return r.outcome.name;
  }
}

extension LaniLocationLatLng on GeoPoint {
  LatLng get asLatLng => latLng;
}
