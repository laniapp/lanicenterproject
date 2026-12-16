// File: lib/screens/shell_screen.dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/order_labels.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/models/app_vertical.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/biometric_lock.dart';
import 'package:lanicenter/services/local_push_service.dart';
import 'package:lanicenter/services/order_alert_service.dart';
import 'package:lanicenter/services/push_bootstrap.dart';
import 'package:lanicenter/services/session_idle_prefs.dart';
import 'package:lanicenter/widgets/brand_logo.dart';
import 'package:lanicenter/widgets/living_canvas.dart';
import 'package:lanicenter/widgets/force_update_gate.dart';
import 'package:lanicenter/widgets/native_glass/native_liquid_glass.dart';
import 'package:lanicenter/widgets/offline_banner.dart';
import 'package:lanicenter/widgets/home/collapse_with_scroll.dart';
import 'package:lanicenter/widgets/phone_verify_banner.dart';
import 'package:lanicenter/widgets/shell/lani_fab_nav.dart';
import 'package:lanicenter/widgets/supplier_apply_sheet.dart';

class ShellScreen extends ConsumerStatefulWidget {
  const ShellScreen({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends ConsumerState<ShellScreen>
    with WidgetsBindingObserver {
  final _alerts = OrderAlertService();
  final _bio = BiometricLock();
  final _idlePrefs = SessionIdlePrefs();
  Timer? _pollTimer;
  Timer? _idleTimer;
  DateTime _lastActivity = DateTime.now();
  bool _checkingAlerts = false;
  bool _locked = false;
  bool _prompting = false;
  bool _sessionUnlocked = false;
  String? _lockError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await LocalPushService.instance.init();
      if (!mounted) return;
      await ForceUpdateGate.checkAndPrompt(context, ref);
      if (!mounted) return;
      await _ensureSecureSession(autoPrompt: true);
      await _syncPushToken();
      await _checkOrderAlerts();
      _restartPoll();
      _restartIdleWatch();
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _idleTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _bumpActivity() {
    _lastActivity = DateTime.now();
  }

  void _restartIdleWatch() {
    _idleTimer?.cancel();
    _idleTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      _checkIdleTimeout();
    });
  }

  Future<void> _checkIdleTimeout() async {
    if (!mounted || _locked || _prompting) return;
    if (!ref.read(authProvider).isAuthenticated) return;
    final mins = await _idlePrefs.minutes;
    if (mins <= 0) return;
    if (DateTime.now().difference(_lastActivity) < Duration(minutes: mins)) {
      return;
    }
    _lastActivity = DateTime.now();
    if (await _bio.enabled) {
      _sessionUnlocked = false;
      if (mounted) {
        setState(() {
          _locked = true;
          _lockError = null;
        });
      }
      return;
    }
    // Idle auto-lock without biometrics must not wipe the login session.
    return;
  }

  void _restartPoll() {
    _pollTimer?.cancel();
    if (!ref.read(authProvider).isAuthenticated) return;
    // When FCM is live, poll less often (resume + rare check). Else every 45s.
    final secs = PushBootstrap.instance.isRemotePushActive ? 180 : 45;
    _pollTimer = Timer.periodic(Duration(seconds: secs), (_) {
      _checkOrderAlerts();
    });
  }

  Future<void> _syncPushToken() async {
    if (!ref.read(authProvider).isAuthenticated) return;
    await PushBootstrap.instance.syncToken(
      api: ref.read(apiClientProvider),
      authenticated: true,
      lang: ref.read(localeProvider).code,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Only fully backgrounded — not `inactive` (biometric dialog triggers that).
    if (state == AppLifecycleState.paused) {
      if (_prompting) return;
      _bio.enabled.then((on) {
        if (!on || !mounted) return;
        _sessionUnlocked = false;
        setState(() {
          _locked = true;
          _lockError = null;
        });
      });
      return;
    }
    if (state == AppLifecycleState.resumed) {
      if (_prompting) return;
      _bumpActivity();
      _ensureSecureSession(autoPrompt: true);
      _checkOrderAlerts();
      _restartPoll();
      _restartIdleWatch();
      // Live APK version check (throttled) when returning from background.
      if (mounted) {
        ForceUpdateGate.checkAndPrompt(context, ref, throttle: true);
      }
    }
  }

  Future<void> _ensureSecureSession({required bool autoPrompt}) async {
    if (!await _bio.enabled) {
      if (mounted) {
        setState(() {
          _locked = false;
          _sessionUnlocked = true;
          _lockError = null;
        });
      }
      return;
    }

    if (_sessionUnlocked) {
      if (mounted) setState(() => _locked = false);
      return;
    }

    if (mounted) {
      setState(() {
        _locked = true;
        _lockError = null;
      });
    }

    if (autoPrompt) {
      await _promptUnlock();
    }
  }

  Future<void> _promptUnlock() async {
    if (_prompting || _sessionUnlocked) return;
    if (!await _bio.enabled) return;

    _prompting = true;
    if (mounted) setState(() => _lockError = null);

    final s = ref.read(stringsProvider);
    final lang = ref.read(localeProvider);
    final types = await _bio.enrolledTypes();
    final hint = _bio.methodsSummary(types, rtl: lang.isRtl);

    final result = await _bio.authenticate(
      reason: s.tr('biometric_unlock'),
      title: s.tr('app_name'),
      hint: hint,
      cancel: s.tr('profile_cancel'),
      fallbackTitle: s.tr('biometric_use_device_pin'),
      force: true,
    );

    _prompting = false;
    if (!mounted) return;

    if (result.success) {
      _sessionUnlocked = true;
      setState(() {
        _locked = false;
        _lockError = null;
      });
      return;
    }

    setState(() {
      _locked = true;
      _sessionUnlocked = false;
      if (result.canceled) {
        _lockError = null;
      } else {
        _lockError = s.tr(result.errorKey ?? 'biometric_failed');
      }
    });
  }

  String _statusLabel(AsyncValue<AppStrings> s, String status) {
    return s.maybeWhen(
      data: (strings) => OrderLabels.orderStatus(strings, status),
      orElse: () => OrderLabels.orderStatus(null, status),
    );
  }

  Future<void> _checkOrderAlerts() async {
    if (_checkingAlerts || _locked) return;
    if (!ref.read(authProvider).isAuthenticated) {
      _pollTimer?.cancel();
      return;
    }
    _checkingAlerts = true;
    try {
      final orders = await ref.read(cartServiceProvider).fetchOrders();
      final changes = await _alerts.detectChanges(orders);
      if (!mounted || changes.isEmpty) return;
      final s = ref.read(stringsProvider);
      for (final change in changes) {
        final statusLabel = _statusLabel(s, change.status);
        final st = change.status.toUpperCase();
        final titleKey = switch (st) {
          'PROCESSING' || 'CONFIRMED' || 'PAID' => 'order_push_confirmed',
          'DISPATCHED' ||
          'SHIPPED' ||
          'OUT_FOR_DELIVERY' => 'order_push_shipped',
          'DELIVERED' => 'order_push_delivered',
          'CANCELLED' || 'CANCELED' || 'FAILED' => 'order_push_cancelled',
          _ => 'notifications_orders',
        };
        final body = s.maybeWhen(
          data: (strings) => OrderLabels.orderPushBody(
            strings,
            orderId: change.orderId,
            status: change.status,
          ),
          orElse: () => statusLabel,
        );
        await LocalPushService.instance.showOrderUpdate(
          orderId: change.orderId,
          title: s.tr(titleKey),
          body: body,
        );
      }
      if (!mounted) return;
      // Soft in-app hint for the first change while visible.
      final first = changes.first;
      showLaniToast(
        context,
        title: s.tr('order_status_updated', {
          'id': first.orderId.length > 8
              ? first.orderId.substring(0, 8)
              : first.orderId,
          'status': _statusLabel(s, first.status),
        }),
        actionLabel: s.tr('orders_title'),
        onAction: () => context.push('/orders/${first.orderId}'),
      );
    } catch (e) {
      debugPrint('[shell] order alerts soft-fail: $e');
    } finally {
      _checkingAlerts = false;
    }
  }

  /// Shop: 0 home, 1 categories, 2 deals, 3 cart, 4 profile.
  /// Classified: 0 explore, 1 videos, 2 plus, 3 favorites, 4 profile.
  int _navIndex(String location, {required bool classified}) {
    final path = Uri.tryParse(location)?.path ?? location;
    final p = path.startsWith('/') ? path : '/$path';
    if (classified) {
      if (p.startsWith('/wishlist') || p.contains('/wishlist')) return 3;
      if (p.startsWith('/profile') || p.contains('/profile')) return 4;
      return 0;
    }
    if (p.startsWith('/categories') || p.contains('/categories')) return 1;
    if (p.startsWith('/deals') || p.contains('/deals')) return 2;
    if (p.startsWith('/cart') || p.contains('/cart')) return 3;
    // Wishlist opened from Profile must keep Profile selected — never Home.
    if (p.startsWith('/wishlist') ||
        p.contains('/wishlist') ||
        p.startsWith('/profile') ||
        p.contains('/profile')) {
      return 4;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final go = GoRouterState.of(context);
    // matchedLocation is the route path (/cart), not lanicenter://app/cart.
    final location = go.matchedLocation.isNotEmpty
        ? go.matchedLocation
        : go.uri.path;
    final vertical = ref.watch(appVerticalProvider);
    final classified = vertical.usesClassifiedNav;
    final index = _navIndex(location, classified: classified);
    final cartCount = ref.watch(cartProvider).valueOrNull?.itemCount ?? 0;
    final s = ref.watch(stringsProvider);

    ref.listen(authProvider, (prev, next) {
      if (next.isAuthenticated) {
        _bumpActivity();
        _restartPoll();
        _restartIdleWatch();
        _syncPushToken();
        _checkOrderAlerts();
      } else {
        _pollTimer?.cancel();
        if (prev?.isAuthenticated == true) {
          unawaited(
            PushBootstrap.instance.clearToken(ref.read(apiClientProvider)),
          );
        }
      }
    });

    // Top route path (product/search/…) — not only the shell child path.
    final topPath = GoRouter.of(context).state.uri.path;
    final dockSuppressed = ref.watch(shellDockSuppressedProvider);
    final showDock = !_locked &&
        !dockSuppressed &&
        shellPathShowsDock(topPath);

    // Native UIWindow glass dock must hide off tab roots (covers PDP / sheets).
    ref.listen<bool>(
      shellDockSuppressedProvider,
      (prev, next) {
        if (next) {
          unawaited(LiquidGlassChannel.hideTabBarOverlay());
        }
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!showDock) {
        unawaited(LiquidGlassChannel.hideTabBarOverlay());
      }
    });

    final tabBar = !showDock
        ? null
        : NativeGlassTabBar(
            selectedIndex: index,
            cartCount: cartCount,
            wishlistCount: ref.watch(wishlistProvider).length,
            accentColor: vertical.accent,
            classified: classified,
            labels: LaniBottomNavLabels(
              home: s.softMin('nav_home_ib', s.tr('nav_home')),
              categories: s.softMin(
                'nav_categories_ib',
                s.tr('nav_categories'),
              ),
              cart: s.softMin('nav_cart_ib', s.tr('nav_cart')),
              wishlist: s.tr('nav_wishlist'),
              profile: s.softMin('nav_profile_ib', s.tr('nav_profile')),
              deals: s.tr('nav_deals'),
              videos: s.softMin('nav_videos', 'ڤیدیۆکان'),
              sell: s.softMin('nav_sell', 'فرۆشتن'),
            ),
            onSelect: (i) {
              if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
                HapticFeedback.selectionClick();
              }
              if (classified) {
                switch (i) {
                  case 0:
                    context.go('/');
                  case 1:
                    showLaniToast(
                      context,
                      title: s.softMin(
                        'vertical_videos_soon',
                        'ڤیدیۆکان بەم زووانە',
                      ),
                    );
                  case 2:
                    unawaited(showSupplierApplySheet(context));
                  case 3:
                    context.go('/wishlist');
                  case 4:
                    context.go('/profile');
                }
                return;
              }
              switch (i) {
                case 0:
                  context.go('/');
                case 1:
                  context.go('/categories');
                case 2:
                  context.go('/deals');
                case 3:
                  context.go('/cart');
                case 4:
                  context.go('/profile');
              }
            },
          );

    final body = _locked
        ? _LockGate(s: s, error: _lockError, onUnlock: _promptUnlock)
        : Column(
            children: [
              const OfflineBanner(),
              topPath == '/'
                  ? const CollapseWithHomeScroll(child: PhoneVerifyBanner())
                  : const PhoneVerifyBanner(),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const LaniLivingCanvas(),
                    widget.child,
                  ],
                ),
              ),
            ],
          );

    // Stack: body clipped between status bar + dock; nav floats on top.
    final Widget shell;
    if (showDock && tabBar != null) {
      final media = MediaQuery.of(context);
      final scrollTop = ref.watch(scrollToTopChromeProvider);
      final showScrollTop = scrollTop?.visible == true;
      final rtl = Directionality.of(context) == TextDirection.rtl;
      final topInset = LaniFabNav.statusTopInset(context);
      final navReserve = LaniFabNav.reservedHeight(context);
      final scrollTopBottom = navReserve + 16;
      // Body lives below a hard top limit and above the dock (+ gap).
      // Column (not Stack) so insets can't be painted over by children.
      final pageMedia = media.copyWith(
        padding: EdgeInsets.zero,
        viewPadding: EdgeInsets.zero,
      );
      // Dock: iOS 26+ = SwiftUI Liquid Glass overlay; Android = M3 NavigationBar.
      shell = Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: LaniColors.canvasOf(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: topInset),
                Expanded(
                  child: MediaQuery(
                    data: pageMedia,
                    child: _ShellBranchMotion(index: index, child: body),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: tabBar,
          ),
          if (showScrollTop)
            Positioned(
              bottom: scrollTopBottom,
              right: rtl ? null : NativeGlassTabBar.sideInset + 6,
              left: rtl ? NativeGlassTabBar.sideInset + 6 : null,
              child: Semantics(
                button: true,
                label: 'Back to top',
                child: NativeGlassIconButton(
                  icon: FLucideIcons.chevronUp,
                  size: 44,
                  onTap: () => scrollTop?.onPressed(),
                ),
              ),
            ),
        ],
      );
    } else {
      shell = FScaffold(childPad: false, footer: tabBar, child: body);
    }

    // Android back is owned by [LaniRootBackGuard] (app-wide).
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _bumpActivity(),
      onPointerMove: (_) => _bumpActivity(),
      child: shell,
    );
  }
}

