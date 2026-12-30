import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/features/counter/counter.dart';
import 'package:lanicenter_supplier/features/counter/counter_role.dart';
import 'package:lanicenter_supplier/features/counter/day/close_day_screen.dart';
import 'package:lanicenter_supplier/features/counter/day/open_day_screen.dart';
import 'package:lanicenter_supplier/features/counter/money/counter_money.dart';
import 'package:lanicenter_supplier/features/counter/sale/pay_sheet.dart';
import 'package:lanicenter_supplier/features/counter/sale/sale_draft.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/screens/barcode_scanner_screen.dart';
import 'package:lanicenter_supplier/widgets/lani_native_glass.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';
import 'package:lanicenter_supplier/widgets/supplier_counter_motion.dart';
import 'package:lani_design/lani_design.dart';

const _favorites = <CounterProduct>[
  CounterProduct(
    id: 'fav-tea',
    nameCkb: 'چا',
    nameEn: 'Tea',
    nameAr: 'شاي',
    priceIqd: 100000,
    stock: 12,
  ),
  CounterProduct(
    id: 'fav-bread',
    nameCkb: 'نان',
    nameEn: 'Bread',
    nameAr: 'خبز',
    priceIqd: 1500,
    stock: 40,
  ),
  CounterProduct(
    id: 'fav-oil',
    nameCkb: 'ڕۆن',
    nameEn: 'Oil',
    nameAr: 'زيت',
    priceIqd: 2500000,
    stock: 0,
  ),
];

class CounterScreen extends ConsumerStatefulWidget {
  const CounterScreen({super.key});

  @override
  ConsumerState<CounterScreen> createState() => _CounterScreenState();
}

class _CounterScreenState extends ConsumerState<CounterScreen> {
  var _closing = false;

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final counter = ref.watch(counterProvider);
    final lang = ref.watch(localeProvider).code;
    return Scaffold(
      backgroundColor: LaniOcean.canvas,
      body: Column(
        children: [
          SellerTopBar(title: strings.tr('counter_title'), showBack: true),
          Expanded(child: _body(strings, counter, lang)),
        ],
      ),
    );
  }

  Widget _body(AsyncValue<AppStrings> strings, CounterState counter, String lang) {
    late final Object paneKey;
    late final Widget pane;
    if (!counter.ready) {
      paneKey = 'skeleton';
      pane = const _CounterSkeleton();
    } else if (!counterCanSell(counter.role)) {
      paneKey = 'locked';
      pane = LaniEmptyBody(
        message: strings.tr('counter_not_role'),
        icon: FLucideIcons.lock,
      );
    } else if (counter.day == null) {
      paneKey = 'open-day';
      pane = const OpenDayScreen();
    } else if (_closing && counterCanClose(counter.role)) {
      paneKey = 'close-day';
      pane = CloseDayScreen(onDone: () => setState(() => _closing = false));
    } else if (counter.error.isNotEmpty && counter.products.isEmpty) {
      paneKey = 'error';
      pane = LaniErrorBody(
        message: strings.tr('counter_load_failed'),
        retryLabel: strings.tr('retry'),
        onRetry: () => ref.read(counterProvider.notifier).refreshCatalog(),
      );
    } else {
      paneKey = 'till';
      pane = _Till(lang: lang, onClose: () => setState(() => _closing = true));
    }
    return SupplierMotionPane(paneKey: paneKey, child: pane);
  }
}

class _Till extends ConsumerWidget {
  const _Till({required this.lang, required this.onClose});

  final String lang;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final start = _StartPane(lang: lang);
        final center = _SalePane(lang: lang);
        final end = _PayPane(lang: lang, onClose: onClose);
        if (constraints.maxWidth < 900) {
          return Column(
            children: [
              start,
              Expanded(child: center),
              end,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 280, child: start),
            Expanded(child: center),
            SizedBox(width: 300, child: end),
          ],
        );
      },
    );
  }
}

class _StartPane extends ConsumerWidget {
  const _StartPane({required this.lang});

