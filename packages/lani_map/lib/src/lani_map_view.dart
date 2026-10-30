import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'geo_point.dart';
import 'map_constants.dart';
import 'osm_tile_layer.dart';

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

/// Read-only map with one or many markers (flutter_map + OSM).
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
    this.userAgentPackageName,
  });

  final List<LaniMapMarker> markers;
  final GeoPoint? initialCenter;
  final double initialZoom;
  final double? height;
  final bool interactive;
  final bool fitBounds;
  final BorderRadius borderRadius;
  final Color? markerColor;
  final String? userAgentPackageName;

  @override
  State<LaniMapView> createState() => _LaniMapViewState();
}

class _LaniMapViewState extends State<LaniMapView> {
  final MapController _controller = MapController();
  bool _cacheReady = false;

  @override
  void initState() {
    super.initState();
    LaniOsmTiles.warmCache().then((_) {
      if (mounted) setState(() => _cacheReady = true);
    });
    if (widget.fitBounds && widget.markers.length > 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitAll());
    }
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

  void _fitAll() {
    if (widget.markers.length < 2) return;
    final pts = widget.markers.map((m) => m.point.latLng).toList();
    var minLat = pts.first.latitude;
    var maxLat = minLat;
    var minLng = pts.first.longitude;
    var maxLng = minLng;
    for (final p in pts) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }
    try {
      _controller.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds(LatLng(minLat, minLng), LatLng(maxLat, maxLng)),
          padding: const EdgeInsets.all(48),
        ),
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.markerColor ?? Theme.of(context).colorScheme.primary;
    final center = widget.initialCenter?.latLng ??
        (widget.markers.isNotEmpty
            ? widget.markers.first.point.latLng
            : LaniMapDefaults.centerLatLng);

    final map = FlutterMap(
      mapController: _controller,
      options: MapOptions(
        initialCenter: center,
        initialZoom: widget.initialZoom,
        minZoom: LaniMapDefaults.minZoom,
        maxZoom: LaniMapDefaults.maxZoom,
        interactionOptions: InteractionOptions(
          flags: widget.interactive
              ? InteractiveFlag.all & ~InteractiveFlag.rotate
              : InteractiveFlag.none,
        ),
      ),
      children: [
        LaniOsmTiles.layer(
          userAgentPackageName: widget.userAgentPackageName,
        ),
        MarkerLayer(
          markers: [
            for (var i = 0; i < widget.markers.length; i++)
              Marker(
                point: widget.markers[i].point.latLng,
                width: 40,
                height: 40,
                child: GestureDetector(
                  onTap: widget.markers[i].onTap,
                  child: Icon(
                    widget.markers[i].icon ?? Icons.location_on,
                    color: widget.markers[i].color ?? accent,
                    size: 36,
                  ),
                ),
              ),
          ],
        ),
        LaniOsmTiles.attribution(),
      ],
    );

    final clipped = ClipRRect(
      borderRadius: widget.borderRadius,
      child: Stack(
        fit: StackFit.expand,
        children: [
          map,
          if (!_cacheReady)
            ColoredBox(
              color: Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest
                  .withValues(alpha: 0.35),
            ),
        ],
      ),
    );

    if (widget.height != null) {
      return SizedBox(
        height: widget.height,
        width: double.infinity,
        child: clipped,
      );
    }
    return clipped;
  }
}
