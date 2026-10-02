import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:lani_design/lani_design.dart';

import 'geo_point.dart';
import 'lani_location.dart';
import 'map_constants.dart';
import 'reverse_geocode.dart';

/// Result of a pin pick, optionally with reverse-geocode hints.
class LaniPinPickResult {
  const LaniPinPickResult({
    required this.point,
    this.governorate,
    this.district,
    this.landmark,
  });

  final GeoPoint point;
  final String? governorate;
  final String? district;
  final String? landmark;
}

/// Full-screen / sheet pin picker: drag map, center pin, confirm.
///
/// Uses Google Maps SDK **without** a Map ID (free Maps SDK SKU).
class LaniPinPicker extends StatefulWidget {
  const LaniPinPicker({
    super.key,
    this.initial,
    this.title = 'Pin location',
    this.confirmLabel = 'Confirm location',
    this.useMyLocationLabel = 'Use my location',
    this.hintLabel = 'Move the map to place the pin',
    this.mapLoadingLabel = 'Loading map…',
    this.mapFailedLabel = 'Map failed to load',
    this.retryLabel = 'Retry',
    this.locationLabels = const LaniLocationLabels(),
    this.reverseGeocode = true,
    this.autoLocate = false,
    this.accentColor,
    this.acceptLanguage,
  });

  final GeoPoint? initial;
  final String title;
  final String confirmLabel;
  final String useMyLocationLabel;
  final String hintLabel;
  final String mapLoadingLabel;
  final String mapFailedLabel;
  final String retryLabel;
  final LaniLocationLabels locationLabels;
  final bool reverseGeocode;

  /// If true and [initial] is null, request GPS once when opened.
  final bool autoLocate;
  final Color? accentColor;
  final String? acceptLanguage;

  /// Opens as a modal route and returns [LaniPinPickResult] or null.
  static Future<LaniPinPickResult?> open(
    BuildContext context, {
    GeoPoint? initial,
    String title = 'Pin location',
    String confirmLabel = 'Confirm location',
    String useMyLocationLabel = 'Use my location',
    String hintLabel = 'Move the map to place the pin',
    String mapLoadingLabel = 'Loading map…',
    String mapFailedLabel = 'Map failed to load',
    String retryLabel = 'Retry',
    LaniLocationLabels locationLabels = const LaniLocationLabels(),
    bool reverseGeocode = true,
    bool autoLocate = false,
    Color? accentColor,
    String? acceptLanguage,
  }) {
    return Navigator.of(context).push<LaniPinPickResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => LaniPinPicker(
          initial: initial,
          title: title,
          confirmLabel: confirmLabel,
          useMyLocationLabel: useMyLocationLabel,
          hintLabel: hintLabel,
          mapLoadingLabel: mapLoadingLabel,
          mapFailedLabel: mapFailedLabel,
          retryLabel: retryLabel,
          locationLabels: locationLabels,
          reverseGeocode: reverseGeocode,
          autoLocate: autoLocate,
          accentColor: accentColor,
          acceptLanguage: acceptLanguage,
        ),
      ),
    );
  }

  @override
  State<LaniPinPicker> createState() => _LaniPinPickerState();
}

class _LaniPinPickerState extends State<LaniPinPicker> {
  GoogleMapController? _controller;
  late LatLng _center;
  bool _locating = false;
  bool _confirming = false;
  bool _usedGps = false;
  bool _programmaticMove = false;
  double? _accuracyMeters;

  /// Map SDK created + first idle — tiles usually visible.
  bool _mapReady = false;
  bool _mapFailed = false;
  int _mapGeneration = 0;
  Timer? _mapTimeout;
  Timer? _geocodeDebounce;
  int _geocodeSeq = 0;
  bool _geocodeLoading = false;
  ReverseGeocodeResult? _addressPreview;

  /// Pin icon tip sits below visual center — shift up so tip = map center.
  static const double _pinTipOffsetY = -22;
  static const Duration _mapReadyTimeout = Duration(seconds: 12);

