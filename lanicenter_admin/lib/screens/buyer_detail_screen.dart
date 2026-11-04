import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lanicenter_admin/core/utils/api_errors.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/l10n/status_labels.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/widgets/admin_page.dart';
import 'package:lanicenter_admin/widgets/async_body.dart';

final buyerDetailProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, id) {
  return ref.watch(platformApiProvider).getBuyer(id);
});

class BuyerDetailScreen extends ConsumerWidget {
  const BuyerDetailScreen({super.key, required this.buyerId});

  final String buyerId;

  Future<void> _setActive(
    BuildContext context,
    WidgetRef ref,
    bool isActive,
  ) async {
    final s = ref.read(stringsProvider).valueOrNull;
    String? reason;
    if (!isActive) {
      final ctrl = TextEditingController();
      final ok = await showAppFormSheetSave(
        context: context,
        title: Text(s?.tr('ban_buyer') ?? 'Ban buyer'),
        cancelLabel: s?.tr('cancel') ?? 'Cancel',
        saveLabel: s?.tr('save') ?? 'Save',
        body: (ctx, _) => LaniTextField(
          controller: ctrl,
          label: s?.tr('suspend_reason') ?? 'Reason',
        ),
      );
      if (ok != true) return;
      reason = ctrl.text.trim();
    }
    try {
      await ref.read(platformApiProvider).setBuyerActive(
            buyerId,
            isActive: isActive,
            reason: reason,
          );
      ref.invalidate(buyerDetailProvider(buyerId));
      if (context.mounted) {
        ApiErrors.showMessage(context, s?.tr('toast_saved') ?? 'Saved');
      }
    } catch (e) {
      if (context.mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _copy(BuildContext context, WidgetRef ref, String text) async {
    if (text.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text.trim()));
    if (!context.mounted) return;
    final s = ref.read(stringsProvider).valueOrNull;
    ApiErrors.showMessage(context, s?.tr('copied') ?? 'Copied');
  }

  String _formatValue(
    AsyncValue<AppStrings> s,
    String key,
    dynamic value,
    DateFormat df,
  ) {
    if (value == null) return '—';
    if (key == 'isActive') {
      return value == false ? s.tr('status_suspended') : s.tr('status_active');
    }
    if (value is Map) {
      final map = value.cast<String, dynamic>();
      return map.entries
          .map((e) => '${buyerFieldLabel(s, e.key)}: ${e.value}')
          .join(' · ');
    }
    if (value is List) {
      return value.map((e) => '$e').join(' · ');
    }
    final raw = '$value';
    final dt = DateTime.tryParse(raw);
    if (dt != null) {
      return df.format(dt.toLocal());
    }
    return raw.isEmpty ? '—' : raw;
  }

  List<MapEntry<String, dynamic>> _detailEntries(Map<String, dynamic> b) {
    const skip = {'recentOrders'};
    final keys = b.keys.where((k) => !skip.contains(k)).toList()..sort();
    return [for (final k in keys) MapEntry(k, b[k])];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final async = ref.watch(buyerDetailProvider(buyerId));
    final nf = NumberFormat.decimalPattern();
    final df = DateFormat.yMMMd().add_Hm();

    return AdminPage(
      title: s.tr('buyer_detail'),
      nested: true,
      onBack: () => context.go('/buyers'),
      onRefresh: () async => ref.invalidate(buyerDetailProvider(buyerId)),
      child: AsyncBody(
        async: async,
        onRetry: () => ref.invalidate(buyerDetailProvider(buyerId)),
        builder: (b) {
          final active = b['isActive'] != false;
          final phone = '${b['phone'] ?? ''}';
          final email = '${b['email'] ?? ''}';
          final ordersQuery = phone.isNotEmpty
              ? phone
              : ('${b['name'] ?? ''}'.trim().isNotEmpty
                  ? '${b['name']}'
                  : buyerId);
          final orders = (b['recentOrders'] as List? ?? [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          final detailRows = _detailEntries(b);

          return ListView(
            padding: EdgeInsets.zero,
            children: [
              LaniTgSection(
                margin: EdgeInsets.zero,
                children: [
                  for (var i = 0; i < detailRows.length; i++)
                    LaniTgCell(
                      title: buyerFieldLabel(s, detailRows[i].key),
                      subtitle: _formatValue(
                        s,
                        detailRows[i].key,
                        detailRows[i].value,
                        df,
                      ),
                      showDivider: i < detailRows.length - 1,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AdminPillButton(
                    label: s.tr('buyer_view_orders'),
                    onPress: () {
                      LaniMotion.lightHaptic();
                      context.go(
                        '/orders?q=${Uri.encodeQueryComponent(ordersQuery)}',
                      );
                    },
                  ),
                  if (phone.isNotEmpty)
                    AdminPillButton(
                      label: s.tr('copy_phone'),
                      onPress: () => _copy(context, ref, phone),
                    ),
                  if (email.isNotEmpty)
                    AdminPillButton(
                      label: s.tr('copy_email'),
                      onPress: () => _copy(context, ref, email),
                    ),
                  if (active)
                    AdminDestructivePill(
                      label: s.tr('ban_buyer'),
                      onPress: () => _setActive(context, ref, false),
                    )
                  else
                    AdminPillButton(
                      filled: true,
                      label: s.tr('unban_buyer'),
                      onPress: () => _setActive(context, ref, true),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              if (orders.isEmpty)
                Text(s.tr('empty'))
              else
                LaniTgSection(
                  header: s.tr('recent_orders'),
                  margin: EdgeInsets.zero,
                  children: [
                    for (var i = 0; i < orders.length; i++)
                      LaniTgCell(
                        title: () {
                          final id = '${orders[i]['id'] ?? ''}';
                          final short =
                              id.length > 8 ? id.substring(0, 8) : id;
                          return '${orderStatusLabel(s, '${orders[i]['status'] ?? ''}')} · #$short';
                        }(),
                        subtitle: [
                          if ('${orders[i]['paymentMethod'] ?? ''}'.isNotEmpty)
                            paymentMethodLabel(
                              s,
                              '${orders[i]['paymentMethod']}',
                            ),
                          if ('${orders[i]['paymentStatus'] ?? ''}'.isNotEmpty)
                            payStatusLabel(
                              s,
                              '${orders[i]['paymentStatus']}',
                            ),
                          if (DateTime.tryParse('${orders[i]['createdAt']}') !=
                              null)
                            df.format(
                              DateTime.parse('${orders[i]['createdAt']}')
                                  .toLocal(),
                            ),
                        ].where((e) => e.isNotEmpty).join(' / '),
                        trailing: Text(
                          nf.format(
                            ((orders[i]['totalIqd'] as num?)?.toDouble() ?? 0)
                                .round(),
                          ),
                        ),
                        showDivider: i < orders.length - 1,
                        onTap: () {
                          LaniMotion.lightHaptic();
                          context.go('/orders/${orders[i]['id']}');
                        },
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}
