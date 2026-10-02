import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/marketplace_api.dart';

/// Active Lani Live / deals sessions strip on home.
class LiveSessionsRail extends ConsumerStatefulWidget {
  const LiveSessionsRail({super.key});

  @override
  ConsumerState<LiveSessionsRail> createState() => _LiveSessionsRailState();
}

class _LiveSessionsRailState extends ConsumerState<LiveSessionsRail> {
  List<Map<String, dynamic>> _sessions = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await MarketplaceApi(
        ref.read(apiClientProvider).dio,
      ).liveSessions();
      final raw = data['sessions'] as List? ?? const [];
      if (!mounted) return;
      setState(() {
        _sessions = raw
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      });
    } catch (e) {
      debugPrint('[live-sessions] load failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sessions.isEmpty) return const SizedBox.shrink();
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.tr('live_sessions_title'),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 88,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _sessions.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final row = _sessions[i];
                final title = () {
                  switch (lang) {
                    case AppLang.ar:
                      return '${row['titleAr'] ?? row['titleEn'] ?? ''}';
                    case AppLang.ckb:
                    case AppLang.bad:
                    case AppLang.hac:
                      return '${row['titleCkb'] ?? row['titleEn'] ?? ''}';
                    case AppLang.en:
                    case AppLang.kmr:
                      return '${row['titleEn'] ?? ''}';
                  }
                }();
                return LaniTapScale(
                  onTap: () {
                    LaniMotion.lightHaptic();
                    final productId = '${row['productId'] ?? ''}'.trim();
                    if (productId.isEmpty) return;
                    context.push('/product/$productId');
                  },
                  child: Container(
                  width: 220,
                  padding: const EdgeInsets.all(12),
                  decoration: LaniSurfaces.card(
                    color: Theme.of(context)
                        .colorScheme
                        .primaryContainer
                        .withValues(alpha: 0.55),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(FLucideIcons.radio, size: 18, color: LaniOcean.primary),
                          const SizedBox(width: 6),
                          Text(
                            s.tr('live_badge'),
                            style: const TextStyle(
                              color: LaniOcean.primary,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        title.isEmpty ? s.tr('live_sessions_title') : title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
