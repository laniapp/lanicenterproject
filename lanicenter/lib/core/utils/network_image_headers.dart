// File: lib/core/utils/network_image_headers.dart
/// HTTP headers for [CachedNetworkImage] / providers.
///
/// Amazon CDN (`m.media-amazon.com`, `ssl-images-amazon.com`) often returns a
/// 43-byte GIF stub to non-browser clients. Send a normal mobile UA + Accept.
Map<String, String> networkImageHeadersFor(String? url) {
  final u = (url ?? '').toLowerCase();
  final amazon =
      u.contains('media-amazon.com') ||
      u.contains('ssl-images-amazon.com') ||
      u.contains('images-na.ssl-images-amazon') ||
      u.contains('images.amazon.com');
  if (!amazon) return const {};
  return const {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36',
    'Accept': 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
  };
}
