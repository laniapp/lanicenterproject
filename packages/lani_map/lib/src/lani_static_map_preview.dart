import 'package:flutter/material.dart';

import 'geo_point.dart';
import 'lani_map_view.dart';
import 'map_constants.dart';

/// Compact in-app map preview for cards / detail panels (no external launcher).
class LaniStaticMapPreview extends StatelessWidget {
  const LaniStaticMapPreview({
    super.key,
    required this.point,
    this.height = LaniMapDefaults.previewHeight,
    @Deprecated('External maps removed — in-app only') this.openLabel,
    @Deprecated('External maps removed — in-app only') this.showOpenButton = false,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    this.markerColor,
    this.queryFallback,
    this.onTap,
  });

  final GeoPoint point;
  final double height;
  final String? openLabel;
  final bool showOpenButton;
  final BorderRadius borderRadius;
  final Color? markerColor;
  final String? queryFallback;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final map = LaniMapView(
      markers: [LaniMapMarker(point: point)],
      initialCenter: point,
      initialZoom: 15,
      height: height,
      interactive: true,
      fitBounds: false,
      borderRadius: borderRadius,
      markerColor: markerColor,
    );
    if (onTap == null) return map;
    return GestureDetector(onTap: onTap, child: map);
  }
}
