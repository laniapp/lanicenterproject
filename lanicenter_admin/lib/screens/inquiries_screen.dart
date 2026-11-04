import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/l10n/status_labels.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

final inquiriesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(platformApiProvider).listInquiries();
});

class InquiriesScreen extends ConsumerWidget {
  const InquiriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final async = ref.watch(inquiriesProvider);
    final df = DateFormat.yMMMd().add_Hm();

    return AdminPage(
      title: s.tr('inquiries'),
      onRefresh: () async => ref.invalidate(inquiriesProvider),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaniPanel(
            margin: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.tr('inquiries_support_cta_title'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  s.tr('inquiries_support_cta_body'),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: LaniOcean.muted,
                      ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: LaniPrimaryButton(
                    expand: false,
                    label: s.tr('open_support_desk'),
                    onPress: () => context.go('/support-desk'),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: AsyncBody(
              async: async,
              onRetry: () => ref.invalidate(inquiriesProvider),
              builder: (items) {
                if (items.isEmpty) {
                  return LaniEmptyBody(
                    message: s.tr('inquiries_empty'),
                    lottie: LaniLottieAsset.document,
                    actionLabel: s.tr('open_support_desk'),
                    onAction: () => context.go('/support-desk'),
                  );
                }
                return ListView(
                  padding: const EdgeInsets.only(bottom: 16),
                  children: [
                    LaniTgSection(
                      margin: EdgeInsets.zero,
                      children: [
                        for (var i = 0; i < items.length; i++)
                          LaniFadeRise(
                            delay: Duration(
                              milliseconds: 28 * i.clamp(0, 14),
                            ),
                            child: LaniTgCell(
                              title:
                                  '${items[i]['sellerName'] ?? items[i]['sellerId'] ?? '—'} · ${inquiryStatusLabel(s, '${items[i]['status'] ?? ''}')}',
                              subtitle: [
                                if ((items[i]['city'] ?? '')
                                    .toString()
                                    .isNotEmpty)
                                  '${items[i]['city']}',
                                if ((items[i]['message'] ?? '')
                                    .toString()
                                    .isNotEmpty)
                                  '${items[i]['message']}',
                                if (DateTime.tryParse(
                                      '${items[i]['createdAt']}',
                                    ) !=
                                    null)
                                  df.format(
                                    DateTime.parse('${items[i]['createdAt']}')
                                        .toLocal(),
                                  ),
                              ].join(' · '),
                              leading: Icon(
                                FLucideIcons.mail,
                                color: LaniStaff.primary,
                                size: 22,
                              ),
                              showDivider: i < items.length - 1,
                              onTap: () {
                                LaniMotion.lightHaptic();
                                final msg =
                                    '${items[i]['message'] ?? ''}'.trim();
                                final reply =
                                    '${items[i]['reply'] ?? items[i]['adminReply'] ?? ''}'
                                        .trim();
                                final body = [
                                  if (msg.isNotEmpty) msg,
                                  if (reply.isNotEmpty)
                                    '${s.softMin('reply', 'Reply')}: $reply',
                                ].join('\n\n');
                                showLaniSheet<void>(
                                  context: context,
                                  title:
                                      '${items[i]['sellerName'] ?? items[i]['sellerId'] ?? '—'}',
                                  expandBody: false,
                                  mainAxisMaxRatio: 0.55,
                                  builder: (ctx) => Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      8,
                                      16,
                                      24,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                          inquiryStatusLabel(
                                            s,
                                            '${items[i]['status'] ?? ''}',
                                          ),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          body.isEmpty ? s.tr('empty') : body,
                                          style: const TextStyle(height: 1.4),
                                        ),
                                        if ('${items[i]['phone'] ?? items[i]['sellerPhone'] ?? ''}'
                                            .isNotEmpty) ...[
                                          const SizedBox(height: 8),
                                          Text(
                                            '${s.tr('phone')}: ${items[i]['phone'] ?? items[i]['sellerPhone']}',
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
