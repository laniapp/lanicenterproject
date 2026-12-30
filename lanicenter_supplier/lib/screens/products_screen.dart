import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lanicenter_supplier/core/constants/api_constants.dart';
import 'package:lanicenter_supplier/core/money/lani_money.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/theme/layout.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/core/utils/network_image_headers.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/models/catalog_extra.dart';
import 'package:lanicenter_supplier/models/product_item.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/providers/live_alarm_provider.dart';
import 'package:lanicenter_supplier/providers/shell_fab_provider.dart';
import 'package:lanicenter_supplier/screens/barcode_scanner_screen.dart';
import 'package:lanicenter_supplier/screens/product_image_editor_screen.dart';
import 'package:lanicenter_supplier/screens/product_images_batch_editor_screen.dart';
import 'package:lanicenter_supplier/services/product_media_recovery.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';
import 'package:lanicenter_supplier/widgets/category_tree_view.dart';
import 'package:lanicenter_supplier/widgets/dynamic_attribute_form.dart';
import 'package:lanicenter_supplier/widgets/phone_verify_gate.dart';
import 'package:lanicenter_supplier/widgets/product_color_picker.dart';
import 'package:lanicenter_supplier/widgets/product_items_editor.dart';
import 'package:lanicenter_supplier/widgets/product_video_player.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';
import 'package:lanicenter_supplier/widgets/video_clip_trimmer.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_providers.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_status_hub.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_telemetry.dart';
import 'package:share_plus/share_plus.dart';

final productsProvider = FutureProvider.autoDispose<ProductsPage>((ref) {
  watchActiveSeller(ref);
  return ref.watch(sellerApiProvider).listProductsPage(
        page: ref.watch(productPageProvider),
        pageSize: ref.watch(productPageSizeProvider),
        search: ref.watch(productSearchProvider),
        availability: ref.watch(productAvailabilityFilterProvider),
        sort: ref.watch(productSortProvider),
      );
});

final productSearchProvider = StateProvider.autoDispose<String>((_) => '');
final productAvailabilityFilterProvider =
    StateProvider.autoDispose<String>((_) => 'ALL'); // ALL | IN_STOCK | OUT | HIDDEN
final productSortProvider =
    StateProvider.autoDispose<String>((_) => 'name:asc'); // field:asc|desc
final productPageProvider = StateProvider.autoDispose<int>((_) => 1);
final productPageSizeProvider = StateProvider.autoDispose<int>((_) => 20);
final inlineEditingProductIdProvider =
    StateProvider.autoDispose<String?>((_) => null);

const _productPageSizeOptions = [10, 20, 50, 100];

/// Keep products list in sync when another tab/device mutates catalog via SSE.
final liveProductsSyncProvider = Provider<void>((ref) {
  final sub = ref.watch(liveAlarmProvider).events.listen((ev) {
    if (ev.type == 'products' || ev.type == 'dashboard') {
      ref.invalidate(productsProvider);
    }
  });
  ref.onDispose(sub.cancel);
});

void _setProductAvailability(WidgetRef ref, String value) {
  ref.read(productAvailabilityFilterProvider.notifier).state = value;
  ref.read(productPageProvider.notifier).state = 1;
  ref.invalidate(productsProvider);
}

void _setProductSort(WidgetRef ref, String value) {
  ref.read(productSortProvider.notifier).state = value;
  ref.read(productPageProvider.notifier).state = 1;
  ref.invalidate(productsProvider);
}

void _setProductPageSize(WidgetRef ref, int value) {
  ref.read(productPageSizeProvider.notifier).state = value;
  ref.read(productPageProvider.notifier).state = 1;
  ref.invalidate(productsProvider);
}

class _ProductSearchBar extends ConsumerStatefulWidget {
  const _ProductSearchBar();

  @override
  ConsumerState<_ProductSearchBar> createState() => _ProductSearchBarState();
}

class _ProductSearchBarState extends ConsumerState<_ProductSearchBar> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: ref.read(productSearchProvider));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _applySearch(String value) {
    ref.read(productSearchProvider.notifier).state = value.trim();
    ref.read(productPageProvider.notifier).state = 1;
    ref.invalidate(productsProvider);
  }

  Future<void> _scanToSearch() async {
    final code = await scanProductBarcode(
      context,
      title: ref.read(stringsProvider).tr('scan_barcode'),
    );
    if (!mounted || code == null || code.isEmpty) return;
    _controller.text = code;
    _controller.selection = TextSelection.collapsed(offset: code.length);
    _applySearch(code);
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    return LaniSearchField(
      controller: _controller,
      hint: strings.tr('search_products_or_barcode'),
      onChanged: _applySearch,
      suffixIcon: LaniBarIcon(
        tooltip: strings.tr('scan_barcode'),
        icon: FLucideIcons.scanBarcode,
        onTap: _scanToSearch,
      ),
    );
  }
}

class ProductsScreen extends ConsumerWidget {
  const ProductsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(liveProductsSyncProvider);
    final strings = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final async = ref.watch(productsProvider);
    final availability = ref.watch(productAvailabilityFilterProvider);
    final sort = ref.watch(productSortProvider);
    final page = ref.watch(productPageProvider);
    final pageSize = ref.watch(productPageSizeProvider);
    final money = ref.watch(moneyDisplayProvider);
    final inlineId = ref.watch(inlineEditingProductIdProvider);
    final user = ref.watch(authProvider).user;
    final canWrite = user?.hasPermission('products.write') ?? false;
    final canDelete = user?.hasPermission('products.delete') ?? false;
    final kycAsync = ref.watch(sellerKycProvider);
    final kycSnap = kycAsync.asData?.value;
    final canPublish = kycSnap?.canPublishProducts ?? false;
    final businessType =
        (user?.businessType ?? '').toUpperCase();
    final showWholesale =
        businessType == 'JWMLA_SELLER' || businessType == 'DIVIDER';
    final retailLabel = strings.tr('lbl_mwfred_short');
    final retailShort = retailLabel == 'lbl_mwfred_short'
        ? strings.tr('price_retail')
        : retailLabel;
    final wholesaleShort = strings.tr('lbl_jwmla_short');
    final wholesaleLabel = wholesaleShort == 'lbl_jwmla_short'
        ? strings.tr('price_wholesale')
        : wholesaleShort;

