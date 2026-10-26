import 'package:lanicenter/core/constants/api_constants.dart';

/// Absolute URL for storefront media (product images, uploads, CDN paths).
String resolveMediaUrl(String? path) {
  final p = (path ?? '').trim();
  if (p.isEmpty) return '';
  if (p.startsWith('http://') || p.startsWith('https://')) return p;
  final base = Uri.parse(ApiConstants.baseUrl);
  final origin =
      '${base.scheme}://${base.host}${base.hasPort ? ':${base.port}' : ''}';
  if (p.startsWith('/')) return '$origin$p';
  return '$origin/$p';
}