  final String lang;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final counter = ref.watch(counterProvider);
    final results = counter.query.trim().isEmpty ? const <CounterProduct>[] : counter.visible;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: SupplierGlassSearchField(
                  label: strings.tr('counter_search'),
                  localeCode: lang,
                  onChanged: ref.read(counterProvider.notifier).setQuery,
                ),
              ),
              const SizedBox(width: 8),
              LaniPrimaryIconButton(
                icon: FLucideIcons.scanBarcode,
                onPress: () async {
                  final code = await scanProductBarcode(
                    context,
                    title: strings.tr('counter_scan'),
                  );
                  if (code == null || code.isEmpty) return;
                  ref.read(counterProvider.notifier).setQuery(code);
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 88,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _favorites.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final product = _favorites[index];
                return SizedBox(
                  width: 140,
                  child: LaniTapScale(
                    onTap: () => ref.read(counterProvider.notifier).addProduct(product, lang),
                    child: LaniPanel(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.nameFor(lang),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            product.stock <= 0
                                ? strings.tr('counter_out')
                                : CounterMoney.phrase(product.priceIqd, lang),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: product.stock <= 0
                                  ? LaniOcean.danger
                                  : LaniSupplier.primary,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (counter.loadingCatalog && counter.products.isEmpty)
            const Padding(
              padding: EdgeInsetsDirectional.only(top: 12),
              child: _CounterSkeleton(),
            ),
          SupplierMotionReveal(
            visible: results.isNotEmpty,
            child: SizedBox(
              height: 180,
              child: SupplierMotionSwap(
                id: results.map((product) => product.id).join(','),
                child: ListView.builder(
                  itemCount: results.length,
                  itemBuilder: (context, index) {
                    final product = results[index];
                    final out = product.stock <= 0;
                    return LaniTapScale(
                      onTap: () => ref
                          .read(counterProvider.notifier)
                          .addProduct(product, lang),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.symmetric(
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                product.nameFor(lang),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              out
                                  ? strings.tr('counter_out')
                                  : CounterMoney.phrase(product.priceIqd, lang),
                              style: TextStyle(
                                color: out
                                    ? LaniOcean.danger
                                    : LaniSupplier.primary,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SalePane extends ConsumerWidget {
  const _SalePane({required this.lang});

  final String lang;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final lines = ref.watch(counterProvider).lines;
    return SupplierTicketList(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
      empty: LaniEmptyBody(
        message: strings.tr('counter_empty'),
        icon: FLucideIcons.shoppingBasket,
      ),
      children: [
        for (final line in lines)
          LaniPanel(
            key: ValueKey(line.productId),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        line.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    LaniPrimaryIconButton(
                      icon: FLucideIcons.stickyNote,
                      size: 32,
                      iconSize: 16,
                      onPress: () => _editNote(context, ref, line),
                    ),
                    const SizedBox(width: 4),
                    LaniPrimaryIconButton(
                      icon: FLucideIcons.trash2,
                      size: 32,
                      iconSize: 16,
                      onPress: () =>
                          ref.read(counterProvider.notifier).setQty(line.productId, 0),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SupplierAnimatedMoneyText(
                  text: line.outOfStock
                      ? strings.tr('counter_out')
                      : CounterMoney.phrase(line.lineIqd, lang),
                  style: TextStyle(
                    color: line.outOfStock ? LaniOcean.danger : LaniOcean.ink2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SupplierMotionReveal(
                  visible: line.note.isNotEmpty,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(top: 6),
                    child: Text(line.note, style: const TextStyle(fontSize: 13)),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    LaniPrimaryIconButton(
                      icon: FLucideIcons.minus,
                      size: 36,
                      iconSize: 16,
                      onPress: () => ref
                          .read(counterProvider.notifier)
                          .setQty(line.productId, line.qty - 1),
                    ),
                    Padding(
                      padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
                      child: SupplierAnimatedQty(qty: line.qty),
                    ),
                    LaniPrimaryIconButton(
                      icon: FLucideIcons.plus,
                      size: 36,
                      iconSize: 16,
                      onPress: line.outOfStock
                          ? null
                          : () => ref
                              .read(counterProvider.notifier)
                              .setQty(line.productId, line.qty + 1),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _editNote(BuildContext context, WidgetRef ref, SaleLine line) async {
    final controller = TextEditingController(text: line.note);
    final strings = ref.read(stringsProvider);
    await showLaniSheet<void>(
      context: context,
      title: strings.tr('counter_line_note'),
      expandBody: false,
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LaniTextField(label: strings.tr('counter_note'), controller: controller),
              const SizedBox(height: 12),
              LaniPrimaryButton(
                label: strings.tr('saved'),
                onPress: () {
                  ref.read(counterProvider.notifier).setLineNote(line.productId, controller.text);
                  Navigator.of(sheetContext).pop();
                },
              ),
            ],
          ),
        );
      },
    );
    controller.dispose();
  }
}

class _PayPane extends ConsumerWidget {
  const _PayPane({required this.lang, required this.onClose});

  final String lang;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final counter = ref.watch(counterProvider);
    final pending = supplierPendingSyncCount(counter);
    final showSyncPill = counter.notice == 'queued' || pending > 0;
    return Material(
      color: LaniOcean.surface,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SupplierCounterSyncPill(
              visible: showSyncPill,
              count: pending > 0 ? pending : null,
              label: strings.tr('counter_queued'),
            ),
            SupplierAnimatedMoneyText(
              text: CounterMoney.phrase(counter.totalIqd, lang),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 16),
            LaniPrimaryButton(
              label: strings.tr('counter_pay'),
              onPress: counter.busy || counter.payBlocked
                  ? null
                  : () => showCounterPaySheet(context, ref),
            ),
            if (counterCanClose(counter.role))
              Align(
                alignment: AlignmentDirectional.center,
                child: LaniTapScale(
                  onTap: onClose,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    child: Text(
                      strings.tr('counter_close'),
                      style: const TextStyle(
                        color: LaniSupplier.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CounterSkeleton extends StatelessWidget {
  const _CounterSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 16),
      children: [
        for (var i = 0; i < 5; i++)
          Container(
            height: 72,
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: LaniOcean.surface,
              borderRadius: BorderRadius.circular(20),
              boxShadow: LaniSurfaces.elevationSoft,
            ),
          ),
      ],
    );
  }
}
