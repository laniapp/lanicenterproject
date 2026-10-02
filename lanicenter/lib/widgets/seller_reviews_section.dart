// File: lib/widgets/seller_reviews_section.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/marketplace_api.dart';
import 'package:lanicenter/widgets/auth_guard.dart';
import 'package:lanicenter/widgets/review_rating_sheet.dart';

class SellerReviewsSection extends ConsumerStatefulWidget {
  const SellerReviewsSection({super.key, required this.sellerId});

  final String sellerId;

  @override
  ConsumerState<SellerReviewsSection> createState() =>
      _SellerReviewsSectionState();
}

class _SellerReviewsSectionState extends ConsumerState<SellerReviewsSection> {
  bool _loading = true;
  String? _error;
  String _sellerName = '';
  double? _avg;
  int _count = 0;
  bool _canReview = false;
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant SellerReviewsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sellerId != widget.sellerId) _load();
  }

  Future<void> _load() async {
    final id = widget.sellerId.trim();
    if (id.isEmpty) {
      setState(() {
        _loading = false;
        _error = null;
        _items = const [];
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await MarketplaceApi(ref.read(apiClientProvider).dio)
          .sellerReviews(id);
      if (!mounted) return;
      setState(() {
        _sellerName = '${data['sellerName'] ?? ''}';
        final avg = data['ratingAvg'];
        _avg = avg is num ? avg.toDouble() : double.tryParse('$avg');
        _count = (data['reviewCount'] is num)
            ? (data['reviewCount'] as num).toInt()
            : 0;
        _canReview = data['canReview'] == true;
        _items = (data['items'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = ApiErrors.message(e, ref.read(stringsProvider).valueOrNull);
      });
    }
  }

  Future<void> _write() async {
    final s = ref.read(stringsProvider);
    final ok = await requireAuth(context, ref, reason: s.tr('auth_review'));
    if (!ok || !mounted) return;
    await _load();
    if (!mounted) return;
    if (!_canReview) {
      showLaniErrorToast(context, s.tr('err_review_not_purchased'));
      return;
    }

    final draft = await showReviewRatingSheet(
      context,
      strings: s,
      titleKey: 'seller_reviews_title',
    );
    if (draft == null || !mounted) return;
    try {
      await MarketplaceApi(ref.read(apiClientProvider).dio).upsertSellerReview(
        sellerId: widget.sellerId,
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
                s.tr('seller_reviews_title'),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
            ),
            LaniSpringTap(
              onTap: _loading ? null : _write,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  s.tr('rate_seller'),
                  style: const TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (_sellerName.isNotEmpty)
          Text(
            _sellerName,
            style: const TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
          ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(child: FCircularProgress(size: .sm)),
          )
        else if (_error != null)
          Text(_error!, style: const TextStyle(color: LaniColors.danger))
        else ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(FLucideIcons.star, color: kLaniStar, size: 20),
              const SizedBox(width: 4),
              Text(
                _avg == null ? '—' : _avg!.toStringAsFixed(1),
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
              const SizedBox(width: 8),
              Text(
                s.tr('reviews_count', {'count': '$_count'}),
                style: const TextStyle(color: LaniColors.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_items.isEmpty)
            Text(
              s.tr('seller_reviews_empty'),
              style: const TextStyle(color: LaniColors.textMuted),
            )
          else
            ..._items.take(5).map((r) {
              final rating = (r['rating'] is num)
                  ? (r['rating'] as num).toInt()
                  : int.tryParse('${r['rating']}') ?? 0;
              final comment = '${r['comment'] ?? ''}'.trim();
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        LaniStarRow(rating: rating, size: 14),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${r['buyerName'] ?? ''}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (comment.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(comment, style: const TextStyle(fontSize: 13)),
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
