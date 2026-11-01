// File: lib/screens/profile_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/input_validators.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/app_rating.dart';
import 'package:lanicenter/widgets/profile_avatar.dart';
import 'package:lanicenter/widgets/auth_guard.dart';
import 'package:lanicenter/widgets/brand_logo.dart';
import 'package:lanicenter/widgets/language_picker.dart';

import 'package:lanicenter/widgets/native_glass/native_glass_tab_bar.dart';
import 'package:lanicenter/widgets/profile/subscription_card.dart';
import 'package:lanicenter/widgets/supplier_apply_sheet.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:share_plus/share_plus.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _ensureAuth(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<AppStrings> s,
  ) async {
    await requireAuth(context, ref, reason: s.tr('auth_profile'));
  }

  Future<void> _signOut(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<AppStrings> s,
  ) async {
    LaniMotion.mediumHaptic();
    final ok = await showLaniConfirmDialog(
      context,
      title: s.tr('sign_out'),
      message: s.tr('profile_signout_confirm'),
      confirmLabel: s.tr('sign_out'),
      cancelLabel: s.tr('profile_cancel'),
    );
    if (ok != true) return;
    await ref.read(authProvider.notifier).logout();
    await ref.read(cartProvider.notifier).refresh();
    await ref.read(wishlistProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final s = ref.watch(stringsProvider);
    final wishCount = ref.watch(wishlistProvider).length;
    final cartCount = ref.watch(cartProvider).valueOrNull?.itemCount ?? 0;
    final orderCount = auth.isAuthenticated
        ? (ref.watch(ordersProvider).valueOrNull?.length ?? 0)
        : 0;

    return Scaffold(
      // Canvas (not flat white) so SwiftUI / Fresnel glass cards can refract.
      backgroundColor: LaniColors.canvasOf(context),
      body: SafeArea(
        // Shell owns status-bar + dock limits.
        top: false,
        bottom: false,
        child: RefreshIndicator(
          color: Theme.of(context).colorScheme.primary,
          onRefresh: () async {
            await ref.read(wishlistProvider.notifier).refresh();
            await ref.read(cartProvider.notifier).refresh(showLoading: false);
            if (ref.read(authProvider).isAuthenticated) {
              await ref.read(authProvider.notifier).syncProfile();
              ref.invalidate(ordersProvider);
              ref.invalidate(membershipPlusProvider);
              await ref.read(ordersProvider.future);
            }
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: LaniScrollPhysics(),
            ),
            // Soft end gap — shell Column already owns the dock.
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              NativeGlassTabBar.contentBottomPadding(context),
            ),
            children: [
              LaniStagger(
                step: const Duration(milliseconds: 35),
                children: [
                  SizedBox(
                    height: 48,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const BrandWordmark(height: 32, maxWidth: 180),
                        PositionedDirectional(
                          end: 0,
                          child: auth.isAuthenticated
                              ? LaniBarIcon(
                                  tooltip: s.tr('sign_out'),
                                  icon: FLucideIcons.logOut,
                                  onTap: () => _signOut(context, ref, s),
                                )
                              : const LanguagePickerButton(),
                        ),
                      ],
                    ),
                  ),
                  if (auth.isAuthenticated)
                    _CenteredAccountHero(
                      name: auth.buyer!.name,
                      phone: auth.buyer!.phone,
                      email: auth.buyer!.email,
                      avatarSource: auth.buyer!.avatarDisplaySource,
                      onEdit: () {
                        LaniMotion.lightHaptic();
                        context.push('/profile/edit');
                      },
                    )
                  else
                    _CenteredGuestHero(
                      onSignIn: () => _ensureAuth(context, ref, s),
                      s: s,
                    ),
                  const SizedBox(height: 14),
                  const SubscriptionCard(),
                  _MenuCard(
                    children: [
                      _MenuTile(
                        icon: FLucideIcons.store,
                        title: s.tr('sell_on_lani'),
                        subtitle: s.tr('sell_on_lani_sub'),
                        onTap: () {
                          LaniMotion.lightHaptic();
                          unawaited(showSupplierApplySheet(context));
                        },
                      ),
                      _MenuTile(
                        icon: FLucideIcons.share2,
                        title: s.tr('share_app'),
                        subtitle: s.tr('share_app_sub'),
                        onTap: () async {
                          LaniMotion.lightHaptic();
                          final url = ApiConstants.appWebHost;
                          // LTR isolate keeps the URL intact next to RTL copy.
                          final safeUrl = '\u2066$url\u2069';
                          var msg = s.tr('share_app_message', {'url': safeUrl});
                          msg = msg.replaceAll(r'\n', '\n').trim();
                          await SharePlus.instance.share(
                            ShareParams(text: msg),
                          );
                        },
                        showDivider: false,
                      ),
                    ],
                  ),
                  _MenuCard(
                    children: [
                      _MenuTile(
                        icon: FLucideIcons.shoppingBag,
                        title: s.tr('cart_title'),
                        subtitle: s.tr('profile_cart_sub'),
                        badge: cartCount > 0 ? '$cartCount' : null,
                        onTap: () {
                          LaniMotion.lightHaptic();
                          context.go('/cart');
                        },
                      ),
                      _MenuTile(
                        icon: FLucideIcons.heart,
                        title: s.tr('wishlist_title'),
                        subtitle: s.tr('profile_wishlist_sub'),
                        badge: wishCount > 0 ? '$wishCount' : null,
                        onTap: () {
                          LaniMotion.lightHaptic();
                          // Root overlay — must not replace Profile as the shell tab.
                          context.push('/favorites');
                        },
                      ),
                      _MenuTile(
                        icon: FLucideIcons.gift,
                        title: s.tr('loyalty_title'),
                        subtitle: s.tr('loyalty_profile_sub'),
                        onTap: () async {
                          LaniMotion.lightHaptic();
                          if (!auth.isAuthenticated) {
                            await _ensureAuth(context, ref, s);
                            if (!context.mounted) return;
                            if (!ref.read(authProvider).isAuthenticated) return;
                          }
                          if (!context.mounted) return;
                          context.push('/loyalty');
                        },
                      ),
                      _MenuTile(
                        icon: FLucideIcons.receiptText,
                        title: s.tr('orders_title'),
                        subtitle: s.tr('profile_orders_sub'),
                        badge: orderCount > 0 ? '$orderCount' : null,
                        onTap: () async {
                          LaniMotion.lightHaptic();
                          if (!auth.isAuthenticated) {
                            await _ensureAuth(context, ref, s);
                            if (!context.mounted) return;
                            if (!ref.read(authProvider).isAuthenticated) return;
                          }
                          if (!context.mounted) return;
                          context.push('/orders');
                        },
                      ),
                      _MenuTile(
                        icon: FLucideIcons.users,
                        title: s.tr('following_title'),
                        subtitle: s.tr('profile_following_sub'),
                        onTap: () async {
                          LaniMotion.lightHaptic();
                          if (!auth.isAuthenticated) {
                            await _ensureAuth(context, ref, s);
                            if (!context.mounted) return;
                            if (!ref.read(authProvider).isAuthenticated) return;
                          }
                          if (!context.mounted) return;
                          context.push('/following');
                        },
                      ),
                      _MenuTile(
                        icon: FLucideIcons.bell,
                        title: s.tr('notifications'),
                        subtitle: s.tr('notifications_orders'),
                        onTap: () {
                          LaniMotion.lightHaptic();
                          context.push('/notifications');
                        },
                      ),
                      _MenuTile(
                        icon: FLucideIcons.mapPin,
                        title: s.tr('saved_addresses'),
                        subtitle: s.tr('use_saved_address'),
                        onTap: () async {
                          LaniMotion.lightHaptic();
                          if (!auth.isAuthenticated) {
                            await _ensureAuth(context, ref, s);
                            if (!context.mounted) return;
                            if (!ref.read(authProvider).isAuthenticated) return;
                          }
                          if (!context.mounted) return;
                          context.push('/addresses');
                        },
                      ),
                      _MenuTile(
                        icon: FLucideIcons.settings,
                        title: s.tr('settings_title'),
                        subtitle: s.tr('settings_profile_sub'),
                        onTap: () {
                          LaniMotion.lightHaptic();
                          context.push('/settings');
                        },
                        showDivider: false,
                      ),
                    ],
                  ),
                  _MenuCard(
                    children: [
                      _MenuTile(
                        icon: FLucideIcons.gavel,
                        title: s.tr('legal_title'),
                        subtitle: s.tr('privacy_policy'),
                        onTap: () {
                          LaniMotion.lightHaptic();
                          context.push('/legal');
                        },
                      ),
                      _MenuTile(
                        icon: FLucideIcons.headset,
                        title: s.tr('support_live_chat'),
                        subtitle: s.tr('support_live_chat_sub'),
                        onTap: () {
                          LaniMotion.lightHaptic();
                          context.push('/support/chat');
                        },
                      ),
                      _MenuTile(
                        icon: FLucideIcons.star,
                        title: s.tr('rate_app'),
                        subtitle: s.tr('rate_app_sub'),
                        onTap: () async {
                          LaniMotion.lightHaptic();
                          final ok = await AppRating.openStore();
                          if (!context.mounted) return;
                          if (!ok) {
                            showLaniErrorToast(
                              context,
                              s.tr('rate_app_failed'),
                            );
                          }
                        },
                        showDivider: false,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CenteredAccountHero extends StatelessWidget {
  const _CenteredAccountHero({
    required this.name,
    this.phone,
    this.email,
    this.avatarSource = '',
    this.onEdit,
  });

  final String name;
  final String? phone;
  final String? email;
  final String avatarSource;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final phoneLabel = InputValidators.displayPhone(phone);
    return Column(
      children: [
        LaniTapScale(
          onTap: onEdit,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              ProfileAvatar(source: avatarSource, nameFallback: name, size: 96),
              if (onEdit != null)
                PositionedDirectional(
                  end: 0,
                  bottom: 0,
                  child: LaniPrimaryIconButton(
                    icon: FLucideIcons.pencil,
                    size: 32,
                    iconSize: 14,
                    onPress: onEdit,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          name,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 22,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        if (email != null && email!.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            email!.trim(),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ] else if (phoneLabel.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            phoneLabel,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    );
  }
}

class _CenteredGuestHero extends StatelessWidget {
  const _CenteredGuestHero({required this.onSignIn, required this.s});

  final VoidCallback onSignIn;
  final AsyncValue<AppStrings> s;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const GuestAvatar(size: 96),
        const SizedBox(height: 14),
        Text(
          s.tr('profile_guest_name'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 22,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          s.tr('profile_guest_hint'),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 14),
        LaniPrimaryButton(label: s.tr('sign_in_register'), onPress: onSignIn),
      ],
    );
  }
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // Same white card on the Ocean canvas as Settings — not a grey glass pane.
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: LaniColors.surfaceOf(context),
          borderRadius: BorderRadius.circular(26),
          boxShadow: LaniSurfaces.elevationSoft,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.badge,
    this.showDivider = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? badge;
  final VoidCallback onTap;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LaniAppleListRow(
      title: title,
      subtitle: subtitle,
      onTap: onTap,
      showSeparator: showDivider,
      leading: SizedBox(
        width: 42,
        height: 42,
        child: DecoratedBox(
          decoration: LaniSurfaces.compactM3(scheme, selected: true),
          child: Center(
            child: Icon(icon, color: LaniColors.primary, size: 22),
          ),
        ),
      ),
      trailing: badge == null
          ? LaniDirectionalIcons.chevronForward(
              size: 18,
              color: scheme.onSurfaceVariant,
            )
          : DecoratedBox(
              decoration: LaniSurfaces.chipM3(
                Theme.of(context).colorScheme,
                selected: true,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: Text(
                  badge!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
    );
  }
}