    return FScaffold(
      header: SellerTopBar(
        title: strings.tr('nav_products'),
      ),
      childPad: false,
      // FAB is owned by ShellScreen (IndexedStack hero-tag collisions).
      child: Column(
        children: [
          Padding(
              padding: LaniLayout.searchPadding,
              child: const _ProductSearchBar(),
            ),
          SizedBox(
            height: LaniLayout.filterStripHeight,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: LaniLayout.filterStripPadding,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: LaniLayout.chipGap),
                  child: LaniFilterChip(
                    label: strings.tr('all'),
                    selected: availability == 'ALL',
                    onSelected: (selected) {
                      if (selected) _setProductAvailability(ref, 'ALL');
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: LaniLayout.chipGap),
                  child: LaniFilterChip(
                    label: strings.tr('in_stock'),
                    selected: availability == 'IN_STOCK',
                    onSelected: (selected) {
                      if (selected) _setProductAvailability(ref, 'IN_STOCK');
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: LaniLayout.chipGap),
                  child: LaniFilterChip(
                    label: strings.tr('out_of_stock'),
                    selected: availability == 'OUT',
                    onSelected: (selected) {
                      if (selected) _setProductAvailability(ref, 'OUT');
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: LaniLayout.chipGap),
                  child: LaniFilterChip(
                    label: strings.tr('hidden'),
                    selected: availability == 'HIDDEN',
                    onSelected: (selected) {
                      if (selected) _setProductAvailability(ref, 'HIDDEN');
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: LaniLayout.chipGap),
                  child: LaniTapScale(
                    onTap: () async {
                      const opts = [
                        ('name:asc', 'sort_name_asc'),
                        ('name:desc', 'sort_name_desc'),
                        ('price:desc', 'sort_price_desc'),
                        ('price:asc', 'sort_price_asc'),
                        ('stock:desc', 'sort_stock_desc'),
                        ('stock:asc', 'sort_stock_asc'),
                      ];
                      final next = await showLaniOptionSheet<String>(
                        context: context,
                        title: strings.tr('sort_by'),
                        selected: sort,
                        options: [
                          for (final opt in opts)
                            (value: opt.$1, label: strings.tr(opt.$2)),
                        ],
                      );
                      if (next != null) _setProductSort(ref, next);
                    },
                    child: LaniMenuChip(
                      leading: const Icon(FLucideIcons.arrowUpDown),
                      label:
                          '${strings.tr('sort_by')}: ${strings.tr(_sortLabelKey(sort))}',
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: LaniLayout.chipGap),
                  child: LaniTapScale(
                    onTap: () async {
                      final next = await showLaniOptionSheet<int>(
                        context: context,
                        title: strings.tr('page_size'),
                        selected: pageSize,
                        options: [
                          for (final size in _productPageSizeOptions)
                            (value: size, label: '$size'),
                        ],
                      );
                      if (next != null) _setProductPageSize(ref, next);
                    },
                    child: LaniMenuChip(
                      leading: const Icon(FLucideIcons.list),
                      label: '$pageSize',
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: LaniColors.primary,
              onRefresh: () async => ref.invalidate(productsProvider),
              child: AsyncBody(
                async: async,
                onRetry: () => ref.invalidate(productsProvider),
                builder: (pageData) {
                  // Client-side guard: if API ignores availability, still filter this page.
                  var pageItems = List<ProductItem>.from(pageData.items);
                  if (availability == 'IN_STOCK') {
                    pageItems = pageItems
                        .where((p) => p.effectivelyInStock)
                        .toList();
                  } else if (availability == 'OUT') {
                    pageItems = pageItems
                        .where(
                          (p) =>
                              p.isAvailable &&
                              p.trackInventory &&
                              p.totalStock <= 0,
                        )
                        .toList();
                  } else if (availability == 'HIDDEN') {
                    pageItems =
                        pageItems.where((p) => !p.isAvailable).toList();
                  }
                  // Keep current page ordered the same way the chip says
                  // (display name / total stock), in case server order differs.
                  final sortParts = sort.split(':');
                  final sortBy =
                      sortParts.isNotEmpty ? sortParts.first : 'name';
                  final sortDir =
                      sortParts.length > 1 && sortParts[1] == 'desc' ? -1 : 1;
                  pageItems.sort((a, b) {
                    int cmp;
                    switch (sortBy) {
                      case 'price':
                        cmp = a.retailPriceUsd.compareTo(b.retailPriceUsd);
                      case 'stock':
                        cmp = a.totalStock.compareTo(b.totalStock);
                      case 'name':
                      default:
                        cmp = a
                            .nameFor(lang)
                            .toLowerCase()
                            .compareTo(b.nameFor(lang).toLowerCase());
                    }
                    return cmp * sortDir;
                  });
                  final totalPages = math.max(1, pageData.totalPages);
                  final safePage = page.clamp(1, totalPages);
                  if (pageItems.isEmpty) {
                    if (canWrite && !canPublish) {
                      final blockedKey = switch (kycSnap?.verificationStatus) {
                        'PENDING_REVIEW' => 'kyc_products_blocked_pending',
                        'REJECTED' => 'kyc_products_blocked_rejected',
                        'SUSPENDED' => 'kyc_products_blocked_suspended',
                        _ => 'kyc_products_blocked_draft',
                      };
                      return EmptyState(
                        lottie: LaniLottieAsset.emptyBox,
                        messageKey: blockedKey,
                        actionLabel: strings.tr('kyc_open_verification'),
                        onAction: () {
                          final st = kycSnap?.verificationStatus;
                          final openFix = st == 'REJECTED' ||
                              (st == 'DRAFT' &&
                                  (kycSnap?.hasFixIssues ?? false));
                          context.push(openFix ? '/kyc?fix=1' : '/kyc');
                        },
                      );
                    }
                    return EmptyState(
                      lottie: LaniLottieAsset.emptyBox,
                      actionLabel: canWrite ? strings.tr('add_product') : null,
                      onAction: canWrite
                          ? () => _openEditor(context, ref)
                          : null,
                    );
                  }
                  return Column(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: LaniLayout.listPadding(hasFab: true),
                          child: LaniTgListSurface(
                            margin: EdgeInsets.zero,
                            child: ListView.builder(
                              itemCount: pageItems.length,
                              itemBuilder: (context, i) {
                                final p = pageItems[i];
                                final isInline = inlineId == p.id;
                                if (isInline) {
                                  return Opacity(
                                    opacity: p.isAvailable ? 1.0 : 0.55,
                                    child: _InlineProductEditor(
                                      product: p,
                                      onCancel: () => ref
                                          .read(
                                            inlineEditingProductIdProvider
                                                .notifier,
                                          )
                                          .state = null,
                                      onDeleted: () => ref
                                          .read(
                                            inlineEditingProductIdProvider
                                                .notifier,
                                          )
                                          .state = null,
                                    ),
                                  );
                                }
                                final subtitle = [
                                  if (p.sku.isNotEmpty) p.sku,
                                  '$retailShort ${money.format(p.retailPriceUsd)}',
                                  if (showWholesale)
                                    '$wholesaleLabel ${money.format(p.wholesalePriceUsd)} · ${strings.tr('stock')} ${p.totalStock}'
                                  else
                                    '${strings.tr('stock')} ${p.totalStock}',
                                ].join(' · ');
                                return LaniFadeRise(
                                  key: ValueKey('product-cell-${p.id}'),
                                  delay: Duration(
                                    milliseconds: 28 * i.clamp(0, 14),
                                  ),
                                  child: Opacity(
                                    opacity: p.isAvailable ? 1.0 : 0.55,
                                    child: LaniSpringTap(
                                      onLongPress: () => ref
                                          .read(
                                            inlineEditingProductIdProvider
                                                .notifier,
                                          )
                                          .state = p.id,
                                      child: LaniTgCell(
                                        dense: true,
                                        title: p.nameFor(lang),
                                        subtitle: subtitle,
                                        leading: _thumb(p.image),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            LaniSwitch(
                                              value: p.isAvailable,
                                              onChange: canWrite
                                                  ? (_) => _toggleVisibility(
                                                        context,
                                                        ref,
                                                        p,
                                                      )
                                                  : null,
                                            ),
                                            LaniSpringTap(
                                              onTap: () => _openProductActions(
                                                context,
                                                ref,
                                                p,
                                                canWrite: canWrite,
                                                canDelete: canDelete,
                                              ),
                                              child: const Padding(
                                                padding: EdgeInsets.all(4),
                                                child: Icon(
                                                  FLucideIcons.ellipsisVertical,
                                                  size: 18,
                                                  color: LaniColors.textMuted,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        onTap: () => _openEditor(
                                          context,
                                          ref,
                                          product: p,
                                        ),
                                        showDivider: i < pageItems.length - 1,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                      if (totalPages > 1)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 72),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              LaniSpringTap(
                                onTap: safePage <= 1
                                    ? null
                                    : () => ref
                                        .read(productPageProvider.notifier)
                                        .state = safePage - 1,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  child: Text(
                                    strings.tr('prev_page'),
                                    style: TextStyle(
                                      color: safePage <= 1
                                          ? LaniColors.textMuted
                                          : LaniColors.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              Text(
                                strings.tr('page_of', {
                                  'page': '$safePage',
                                  'total': '$totalPages',
                                }),
                              ),
                              LaniSpringTap(
                                onTap: safePage >= totalPages
                                    ? null
                                    : () => ref
                                        .read(productPageProvider.notifier)
                                        .state = safePage + 1,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  child: Text(
                                    strings.tr('next_page'),
                                    style: TextStyle(
                                      color: safePage >= totalPages
                                          ? LaniColors.textMuted
                                          : LaniColors.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _sortLabelKey(String sort) {
    switch (sort) {
      case 'name:desc':
        return 'sort_name_desc';
      case 'price:desc':
        return 'sort_price_desc';
      case 'price:asc':
        return 'sort_price_asc';
      case 'stock:desc':
        return 'sort_stock_desc';
      case 'stock:asc':
        return 'sort_stock_asc';
      case 'name:asc':
      default:
        return 'sort_name_asc';
    }
  }

  Widget _thumb(String? url) {
    final resolved = _resolveMediaUrl(url);
    if (resolved == null) {
      return Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: laniToneBg(LaniTone.primary),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(FLucideIcons.package, size: 15, color: LaniColors.primary),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: CachedNetworkImage(
        imageUrl: resolved,
        httpHeaders: networkImageHeadersFor(resolved),
        width: 32,
        height: 32,
        memCacheWidth: 96,
        memCacheHeight: 96,
        fit: BoxFit.cover,
        errorWidget: (_, _, _) => Container(
          width: 32,
          height: 32,
          color: LaniColors.background,
          child: Icon(FLucideIcons.imageOff, size: 15, color: LaniColors.textMuted),
        ),
      ),
    );
  }

  static String? _resolveMediaUrl(String? url) {
    final raw = (url ?? '').trim();
    if (raw.isEmpty) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
    if (raw.startsWith('/')) {
      return '${ApiConstants.baseUrl}$raw';
    }
    return raw;
  }

  Future<void> _openProductActions(
    BuildContext context,
    WidgetRef ref,
    ProductItem p, {
    required bool canWrite,
    required bool canDelete,
  }) async {
    final strings = ref.read(stringsProvider);
    final options = <({String value, String label})>[
      if (canWrite) (value: 'inline', label: strings.tr('inline_edit')),
      if (canWrite) (value: 'edit', label: strings.tr('edit_product')),
      if (canWrite) (value: 'promote', label: strings.tr('promote')),
      if (canWrite) (value: 'price', label: strings.tr('edit_price')),
      if (canWrite) (value: 'stock', label: strings.tr('quick_stock')),
      if (canWrite) (value: 'duplicate', label: strings.tr('duplicate_product')),
      (value: 'share', label: strings.tr('share_product')),
      if (canDelete) (value: 'delete', label: strings.tr('delete')),
    ];
    ref.read(shellFabVisibleProvider.notifier).state = false;
    final String? action;
    try {
      action = await showLaniOptionSheet<String>(
        context: context,
        title: p.displayName,
        options: options,
      );
    } finally {
      ref.read(shellFabVisibleProvider.notifier).state = true;
    }
    if (action == null || !context.mounted) return;
    switch (action) {
      case 'inline':
        ref.read(inlineEditingProductIdProvider.notifier).state = p.id;
      case 'edit':
        await _openEditor(context, ref, product: p);
      case 'promote':
        context.push(
          '/promote',
          extra: {
            'productId': p.id,
            'productName': p.displayName,
            'categoryId': p.categoryId,
          },
        );
      case 'price':
        await _quickPrice(context, ref, p);
      case 'stock':
        await _quickStock(context, ref, p);
      case 'duplicate':
        await _duplicate(context, ref, p);
      case 'share':
        _shareProduct(p);
      case 'delete':
        await _confirmDelete(context, ref, p);
    }
  }

  Future<void> _toggleVisibility(
    BuildContext context,
    WidgetRef ref,
    ProductItem p,
  ) async {
    if (!ensurePhoneVerified(context, ref)) return;
    if (p.isAvailable) {
      final strings = ref.read(stringsProvider);
      final ok = await showLaniConfirmSheet(
        context: context,
        title: strings.tr('hide'),
        message: strings.tr('confirm_hide'),
        confirmLabel: strings.tr('hide'),
        cancelLabel: strings.tr('cancel'),
      );
      if (ok != true) return;
    }
    try {
      await ref
          .read(sellerApiProvider)
          .toggleProductVisibility(p.id, isAvailable: !p.isAvailable);
      ref.invalidate(productsProvider);
    } catch (e) {
      if (context.mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    ProductItem p,
  ) async {
    if (!ensurePhoneVerified(context, ref)) return;
    final strings = ref.read(stringsProvider);
    final ok = await showLaniConfirmSheet(
      context: context,
      title: strings.tr('delete'),
      message: strings.tr('confirm_delete'),
      confirmLabel: strings.tr('delete'),
      cancelLabel: strings.tr('cancel'),
      destructive: true,
    );
    if (ok != true) return;
    try {
      await ref.read(sellerApiProvider).deleteProduct(p.id);
      ref.invalidate(productsProvider);
    } catch (e) {
      if (context.mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<bool> _ensureKycAllowsPublish(BuildContext context, WidgetRef ref) async {
    try {
      final snap = await ref.read(sellerKycProvider.future);
      if (snap.canPublishProducts) return true;
      if (!context.mounted) return false;
      kycLog('kyc_gate_block', extras: {'status': snap.verificationStatus});
      final strings = ref.read(stringsProvider);
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: LaniColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (sheetCtx) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          child: KycStatusHub(
            snap: snap,
            strings: strings,
            compact: false,
            onFix: () {
              Navigator.of(sheetCtx).pop();
              final openFix = snap.verificationStatus == 'REJECTED' ||
                  (snap.verificationStatus == 'DRAFT' && snap.hasFixIssues);
              context.push(openFix ? '/kyc?fix=1' : '/kyc');
            },
          ),
        ),
      );
      return false;
    } catch (_) {
      // Fail closed — do not allow product edits when KYC status is unknown.
      if (!context.mounted) return false;
      kycLog('kyc_gate_block', extras: {'status': 'unknown'});
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: LaniColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (sheetCtx) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          child: LaniPanel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(ref.read(stringsProvider).tr('kyc_products_blocked_title')),
                const SizedBox(height: 12),
                LaniPrimaryButton(
                  label: ref.read(stringsProvider).tr('kyc_open_verification'),
                  onPress: () {
                    Navigator.of(sheetCtx).pop();
                    context.push('/kyc');
                  },
                ),
              ],
            ),
          ),
        ),
      );
      return false;
    }
  }

  Future<void> _openEditor(
    BuildContext context,
    WidgetRef ref, {
    ProductItem? product,
  }) async {
    // New products require APPROVED KYC; edits of existing still need it (server gate).
    final ok = await _ensureKycAllowsPublish(context, ref);
    if (!ok || !context.mounted) return;
    await openProductEditor(context, ref, product: product);
  }

  Future<void> _quickPrice(
    BuildContext context,
    WidgetRef ref,
    ProductItem p,
  ) async {
    if (!ensurePhoneVerified(context, ref)) return;
    final strings = ref.read(stringsProvider);
    final businessType =
        (ref.read(authProvider).user?.businessType ?? '').toUpperCase();
    final showWholesale =
        businessType == 'JWMLA_SELLER' || businessType == 'DIVIDER';
    ref.read(moneyDisplayProvider);
    final retail = TextEditingController(
      text: p.retailPriceUsd == 0 ? '' : LaniMoney.inputValue(p.retailPriceUsd),
    );
    final wholesale = TextEditingController(
      text: p.wholesalePriceUsd == 0
          ? ''
          : LaniMoney.inputValue(p.wholesalePriceUsd),
    );
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(strings.tr('edit_price')),
      cancelLabel: strings.tr('cancel'),
      saveLabel: strings.tr('save'),
      body: (ctx, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            p.displayName,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: LaniColors.text,
            ),
          ),
          const SizedBox(height: 12),
          Directionality(
            textDirection: TextDirection.ltr,
            child: LaniTextField(
              controller: retail,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              label: strings.tr('price_retail'),
            ),
          ),
          if (showWholesale) ...[
            const SizedBox(height: 12),
            Directionality(
              textDirection: TextDirection.ltr,
              child: LaniTextField(
                controller: wholesale,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                label: strings.tr('price_wholesale'),
              ),
            ),
          ],
        ],
      ),
    );
    if (ok != true) {
      retail.dispose();
      wholesale.dispose();
      return;
    }
    final retailVal = LaniMoney.toIqd(retail.text);
    final wholesaleVal = LaniMoney.toIqd(wholesale.text);
    retail.dispose();
    wholesale.dispose();
    try {
      final body = <String, dynamic>{
        'retailPriceUsd': retailVal,
      };
      if (showWholesale) {
        body['wholesalePriceUsd'] = wholesaleVal;
      }
      await ref.read(sellerApiProvider).updateProduct(p.id, body);
      ref.invalidate(productsProvider);
    } catch (e) {
      if (context.mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _quickStock(
    BuildContext context,
    WidgetRef ref,
    ProductItem p,
  ) async {
    if (!ensurePhoneVerified(context, ref)) return;
    final strings = ref.read(stringsProvider);
    var stock = p.totalStock;
    final ok = await showAppFormSheetSave(
      context: context,
      title: Text(strings.tr('quick_stock')),
      cancelLabel: strings.tr('cancel'),
      saveLabel: strings.tr('save'),
      body: (ctx, setLocal) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(p.displayName),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: Text(strings.tr('stock'))),
              LaniBarIcon(
                tooltip: strings.tr('remove'),
                icon: FLucideIcons.circleMinus,
                onTap: () =>
                    setLocal(() => stock = (stock - 1).clamp(0, 999999)),
              ),
              Text('$stock'),
              LaniBarIcon(
                tooltip: strings.tr('restock'),
                icon: FLucideIcons.circlePlus,
                onTap: () => setLocal(() => stock++),
              ),
            ],
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(sellerApiProvider).updateProduct(p.id, {
        'stockSuly': stock,
        'stockErbil': 0,
        'stock': stock,
      });
      ref.invalidate(productsProvider);
    } catch (e) {
      if (context.mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _duplicate(
    BuildContext context,
    WidgetRef ref,
    ProductItem p,
  ) async {
    if (!ensurePhoneVerified(context, ref)) return;
    try {
      await ref.read(sellerApiProvider).createProduct({
        'name': '${p.displayName} (copy)',
        'nameEn': p.nameEn.isEmpty ? p.displayName : '${p.nameEn} (copy)',
        'nameCkb': p.nameCkb.isEmpty ? p.displayName : '${p.nameCkb} (copy)',
        'nameAr': p.nameAr.isEmpty ? p.displayName : '${p.nameAr} (copy)',
        'summary': p.summaryCkb.isNotEmpty ? p.summaryCkb : p.summary,
        'summaryEn': p.summaryEn,
        'summaryCkb': p.summaryCkb.isNotEmpty ? p.summaryCkb : p.summary,
        'summaryAr': p.summaryAr,
        'sku': p.sku.isEmpty ? '' : '${p.sku}-COPY',
        'barcode': '',
        'category': p.category,
        'brand': p.brand,
        'retailPriceUsd': p.retailPriceUsd,
        'wholesalePriceUsd': p.wholesalePriceUsd,
        'wholesaleMoq': p.wholesaleMoq,
        'paidPriceUsd': p.costPriceUsd,
        'costPriceUsd': p.costPriceUsd,
        'stockSuly': 0,
        'stockErbil': 0,
        'stock': 0,
        'isAvailable': false,
        'skipAiLocalize': true,
        'colors': p.colors,
        'size': p.size,
        'dividerPriceUsd': p.dividerPriceUsd,
        if ((p.image ?? '').isNotEmpty) 'image': p.image,
        if (p.images.isNotEmpty) 'images': p.images,
      });
      ref.invalidate(productsProvider);
      if (context.mounted) {
        showLaniToast(context, title: ref.read(stringsProvider).tr('saved'));
      }
    } catch (e) {
      if (context.mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  void _shareProduct(ProductItem p) {
    final host = () {
      final base = ApiConstants.baseUrl.replaceAll(RegExp(r'/api/?$'), '');
      if (base.contains('lanicenter')) return 'https://lanicenter.com';
      return base.isEmpty ? 'https://lanicenter.com' : base;
    }();
    final code = p.sku.trim().isNotEmpty ? p.sku.trim() : p.id.trim();
    final link = '$host/product?id=${Uri.encodeQueryComponent(code)}';
    SharePlus.instance.share(
      ShareParams(text: '${p.displayName}\n$link'),
    );
  }
}

/// Compact inline row editor (website `startInlineProduct` / `saveInlineProduct`).
class _InlineProductEditor extends ConsumerStatefulWidget {
  const _InlineProductEditor({
    required this.product,
    required this.onCancel,
    required this.onDeleted,
  });

  final ProductItem product;
  final VoidCallback onCancel;
  final VoidCallback onDeleted;

  @override
  ConsumerState<_InlineProductEditor> createState() =>
      _InlineProductEditorState();
}

class _InlineProductEditorState extends ConsumerState<_InlineProductEditor> {
  late final TextEditingController _name;
  late final TextEditingController _barcode;
  late final TextEditingController _colors;
  late final TextEditingController _size;
  late final TextEditingController _stock;
  late final TextEditingController _retail;
  late final TextEditingController _wholesale;
  late final TextEditingController _divider;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    // Ensure money helpers use latest currency/rate.
    ref.read(moneyDisplayProvider);
    _name = TextEditingController(text: p.displayName);
    _barcode = TextEditingController(text: p.barcode);
    _colors = TextEditingController(text: p.colors);
    _size = TextEditingController(text: p.size);
    _stock = TextEditingController(text: '${p.totalStock}');
    _retail =
        TextEditingController(text: LaniMoney.inputValue(p.retailPriceUsd));
    _wholesale =
        TextEditingController(text: LaniMoney.inputValue(p.wholesalePriceUsd));
    _divider =
        TextEditingController(text: LaniMoney.inputValue(p.dividerPriceUsd));
  }

  @override
  void dispose() {
    _name.dispose();
    _barcode.dispose();
    _colors.dispose();
    _size.dispose();
    _stock.dispose();
    _retail.dispose();
    _wholesale.dispose();
    _divider.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    if (!ensurePhoneVerified(context, ref)) return;
    final p = widget.product;
    final strings = ref.read(stringsProvider);
    final businessType =
        (ref.read(authProvider).user?.businessType ?? '').toUpperCase();
    final showWholesale =
        businessType == 'JWMLA_SELLER' || businessType == 'DIVIDER';
    final showDivider = businessType == 'DIVIDER';

    final name = _name.text.trim().isEmpty ? p.displayName : _name.text.trim();
    final mwfredIqd = LaniMoney.toIqd(_retail.text);
    final jwmlaIqd =
        showWholesale ? LaniMoney.toIqd(_wholesale.text) : p.wholesalePriceUsd;
    final dividerIqd =
        showDivider ? LaniMoney.toIqd(_divider.text) : p.dividerPriceUsd;
    final stock = int.tryParse(_stock.text.trim()) ?? 0;

    final body = <String, dynamic>{
      'sku': p.sku,
      'barcode': _barcode.text.trim(),
      'name': name,
      'nameEn': name,
      'nameCkb': name,
      'nameAr': name,
      'category': p.category,
      'brand': p.brand.isNotEmpty ? p.brand : 'Lani',
      'colors': _colors.text.trim(),
      'size': _size.text.trim(),
      'description': p.summary,
      'summary': p.summary,
      'paidPriceUsd': p.costPriceUsd,
      'costPriceUsd': p.costPriceUsd,
      'retailPriceUsd': mwfredIqd,
      'basePriceUsd': mwfredIqd,
      'wholesalePriceUsd': showWholesale ? jwmlaIqd : 0,
      'dividerPriceUsd': showDivider ? dividerIqd : null,
      'wholesaleMoq': p.wholesaleMoq < 1 ? 1 : p.wholesaleMoq,
      'isAvailable': p.isAvailable,
      'stock': stock,
      'stockSuly': stock,
    };

    setState(() => _busy = true);
    try {
      await ref.read(sellerApiProvider).updateProduct(p.id, body);
      ref.read(inlineEditingProductIdProvider.notifier).state = null;
      ref.invalidate(productsProvider);
      if (mounted) {
        showLaniToast(context, title: strings.tr('saved'));
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final strings = ref.read(stringsProvider);
    final ok = await showLaniConfirmSheet(
      context: context,
      title: strings.tr('delete'),
      message: widget.product.displayName,
      confirmLabel: strings.tr('delete'),
      cancelLabel: strings.tr('cancel'),
      destructive: true,
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(sellerApiProvider).deleteProduct(widget.product.id);
      widget.onDeleted();
      ref.invalidate(productsProvider);
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final businessType =
        (ref.watch(authProvider).user?.businessType ?? '').toUpperCase();
    final showWholesale =
        businessType == 'JWMLA_SELLER' || businessType == 'DIVIDER';
    final showDivider = businessType == 'DIVIDER';
    final moneyStep = LaniMoney.decimals() == 0
        ? const TextInputType.numberWithOptions(decimal: false)
        : const TextInputType.numberWithOptions(decimal: true);

    return LaniPanel(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  strings.tr('inline_edit'),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: LaniColors.text,
                  ),
                ),
              ),
              LaniBarIcon(
                tooltip: strings.tr('save'),
                onTap: _busy ? null : _save,
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(FLucideIcons.check, color: LaniColors.primary),
              ),
              LaniBarIcon(
                tooltip: strings.tr('cancel'),
                onTap: _busy ? null : widget.onCancel,
                icon: FLucideIcons.x,
                color: LaniColors.textSecondary,
              ),
              LaniBarIcon(
                tooltip: strings.tr('delete'),
                onTap: _busy ? null : _delete,
                icon: FLucideIcons.trash2,
                color: LaniColors.danger,
              ),
            ],
          ),
          LaniTextField(
            controller: _name,
            label: strings.tr('name'),
          ),
          const SizedBox(height: 8),
          Directionality(
            textDirection: TextDirection.ltr,
            child: LaniTextField(
              controller: _barcode,
              label: strings.tr('barcode'),
              suffix: LaniBarIcon(
                tooltip: ref.read(stringsProvider).tr('scan_barcode'),
                icon: FLucideIcons.scanBarcode,
                onTap: _busy
                    ? null
                    : () async {
                        final code = await scanProductBarcode(
                          context,
                          title:
                              ref.read(stringsProvider).tr('scan_barcode'),
                        );
                        if (!mounted || code == null || code.isEmpty) {
                          return;
                        }
                        setState(() => _barcode.text = code);
                      },
              ),
            ),
          ),
          const SizedBox(height: 8),
          LaniFormRow(
            left: LaniTextField(
              controller: _colors,
              label: strings.tr('colors'),
            ),
            right: LaniTextField(
              controller: _size,
              label: strings.tr('size'),
            ),
          ),
          const SizedBox(height: 8),
          Directionality(
            textDirection: TextDirection.ltr,
            child: LaniTextField(
              controller: _stock,
              keyboardType: TextInputType.number,
              label: strings.tr('stock'),
            ),
          ),
          const SizedBox(height: 8),
          Directionality(
            textDirection: TextDirection.ltr,
            child: LaniTextField(
              controller: _retail,
              keyboardType: moneyStep,
              label: strings.tr('price_retail'),
            ),
          ),
          if (showWholesale) ...[
            const SizedBox(height: 8),
            Directionality(
              textDirection: TextDirection.ltr,
              child: LaniTextField(
                controller: _wholesale,
                keyboardType: moneyStep,
                label: strings.tr('price_wholesale'),
              ),
            ),
          ],
          if (showDivider) ...[
            const SizedBox(height: 8),
            Directionality(
              textDirection: TextDirection.ltr,
              child: LaniTextField(
                controller: _divider,
                keyboardType: moneyStep,
                label: strings.tr('divider_price'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Opens the product editor sheet (create or edit). Returns true if saved.
Future<bool> openProductEditor(
  BuildContext context,
  WidgetRef ref, {
  ProductItem? product,
  Map<String, dynamic>? restoreDraft,
  List<Uint8List>? restoreLocalImages,
  String? restoreLocalVideoPath,
  bool skipPhoneGate = false,
}) async {
  if (!skipPhoneGate && !ensurePhoneVerified(context, ref)) return false;
  ref.read(shellFabVisibleProvider.notifier).state = false;
  try {
    final strings = ref.read(stringsProvider);
    final saved = await showLaniSheet<bool>(
      context: context,
      framed: false,
      mainAxisMaxRatio: 0.92,
      useRootNavigator: true,
      builder: (ctx) => LaniSheetFrame(
        title: product == null
            ? strings.tr('add_product')
            : strings.tr('edit_product'),
        onClose: () => Navigator.pop(ctx),
        padding: EdgeInsets.zero,
        child: ProductEditorSheet(
          product: product,
          restoreDraft: restoreDraft,
          restoreLocalImages: restoreLocalImages,
          restoreLocalVideoPath: restoreLocalVideoPath,
        ),
      ),
    );
    if (saved == true) ref.invalidate(productsProvider);
    return saved == true;
  } finally {
    ref.read(shellFabVisibleProvider.notifier).state = true;
  }
}

/// After Android kills the activity during camera, reopen editor with the photo.
Future<void> recoverProductMediaAfterCamera(
  BuildContext context,
  WidgetRef ref,
) async {
  final result = await ProductMediaRecovery.consumeRecoveredImages();
  if (result == null || !context.mounted) return;

  ProductItem? product;
  final productId = result.draft['productId']?.toString();
  if (productId != null && productId.isNotEmpty) {
    try {
      final page = await ref.read(sellerApiProvider).listProductsPage(
            page: 1,
            pageSize: 100,
            search: '',
            availability: 'ALL',
            sort: 'name:asc',
          );
      for (final p in page.items) {
        if (p.id == productId) {
          product = p;
          break;
        }
      }
    } catch (_) {
      /* open as create with draft fields */
    }
  }

  final images = <Uint8List>[];
  String? videoPath;
  if (result.isVideo && result.files.isNotEmpty) {
    videoPath = result.files.first.path;
  } else {
    for (final f in result.files) {
      try {
        images.add(await f.readAsBytes());
      } catch (_) {}
    }
  }

  if (!context.mounted) return;
  // Skip phone gate so recovery is not aborted after pending was already read.
  final opened = await openProductEditor(
    context,
    ref,
    product: product,
    restoreDraft: result.draft,
    restoreLocalImages: images.isEmpty ? null : images,
    restoreLocalVideoPath: videoPath,
    skipPhoneGate: true,
  );
  // Clear only after editor was shown (or user dismissed without crash).
  if (opened || context.mounted) {
    await ProductMediaRecovery.clear();
  }
}

class ProductEditorSheet extends ConsumerStatefulWidget {
  const ProductEditorSheet({
    super.key,
    this.product,
    this.restoreDraft,
    this.restoreLocalImages,
    this.restoreLocalVideoPath,
  });

  final ProductItem? product;
  final Map<String, dynamic>? restoreDraft;
  final List<Uint8List>? restoreLocalImages;
  final String? restoreLocalVideoPath;

  @override
  ConsumerState<ProductEditorSheet> createState() => _ProductEditorSheetState();
}

class _ProductEditorSheetState extends ConsumerState<ProductEditorSheet> {
  static const _maxImages = 5;
  static const _clipSec = 10.0;
  static const _minClipSec = 1.0;

  late final TextEditingController _nameEn;
  late final TextEditingController _nameCkb;
  late final TextEditingController _nameAr;
  late final TextEditingController _summaryEn;
  late final TextEditingController _summaryCkb;
  late final TextEditingController _summaryAr;
  late final TextEditingController _sku;
  late final TextEditingController _barcode;
  late final TextEditingController _brand;
  late final TextEditingController _cost;
  late final List<TextEditingController> _tierMoq;
  late final List<TextEditingController> _tierPrice;
  String? _category;
  String? _categoryId;
  List<CategoryAttribute> _leafAttributes = const [];
  Map<String, dynamic> _attributeValues = {};
  final GlobalKey<DynamicAttributeFormState> _attrFormKey =
      GlobalKey<DynamicAttributeFormState>();
  late bool _available;
  /// Mode A (`true`) numeric qty; Mode B (`false`) status toggle only.
  late bool _trackInventory;
  bool _busy = false;
  bool _translating = false;
  String? _videoStatus;
  Set<String> _selectedColors = {};
  List<ProductVariantItem> _items = [];
  List<ProductColorOption> _colorCatalog = kProductColorOptions;

  /// Remote signed/public URL currently on the product (null if cleared).
  String? _remoteVideoUrl;

  /// Local path of a newly picked video awaiting upload on save.
  String? _localVideoPath;

  double _videoStartSec = 0;
  double _videoClipDurationSec = 10;
  bool _clearRemoteVideo = false;

  /// Preview-only next number was used by old sequential IDs; random SKUs do not need it.
  final List<_GallerySlot> _slots = [];

  /// Tracks a successfully created product id so a video-upload retry doesn't
  /// call createProduct again and produce a duplicate.
  String? _savedProductId;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    // Ensure money helpers use latest currency/rate.
    ref.read(moneyDisplayProvider);
    _nameEn = TextEditingController(text: p?.nameEn ?? '');
    _nameCkb = TextEditingController(text: p?.nameCkb ?? '');
    _nameAr = TextEditingController(text: p?.nameAr ?? '');
    _summaryEn = TextEditingController(text: p?.summaryEn ?? '');
    _summaryCkb = TextEditingController(
      text: (p?.summaryCkb ?? '').isNotEmpty
          ? p!.summaryCkb
          : (p?.summary ?? ''),
    );
    _summaryAr = TextEditingController(text: p?.summaryAr ?? '');
    _sku = TextEditingController(text: p?.sku ?? '');
    _barcode = TextEditingController(text: p?.barcode ?? '');
    _brand = TextEditingController(text: p?.brand ?? '');
    _cost = TextEditingController(
      text: p == null || p.costPriceUsd <= 0
          ? ''
          : LaniMoney.inputValue(p.costPriceUsd),
    );
    final tiers = p?.priceTiers ?? const <MoqPriceTier>[];
    _tierMoq = List.generate(
      5,
      (i) => TextEditingController(
        text: i < tiers.length ? '${tiers[i].moq}' : '',
      ),
    );
    _tierPrice = List.generate(
      5,
      (i) => TextEditingController(
        text: i < tiers.length ? LaniMoney.inputValue(tiers[i].price) : '',
      ),
    );
    _selectedColors = parseProductColors(p?.colors ?? '');
    _items = p?.variants.isNotEmpty == true
        ? [...p!.variants]
        : [const ProductVariantItem()];
    _category = (p?.category ?? '').trim().isEmpty ? null : p!.category.trim();
    _categoryId = (p?.categoryId ?? '').trim().isEmpty ? null : p!.categoryId;
    _attributeValues = {
      for (final a in p?.attributeValues ?? const <ProductAttributeValue>[])
        if (a.attributeId.isNotEmpty) a.attributeId: a.value,
    };
    _available = p?.isAvailable ?? true;
    _trackInventory = p?.trackInventory ?? true;
    // Dropship is platform/admin-only — suppliers do not edit those fields.
    final existingVideo = (p?.videoUrl ?? '').trim();
    _remoteVideoUrl = existingVideo.isEmpty ? null : existingVideo;
    for (final url in p?.gallery ?? const <String>[]) {
      if (_slots.length >= _maxImages) break;
      _slots.add(_GallerySlot.remote(url));
    }
    if (p == null && _sku.text.trim().isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _prefillSkuFromSettings();
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadColorCatalog();
      if ((_categoryId ?? '').isNotEmpty) {
        _loadLeafAttributes(_categoryId!);
      }
    });
    _applyRestorePayload();
  }

  void _applyRestorePayload() {
    final draft = widget.restoreDraft;
    if (draft != null && draft.isNotEmpty) {
      void apply(TextEditingController c, String key) {
        final v = draft[key]?.toString();
        if (v != null && v.isNotEmpty) c.text = v;
      }
      apply(_nameEn, 'nameEn');
      apply(_nameCkb, 'nameCkb');
      apply(_nameAr, 'nameAr');
      apply(_summaryEn, 'summaryEn');
      apply(_summaryCkb, 'summaryCkb');
      apply(_summaryAr, 'summaryAr');
      apply(_sku, 'sku');
      apply(_barcode, 'barcode');
      apply(_brand, 'brand');
      apply(_cost, 'cost');
      final cat = draft['category']?.toString().trim();
      if (cat != null && cat.isNotEmpty) _category = cat;
      final catId = draft['categoryId']?.toString().trim();
      if (catId != null && catId.isNotEmpty) _categoryId = catId;
      if (draft['available'] is bool) _available = draft['available'] as bool;
      if (draft['trackInventory'] is bool) {
        _trackInventory = draft['trackInventory'] as bool;
      }
    }
    final images = widget.restoreLocalImages;
    if (images != null) {
      for (final bytes in images) {
        if (_slots.length >= _maxImages) break;
        _slots.add(_GallerySlot.local(bytes, 'image/jpeg'));
      }
    }
    final videoPath = (widget.restoreLocalVideoPath ?? '').trim();
    if (videoPath.isNotEmpty) {
      _localVideoPath = videoPath;
      _clearRemoteVideo = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _videoStatus = ref.read(stringsProvider).tr('video_selected_local');
        });
      });
    }
  }

  Map<String, dynamic> _draftSnapshot() {
    return {
      'productId': widget.product?.id,
      'nameEn': _nameEn.text,
      'nameCkb': _nameCkb.text,
      'nameAr': _nameAr.text,
      'summaryEn': _summaryEn.text,
      'summaryCkb': _summaryCkb.text,
      'summaryAr': _summaryAr.text,
      'sku': _sku.text,
      'barcode': _barcode.text,
      'brand': _brand.text,
      'cost': _cost.text,
      'category': _category,
      'categoryId': _categoryId,
      'available': _available,
      'trackInventory': _trackInventory,
    };
  }

  Future<void> _loadLeafAttributes(String categoryId) async {
    try {
      final attrs =
          await ref.read(sellerApiProvider).listCategoryAttributes(categoryId);
      if (!mounted) return;
      setState(() => _leafAttributes = attrs);
    } catch (_) {
      if (!mounted) return;
      setState(() => _leafAttributes = const []);
    }
  }

  Future<void> _pickLeafCategory() async {
    if (_busy) return;
    final strings = ref.read(stringsProvider);
    final lang = ref.read(localeProvider);
    List<CategoryModel> roots;
    try {
      roots = await ref.read(sellerApiProvider).listCategories(tree: true);
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
      return;
    }
    if (!mounted) return;
    if (roots.isEmpty) {
      ApiErrors.showMessage(context, strings.tr('no_categories_yet'));
      return;
    }
    final picked = await showCategoryTreePicker(
      context: context,
      roots: roots,
      selectedId: _categoryId,
      title: strings.tr('category'),
      labelOf: (c) => c.nameFor(lang),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _categoryId = picked.id;
      _category = picked.nameFor(lang);
      _attributeValues = {};
      _leafAttributes = const [];
    });
    await _loadLeafAttributes(picked.id);
  }

  Future<void> _loadColorCatalog() async {
    try {
      final rows = await ref.read(sellerApiProvider).listColors();
      if (!mounted || rows.isEmpty) return;
      setState(() => _colorCatalog = mergeProductColorCatalog(rows));
    } catch (_) {
      /* keep built-in palette */
    }
  }

  /// Display IDs are always allocated server-side as `LC-********`.
  Future<void> _prefillSkuFromSettings() async {
    if (!mounted) return;
    if (widget.product == null) {
      setState(() => _sku.text = '');
    }
  }

  @override
  void dispose() {
    _nameEn.dispose();
    _nameCkb.dispose();
    _nameAr.dispose();
    _summaryEn.dispose();
    _summaryCkb.dispose();
    _summaryAr.dispose();
    _sku.dispose();
    _barcode.dispose();
    _brand.dispose();
    _cost.dispose();
    for (final c in _tierMoq) {
      c.dispose();
    }
    for (final c in _tierPrice) {
      c.dispose();
    }
    super.dispose();
  }

  List<MoqPriceTier> _collectProductTiers() {
    final out = <MoqPriceTier>[];
    final seen = <int>{};
    for (var i = 0; i < 5; i++) {
      final moqText = _tierMoq[i].text.trim();
      final priceText = _tierPrice[i].text.trim();
      if (moqText.isEmpty || priceText.isEmpty) continue;
      final moq = int.tryParse(moqText) ?? 0;
      final price = LaniMoney.toIqd(priceText);
      if (moq < 1 || price <= 0 || seen.contains(moq)) continue;
      seen.add(moq);
      out.add(MoqPriceTier(moq: moq, price: price));
    }
    out.sort((a, b) => a.moq.compareTo(b.moq));
    return out;
  }

  Future<void> _attachEditedImages(List<Uint8List> edited) async {
    if (edited.isEmpty || !mounted) return;
    final room = _maxImages - _slots.length;
    if (room <= 0) return;
    setState(() {
      for (final bytes in edited.take(room)) {
        _slots.add(_GallerySlot.local(bytes, 'image/jpeg'));
      }
    });
  }

  Future<void> _reviewAndAttach(List<Uint8List> rawImages) async {
    if (rawImages.isEmpty || !mounted) return;
    final strings = ref.read(stringsProvider).valueOrNull;
    if (strings == null) return;
    final reviewed = await openProductImagesBatchEditor(
      context,
      images: rawImages,
      strings: strings,
      removeBackground: (jpeg) =>
          ref.read(sellerApiProvider).removeProductBackground(jpeg),
    );
    if (reviewed == null || !mounted) return;
    await _attachEditedImages(reviewed);
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_slots.length >= _maxImages) return;
    try {
      if (source == ImageSource.gallery) {
        final room = _maxImages - _slots.length;
        final files = await ProductMediaRecovery.pickImages(
          draft: _draftSnapshot(),
          limit: room,
        );
        if (files.isEmpty || !mounted) return;
        final raw = <Uint8List>[];
        for (final file in files) {
          raw.add(await file.readAsBytes());
        }
        if (!mounted) return;
        await _reviewAndAttach(raw);
        return;
      }

      final file = await ProductMediaRecovery.pickImage(
        source: source,
        draft: _draftSnapshot(),
      );
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      await _reviewAndAttach([bytes]);
    } catch (e) {
      if (!mounted) return;
      ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _editSlot(int index) async {
    if (_busy || index < 0 || index >= _slots.length) return;
    final strings = ref.read(stringsProvider).valueOrNull;
    if (strings == null) return;
    try {
      final slot = _slots[index];
      Uint8List? bytes = slot.bytes;
      if (bytes == null || bytes.isEmpty) {
        final url = (slot.remoteUrl ?? '').trim();
        if (url.isEmpty) return;
        bytes = await ref.read(sellerApiProvider).fetchMediaBytes(url);
      }
      if (!mounted) return;
      final edited = await openProductImageEditor(
        context,
        bytes: bytes,
        strings: strings,
        removeBackground: (jpeg) =>
            ref.read(sellerApiProvider).removeProductBackground(jpeg),
      );
      if (edited == null || !mounted) return;
      setState(() {
        _slots[index] = _GallerySlot.local(edited, 'image/jpeg');
      });
    } catch (e) {
      if (!mounted) return;
      ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _chooseImageSource() async {
    if (_slots.length >= _maxImages) return;
    final strings = ref.read(stringsProvider);
    final source = await showLaniSheet<ImageSource>(
      context: context,
      framed: false,
      builder: (ctx) => LaniSheetFrame(
        padding: EdgeInsets.zero,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LaniTgCell(
              title: strings.tr('from_gallery'),
              leading: const Icon(FLucideIcons.images),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            LaniTgCell(
              title: strings.tr('from_camera'),
              leading: const Icon(FLucideIcons.camera),
              showDivider: false,
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    // Let the sheet finish closing before launching the camera Activity.
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!mounted) return;
    await _pickImage(source);
  }

  Future<void> _pickVideo(ImageSource source) async {
    final strings = ref.read(stringsProvider);
    try {
      final file = await ProductMediaRecovery.pickVideo(
        source: source,
        draft: _draftSnapshot(),
      );
      if (file == null || !mounted) return;
      setState(() {
        _localVideoPath = file.path;
        _videoStartSec = 0;
        _videoClipDurationSec = _clipSec;
        _clearRemoteVideo = false;
        _videoStatus = strings.tr('video_selected_local');
      });
    } catch (e) {
      if (!mounted) return;
      ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _chooseVideoSource() async {
    final strings = ref.read(stringsProvider);
    final source = await showLaniSheet<ImageSource>(
      context: context,
      framed: false,
      builder: (ctx) => LaniSheetFrame(
        padding: EdgeInsets.zero,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LaniTgCell(
              title: strings.tr('video_from_gallery'),
              leading: const Icon(FLucideIcons.film),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            LaniTgCell(
              title: strings.tr('video_from_camera'),
              leading: const Icon(FLucideIcons.video),
              showDivider: false,
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!mounted) return;
    await _pickVideo(source);
  }

  void _clearVideo() {
    final strings = ref.read(stringsProvider);
    setState(() {
      _localVideoPath = null;
      _videoStartSec = 0;
      _videoClipDurationSec = _clipSec;
      if (_remoteVideoUrl != null) {
        _clearRemoteVideo = true;
        _remoteVideoUrl = null;
      }
      _videoStatus = strings.tr('video_none_selected');
    });
  }

  String? get _previewVideoUrl {
    if (_localVideoPath != null && _localVideoPath!.trim().isNotEmpty) {
      return _localVideoPath;
    }
    if (_clearRemoteVideo) return null;
    final remote = (_remoteVideoUrl ?? '').trim();
    if (remote.isEmpty) return null;
    return ProductsScreen._resolveMediaUrl(remote) ?? remote;
  }

  Future<void> _translateWithAi() async {
    final strings = ref.read(stringsProvider);
    final nameCkb = _nameCkb.text.trim();
    final nameEn = _nameEn.text.trim();
    final nameAr = _nameAr.text.trim();
    final primary = nameCkb.isNotEmpty
        ? nameCkb
        : nameEn.isNotEmpty
            ? nameEn
            : nameAr;
    if (primary.isEmpty) {
      ApiErrors.showMessage(context, strings.tr('validation_name'));
      return;
    }
    final description = _summaryCkb.text.trim().isNotEmpty
        ? _summaryCkb.text.trim()
        : _summaryEn.text.trim().isNotEmpty
            ? _summaryEn.text.trim()
            : _summaryAr.text.trim();

    setState(() {
      _busy = true;
      _translating = true;
    });
    try {
      final loc = await ref.read(sellerApiProvider).translateProductCopy(
            name: primary,
            description: description,
            nameEn: nameEn,
            nameCkb: nameCkb,
            nameAr: nameAr,
            category: _category,
            brand: _brand.text.trim(),
            colors: encodeProductColors(_selectedColors),
            size: _items
                .map((v) => v.size.trim())
                .where((s) => s.isNotEmpty)
                .join(', '),
          );
      if (!mounted) return;
      setState(() {
        if (loc['nameCkb']!.isNotEmpty) _nameCkb.text = loc['nameCkb']!;
        if (loc['nameEn']!.isNotEmpty) _nameEn.text = loc['nameEn']!;
        if (loc['nameAr']!.isNotEmpty) _nameAr.text = loc['nameAr']!;
        if (loc['summaryCkb']!.isNotEmpty) {
          _summaryCkb.text = loc['summaryCkb']!;
        } else if (loc['summary']!.isNotEmpty) {
          _summaryCkb.text = loc['summary']!;
        }
        if (loc['summaryEn']!.isNotEmpty) _summaryEn.text = loc['summaryEn']!;
        if (loc['summaryAr']!.isNotEmpty) _summaryAr.text = loc['summaryAr']!;
      });
      ApiErrors.showMessage(context, strings.tr('translate_done'));
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _translating = false;
        });
      }
    }
  }

  Future<void> _save() async {
    final strings = ref.read(stringsProvider);
    final nameEn = _nameEn.text.trim();
    final nameCkb = _nameCkb.text.trim();
    final nameAr = _nameAr.text.trim();
    final primary = nameCkb.isNotEmpty
        ? nameCkb
        : nameEn.isNotEmpty
            ? nameEn
            : nameAr;
    if (primary.isEmpty) {
      ApiErrors.showMessage(context, strings.tr('validation_name'));
      return;
    }
    if (_leafAttributes.isNotEmpty) {
      final attrs = _attrFormKey.currentState?.submit();
      if (attrs == null) {
        ApiErrors.showMessage(context, strings.tr('validation_attributes'));
        return;
      }
      _attributeValues = attrs;
    }
    setState(() => _busy = true);

    final productTiers = _collectProductTiers();
    final legacyRetail = productTiers.isNotEmpty ? productTiers.first.price : 0.0;
    final legacyWholesale =
        productTiers.length > 1 ? productTiers[1].price : 0.0;
    final legacyDivider =
        productTiers.length > 2 ? productTiers[2].price : 0.0;
    final wholesaleMoq =
        productTiers.length > 1 ? productTiers[1].moq : 1;
    final dividerMoq = productTiers.length > 2 ? productTiers[2].moq : 1;
    final items = _items.isEmpty ? [const ProductVariantItem()] : _items;
    final sizes = [
      for (final v in items)
        if (v.size.trim().isNotEmpty) v.size.trim(),
    ];
    final stock = items.fold<int>(0, (s, v) => s + (v.stock < 0 ? 0 : v.stock));
    final imagePayloads = _slots.map((slot) => slot.toApiValue()).toList();
    final summaryCkb = _summaryCkb.text.trim();
    final summaryEn = _summaryEn.text.trim();
    final summaryAr = _summaryAr.text.trim();
    final costIqd = LaniMoney.toIqd(_cost.text);
    final variants = items.map((v) => v.toApiJson(productTiers)).toList();
    final body = <String, dynamic>{
      'name': primary,
      'nameEn': nameEn.isNotEmpty ? nameEn : primary,
      'nameCkb': nameCkb.isNotEmpty ? nameCkb : primary,
      'nameAr': nameAr.isNotEmpty ? nameAr : primary,
      'summary': summaryCkb.isNotEmpty
          ? summaryCkb
          : summaryEn.isNotEmpty
              ? summaryEn
              : summaryAr,
      'summaryEn': summaryEn,
      'summaryCkb': summaryCkb,
      'summaryAr': summaryAr,
      'barcode': _barcode.text.trim(),
      'category': _category ?? '',
      'categoryId': _categoryId,
      'attributes': [
        for (final e in _attributeValues.entries)
          if (e.key.toString().isNotEmpty)
            {'attribute_id': e.key, 'value': e.value},
      ],
      'brand': _brand.text.trim(),
      'paidPriceUsd': costIqd,
      'costPriceUsd': costIqd,
      'costPrice': costIqd,
      'retailPrice': legacyRetail,
      'retailPriceUsd': legacyRetail,
      'wholesalePrice': legacyWholesale,
      'wholesalePriceUsd': legacyWholesale,
      'wholesaleMoq': wholesaleMoq,
      'dividerPrice': legacyDivider > 0 ? legacyDivider : null,
      'dividerPriceUsd': legacyDivider > 0 ? legacyDivider : null,
      'dividerMoq': dividerMoq,
      'priceTiers': productTiers.map((t) => t.toJson()).toList(),
      'stock': _trackInventory ? stock : 0,
      'isAvailable': _available,
      'trackInventory': _trackInventory,
      'skipAiLocalize': true,
      'images': imagePayloads,
      if (imagePayloads.isNotEmpty) 'image': imagePayloads.first,
      'colors': encodeProductColors(_selectedColors),
      'colorOptions': buildColorOptionsPayload(
        _selectedColors,
        extraNames: [
          for (final v in items)
            if (v.color.trim().isNotEmpty) v.color.trim(),
        ],
        options: _colorCatalog,
        imageUrlByColor: {
          for (final v in items)
            if (v.color.trim().isNotEmpty &&
                (v.imageUrl ?? '').trim().isNotEmpty)
              v.color.trim(): v.imageUrl!.trim(),
        },
      ),
      'size': sizes.join(', '),
      'variants': variants,
    };

    try {
      final api = ref.read(sellerApiProvider);
      final ProductItem saved;
      if (widget.product == null && _savedProductId == null) {
        saved = await api.createProduct(body);
        // Persist the created id so a retry (e.g. after video-upload failure)
        // calls updateProduct instead of creating a second product.
        _savedProductId = saved.id.trim().isNotEmpty ? saved.id.trim() : null;
      } else {
        final editId = _savedProductId ?? widget.product!.id;
        saved = await api.updateProduct(editId, body);
      }

      final productId = saved.id.trim().isNotEmpty
          ? saved.id.trim()
          : (_savedProductId ?? widget.product?.id ?? '').trim();

      if (productId.isNotEmpty &&
          _localVideoPath != null &&
          _localVideoPath!.trim().isNotEmpty) {
        if (mounted) {
          setState(() => _videoStatus = strings.tr('video_uploading'));
        }
        await api.uploadProductVideo(
          productId,
          filePath: _localVideoPath!.trim(),
          startTimeSec: _videoStartSec,
          durationSec: _videoClipDurationSec,
        );
      } else if (productId.isNotEmpty &&
          _clearRemoteVideo &&
          (widget.product?.videoUrl ?? '').trim().isNotEmpty) {
        await api.deleteProductVideo(productId);
      }

      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) await ApiErrors.showErrorDialog(context, ref, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _quickAddCategory() async {
    final strings = ref.read(stringsProvider);
    ApiErrors.showMessage(
      context,
      strings.tr('categories_platform_only_hint'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final money = ref.watch(moneyDisplayProvider);
    final lang = ref.watch(localeProvider);
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final cur = money.currency.toUpperCase();

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.product != null) ...[
              LaniSpringTap(
                onTap: _busy
                    ? null
                    : () {
                        context.push(
                          '/promote',
                          extra: {
                            'productId': widget.product!.id,
                            'productName': widget.product!.displayName,
                            'categoryId': widget.product!.categoryId,
                          },
                        );
                      },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        FLucideIcons.megaphone,
                        color: LaniColors.primary,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        strings.tr('promote'),
                        style: const TextStyle(
                          color: LaniColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Divider(height: 1, color: LaniColors.border),
              const SizedBox(height: 14),
            ],
            Text(
              strings.tr('images_label'),
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: LaniColors.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              strings.tr('images_enhance_hint'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: LaniColors.textSecondary,
                  ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (var i = 0; i < _slots.length; i++)
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppTheme.radius),
                        child: SizedBox(
                          width: 96,
                          height: 96,
                          child: _slots[i].preview(),
                        ),
                      ),
                      Positioned(
                        top: 4,
                        left: 4,
                        child: LaniSpringTap(
                          enabled: !_busy,
                          onTap: () => _editSlot(i),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: LaniColors.primary.withValues(alpha: 0.92),
                              shape: BoxShape.circle,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(5),
                              child: Icon(
                                FLucideIcons.pencil,
                                size: 15,
                                color: LaniColors.onPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: LaniSpringTap(
                          enabled: !_busy,
                          onTap: () => setState(() => _slots.removeAt(i)),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: LaniColors.text.withValues(alpha: 0.54),
                              shape: BoxShape.circle,
                            ),
                            child: Padding(
                              padding: EdgeInsets.all(4),
                              child: Icon(
                                FLucideIcons.x,
                                size: 16,
                                color: LaniColors.onPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                if (_slots.length < _maxImages)
                  LaniDropzone(
                    onTap: _busy ? null : _chooseImageSource,
                  ),
              ],
            ),
            if (_busy && !_translating) ...[
              const SizedBox(height: 8),
              Text(
                (_videoStatus != null &&
                        (_videoStatus!.contains('…') ||
                            _videoStatus == strings.tr('video_uploading')))
                    ? _videoStatus!
                    : strings.tr('enhancing_image'),
                style: TextStyle(color: LaniColors.textSecondary),
              ),
            ],
            const LaniFieldGap(),
            Text(
              strings.tr('product_video_label'),
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: LaniColors.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              strings.tr('product_video_hint'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: LaniColors.textSecondary,
                  ),
            ),
            const SizedBox(height: 10),
            if (_previewVideoUrl != null) ...[
              if (_localVideoPath != null) ...[
                VideoClipTrimmer(
                  key: ValueKey(_localVideoPath),
                  filePath: _localVideoPath!,
                  startSec: _videoStartSec,
                  durationSec: _videoClipDurationSec,
                  maxClipSec: _clipSec,
                  minClipSec: _minClipSec,
                  enabled: !_busy,
                  hintText: strings.tr('video_trim_hint'),
                  onChanged: (range) {
                    setState(() {
                      _videoStartSec = range.startSec;
                      _videoClipDurationSec = range.durationSec;
                    });
                  },
                ),
              ] else ...[
                Stack(
                  children: [
                    ProductVideoPlayer(url: _previewVideoUrl!),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: LaniSpringTap(
                        enabled: !_busy,
                        onTap: _clearVideo,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: LaniColors.text.withValues(alpha: 0.54),
                            shape: BoxShape.circle,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Icon(
                              FLucideIcons.x,
                              size: 18,
                              color: LaniColors.onPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  LaniOutlineButton(
                    label: strings.tr('video_change'),
                    expand: false,
                    onPress: _busy ? null : _chooseVideoSource,
                  ),
                  const SizedBox(width: 8),
                  LaniSpringTap(
                    onTap: _busy ? null : _clearVideo,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Text(
                        strings.tr('video_remove'),
                        style: const TextStyle(
                          color: LaniColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (_localVideoPath != null) ...[
                const SizedBox(height: 6),
                Text(
                  strings.tr('video_10s_lock'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: LaniColors.textMuted,
                      ),
                ),
              ],
            ] else ...[
              LaniSpringTap(
                enabled: !_busy,
                onTap: _chooseVideoSource,
                child: Container(
                    height: 96,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppTheme.radius),
                      border: Border.all(color: LaniColors.border, width: 1.5),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          LaniColors.text.withValues(alpha: 0.04),
                          LaniColors.text.withValues(alpha: 0.01),
                        ],
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          FLucideIcons.video,
                          color: LaniColors.primary,
                          size: 28,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          strings.tr('video_add'),
                          style: TextStyle(
                            color: LaniColors.primary,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
              ),
            ],
            if (_videoStatus != null && !_busy) ...[
              const SizedBox(height: 6),
              Text(
                _videoStatus!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: LaniColors.textSecondary,
                    ),
              ),
            ],
            const LaniFieldGap(),
            LaniTextField(
              controller: _nameCkb,
              label: strings.tr('name_ckb'),
            ),
            const LaniFieldGap(),
            LaniTextField(
              controller: _nameEn,
              label: strings.tr('name_en'),
            ),
            const LaniFieldGap(),
            LaniTextField(
              controller: _nameAr,
              label: strings.tr('name_ar'),
            ),
            const LaniFieldGap(),
            LaniTextField(
              controller: _summaryCkb,
              maxLines: 3,
              label: strings.tr('summary_ckb'),
            ),
            const LaniFieldGap(),
            LaniTextField(
              controller: _summaryEn,
              maxLines: 3,
              label: strings.tr('summary_en'),
            ),
            const LaniFieldGap(),
            LaniTextField(
              controller: _summaryAr,
              maxLines: 3,
              label: strings.tr('summary_ar'),
            ),
            const SizedBox(height: 8),
            LaniOutlineButton(
              label: _translating
                  ? strings.tr('translating')
                  : strings.tr('translate_with_ai'),
              onPress: (_busy || _translating) ? null : _translateWithAi,
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                strings.tr('translate_with_ai_hint'),
                style: TextStyle(
                  color: LaniColors.textSecondary,
                  fontSize: 12,
                  height: 1.35,
                ),
              ),
            ),
            const LaniFieldGap(),
            LaniFormRow(
              left: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LaniTextField(
                    controller: _sku,
                    label: strings.tr('sku'),
                    enabled: false,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      strings.tr('sku_locked_hint') == 'sku_locked_hint'
                          ? 'Auto ID (LC-********). Not editable'
                          : strings.tr('sku_locked_hint'),
                      style: TextStyle(
                        color: LaniColors.textSecondary,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
              right: Directionality(
                textDirection: TextDirection.ltr,
                child: LaniTextField(
                  controller: _barcode,
                  label: strings.tr('barcode'),
                  suffix: LaniBarIcon(
                    tooltip: strings.tr('scan_barcode'),
                    icon: FLucideIcons.scanBarcode,
                    onTap: _busy
                        ? null
                        : () async {
                            final code = await scanProductBarcode(
                              context,
                              title: strings.tr('scan_barcode'),
                            );
                            if (!mounted || code == null || code.isEmpty) {
                              return;
                            }
                            setState(() => _barcode.text = code);
                          },
                  ),
                ),
              ),
            ),
            const LaniFieldGap(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: LaniTgCell(
                    title: strings.tr('category'),
                    subtitle: (_category ?? '').trim().isEmpty
                        ? strings.tr('choose_leaf_category')
                        : _category!,
                    trailing: const Icon(
                      FLucideIcons.folders,
                      color: LaniColors.textMuted,
                      size: 20,
                    ),
                    showDivider: false,
                    onTap: _busy ? null : _pickLeafCategory,
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Tooltip(
                    message: strings.tr('categories_platform_only_hint'),
                    child: LaniSpringTap(
                      enabled: !_busy,
                      onTap: _quickAddCategory,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: LaniColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: Icon(
                            FLucideIcons.info,
                            color: _busy
                                ? LaniColors.textSecondary
                                : LaniColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (_leafAttributes.isNotEmpty) ...[
              const LaniFieldGap(),
              Text(
                strings.tr('category_attributes'),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: LaniColors.text,
                ),
              ),
              const SizedBox(height: 8),
              DynamicAttributeForm(
                key: _attrFormKey,
                attributes: _leafAttributes,
                initialValues: _attributeValues,
                showSubmit: false,
              ),
            ],
            const LaniFieldGap(),
            LaniTextField(
              controller: _brand,
              label: strings.tr('brand'),
            ),
            const LaniFieldGap(),
            ProductColorPicker(
              selected: _selectedColors,
              options: _colorCatalog,
              title: strings.tr('colors'),
              hint: strings.tr('colors_select_hint'),
              lang: lang.code,
              onChanged: (next) => setState(() => _selectedColors = next),
            ),
            const LaniFieldGap(),
            LaniTextField(
              controller: _cost,
              keyboardType: TextInputType.number,
              label: '${strings.tr('cost_price')} ($cur)',
              hint: strings.tr('price_stored_iqd_hint'),
            ),
            const LaniFieldGap(),
            Text(
              strings.tr('stock_mode_label'),
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: LaniColors.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              strings.tr('stock_mode_hint'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: LaniColors.textSecondary,
                  ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                LaniFilterChip(
                  label: strings.tr('stock_mode_quantity'),
                  selected: _trackInventory,
                  onSelected: (_) {
                    if (_busy) return;
                    setState(() => _trackInventory = true);
                  },
                ),
                LaniFilterChip(
                  label: strings.tr('stock_mode_status'),
                  selected: !_trackInventory,
                  onSelected: (_) {
                    if (_busy) return;
                    setState(() => _trackInventory = false);
                  },
                ),
              ],
            ),
            const LaniFieldGap(),
            ProductPricesAndItemsEditor(
              tierMoq: _tierMoq,
              tierPrice: _tierPrice,
              items: _items,
              selectedColors: _selectedColors,
              colorOptions: _colorCatalog,
              enabled: !_busy,
              trackInventory: _trackInventory,
              onColorsChanged: (next) => setState(() => _selectedColors = next),
              onItemsChanged: (next) => setState(() => _items = next),
            ),
            LaniSwitchTile(
              title: _trackInventory
                  ? strings.tr('available')
                  : strings.tr('stock_status_in_stock'),
              value: _available,
              onChange: (v) => setState(() => _available = v),
            ),
            if (!_trackInventory)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _available
                      ? strings.tr('stock_status_in_stock_hint')
                      : strings.tr('stock_status_out_hint'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: LaniColors.textSecondary,
                      ),
                ),
              ),
            const SizedBox(height: 8),
            LaniPrimaryButton(
              label: strings.tr('save'),
              onPress: _busy ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}



class _GallerySlot {
  _GallerySlot._({this.remoteUrl, this.bytes, this.mime});

  factory _GallerySlot.remote(String url) => _GallerySlot._(remoteUrl: url);
  factory _GallerySlot.local(Uint8List bytes, String mime) =>
      _GallerySlot._(bytes: bytes, mime: mime);

  final String? remoteUrl;
  final Uint8List? bytes;
  final String? mime;

  String toApiValue() {
    if (bytes != null && bytes!.isNotEmpty) {
      return 'data:${mime ?? 'image/jpeg'};base64,${base64Encode(bytes!)}';
    }
    return remoteUrl ?? '';
  }

  Widget preview() {
    if (bytes != null) {
      return Image.memory(bytes!, fit: BoxFit.cover);
    }
    final url = remoteUrl;
    if (url != null && url.isNotEmpty) {
      var resolved = url;
      if (resolved.startsWith('/')) {
        resolved = '${ApiConstants.baseUrl}$resolved';
      }
      return CachedNetworkImage(
        imageUrl: resolved,
        httpHeaders: networkImageHeadersFor(resolved),
        memCacheWidth: 800,
        fit: BoxFit.cover,
        errorWidget: (_, _, _) => const Icon(FLucideIcons.imageOff),
      );
    }
    return const Icon(FLucideIcons.imageOff);
  }
}
