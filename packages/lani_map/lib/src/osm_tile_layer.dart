import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cache/flutter_map_cache.dart';
import 'package:http_cache_file_store/http_cache_file_store.dart';
import 'package:path_provider/path_provider.dart';

import 'map_constants.dart';

Future<CacheStore>? _storeFuture;

Future<CacheStore> laniTileCacheStore() {
  return _storeFuture ??= () async {
    final dir = await getApplicationSupportDirectory();
    return FileCacheStore('${dir.path}/lani_osm_tiles');
  }();
}

/// OSM / OpenFreeMap-compatible tiles with 7+ day disk cache + attribution.
class LaniOsmTiles {
  LaniOsmTiles._();

  static Widget attribution() {
    return const SimpleAttributionWidget(
      source: Text('© OpenStreetMap contributors'),
    );
  }

  static Future<void> warmCache() => laniTileCacheStore();

  /// Async tile layer that upgrades from memory to file cache when ready.
  static Widget layer({String? urlTemplate, String? userAgentPackageName}) {
    return _LaniCachedTileLayer(
      urlTemplate: urlTemplate ?? LaniMapDefaults.tileUrlTemplate,
      userAgentPackageName:
          userAgentPackageName ?? LaniMapDefaults.userAgentPackageName,
    );
  }
}

class _LaniCachedTileLayer extends StatefulWidget {
  const _LaniCachedTileLayer({
    required this.urlTemplate,
    required this.userAgentPackageName,
  });

  final String urlTemplate;
  final String userAgentPackageName;

  @override
  State<_LaniCachedTileLayer> createState() => _LaniCachedTileLayerState();
}

class _LaniCachedTileLayerState extends State<_LaniCachedTileLayer> {
  CacheStore _store = MemCacheStore();
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    laniTileCacheStore().then((store) {
      if (!mounted) return;
      setState(() {
        _store = store;
        _ready = true;
      });
    }).catchError((_) {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return TileLayer(
      key: ValueKey('tiles-${_ready ? 'disk' : 'mem'}'),
      urlTemplate: widget.urlTemplate,
      userAgentPackageName: widget.userAgentPackageName,
      maxZoom: LaniMapDefaults.maxZoom,
      minZoom: LaniMapDefaults.minZoom,
      tileProvider: CachedTileProvider(
        maxStale: LaniMapDefaults.tileCacheMaxAge,
        store: _store,
        dio: Dio(
          BaseOptions(
            headers: {'User-Agent': LaniMapDefaults.httpUserAgent},
          ),
        ),
      ),
    );
  }
}
