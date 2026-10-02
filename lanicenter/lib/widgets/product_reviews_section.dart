// File: lib/widgets/product_reviews_section.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/auth_guard.dart';
import 'package:lanicenter/widgets/review_rating_sheet.dart';

class ProductReviewsSection extends ConsumerStatefulWidget {
  const ProductReviewsSection({
    super.key,
    required this.productId,
    this.onSummary,
  });

  final String productId;

  /// Fires when review summary loads so parents can show a compact rating chip.
  final void Function(double? avg, int count)? onSummary;

  @override
  ConsumerState<ProductReviewsSection> createState() =>
      _ProductReviewsSectionState();
}

class _ProductReviewsSectionState extends ConsumerState<ProductReviewsSection> {
  bool _loading = true;
  String? _error;
  double? _avg;
  int _count = 0;
  bool _canReview = false;
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ref
          .read(catalogServiceProvider)
          .fetchReviews(widget.productId);
      if (!mounted) return;
      setState(() {
        _avg = data.ratingAvg;
        _count = data.reviewCount;
        _canReview = data.canReview;
        _items = data.items;
        _loading = false;
      });
      widget.onSummary?.call(data.ratingAvg, data.reviewCount);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = ApiErrors.message(e, ref.read(stringsProvider).valueOrNull);
      });
      widget.onSummary?.call(null, 0);
    }
  }

  Future<void> _writeReview() async {
    final s = ref.read(stringsProvider);
    final ok = await requireAuth(context, ref, reason: s.tr('auth_review'));
    if (!ok || !mounted) return;

    // Re-check eligibility after login (token now available).
    await _load();
    if (!mounted) return;
    if (!_canReview) {
      showLaniErrorToast(context, s.tr('err_review_not_purchased'));
      return;
    }

    final draft = await showReviewRatingSheet(context, strings: s);
    if (draft == null || !mounted) return;
    try {
      await ref.read(catalogServiceProvider).submitReview(
            widget.productId,
            rating: draft.rating,
            comment: draft.comment,
          );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      showLaniToast(context, title: s.tr('review_saved'));
      await _load();
    } catch (e) {
      if (!mounted) return;
      showLaniErrorToast(context, ApiErrors.message(e, s.valueOrNull));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: Text(
                s.tr('reviews_title'),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
            ),
            LaniSpringTap(
              onTap: _loading ? null : _writeReview,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  s.tr('write_review'),
                  style: const TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (!_loading && !_canReview)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              s.tr('review_need_purchase'),
              style: const TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(child: FCircularProgress(size: .sm)),
          )
        else if (_error != null)
          Text(_error!, style: const TextStyle(color: LaniColors.danger))
        else if (_count == 0 || _items.isEmpty) ...[
          Text(
            s.tr('reviews_empty'),
            style: const TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.4),
          ),
        ] else ...[
          Row(
            children: [
              const Icon(FLucideIcons.star, color: kLaniStar, size: 22),
              const SizedBox(width: 4),
              Text(
                _avg == null ? '—' : _avg!.toStringAsFixed(1),
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
              ),
              const SizedBox(width: 8),
              Text(
                s.tr('reviews_count', {'count': '$_count'}),
                style: const TextStyle(color: LaniColors.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ..._items.take(8).map((r) {
              final rating = (r['rating'] is num)
                  ? (r['rating'] as num).toInt()
                  : int.tryParse('${r['rating']}') ?? 0;
              final comment = '${r['comment'] ?? ''}'.trim();
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        LaniStarRow(rating: rating, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${r['buyerName'] ?? ''}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    if (comment.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        comment,
                        style: const TextStyle(height: 1.35, fontSize: 14),
                      ),
                    ],
                  ],
                ),
              );
            }),
        ],
      ],
    );
  }
}