class _LockGate extends StatelessWidget {
  const _LockGate({required this.s, required this.onUnlock, this.error});

  final AsyncValue<AppStrings> s;
  final VoidCallback onUnlock;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BrandMark(size: 88, asAppIcon: true),
                const SizedBox(height: 20),
                Text(
                  s.tr('app_name'),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 22,
                    color: context.theme.colors.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  s.tr('biometric_gate_hint'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: context.theme.colors.mutedForeground,
                    height: 1.4,
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.theme.colors.destructive),
                  ),
                ],
                const SizedBox(height: 24),
                LaniSpringButton(
                  label: s.tr('biometric_unlock_cta'),
                  icon: FLucideIcons.fingerprint,
                  onPress: onUnlock,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Slides the current shell branch in from the side.
///
/// The shell [child] is go_router's nested navigator, keyed with
/// `GlobalObjectKey(navigatorKey.hashCode)`. An [AnimatedSwitcher] that keeps
/// the previous branch mounts that int key twice (home after /profile).
class _ShellBranchMotion extends StatefulWidget {
  const _ShellBranchMotion({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_ShellBranchMotion> createState() => _ShellBranchMotionState();
}

class _ShellBranchMotionState extends State<_ShellBranchMotion>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: LaniMotion.fast,
    value: 1,
  );
  late final CurvedAnimation _curved = CurvedAnimation(
    parent: _controller,
    curve: LaniMotion.easeOut,
  );
  double _enterSign = 1;

  @override
  void didUpdateWidget(covariant _ShellBranchMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final forward = widget.index >= oldWidget.index;
    _enterSign = (forward ? 1.0 : -1.0) * (rtl ? -1.0 : 1.0);
    if (LaniMotion.reduced(context)) {
      _controller.value = 1;
      return;
    }
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _curved.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedBuilder(
        animation: _curved,
        child: widget.child,
        builder: (context, child) {
          return FractionalTranslation(
            translation: Offset(_enterSign * (1 - _curved.value), 0),
            child: child,
          );
        },
      ),
    );
  }
}