  @override
  void initState() {
    super.initState();
    _center = widget.initial?.latLng ?? LaniMapDefaults.centerLatLng;
    _armMapTimeout();
    if (widget.autoLocate && widget.initial == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _useMyLocation(silentDenied: true);
      });
    }
  }

  @override
  void dispose() {
    _mapTimeout?.cancel();
    _geocodeDebounce?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  void _armMapTimeout() {
    _mapTimeout?.cancel();
    _mapTimeout = Timer(_mapReadyTimeout, () {
      if (!mounted || _mapReady) return;
      setState(() => _mapFailed = true);
    });
  }

  void _onMapCreated(GoogleMapController c) {
    _controller = c;
    // Wait for first camera idle before enabling confirm (blank tiles often
    // mean the SDK never finished the first frame).
  }

  void _onCameraIdle() {
    _programmaticMove = false;
    if (!_mapReady && mounted) {
      _mapTimeout?.cancel();
      setState(() {
        _mapReady = true;
        _mapFailed = false;
      });
    } else if (mounted) {
      setState(() {});
    }
    if (_mapReady && !_mapFailed && widget.reverseGeocode) {
      _scheduleAddressPreview();
    }
  }

  void _scheduleAddressPreview() {
    _geocodeDebounce?.cancel();
    _geocodeDebounce = Timer(const Duration(milliseconds: 550), () {
      unawaited(_refreshAddressPreview());
    });
  }

  Future<void> _refreshAddressPreview() async {
    if (!mounted || !widget.reverseGeocode) return;
    final seq = ++_geocodeSeq;
    setState(() => _geocodeLoading = true);
    final point = GeoPoint(
      latitude: _center.latitude,
      longitude: _center.longitude,
    );
    final hint = await ReverseGeocodeService().reverse(
      point,
      acceptLanguage: widget.acceptLanguage,
    );
    if (!mounted || seq != _geocodeSeq) return;
    setState(() {
      _addressPreview = hint;
      _geocodeLoading = false;
    });
  }

  String? get _previewLine {
    final p = _addressPreview;
    if (p == null) return null;
    final parts = <String>[
      if ((p.landmark ?? '').trim().isNotEmpty) p.landmark!.trim(),
      if ((p.district ?? '').trim().isNotEmpty) p.district!.trim(),
      if ((p.governorate ?? '').trim().isNotEmpty) p.governorate!.trim(),
    ];
    if (parts.isEmpty && (p.displayName ?? '').trim().isNotEmpty) {
      return p.displayName!.trim();
    }
    if (parts.isEmpty) return null;
    return parts.take(3).join(' · ');
  }

  void _retryMap() {
    _controller?.dispose();
    _controller = null;
    setState(() {
      _mapGeneration++;
      _mapReady = false;
      _mapFailed = false;
    });
    _armMapTimeout();
  }

  Future<void> _useMyLocation({bool silentDenied = false}) async {
    if (_locating || !_mapReady) return;
    setState(() => _locating = true);
    try {
      final result = await LaniLocationService.getCurrentFix(
        timeout: const Duration(seconds: 12),
      );
      if (!mounted) return;

      if (result.outcome == LaniLocationOutcome.success &&
          result.point != null) {
        final ll = result.point!.latLng;
        final acc = result.accuracyMeters;
        final zoom = (acc != null && acc > 60)
            ? 16.0
            : (acc != null && acc > 25)
                ? 17.0
                : 18.0;
        final c = _controller;
        setState(() {
          _center = ll;
          _usedGps = true;
          _accuracyMeters = acc;
        });
        if (c != null) {
          _programmaticMove = true;
          await c.animateCamera(CameraUpdate.newLatLngZoom(ll, zoom));
        }
        return;
      }

      if (silentDenied &&
          (result.outcome == LaniLocationOutcome.permissionDenied ||
              result.outcome ==
                  LaniLocationOutcome.permissionPermanentlyDenied)) {
        return;
      }

      LaniLocationService.showOutcomeFeedback(
        context,
        result: result,
        labels: widget.locationLabels,
      );
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _confirm() async {
    if (_confirming || !_mapReady || _mapFailed) return;
    setState(() => _confirming = true);
    final point = GeoPoint(
      latitude: _center.latitude,
      longitude: _center.longitude,
    );
    String? gov;
    String? dist;
    String? landmark;
    final preview = _addressPreview;
    if (preview != null &&
        ((preview.governorate ?? '').isNotEmpty ||
            (preview.district ?? '').isNotEmpty ||
            (preview.landmark ?? preview.displayName ?? '').isNotEmpty)) {
      gov = preview.governorate;
      dist = preview.district;
      landmark = preview.landmark ?? preview.displayName;
    } else if (widget.reverseGeocode) {
      final hint = await ReverseGeocodeService().reverse(
        point,
        acceptLanguage: widget.acceptLanguage,
      );
      gov = hint.governorate;
      dist = hint.district;
      landmark = hint.landmark ?? hint.displayName;
    }
    if (!mounted) return;
    Navigator.of(context).pop(
      LaniPinPickResult(
        point: point,
        governorate: gov,
        district: dist,
        landmark: landmark,
      ),
    );
  }

  Set<Circle> get _accuracyCircles {
    final accent = widget.accentColor ?? Theme.of(context).colorScheme.primary;
    if (!_usedGps ||
        _accuracyMeters == null ||
        _accuracyMeters! <= 0 ||
        _accuracyMeters! >= 500) {
      return {};
    }
    return {
      Circle(
        circleId: const CircleId('gps_accuracy'),
        center: _center,
        radius: _accuracyMeters!,
        fillColor: accent.withValues(alpha: 0.12),
        strokeColor: accent.withValues(alpha: 0.45),
        strokeWidth: 2,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.accentColor ?? LaniBrandTokens.primary;
    final surface = LaniOcean.surface;
    final initialZoom = widget.initial != null ? 16.0 : LaniMapDefaults.zoom;
    final canConfirm = _mapReady && !_mapFailed && !_confirming;

    return Scaffold(
      backgroundColor: LaniOcean.canvas,
      appBar: LaniCompactBar.of(
        context,
        title: widget.title,
        onBack: () => Navigator.of(context).maybePop(),
        actions: [
          LaniBarIcon(
            tooltip: widget.useMyLocationLabel,
            icon: Icons.my_location,
            onTap: (_locating || !_mapReady) ? null : () => _useMyLocation(),
            child: _locating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : null,
          ),
        ],
      ),
      body: Stack(
        alignment: Alignment.center,
        children: [
          GoogleMap(
            key: ValueKey('lani-pin-map-$_mapGeneration'),
            // Free Maps SDK: never set cloudMapId / mapId.
            initialCameraPosition: CameraPosition(
              target: _center,
              zoom: initialZoom,
            ),
            onMapCreated: _onMapCreated,
            onCameraMove: (pos) {
              _center = pos.target;
              if (!_programmaticMove && _usedGps) {
                setState(() {
                  _usedGps = false;
                  _accuracyMeters = null;
                });
              }
            },
            onCameraIdle: _onCameraIdle,
            circles: _accuracyCircles,
            myLocationEnabled: false,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
            compassEnabled: false,
            rotateGesturesEnabled: false,
            tiltGesturesEnabled: false,
            buildingsEnabled: true,
            indoorViewEnabled: false,
            trafficEnabled: false,
            liteModeEnabled: false,
          ),
          // Tip of the pin must sit on the geographic center (not icon midpoint).
          IgnorePointer(
            child: Transform.translate(
              offset: const Offset(0, _pinTipOffsetY),
              child: Icon(
                Icons.location_on,
                size: 48,
                color: accent,
                shadows: const [Shadow(color: Colors.black38, blurRadius: 6)],
              ),
            ),
          ),
          // Small crosshair at exact map center.
          IgnorePointer(
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.95),
                shape: BoxShape.circle,
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
            ),
          ),
          if (!_mapReady && !_mapFailed)
            Positioned.fill(
              child: ColoredBox(
                color: LaniOcean.canvas.withValues(alpha: 0.72),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(color: accent),
                    const SizedBox(height: 12),
                    Text(
                      widget.mapLoadingLabel,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ),
          if (_mapFailed)
            Positioned.fill(
              child: ColoredBox(
                color: LaniOcean.canvas.withValues(alpha: 0.92),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.map_outlined,
                          size: 48,
                          color: LaniOcean.danger,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          widget.mapFailedLabel,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 16),
                        LaniSecondaryButton(
                          label: widget.retryLabel,
                          onPress: _retryMap,
                          expand: false,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (_locating && _mapReady)
            Positioned(
              left: 16,
              right: 16,
              top: 12,
              child: Material(
                color: surface,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Text(
                    widget.locationLabels.locating,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
            ),
          if (_usedGps &&
              _accuracyMeters != null &&
              _accuracyMeters! > 35 &&
              _mapReady)
            Positioned(
              left: 16,
              right: 16,
              top: 12,
              child: Material(
                color: surface,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Text(
                    '±${_accuracyMeters!.round()} m — move the map to fine-tune',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
            ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_mapReady && !_mapFailed) ...[
                    if (_geocodeLoading || _previewLine != null)
                      Material(
                        color: surface,
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.place_outlined,
                                size: 18,
                                color: accent,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _geocodeLoading && _previewLine == null
                                    ? Text(
                                        '…',
                                        textAlign: TextAlign.center,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      )
                                    : Text(
                                        _previewLine ?? '',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.start,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                              ),
                              if (_geocodeLoading)
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    if (_geocodeLoading || _previewLine != null)
                      const SizedBox(height: 8),
                    Material(
                      color: surface,
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Text(
                          widget.hintLabel,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  SizedBox(
                    width: double.infinity,
                    child: LaniPrimaryButton(
                      label: widget.confirmLabel,
                      onPress: canConfirm ? _confirm : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
