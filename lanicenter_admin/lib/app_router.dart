import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lanicenter_admin/core/qa/qa_smoke_launch.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/screens/account_screen.dart';
import 'package:lanicenter_admin/screens/audit_logs_screen.dart';
import 'package:lanicenter_admin/screens/bank_screen.dart';
import 'package:lanicenter_admin/screens/buyer_detail_screen.dart';
import 'package:lanicenter_admin/screens/buyers_screen.dart';
import 'package:lanicenter_admin/screens/categories_screen.dart';
import 'package:lanicenter_admin/screens/dashboard_screen.dart';
import 'package:lanicenter_admin/screens/dropship_screen.dart';
import 'package:lanicenter_admin/screens/finance_screen.dart';
import 'package:lanicenter_admin/screens/health_screen.dart';
import 'package:lanicenter_admin/screens/inquiries_screen.dart';
import 'package:lanicenter_admin/screens/login_screen.dart';
import 'package:lanicenter_admin/screens/monetization_settings_screen.dart';
import 'package:lanicenter_admin/screens/order_detail_screen.dart';
import 'package:lanicenter_admin/screens/orders_screen.dart';
import 'package:lanicenter_admin/screens/owners_screen.dart';
import 'package:lanicenter_admin/screens/people_screen.dart';
import 'package:lanicenter_admin/screens/products_moderation_screen.dart';
import 'package:lanicenter_admin/screens/search_screen.dart';
import 'package:lanicenter_admin/screens/security_screen.dart';
import 'package:lanicenter_admin/screens/services_screen.dart';
import 'package:lanicenter_admin/screens/seller_detail_screen.dart';
import 'package:lanicenter_admin/screens/sellers_screen.dart';
import 'package:lanicenter_admin/screens/settings_screen.dart';
import 'package:lanicenter_admin/screens/shell_screen.dart';
import 'package:lanicenter_admin/screens/splash_screen.dart';
import 'package:lanicenter_admin/screens/supplier_applications_screen.dart';
import 'package:lanicenter_admin/screens/kyc_review_screen.dart';
import 'package:lanicenter_admin/screens/support_desk_links_screen.dart';
import 'package:lanicenter_admin/screens/install_links_screen.dart';

final _rootKey = GlobalKey<NavigatorState>();
final _shellKey = GlobalKey<NavigatorState>();

typedef _ScreenBuilder = Widget Function(BuildContext, GoRouterState);

/// Peer navigation target reached from the nav rail.
/// Shell [LaniTabSlideSwitch] owns the L/R motion — page itself stays still.
GoRoute _destination(String path, _ScreenBuilder builder) => GoRoute(
      path: path,
      pageBuilder: (context, state) => laniShellPage(
        key: state.pageKey,
        child: builder(context, state),
      ),
    );

/// Detail view opened from a list.
/// Phone slides in from the edge. Desktop fades in the shell instead.
GoRoute _drillDown(String path, _ScreenBuilder builder) => GoRoute(
      path: path,
      pageBuilder: (context, state) {
        final child = builder(context, state);
        if (LaniBreakpoints.isDesktop(MediaQuery.sizeOf(context).width)) {
          return CustomTransitionPage<void>(
            key: state.pageKey,
            child: child,
            transitionDuration: LaniMotion.normal,
            reverseTransitionDuration: LaniMotion.fast,
            transitionsBuilder: (context, animation, secondaryAnimation, child) {
              final curved = CurvedAnimation(
                parent: animation,
                curve: LaniMotion.easeOut,
              );
              return FadeTransition(
                opacity: curved,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.016),
                    end: Offset.zero,
                  ).animate(curved),
                  child: child,
                ),
              );
            },
          );
        }
        return laniPushPage<void>(key: state.pageKey, child: child);
      },
    );

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthListenable(ref);

  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: '/splash',
    refreshListenable: refresh,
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
        const startPath = String.fromEnvironment('START_PATH');
        if (startPath.startsWith('/')) return startPath;
        return QaSmokeLaunch.takePendingRoute() ?? '/';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        pageBuilder: (context, state) => laniShellPage(
          key: state.pageKey,
          child: const SplashScreen(),
        ),
      ),
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) => laniPushPage(
          key: state.pageKey,
          backSwipe: false,
          child: const LoginScreen(),
        ),
      ),
      ShellRoute(
        navigatorKey: _shellKey,
        builder: (context, state, child) => ShellScreen(child: child),
        routes: [
          GoRoute(path: '/sellers', redirect: (_, _) => '/suppliers'),
          GoRoute(
            path: '/sellers/:id',
            redirect: (context, state) =>
                '/suppliers/${state.pathParameters['id']}',
          ),
          GoRoute(path: '/supporters', redirect: (_, _) => '/suppliers'),
          GoRoute(
            path: '/supporters/:id',
            redirect: (context, state) =>
                '/suppliers/${state.pathParameters['id']}',
          ),
          // Sibling destinations slide left/right; drill-downs also slide.
          _destination('/', (_, _) => const DashboardScreen()),
          _destination('/suppliers', (_, _) => const SellersScreen()),
          _drillDown(
            '/suppliers/:id',
            (context, state) =>
                SellerDetailScreen(orgId: state.pathParameters['id']!),
          ),
          _destination(
            '/orders',
            (context, state) => OrdersScreen(
              initialFilter: state.uri.queryParameters['filter'],
              initialQuery: state.uri.queryParameters['q'],
            ),
          ),
          _drillDown(
            '/orders/:id',
            (context, state) =>
                OrderDetailScreen(orderId: state.pathParameters['id']!),
          ),
          _destination(
            '/buyers',
            (context, state) => BuyersScreen(
              initialQuery: state.uri.queryParameters['q'],
            ),
          ),
          _drillDown(
            '/buyers/:id',
            (context, state) =>
                BuyerDetailScreen(buyerId: state.pathParameters['id']!),
          ),
          _destination('/finance', (_, _) => const FinanceScreen()),
          _destination('/bank', (_, _) => const BankScreen()),
          _destination('/inquiries', (_, _) => const InquiriesScreen()),
          _destination(
            '/moderation',
            (_, _) => const ProductsModerationScreen(),
          ),
          _destination('/dropship', (_, _) => const DropshipScreen()),
          _destination('/owners', (_, _) => const OwnersScreen()),
          _destination('/categories', (_, _) => const CategoriesScreen()),
          _destination(
            '/supplier-applications',
            (_, _) => const SupplierApplicationsScreen(),
          ),
          _destination('/kyc-review', (_, _) => const KycReviewScreen()),
          _destination('/search', (_, _) => const SearchScreen()),
          _destination('/people', (_, _) => const PeopleScreen()),
          _destination('/audit-logs', (_, _) => const AuditLogsScreen()),
          _destination('/services', (_, _) => const ServicesScreen()),
          _destination('/security', (_, _) => const SecurityScreen()),
          _destination(
            '/support-desk',
            (_, _) => const SupportDeskLinksScreen(),
          ),
          _destination(
            '/install-links',
            (_, _) => const InstallLinksScreen(),
          ),
          _destination('/settings', (_, _) => const SettingsScreen()),
          _destination(
            '/monetization',
            (_, _) => const MonetizationSettingsScreen(),
          ),
          _destination('/health', (_, _) => const HealthScreen()),
          _destination('/account', (_, _) => const AccountScreen()),
        ],
      ),
    ],
  );
});

class _AuthListenable extends ChangeNotifier {
  _AuthListenable(this._ref) {
    _ref.listen<AuthState>(authProvider, (_, _) => notifyListeners());
  }

  final Ref _ref;
}
