import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/providers/shell_fab_provider.dart';
import 'package:lanicenter_supplier/screens/notifications_screen.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';
import 'package:lanicenter_supplier/widgets/brand_logo.dart';
import 'package:lanicenter_supplier/widgets/seller_notification_ui.dart';

/// Shared page header — same Forui [FHeader] chrome as buyer [LaniPage].
class SellerTopBar extends ConsumerWidget {
  const SellerTopBar({
    super.key,
    this.title,
    this.extraActions,
    this.showBack = false,
    this.showNotifications = true,
    this.onBack,
  });

  final String? title;
  final List<Widget>? extraActions;
  final bool showBack;
  final bool showNotifications;
  final VoidCallback? onBack;

  Future<void> _openNotificationsSheet(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<AppStrings> strings,
  ) async {
    final prevFab = ref.read(shellFabVisibleProvider);
    ref.read(shellFabVisibleProvider.notifier).state = false;
    try {
      final title = strings.valueOrNull?.tr('notifications') ?? 'Notifications';
      await showLaniSheet<void>(
        context: context,
        title: title,
        mainAxisMaxRatio: 0.55,
        builder: (sheetContext) {
          return _NotificationsPreviewSheet(
            strings: strings,
            onSeeAll: () {
              Navigator.of(sheetContext).pop();
              context.push('/notifications');
            },
          );
        },
      );
    } finally {
      ref.read(shellFabVisibleProvider.notifier).state = prevFab;
    }
  }

  Widget _titleRow(String label) {
    return Row(
      children: [
        const BrandMark(size: 28),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  void _pop(BuildContext context) {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
      return;
    }
    final nav = Navigator.of(context);
    if (nav.canPop()) nav.pop();
  }

  Widget _nestedTitle(String label) {
    return Text(
      label,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(liveNotificationsSyncProvider);
    final strings = ref.watch(stringsProvider);
    final unread = ref.watch(unreadCountProvider).valueOrNull ?? 0;
    final label = (title ?? '').trim();
    final titleText = label.isEmpty ? strings.tr('app_name') : label;
    final router = GoRouter.maybeOf(context);
    final canPop = showBack &&
        ((router?.canPop() ?? false) || Navigator.of(context).canPop());

    final suffixes = <Widget>[
      ...?extraActions,
      if (showNotifications)
        FHeaderAction(
          semanticsTooltip: strings.tr('notifications'),
          onPress: () => _openNotificationsSheet(context, ref, strings),
          icon: Badge(
            isLabelVisible: unread > 0,
            backgroundColor: LaniColors.danger,
            label: Text(unread > 99 ? '99+' : '$unread'),
            child: const Icon(FLucideIcons.bell),
          ),
        ),
    ];

    final desktop = LaniBreakpoints.isDesktop(MediaQuery.sizeOf(context).width);
    if (desktop) {
      final scheme = Theme.of(context).colorScheme;
      final headerStyle = context.theme.headerStyles.resolve({
        FHeaderVariant.root,
        context.platformVariant,
      });
      return ColoredBox(
        color: LaniColors.background,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 16, 0),
          child: Row(
            children: [
              if (canPop)
                LaniSpringTap(
                  onTap: () {
                    LaniMotion.lightHaptic();
                    final back = onBack;
                    if (back != null) {
                      back();
                    } else {
                      _pop(context);
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(end: 12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        LaniDirectionalIcons.arrowBack(
                          color: LaniSupplier.primary,
                          size: 18,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          strings.tr('back'),
                          style: const TextStyle(
                            color: LaniSupplier.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: Text(
                  titleText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 28,
                    letterSpacing: -0.4,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              if (suffixes.isNotEmpty)
                FHeaderData(
                  actionStyle: headerStyle.actionStyle,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: suffixes,
                  ),
                ),
            ],
          ),
        ),
      );
    }

    if (canPop) {
      return FHeader.nested(
        // Slide-across steals a still click on the Mac, so the back arrow
        // looks tappable and does nothing.
        style: FHeaderStyleDelta.delta(
          slidableActions: FVariantsValueDelta.delta([
            FVariantValueDeltaOperation.all(false),
          ]),
        ),
        title: _nestedTitle(titleText),
        prefixes: [
          FHeaderAction(
            semanticsTooltip: strings.tr('back'),
            icon: LaniDirectionalIcons.arrowBack(),
            onPress: onBack ?? () => _pop(context),
          ),
        ],
        suffixes: suffixes,
      );
    }

    return FHeader(
      title: _titleRow(titleText),
      suffixes: suffixes,
    );
  }
}

class _NotificationsPreviewSheet extends ConsumerStatefulWidget {
  const _NotificationsPreviewSheet({
    required this.strings,
    required this.onSeeAll,
  });

  final AsyncValue<AppStrings> strings;
  final VoidCallback onSeeAll;

  @override
  ConsumerState<_NotificationsPreviewSheet> createState() =>
      _NotificationsPreviewSheetState();
}

class _NotificationsPreviewSheetState
    extends ConsumerState<_NotificationsPreviewSheet> {
  var _markedAllRead = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _markAllReadOnce());
  }

  Future<void> _markAllReadOnce() async {
    if (_markedAllRead || !mounted) return;
    _markedAllRead = true;
    try {
      await ref.read(sellerApiProvider).markAllNotificationsRead();
      ref.invalidate(notificationsProvider);
      ref.invalidate(unreadCountProvider);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final async = ref.watch(notificationsProvider);
    final appStrings =
        strings.valueOrNull ?? AppStrings(const {}, AppLang.ckb);

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.42,
      child: async.when(
        loading: () => const LaniRowSkeleton(rows: 4, padding: EdgeInsets.zero),
        error: (_, _) => Center(
          child: LaniOutlineButton(
            label: strings.tr('retry'),
            expand: false,
            onPress: () => ref.invalidate(notificationsProvider),
          ),
        ),
        data: (page) {
          if (page.items.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  strings.tr('notifications_empty'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: LaniColors.textMuted),
                ),
              ),
            );
          }
          final previewCount = page.items.length.clamp(0, 12);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: LaniSpringTap(
                  onTap: widget.onSeeAll,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                    child: Text(
                      strings.tr('view_all'),
                      style: const TextStyle(
                        color: LaniColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(0, 0, 0, 8),
                  itemCount: previewCount,
                  itemBuilder: (context, i) {
                    final n = page.items[i];
                    return sellerNotificationCell(
                      item: n,
                      strings: appStrings,
                      showDivider: i < previewCount - 1,
                      onTap: () {
                        LaniMotion.lightHaptic();
                        Navigator.pop(context);
                        final orderId = n.orderId;
                        if (orderId != null && orderId.isNotEmpty) {
                          context.push('/orders/$orderId');
                        } else {
                          context.push('/notifications');
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
