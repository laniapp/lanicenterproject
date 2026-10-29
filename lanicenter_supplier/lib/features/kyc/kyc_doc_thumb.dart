import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';

class KycDocThumbRow extends StatelessWidget {
  const KycDocThumbRow({
    super.key,
    required this.label,
    required this.done,
    this.rejectReason,
    this.previewBytes,
    required this.onCapture,
    required this.replaceLabel,
  });

  final String label;
  final bool done;
  final String? rejectReason;
  final Uint8List? previewBytes;
  final VoidCallback? onCapture;
  final String replaceLabel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (previewBytes != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    previewBytes!,
                    width: 72,
                    height: 48,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 10),
              ] else if (done)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Icon(
                    FLucideIcons.circleCheck,
                    color: LaniColors.primary,
                    size: 22,
                  ),
                ),
              Expanded(
                child: Text(
                  done ? '✓ $label' : label,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          if ((rejectReason ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                rejectReason!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 12,
                ),
              ),
            ),
          const SizedBox(height: 6),
          LaniOutlineButton(
            label: done ? replaceLabel : label,
            onPress: onCapture,
          ),
        ],
      ),
    );
  }
}
