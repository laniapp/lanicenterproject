import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';

/// Warm gold for ratings (not brand sky — stars must read as filled/empty).
const Color kLaniStar = LaniOcean.star;

/// Interactive 1–5 star row.
class LaniStarPicker extends StatelessWidget {
  const LaniStarPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.size = 36,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var n = 1; n <= 5; n++)
          LaniSpringTap(
            onTap: () {
              HapticFeedback.selectionClick();
              onChanged(n);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: AnimatedScale(
                scale: n <= value ? 1.0 : 0.92,
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOut,
                child: Icon(
                  FLucideIcons.star,
                  size: size,
                  color: n <= value
                      ? kLaniStar
                      : LaniOcean.muted.withValues(alpha: 0.55),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Compact read-only stars for review lists / summary chips.
class LaniStarRow extends StatelessWidget {
  const LaniStarRow({
    super.key,
    required this.rating,
    this.size = 16,
  });

  final int rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    final r = rating.clamp(0, 5);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 5; i++)
          Icon(
            FLucideIcons.star,
            size: size,
            color: i < r ? kLaniStar : LaniOcean.muted.withValues(alpha: 0.55),
          ),
      ],
    );
  }
}

class ReviewDraft {
  const ReviewDraft({required this.rating, required this.comment});
  final int rating;
  final String comment;
}

/// Polished write-review bottom sheet (Ocean chrome).
Future<ReviewDraft?> showReviewRatingSheet(
  BuildContext context, {
  required AsyncValue<AppStrings> strings,
  String? titleKey,
}) {
  final s = strings;
  var rating = 0;
  final comment = TextEditingController();

  return showLaniFormSheet<ReviewDraft>(
    context: context,
    title: Text(s.tr(titleKey ?? 'write_review')),
    maxHeightFactor: 0.72,
    body: (ctx, setLocal) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            s.softMin(
              'review_rate_hint',
              'Tap a star to rate',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 13,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 14),
          LaniStarPicker(
            value: rating,
            onChanged: (n) => setLocal(() => rating = n),
          ),
          const SizedBox(height: 6),
          AnimatedOpacity(
            opacity: rating > 0 ? 1 : 0,
            duration: const Duration(milliseconds: 160),
            child: Text(
              rating > 0 ? '$rating / 5' : ' ',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 14),
          LaniTextField(
            controller: comment,
            label: s.tr('review_comment'),
            hint: s.softMin(
              'review_comment_hint',
              'Share your experience (optional)',
            ),
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
          ),
        ],
      );
    },
    actions: (ctx, _) => [
      LaniDialogActions(
        secondaryLabel: s.tr('profile_cancel'),
        primaryLabel: s.tr('submit_review'),
        onSecondary: () => Navigator.of(ctx).pop(),
        onPrimary: rating < 1
            ? null
            : () {
                HapticFeedback.lightImpact();
                Navigator.of(ctx).pop(
                  ReviewDraft(
                    rating: rating,
                    comment: comment.text.trim(),
                  ),
                );
              },
      ),
    ],
  ).whenComplete(comment.dispose);
}
