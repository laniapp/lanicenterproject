import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'geo_point.dart';
import 'map_constants.dart';

class LaniMapMarker {
  const LaniMapMarker({
    required this.point,
    this.id,
    this.color,
    this.icon,
    this.label,
    this.onTap,
  });

  final GeoPoint point;
  final String? id;
  final Color? color;
  final IconData? icon;
  final String? label;
  final VoidCallback? onTap;
}

/// Read-only map with one or many labeled markers (Google Maps SDK, no Map ID).
class LaniMapView extends StatefulWidget {
  const LaniMapView({
    super.key,
    this.markers = const [],
    this.initialCenter,
    this.initialZoom = LaniMapDefaults.zoom,
    this.height,
    this.interactive = true,
    this.fitBounds = true,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    this.markerColor,
  });

  final List<LaniMapMarker> markers;
  final GeoPoint? initialCenter;
  final double initialZoom;
  final double? height;
  final bool interactive;
  final bool fitBounds;
  final BorderRadius borderRadius;
  final Color? markerColor;

  @override
  State<LaniMapView> createState() => _LaniMapViewState();
}

class _LaniMapViewState extends State<LaniMapView> {
  GoogleMapController? _controller;
  final Map<String, BitmapDescriptor> _hueIcons = {};
  bool _mapReady = false;
  bool _mapFailed = false;
  int _mapGeneration = 0;
  Timer? _mapTimeout;

  @override
  void initState() {
    super.initState();
    _armMapTimeout();
  }

  @override
  void dispose() {
    _mapTimeout?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  void _armMapTimeout() {
    _mapTimeout?.cancel();
    _mapTimeout = Timer(const Duration(seconds: 12), () {
      if (!mounted || _mapReady) return;
      setState(() => _mapFailed = true);
    });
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

  @override
  void didUpdateWidget(covariant LaniMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.fitBounds &&
        widget.markers.length > 1 &&
        widget.markers.length != oldWidget.markers.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitAll());
    }
  }

  Future<void> _fitAll() async {
    final c = _controller;
    if (c == null || widget.markers.length < 2) return;
    double minLat = widget.markers.first.point.latitude;
    double maxLat = minLat;
    double minLng = widget.markers.first.point.longitude;
    double maxLng = minLng;
    for (final m in widget.markers) {
      final p = m.point;
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }
    try {
      await c.animateCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(
            southwest: LatLng(minLat, minLng),
            northeast: LatLng(maxLat, maxLng),
          ),
          48,
        ),
      );
    } catch (_) {}
  }

  BitmapDescriptor _iconFor(Color color) {
    final key = color.hashCode.toRadixString(16);
    return _hueIcons.putIfAbsent(
      key,
      () => BitmapDescriptor.defaultMarkerWithHue(_hueFromColor(color)),
    );
  }

  double _hueFromColor(Color color) {
    final hsl = HSLColor.fromColor(color);
    return hsl.hue.clamp(0, 360);
  }

  Set<Marker> _buildMarkers(Color accent) {
    final out = <Marker>{};
    for (var i = 0; i < widget.markers.length; i++) {
      final m = widget.markers[i];
      final color = m.color ?? accent;
      out.add(
        Marker(
          markerId: MarkerId(m.id ?? 'm$i'),
          position: m.point.latLng,
          infoWindow: (m.label != null && m.label!.isNotEmpty)
              ? InfoWindow(title: m.label)
              : InfoWindow.noText,
          icon: _iconFor(color),
          onTap: m.onTap,
          consumeTapEvents: m.onTap != null,
        ),
      );
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.markerColor ?? Theme.of(context).colorScheme.primary;
    final center = widget.initialCenter?.latLng ??
        (widget.markers.isNotEmpty
            ? widget.markers.first.point.latLng
            : LaniMapDefaults.centerLatLng);

    final map = GoogleMap(
      key: ValueKey('lani-map-view-$_mapGeneration'),
      // Free Maps SDK: never set cloudMapId / mapId.
      initialCameraPosition: CameraPosition(
        target: center,
        zoom: widget.initialZoom,
      ),
      onMapCreated: (c) {
        _controller = c;
        if (widget.fitBounds && widget.markers.length > 1) {
          unawaited(_fitAll());
        }
      },
      onCameraIdle: () {
        if (!_mapReady && mounted) {
          _mapTimeout?.cancel();
          setState(() {
            _mapReady = true;
            _mapFailed = false;
          });
        }
      },
      markers: _buildMarkers(accent),
      myLocationEnabled: false,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: false,
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
      scrollGesturesEnabled: widget.interactive,
      zoomGesturesEnabled: widget.interactive,
      liteModeEnabled: false,
      trafficEnabled: false,
      indoorViewEnabled: false,
    );

    final stack = Stack(
      fit: StackFit.expand,
      children: [
        map,
        if (!_mapReady && !_mapFailed)
          ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: const Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            ),
          ),
        if (_mapFailed)
          ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Center(
              child: IconButton(
                tooltip: 'Retry',
                onPressed: _retryMap,
                icon: const Icon(Icons.refresh),
              ),
            ),
          ),
      ],
    );

    final clipped = ClipRRect(
      borderRadius: widget.borderRadius,
      child: stack,
    );

    if (widget.height != null) {
      return SizedBox(height: widget.height, width: double.infinity, child: clipped);
    }
    return clipped;
  }
}
