import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lanicenter_supplier/models/order_item.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/screens/account_screen.dart';
import 'package:lanicenter_supplier/screens/earnings_screen.dart';
import 'package:lanicenter_supplier/screens/categories_screen.dart';
import 'package:lanicenter_supplier/screens/coupons_screen.dart';
import 'package:lanicenter_supplier/screens/dashboard_screen.dart';
import 'package:lanicenter_supplier/screens/inquiries_screen.dart';
import 'package:lanicenter_supplier/screens/login_screen.dart';
import 'package:lanicenter_supplier/screens/more_screen.dart';
import 'package:lanicenter_supplier/screens/notifications_screen.dart';
import 'package:lanicenter_supplier/screens/order_detail_screen.dart';
import 'package:lanicenter_supplier/screens/orders_screen.dart';
import 'package:lanicenter_supplier/screens/products_screen.dart';
import 'package:lanicenter_supplier/screens/promote_product_screen.dart';
import 'package:lanicenter_supplier/screens/reports_screen.dart';
import 'package:lanicenter_supplier/screens/reviews_audit_screen.dart';
import 'package:lanicenter_supplier/screens/report_bug_screen.dart';
import 'package:lanicenter_supplier/screens/settings_screen.dart';
import 'package:lanicenter_supplier/screens/shell_screen.dart';
import 'package:lanicenter_supplier/screens/splash_screen.dart';
import 'package:lanicenter_supplier/screens/staff_roles_screen.dart';
import 'package:lanicenter_supplier/features/counter/order/driver_screen.dart';
import 'package:lanicenter_supplier/features/counter/order/online_queue_screen.dart';
import 'package:lanicenter_supplier/features/counter/sale/counter_screen.dart';
import 'package:lanicenter_supplier/features/counter/shelf/count_screen.dart';
import 'package:lanicenter_supplier/features/kyc/kyc_onboarding_screen.dart';
/// Module-level keys survive hot reload; nesting them inside the provider
/// recreates GlobalKeys while old Navigators are still mounted → duplicate keys.
final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'rootNav');

Widget _orderDetail(GoRouterState state) {
  final extra = state.extra;
  if (extra is OrderItem) return OrderDetailScreen(order: extra);
  final id = state.pathParameters['id'] ?? '';
  return OrderDetailLoader(orderId: id);
}

GoRoute _overlayRoute({
  required String path,
  required String name,
  required Widget Function(BuildContext, GoRouterState) builder,
}) {
  return GoRoute(
    path: path,
    name: name,
    parentNavigatorKey: rootNavigatorKey,
    pageBuilder: (context, state) {
      final page = builder(context, state);
      final phone = LaniBreakpoints.isPhone(MediaQuery.sizeOf(context).width);
      if (phone) {
        return laniPushPage(
          key: state.pageKey,
          name: name,
          child: page,
        );
      }
      // Desktop keeps the same rail as the shell. A slide would drag that rail.
      return laniShellPage(
        key: state.pageKey,
        name: name,
        child: SupplierDeskFrame(path: state.uri.path, child: page),
      );
    },
  );
}

