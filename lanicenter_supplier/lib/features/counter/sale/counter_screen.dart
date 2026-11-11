import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/features/counter/counter.dart';
import 'package:lanicenter_supplier/features/counter/counter_role.dart';
import 'package:lanicenter_supplier/features/counter/day/close_day_screen.dart';
import 'package:lanicenter_supplier/features/counter/day/open_day_screen.dart';
import 'package:lanicenter_supplier/features/counter/money/counter_money.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';
import 'package:lani_design/lani_design.dart';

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
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(
          primary: LaniPos.primary,
          onPrimary: LaniPos.onPrimary,
        ),
      ),
      child: Scaffold(
        backgroundColor: LaniOcean.canvas,
        body: Column(
          children: [
            SellerTopBar(title: strings.tr('counter_title'), showBack: true),
            Expanded(child: _body(strings, counter, lang)),
          ],
        ),
      ),
    );
  }

  Widget _body(AsyncValue<AppStrings> strings, CounterState counter, String lang) {
    if (!counter.ready) return const _CounterSkeleton();
    if (!counterCanSell(counter.role)) {
      return LaniEmptyBody(
        message: strings.tr('counter_not_role'),
        icon: FLucideIcons.lock,
      );
    }
    if (counter.day == null) return const OpenDayScreen();
    if (_closing && counterCanClose(counter.role)) {
      return CloseDayScreen(onDone: () => setState(() => _closing = false));
    }
    return _Till(lang: lang, onClose: () => setState(() => _closing = true));
  }
}

class _Till extends ConsumerWidget {
  const _Till({required this.lang, required this.onClose});

  final String lang;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final counter = ref.watch(counterProvider);
    final role = counter.role;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 8),
          child: LaniTextField(
            label: strings.tr('counter_search'),
            onChanged: ref.read(counterProvider.notifier).setQuery,
          ),
        ),
        if (counter.notice == 'queued')
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
            child: Text(
              strings.tr('counter_queued'),
              style: TextStyle(color: LaniPos.primary, fontWeight: FontWeight.w700),
            ),
          ),
        Expanded(child: _catalog(ref, strings, counter)),
        _ticket(ref, strings, counter, role),
      ],
    );
  }

  Widget _catalog(
    WidgetRef ref,
    AsyncValue<AppStrings> strings,
    CounterState counter,
  ) {
    if (counter.loadingCatalog && counter.products.isEmpty) {
      return const _CounterSkeleton();
    }
    if (counter.error.isNotEmpty && counter.products.isEmpty) {
      return LaniErrorBody(
        message: strings.tr('counter_load_failed'),
        retryLabel: strings.tr('retry'),
        onRetry: () => ref.read(counterProvider.notifier).refreshCatalog(),
      );
    }
    final rows = counter.visible;
    if (rows.isEmpty) {
      return LaniEmptyBody(
        message: strings.tr('counter_search_empty'),
        icon: FLucideIcons.search,
      );
    }
    return ListView.builder(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final product = rows[index];
        final out = product.stock <= 0;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: LaniPanel(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.nameFor(lang),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        out
                            ? strings.tr('counter_out')
                            : CounterMoney.phrase(product.priceIqd, lang),
                        style: TextStyle(
                          color: out ? LaniOcean.danger : LaniOcean.ink2,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                LaniPrimaryButton(
                  label: strings.tr('counter_add'),
                  expand: false,
                  onPress: out
                      ? null
                      : () {
                          final fail = ref
                              .read(counterProvider.notifier)
                              .addProduct(product, lang);
                          if (fail == 'out' && context.mounted) {
                            showLaniToast(
                              context,
                              title: strings.tr('counter_out'),
                            );
                          }
                        },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _ticket(
    WidgetRef ref,
    AsyncValue<AppStrings> strings,
    CounterState counter,
    CounterRole role,
  ) {
    return Material(
      color: LaniOcean.surface,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (counter.lines.isEmpty)
              Text(
                strings.tr('counter_empty'),
                style: TextStyle(color: LaniOcean.ink2),
              )
            else
              ...counter.lines.map(
                (line) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          line.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${line.qty}',
                        style: const TextStyle(
                          fontFeatures: [FontFeature.tabularFigures()],
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      LaniPrimaryIconButton(
                        icon: FLucideIcons.minus,
                        size: 32,
                        iconSize: 16,
                        onPress: () => ref
                            .read(counterProvider.notifier)
                            .setQty(line.productId, line.qty - 1),
                      ),
                      const SizedBox(width: 4),
                      LaniPrimaryIconButton(
                        icon: FLucideIcons.plus,
                        size: 32,
                        iconSize: 16,
                        onPress: () => ref
                            .read(counterProvider.notifier)
                            .setQty(line.productId, line.qty + 1),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 4),
            Text(
              CounterMoney.phrase(counter.totalIqd, lang),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 12),
            LaniPrimaryButton(
              label: strings.tr('counter_pay'),
              onPress: counter.busy || counter.lines.isEmpty
                  ? null
                  : () => ref.read(counterProvider.notifier).payCash(),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                TextButton(
                  onPressed: counter.lines.isEmpty
                      ? null
                      : () => ref.read(counterProvider.notifier).hold(),
                  child: Text(strings.tr('counter_hold')),
                ),
                if (counterCanClose(role))
                  TextButton(
                    onPressed: onClose,
                    child: Text(strings.tr('counter_close')),
                  ),
              ],
            ),
            if (counter.held.isNotEmpty)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => ref.read(counterProvider.notifier).resumeHeld(),
                  child: Text(strings.tr('counter_resume')),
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
