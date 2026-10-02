// File: lib/core/utils/network_image_headers.dart
/// Amazon CDN often returns a 43-byte GIF stub without a browser-like UA.
Map<String, String> networkImageHeadersFor(String? url) {
  final u = (url ?? '').toLowerCase();
  final amazon =
      u.contains('media-amazon.com') ||
      u.contains('ssl-images-amazon.com') ||
      u.contains('images.amazon.com');
  if (!amazon) return const {};
  return const {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36',
    'Accept': 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
  };
}