/// Stable GoRouter — refreshListenable only; do not recreate on auth rebuilds.
final routerProvider = Provider<GoRouter>((ref) {
  final authRefresh = ValueNotifier<int>(0);

  ref.listen<AuthState>(authProvider, (_, _) {
    authRefresh.value++;
  });

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: authRefresh,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final status = ref.read(authProvider).status;
      final loggingIn = loc == '/login' || loc == '/splash';

      if (status == AuthStatus.unknown) {
        return loc == '/splash' ? null : '/splash';
      }
      if (status == AuthStatus.unauthenticated) {
        return loggingIn ? null : '/login';
      }
      if (status == AuthStatus.authenticated && loggingIn) {
        return '/';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        name: 'splash',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => laniShellPage(
          key: state.pageKey,
          name: 'splash',
          child: const SplashScreen(),
        ),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => laniPushPage(
          key: state.pageKey,
          name: 'login',
          backSwipe: false,
          child: const LoginScreen(),
        ),
      ),
      // Animated branch stack — full left/right tab slides while keeping
      // each branch navigator alive (same lifetime as IndexedStack).
      StatefulShellRoute(
        builder: (context, state, navigationShell) {
          return ShellScreen(navigationShell: navigationShell);
        },
        navigatorContainerBuilder: (context, navigationShell, children) {
          return LaniSlidingBranchStack(
            currentIndex: navigationShell.currentIndex,
            children: children,
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                name: 'dashboard',
                pageBuilder: (context, state) => laniShellPage(
                  key: state.pageKey,
                  name: 'dashboard',
                  child: const DashboardScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/products',
                name: 'products',
                pageBuilder: (context, state) => laniShellPage(
                  key: state.pageKey,
                  name: 'products',
                  child: const ProductsScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/orders',
                name: 'orders',
                pageBuilder: (context, state) => laniShellPage(
                  key: state.pageKey,
                  name: 'orders',
                  child: const OrdersScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/categories',
                name: 'categories',
                pageBuilder: (context, state) => laniShellPage(
                  key: state.pageKey,
                  name: 'categories',
                  child: const CategoriesScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/more',
                name: 'more',
                pageBuilder: (context, state) => laniShellPage(
                  key: state.pageKey,
                  name: 'more',
                  child: const MoreScreen(),
                ),
              ),
            ],
          ),
        ],
      ),
      // Full-screen overlays on the root navigator (above bottom nav).
      _overlayRoute(
        path: '/promote',
        name: 'promote',
        builder: (context, state) {
          final extra = state.extra;
          var productId = '';
          var productName = '';
          String? categoryId;
          if (extra is Map) {
            productId = '${extra['productId'] ?? ''}';
            productName = '${extra['productName'] ?? ''}';
            final cid = '${extra['categoryId'] ?? ''}'.trim();
            categoryId = cid.isEmpty ? null : cid;
          }
          return PromoteProductScreen(
            productId: productId,
            productName: productName,
            categoryId: categoryId,
          );
        },
      ),
      _overlayRoute(
        path: '/orders/:id',
        name: 'order-detail',
        builder: (context, state) => _orderDetail(state),
      ),
      _overlayRoute(
        path: '/account',
        name: 'account',
        builder: (_, _) => const AccountScreen(),
      ),
      _overlayRoute(
        path: '/kyc',
        name: 'kyc',
        builder: (_, state) => KycOnboardingScreen(
          openFix: state.uri.queryParameters['fix'] == '1',
        ),
      ),
      _overlayRoute(
        path: '/coupons',
        name: 'coupons',
        builder: (_, _) => const CouponsScreen(),
      ),
      _overlayRoute(
        path: '/staff',
        name: 'staff',
        builder: (_, _) => const StaffScreen(),
      ),
      _overlayRoute(
        path: '/roles',
        name: 'roles',
        builder: (_, _) => const RolesScreen(),
      ),
      _overlayRoute(
        path: '/settings',
        name: 'settings',
        builder: (_, _) => const SettingsScreen(),
      ),
      _overlayRoute(
        path: '/report-bug',
        name: 'report-bug',
        builder: (_, _) => const ReportBugScreen(),
      ),
      _overlayRoute(
        path: '/counter',
        name: 'counter',
        builder: (_, _) => const CounterScreen(),
      ),
      _overlayRoute(
        path: '/counter/shelf',
        name: 'counter-shelf',
        builder: (_, _) => const ShelfCountScreen(),
      ),
      _overlayRoute(
        path: '/counter/online',
        name: 'counter-online',
        builder: (_, _) => const OnlineQueueScreen(),
      ),
      _overlayRoute(
        path: '/counter/driver',
        name: 'counter-driver',
        builder: (_, _) => const DriverScreen(),
      ),
      _overlayRoute(
        path: '/notifications',
        name: 'notifications',
        builder: (_, _) => const NotificationsScreen(),
      ),
      _overlayRoute(
        path: '/reports',
        name: 'reports',
        builder: (_, _) => const ReportsScreen(),
      ),
      GoRoute(
        path: '/accounting',
        redirect: (_, _) => '/earnings',
      ),
      _overlayRoute(
        path: '/earnings',
        name: 'earnings',
        builder: (_, _) => const EarningsScreen(),
      ),
      _overlayRoute(
        path: '/reviews',
        name: 'reviews',
        builder: (_, _) => const ReviewsScreen(),
      ),
      _overlayRoute(
        path: '/inquiries',
        name: 'inquiries',
        builder: (_, _) => const InquiriesScreen(),
      ),
      _overlayRoute(
        path: '/audit-logs',
        name: 'audit-logs',
        builder: (_, _) => const AuditLogsScreen(),
      ),
    ],
  );

  ref.onDispose(() {
    authRefresh.dispose();
    router.dispose();
  });

  return router;
});
