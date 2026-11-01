import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/marketplace_api.dart';
import 'package:lanicenter/widgets/auth_guard.dart';

Future<void> showRfqSheet(BuildContext context, WidgetRef ref) async {
  final s = ref.read(stringsProvider);
  final ok = await requireAuth(context, ref, reason: s.tr('auth_rfq'));
  if (!ok || !context.mounted) return;

  final title = TextEditingController();
  final details = TextEditingController();
  final qty = TextEditingController();
  final city = TextEditingController();
  var busy = false;
  String? error;

  await showLaniSheet<void>(
    context: context,
    useSafeArea: true,
    framed: true,
    title: s.tr('rfq_title'),
    expandBody: false,
    mainAxisMaxRatio: 0.88,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setSheet) {
          final bottom = laniSheetBottomInset(ctx);
          return LayoutBuilder(
            builder: (context, constraints) {
              final kb = MediaQuery.viewInsetsOf(context).bottom;
              final screen = MediaQuery.sizeOf(context).height;
              final lifted = constraints.maxHeight.isFinite &&
                  constraints.maxHeight <= screen - kb + 8;
              return Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, bottom + (lifted ? 0 : kb)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.tr('rfq_subtitle'),
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.35),
                ),
                const SizedBox(height: 12),
                LaniTextField(
                  controller: title,
                  label: s.tr('rfq_field_title'),
                ),
                const LaniFieldGap(),
                LaniTextField(
                  controller: details,
                  label: s.tr('rfq_field_details'),
                  maxLines: 5,
                ),
                const LaniFieldGap(),
                LaniFormRow(
                  left: LaniTextField(
                    controller: qty,
                    label: s.tr('quantity'),
                    keyboardType: TextInputType.number,
                  ),
                  right: LaniTextField(
                    controller: city,
                    label: s.tr('governorate'),
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 8),
                  Text(error!, style: TextStyle(color: LaniOcean.danger)),
                ],
                const SizedBox(height: 12),
                LaniPrimaryButton(
                  icon: FLucideIcons.send,
                  label: s.tr('rfq_submit'),
                  onPress: busy
                      ? null
                      : () async {
                          final t = title.text.trim();
                          final d = details.text.trim();
                          if (t.isEmpty || d.isEmpty) {
                            setSheet(() => error = s.tr('rfq_required'));
                            return;
                          }
                          setSheet(() {
                            busy = true;
                            error = null;
                          });
                          try {
                            await MarketplaceApi(ref.read(apiClientProvider).dio)
                                .createRfq(
                              title: t,
                              details: d,
                              qty: int.tryParse(qty.text.trim()),
                              city: city.text.trim().isEmpty
                                  ? null
                                  : city.text.trim(),
                            );
                            if (!ctx.mounted) return;
                            Navigator.pop(ctx);
                            if (context.mounted) {
                              showLaniToast(context, title: s.tr('rfq_sent'));
                            }
                          } catch (e) {
                            setSheet(() {
                              busy = false;
                              error = ApiErrors.message(e, s.valueOrNull);
                            });
                          }
                        },
                ),
              ],
            ),
          );
            },
          );
        },
      );
    },
  );

  title.dispose();
  details.dispose();
  qty.dispose();
  city.dispose();
}
