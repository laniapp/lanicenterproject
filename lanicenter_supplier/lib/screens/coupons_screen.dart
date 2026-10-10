import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/money/lani_money.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/models/catalog_extra.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';
import 'package:lanicenter_supplier/widgets/phone_verify_gate.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';

final couponsProvider = FutureProvider.autoDispose<List<CouponItem>>((ref) {
  return ref.watch(sellerApiProvider).listCoupons();
});

class CouponsScreen extends ConsumerWidget {
  const CouponsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(couponsProvider);
    final money = ref.watch(moneyDisplayProvider);
    final canWrite = ref.watch(authProvider).user?.canAdmin == true;

    return FScaffold(
      header: SellerTopBar(
        showBack: true,
        title: strings.tr('coupons'),
        extraActions: [
          if (canWrite)
            FHeaderAction(
              semanticsTooltip: strings.tr('add_coupon'),
              onPress: () => _openEditor(context, ref),
              icon: const Icon(FLucideIcons.plus),
            ),
        ],
      ),
      childPad: false,
      child: RefreshIndicator(
        color: LaniColors.primary,
        onRefresh: () async => ref.invalidate(couponsProvider),
        child: AsyncBody(
          async: async,
          onRetry: () => ref.invalidate(couponsProvider),
          builder: (items) {
            if (items.isEmpty) {
              return EmptyState(
                lottie: LaniLottieAsset.emptyBox,
                messageKey: 'coupons_empty',
                actionLabel: canWrite ? strings.tr('add_coupon') : null,
                onAction: canWrite ? () => _openEditor(context, ref) : null,
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                LaniTgSection(
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Builder(
                          builder: (context) {
                            final c = items[i];
                            final typeLabel = c.type == 'FIXED_IQD'
                                ? strings.tr('coupon_fixed')
                                : strings.tr('coupon_percent');
                            final valueLabel = c.type == 'FIXED_IQD'
                                ? money.format(LaniMoney.asNum(c.value))
                                : '${c.value}%';
                            final meta = [
                              valueLabel,
                              if (c.minOrderIqd > 0)
                                '${strings.tr('min_order')}: ${money.format(LaniMoney.asNum(c.minOrderIqd))}',
                              if (c.maxUses != null)
                                '${strings.tr('max_uses')}: ${c.maxUses}',
                              if (c.endsAt != null)
                                '${strings.tr('coupon_ends_at')}: ${_fmtDate(c.endsAt!)}',
                            ].join(' · ');
                            return LaniTgCell(
                              title: c.code,
                              subtitle: meta,
                              leading: Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: laniToneBg(
                                    c.isActive
                                        ? LaniTone.success
                                        : LaniTone.muted,
                                  ),
                                  borderRadius: BorderRadius.circular(22),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  FLucideIcons.ticketPercent,
                                  color: laniToneFg(
                                    c.isActive
                                        ? LaniTone.success
                                        : LaniTone.muted,
                                  ),
                                  size: 22,
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  LaniStatusBadge(
                                    label: typeLabel,
                                    tone: c.type == 'FIXED_IQD'
                                        ? LaniTone.primary
                                        : LaniTone.warning,
                                  ),
                                  if (canWrite)
                                    LaniSwitch(
                                      value: c.isActive,
                                      onChange: (v) async {
                                        if (!ensurePhoneVerified(
                                          context,
                                          ref,
                                        )) {
                                          return;
                                        }
                                        try {
                                          await ref
                                              .read(sellerApiProvider)
                                              .updateCoupon(c.id, {
                                            'isActive': v,
                                          });
                                          ref.invalidate(couponsProvider);
                                        } catch (e) {
                                          if (context.mounted) {
                                            ApiErrors.showSnack(
                                              context,
                                              ref,
                                              e,
                                            );
                                          }
                                        }
                                      },
                                    ),
                                ],
                              ),
                              onTap: canWrite
                                  ? () => _openEditor(
                                        context,
                                        ref,
                                        existing: c,
                                      )
                                  : null,
                              showDivider: i < items.length - 1,
                            );
                          },
                        ),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  static String _fmtDate(DateTime d) {
    final local = d.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  Future<void> _openEditor(
    BuildContext context,
    WidgetRef ref, {
    CouponItem? existing,
  }) async {
    if (!ensurePhoneVerified(context, ref)) return;
    final strings = ref.read(stringsProvider);
    final isEdit = existing != null;
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final valueCtrl = TextEditingController(
      text: existing == null ? '' : '${existing.value}',
    );
    final minCtrl = TextEditingController(
      text: '${existing?.minOrderIqd ?? 0}',
    );
    final maxCtrl = TextEditingController(
      text: existing?.maxUses == null ? '' : '${existing!.maxUses}',
    );
    var type = existing?.type == 'FIXED_IQD' ? 'FIXED_IQD' : 'PERCENT';
    var isActive = existing?.isActive ?? true;
    DateTime? endsAt = existing?.endsAt;

    final saved = await showAppFormSheetSave(
      context: context,
      title: Text(
        isEdit ? strings.tr('edit_coupon') : strings.tr('add_coupon'),
      ),
      cancelLabel: strings.tr('cancel'),
      saveLabel: strings.tr('save'),
      body: (ctx, setLocal) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LaniTextField(
            controller: codeCtrl,
            enabled: !isEdit,
            label: strings.tr('coupon_code'),
          ),
          const LaniFieldGap(),
          if (!isEdit) ...[
            Text(
              strings.tr('coupon_type'),
              style: Theme.of(ctx).textTheme.labelMedium,
            ),
            const SizedBox(height: 8),
            LaniChoiceGroup(
              children: [
                LaniFilterChip(
                  label: strings.tr('coupon_percent'),
                  selected: type == 'PERCENT',
                  onSelected: (_) => setLocal(() => type = 'PERCENT'),
                ),
                LaniFilterChip(
                  label: strings.tr('coupon_fixed'),
                  selected: type == 'FIXED_IQD',
                  onSelected: (_) => setLocal(() => type = 'FIXED_IQD'),
                ),
              ],
            ),
            const LaniFieldGap(),
            LaniTextField(
              controller: valueCtrl,
              keyboardType: TextInputType.number,
              label: strings.tr('coupon_value'),
            ),
            const LaniFieldGap(),
          ] else ...[
            LaniTgCell(
              title: strings.tr('coupon_type'),
              subtitle: type == 'FIXED_IQD'
                  ? strings.tr('coupon_fixed')
                  : strings.tr('coupon_percent'),
              showDivider: false,
              trailing: const SizedBox.shrink(),
            ),
            const LaniFieldGap(),
            LaniTgCell(
              title: strings.tr('coupon_value'),
              subtitle: type == 'FIXED_IQD'
                  ? '${existing.value} IQD'
                  : '${existing.value}%',
              showDivider: false,
              trailing: const SizedBox.shrink(),
            ),
            const LaniFieldGap(),
          ],
          LaniTextField(
            controller: minCtrl,
            keyboardType: TextInputType.number,
            label: strings.tr('min_order'),
          ),
          const LaniFieldGap(),
          LaniTextField(
            controller: maxCtrl,
            keyboardType: TextInputType.number,
            label: strings.tr('max_uses'),
            hint: '—',
          ),
          const LaniFieldGap(),
          LaniTgCell(
            title: strings.tr('coupon_ends_at'),
            subtitle: endsAt == null ? '—' : _fmtDate(endsAt!),
            showDivider: false,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (endsAt != null)
                  LaniBarIcon(
                    tooltip: strings.tr('clear'),
                    icon: FLucideIcons.x,
                    padding: const EdgeInsets.all(4),
                    onTap: () => setLocal(() => endsAt = null),
                  ),
                LaniBarIcon(
                  tooltip: strings.tr('coupon_ends_at'),
                  icon: FLucideIcons.calendar,
                  padding: const EdgeInsets.all(4),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: endsAt?.toLocal() ??
                          DateTime.now().add(const Duration(days: 30)),
                      firstDate: DateTime.now()
                          .subtract(const Duration(days: 1)),
                      lastDate:
                          DateTime.now().add(const Duration(days: 365 * 5)),
                    );
                    if (picked != null) {
                      setLocal(() => endsAt = picked);
                    }
                  },
                ),
              ],
            ),
          ),
          LaniSwitchTile(
            title: strings.tr('enabled'),
            value: isActive,
            onChange: (v) => setLocal(() => isActive = v),
          ),
        ],
      ),
    );
    if (saved != true) return;

    try {
      final api = ref.read(sellerApiProvider);
      final minOrder = int.tryParse(minCtrl.text.trim()) ?? 0;
      final maxRaw = maxCtrl.text.trim();
      final maxUses =
          maxRaw.isEmpty ? null : int.tryParse(maxRaw)?.clamp(1, 999999999);

      if (isEdit) {
        await api.updateCoupon(existing.id, {
          'isActive': isActive,
          'minOrderIqd': minOrder,
          'maxUses': ?maxUses,
          'endsAt': endsAt?.toUtc().toIso8601String(),
        });
      } else {
        final code = codeCtrl.text.trim();
        final value = int.tryParse(valueCtrl.text.trim()) ?? 0;
        if (code.length < 2 || value <= 0) {
          if (context.mounted) {
            ApiErrors.showMessage(
              context,
              strings.tr('err_code_value_required'),
            );
          }
          return;
        }
        final endsIso = endsAt?.toUtc().toIso8601String();
        await api.createCoupon({
          'code': code,
          'type': type,
          'value': value,
          'minOrderIqd': minOrder,
          'maxUses': ?maxUses,
          'endsAt': ?endsIso,
          'isActive': isActive,
        });
      }
      ref.invalidate(couponsProvider);
    } catch (e) {
      if (context.mounted) ApiErrors.showSnack(context, ref, e);
    }
  }
}
