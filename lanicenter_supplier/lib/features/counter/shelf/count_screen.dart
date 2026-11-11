import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/features/counter/counter.dart';
import 'package:lanicenter_supplier/features/counter/counter_role.dart';
import 'package:lanicenter_supplier/features/counter/sale/sale_draft.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';
import 'package:lani_design/lani_design.dart';

class ShelfCountScreen extends ConsumerWidget {
  const ShelfCountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
            SellerTopBar(title: strings.tr('counter_shelf'), showBack: true),
            Expanded(child: _body(context, ref, strings, counter, lang)),
          ],
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<AppStrings> strings,
    CounterState counter,
    String lang,
  ) {
    if (!counter.ready || (counter.loadingCatalog && counter.products.isEmpty)) {
      return const _ShelfSkeleton();
    }
    if (counter.role != CounterRole.owner && counter.role != CounterRole.shelf) {
      return LaniEmptyBody(
        message: strings.tr('counter_shelf_only'),
        icon: FLucideIcons.lock,
      );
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
    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 8),
          child: LaniTextField(
            label: strings.tr('counter_search'),
            onChanged: ref.read(counterProvider.notifier).setQuery,
          ),
        ),
        if (counter.notice == 'counted')
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
            child: Text(
              strings.tr('counter_count_saved'),
              style: const TextStyle(color: LaniPos.primary, fontWeight: FontWeight.w700),
            ),
          ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 24),
            itemCount: rows.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final product = rows[index];
              return LaniPanel(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    product.nameFor(lang),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${strings.tr('counter_on_shelf')} ${product.stock}',
                    style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
                  ),
                  onTap: () => _askCount(
                    context,
                    ref,
                    product,
                    lang,
                    strings.tr('counter_count_confirm'),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _askCount(
    BuildContext context,
    WidgetRef ref,
    CounterProduct product,
    String lang,
    String confirmLabel,
  ) {
    return showLaniSheet<void>(
      context: context,
      title: product.nameFor(lang),
      expandBody: false,
      builder: (sheetContext) => _CountPad(
        previous: product.stock,
        confirmLabel: confirmLabel,
        onConfirm: (counted) async {
          await ref.read(counterProvider.notifier).recordCount(product, counted, lang);
          if (sheetContext.mounted) Navigator.of(sheetContext).pop();
        },
      ),
    );
  }
}

class _CountPad extends StatefulWidget {
  const _CountPad({
    required this.previous,
    required this.confirmLabel,
    required this.onConfirm,
  });

  final int previous;
  final String confirmLabel;
  final Future<void> Function(int counted) onConfirm;

  @override
  State<_CountPad> createState() => _CountPadState();
}

class _CountPadState extends State<_CountPad> {
  String _digits = '';
  var _saving = false;

  void _tap(String key) {
    setState(() {
      if (key == 'c') {
        _digits = '';
      } else if (_digits.length < 6) {
        _digits = '$_digits$key';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final counted = int.tryParse(_digits);
    final ready = counted != null && !_saving;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _digits.isEmpty ? '0' : _digits,
            style: const TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.w800,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${widget.previous}',
            style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
          ),
          const Text('Counter Check'),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.6,
            children: [
              for (final key in ['1', '2', '3', '4', '5', '6', '7', '8', '9', 'c', '0'])
                LaniPrimaryButton(
                  label: key == 'c' ? 'C' : key,
                  onPress: _saving ? null : () => _tap(key),
                ),
            ],
          ),
          const SizedBox(height: 12),
          LaniPrimaryButton(
            label: widget.confirmLabel,
            onPress: ready
                ? () async {
                    setState(() => _saving = true);
                    await widget.onConfirm(counted);
                  }
                : null,
          ),
        ],
      ),
    );
  }
}

class _ShelfSkeleton extends StatelessWidget {
  const _ShelfSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 16),
      children: [
        for (var i = 0; i < 6; i++)
          Container(
            height: 64,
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
