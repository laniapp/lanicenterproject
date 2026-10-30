import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'package:lanicenter/core/utils/media_url.dart';
import 'package:lanicenter/widgets/app_network_image.dart';

/// Avatar for buyer profile — local file, data URL, or network.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.source,
    required this.nameFallback,
    this.size = 96,
  });

  final String source;
  final String nameFallback;
  final double size;

  @override
  Widget build(BuildContext context) {
    final src = source.trim();
    if (src.isEmpty) return _initials(context);

    if (src.startsWith('data:image')) {
      try {
        final b64 = src.contains(',') ? src.split(',').last : src;
        final bytes = base64Decode(b64);
        return ClipOval(
          child: Image.memory(
            bytes,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _initials(context),
          ),
        );
      } catch (_) {
        return _initials(context);
      }
    }

    final localFile = _localFile(src);
    if (localFile != null) {
      return ClipOval(
        child: Image.file(
          localFile,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _initials(context),
        ),
      );
    }

    final network = resolveMediaUrl(src);
    if (network.isEmpty) return _initials(context);
    return ClipOval(
      child: AppNetworkImage(
        url: network,
        width: size,
        height: size,
        fit: BoxFit.cover,
        memCacheWidth: (size * 2).round(),
      ),
    );
  }

  /// Device file only. `/uploads/...` is a server path, not a file on the phone.
  File? _localFile(String src) {
    if (src.startsWith('/uploads/') || src.startsWith('/admin/uploads/')) {
      return null;
    }
    final path = src.startsWith('file://')
        ? src.replaceFirst('file://', '')
        : src;
    if (!path.startsWith('/')) return null;
    final file = File(path.split('?').first);
    if (!file.existsSync()) return null;
    return file;
  }

  Widget _initials(BuildContext context) {
    final initial = nameFallback.trim().isNotEmpty
        ? nameFallback.trim()[0].toUpperCase()
        : 'L';
    final scheme = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: scheme.primaryContainer,
      child: Text(
        initial,
        style: TextStyle(
          fontSize: size * 0.34,
          fontWeight: FontWeight.w800,
          color: scheme.primary,
        ),
      ),
    );
  }
}
