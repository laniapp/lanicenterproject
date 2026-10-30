import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/features/id_scan/id_scan_result.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

Future<IdCardPhotos?> showIdCardReviewSheet(
  BuildContext context,
  IdCardPhotos photos,
) {
  return showModalBottomSheet<IdCardPhotos>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: LaniColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _IdCardReviewBody(photos: photos),
  );
}

class _IdCardReviewBody extends ConsumerWidget {
  const _IdCardReviewBody({required this.photos});

  final IdCardPhotos photos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: LaniColors.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            Text(
              strings.tr('id_scan_review_title'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: LaniColors.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              strings.tr('id_scan_review_subtitle'),
              style: const TextStyle(
                fontSize: 13,
                color: LaniColors.textSecondary,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 16),
            _SidePreview(
              label: strings.tr('id_scan_side_front'),
              bytes: photos.frontBytes,
            ),
            const SizedBox(height: 12),
            _SidePreview(
              label: strings.tr('id_scan_side_back'),
              bytes: photos.backBytes,
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: LaniOutlineButton(
                    label: strings.tr('id_scan_retake'),
                    onPress: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: LaniPrimaryButton(
                    label: strings.tr('id_scan_save_photos'),
                    onPress: () => Navigator.of(context).pop(photos),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SidePreview extends StatelessWidget {
  const _SidePreview({required this.label, required this.bytes});

  final String label;
  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: LaniColors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: 85.6 / 54,
            child: bytes.isEmpty
                ? const ColoredBox(color: Color(0x11000000))
                : Image.memory(bytes, fit: BoxFit.cover),
          ),
        ),
      ],
    );
  }
}
