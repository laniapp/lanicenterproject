import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/marketplace_api.dart';
import 'package:lanicenter/widgets/auth_guard.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';
import 'package:lanicenter/widgets/lani_buyer_panel.dart';

class LoyaltyScreen extends ConsumerStatefulWidget {
  const LoyaltyScreen({super.key});

  @override
  ConsumerState<LoyaltyScreen> createState() => _LoyaltyScreenState();
}

class _LoyaltyScreenState extends ConsumerState<LoyaltyScreen> {
  Map<String, dynamic>? _loyalty;
  Map<String, dynamic>? _preview;
  String? _error;
  bool _loading = true;

  static String _loyaltyTierLabel(AppStrings? s, String raw) {
    if (s == null) return raw;
    final key = 'loyalty_tier_${raw.toLowerCase()}';
    final label = s.t(key);
    return label == key ? raw : label;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final s = ref.read(stringsProvider);
    final ok = await requireAuth(context, ref, reason: s.tr('auth_loyalty'));
    if (!ok || !mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = MarketplaceApi(ref.read(apiClientProvider).dio);
      final cartTotal =
          ref.read(cartProvider).valueOrNull?.subtotal ?? 0;
      final results = await Future.wait([
        api.loyalty(),
        api.loyaltyEarnPreview(cartTotal: cartTotal),
      ]);
      if (!mounted) return;
      setState(() {
        _loyalty = results[0];
        _preview = results[1];
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = ApiErrors.message(e, s.valueOrNull);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final loyalty = _loyalty?['loyalty'] is Map
        ? Map<String, dynamic>.from(_loyalty!['loyalty'] as Map)
        : _loyalty;

    return LaniPage(
      nested: true,
      title: Text(s.tr('loyalty_title')),
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/profile');
        }
      },
      child: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? ListView(
                children: const [
                  SizedBox(height: 120),
                  PageSkeleton(),
                ],
              )
            : _error != null
                ? ListView(
                    children: [
                      SizedBox(height: 120),
                      Center(child: Text(_error!)),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      LaniStagger(
                        step: const Duration(milliseconds: 50),
                        children: [
                          Text(
                            s.tr('loyalty_tier', {
                              'tier': _loyaltyTierLabel(
                                s.valueOrNull,
                                '${loyalty?['tier'] ?? 'BRONZE'}',
                              ),
                            }),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 22,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            s.tr('loyalty_points', {
                              'points':
                                  '${loyalty?['points'] ?? loyalty?['balance'] ?? 0}',
                            }),
                            style:
                                TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 16),
                          ),
                          Builder(
                            builder: (_) {
                              final pts = int.tryParse(
                                    '${loyalty?['points'] ?? loyalty?['balance'] ?? 0}',
                                  ) ??
                                  0;
                              if (pts > 0) return const SizedBox.shrink();
                              return Padding(
                                padding: const EdgeInsets.only(top: 16),
                                child: LaniBuyerPanel(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        s.tr('loyalty_how_earn_title'),
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        s.tr('loyalty_how_earn_body'),
                                        style: TextStyle(
                                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                                          height: 1.45,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 16),
                          if (_preview != null)
                            LaniTgSection(
                              children: [
                                LaniTgCell(
                                  title: s.tr('loyalty_earn_preview'),
                                  subtitle: s.tr('loyalty_earn_points', {
                                    'points':
                                        '${_preview!['pointsPreview'] ?? 0}',
                                  }),
                                  onTap: null,
                                  showDivider: false,
                                  trailing: const SizedBox.shrink(),
                                ),
                              ],
                            ),
                          const SizedBox(height: 12),
                          Text(
                            s.tr('loyalty_hint'),
                            style:
                                TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.4),
                          ),
                        ],
                      ),
                    ],
                  ),
      ),
    );
  }
}
