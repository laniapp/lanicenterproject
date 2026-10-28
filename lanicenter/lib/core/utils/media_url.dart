import 'package:lanicenter/core/constants/api_constants.dart';

/// Absolute URL for storefront media (product images, uploads, CDN paths).
String resolveMediaUrl(String? path) {
  final raw = (path ?? '').trim();
  if (raw.isEmpty) return '';
  // Protocol-relative CDN URLs.
  if (raw.startsWith('//')) return 'https:$raw';
  if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;

  final base = Uri.parse(ApiConstants.baseUrl);
  final origin =
      '${base.scheme}://${base.host}${base.hasPort ? ':${base.port}' : ''}';

  // Common storefront shapes: "/uploads/…", "uploads/…", "media/…".
  var p = raw;
  if (p.startsWith('file://')) {
    p = p.replaceFirst(RegExp(r'^file://'), '');
  }
  // Strip accidental API host duplicates: "https://api…/https://cdn…"
  final nested = RegExp(r'https?://', caseSensitive: false).allMatches(p);
  if (nested.length > 1) {
    final last = nested.last;
    return p.substring(last.start);
  }
  if (p.startsWith('/')) return '$origin$p';
  return '$origin/$p';
}
