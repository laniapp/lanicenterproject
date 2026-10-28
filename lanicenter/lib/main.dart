// File: lib/main.dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:fresnel/fresnel.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/app_router.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/web_device_preview.dart';
import 'package:lanicenter/core/utils/formatters.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/ckb_material_localizations.dart';
import 'package:lanicenter/l10n/ckb_widgets_localizations.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/screens/onboarding_screen.dart';
import 'package:lanicenter/services/desktop_window.dart';
import 'package:lanicenter/services/funnel_analytics.dart';
import 'package:lanicenter/services/local_push_service.dart';
import 'package:lanicenter/services/push_bootstrap.dart';
import 'package:lanicenter/services/telemetry.dart';
import 'package:lanicenter/widgets/brand_logo.dart';
import 'package:lanicenter/widgets/buyer_desktop_chrome.dart';
import 'package:lanicenter/widgets/lani_system_back.dart';
import 'package:lanicenter/widgets/native_glass/lani_liquid_glass_gate.dart';
import 'package:lanicenter/widgets/native_glass/liquid_glass_channel.dart';
import 'package:lanicenter/core/io_compat.dart';

Future<void> main() async {
  await runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      // Platform chrome:
      // - Android: Material 3 + Lani Ocean only (no glass packages).
      // - iOS 26+: SwiftUI Liquid Glass via UiKitView (Runner probe below).
      await Fresnel.ensureInitialized();
      if (!kIsWeb && Platform.isIOS) {
        final native = await LiquidGlassChannel.isLiquidGlassAvailable();
        LaniImpellerGlassGate.nativeGlassOverride =
            native || Fresnel.capabilities.hasNativeGlass;
      }
      // Image decode budget — release gets a larger cache for smooth grids.
      // Debug stays smaller so hot-reload machines do not thrash RAM.
      if (kReleaseMode) {
        PaintingBinding.instance.imageCache.maximumSize = 280;
        PaintingBinding.instance.imageCache.maximumSizeBytes = 160 << 20; // 160 MB
      } else {
        PaintingBinding.instance.imageCache.maximumSize = 160;
        PaintingBinding.instance.imageCache.maximumSizeBytes = 96 << 20; // 96 MB
      }
      // Clean URLs on lanicenter.com (/product/123 instead of /#/product/123).
      usePathUrlStrategy();
      // Public hosts only. `.env` is gitignored and is not an asset.
      await dotenv.load(fileName: '.env.example');
      await DesktopWindow.init(title: 'Lani Center');
      // Phone-portrait only on mobile; desktop stays free to resize.
      if (!isDesktopOs) {
        await SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.portraitUp,
        ]);
      }
      // Prefer continuous high-Hz rendering where the panel allows (ProMotion / 90–120).
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      // Initial chrome; MaterialApp AnnotatedRegion / LaniColors.overlayOf
      // keep this in sync after first frame with system brightness.
      final dark =
          WidgetsBinding.instance.platformDispatcher.platformBrightness ==
              Brightness.dark;
      SystemChrome.setSystemUIOverlayStyle(
        SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness:
              dark ? Brightness.light : Brightness.dark,
          statusBarBrightness: dark ? Brightness.dark : Brightness.light,
          systemNavigationBarColor:
              dark ? LaniOcean.darkCanvas : LaniOcean.canvas,
          systemNavigationBarDividerColor:
              dark ? LaniOcean.darkCanvas : LaniOcean.canvas,
          systemNavigationBarIconBrightness:
              dark ? Brightness.light : Brightness.dark,
          systemNavigationBarContrastEnforced: false,
        ),
      );
      // Show UI immediately — push/telemetry warm up after first frame.
      runApp(
        laniWebPreviewRoot(
          builder: (context) => const ProviderScope(child: LaniCenterApp()),
        ),
      );
      if (kDebugMode) {
        // ignore: avoid_print
        print('[Lani] API_BASE=${ApiConstants.baseUrl}');
        // ignore: avoid_print
        print(
          '[Lani] chrome=${LaniLiquidGlassGate.useRealAppleGlass ? 'ios-swiftui-native' : LaniLiquidGlassGate.debugLabel} '
          'fresnelNative=${Fresnel.capabilities.hasNativeGlass} '
          'nativeOverride=${LaniImpellerGlassGate.nativeGlassOverride}',
        );
      }
      unawaited(PushBootstrap.instance.init());
      unawaited(Telemetry.instance.install());
      unawaited(LocalPushService.instance.init());
    },
    (error, stack) {
      unawaited(
        Telemetry.instance.recordError(
          '$error',
          stack,
          fatal: true,
          name: 'zone_error',
        ),
      );
    },
  );
}

class LaniCenterApp extends ConsumerStatefulWidget {
  const LaniCenterApp({super.key});

  @override
  ConsumerState<LaniCenterApp> createState() => _LaniCenterAppState();
}

class _LaniCenterAppState extends ConsumerState<LaniCenterApp> {
  late final GoRouter _router = createRouter();
  var _loggedOpen = false;
  bool? _onboardingDone;

  @override
  void initState() {
    super.initState();
    OnboardingPrefs.isDone().then((done) {
      if (mounted) setState(() => _onboardingDone = done);
    });
  }

  /// Material/Cupertino have no stock `ckb` bundle. We ship Kurdish Material
  /// tooltips via [LaniCkbMaterialLocalizationsDelegate]; Arabic/English use
  /// the framework delegates.
  Locale get _materialLocale {
    final lang = ref.watch(localeProvider);
    switch (lang) {
      case AppLang.en:
      case AppLang.kmr:
        return const Locale('en');
      case AppLang.ckb:
      case AppLang.bad:
      case AppLang.hac:
        return const Locale('ckb');
      case AppLang.ar:
        return const Locale('ar');
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(localeProvider);
    final stringsAsync = ref.watch(stringsProvider);

    // Ensure Dio is ready for telemetry; log one app_open.
    ref.watch(apiClientProvider);
    ref.watch(displayCurrencyProvider);
    final fontSetting = ref.watch(uiFontProvider);
    final uiFont = LaniUiFont.fromSetting(fontSetting, lang: lang.code);
    final theme = AppTheme.lightFor(
      rtl: lang.isRtl,
      fontFamily: uiFont.packageFamily,
      fontFamilyFallback: uiFont.fallbackFamilies(),
    );
    final darkTheme = AppTheme.darkFor(
      rtl: lang.isRtl,
      fontFamily: uiFont.packageFamily,
      fontFamilyFallback: uiFont.fallbackFamilies(),
    );
    if (!_loggedOpen) {
      _loggedOpen = true;
      unawaited(Telemetry.instance.logEvent('app_open'));
      FunnelAnalytics.instance.setLocale(lang.code);
      unawaited(FunnelAnalytics.instance.trackLandingOnce());
    }

    ref.listen<AppLang>(localeProvider, (_, next) {
      ref.read(apiClientProvider).dio.options.headers['Accept-Language'] =
          next.code;
      FunnelAnalytics.instance.setLocale(next.code);
    });

    // Keep the IQD label localized ("IQD" in en, "دینار" in ckb, "دينار" in ar)
    // whenever strings load or the display currency toggles back to IQD.
    ref.listen<AsyncValue<AppStrings>>(stringsProvider, (_, next) {
      final s = next.valueOrNull;
      if (s == null) return;
      if (Money.code == 'IQD') {
        final label = s.t('currency_iqd');
        if (label.isNotEmpty && label != 'currency_iqd') {
          Money.iqdLabel = label;
        }
      }
      LocalPushService.configureChannel(
        name: s.t('push_channel_name'),
        description: s.t('push_channel_desc'),
      );
    });
    ref.listen<String>(displayCurrencyProvider, (_, next) {
      if (next.toUpperCase() != 'IQD') return;
      final s = ref.read(stringsProvider).valueOrNull;
      if (s == null) return;
      final label = s.t('currency_iqd');
      if (label.isNotEmpty && label != 'currency_iqd') {
        Money.iqdLabel = label;
      }
    });

    return stringsAsync.when(
      loading: () => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        darkTheme: darkTheme,
        themeMode: ThemeMode.system,
        locale: const Locale('en'),
        supportedLocales: const [Locale('ckb'), Locale('ar'), Locale('en')],
        localizationsDelegates: <LocalizationsDelegate<dynamic>>[
          const LaniCkbWidgetsLocalizationsDelegate(),
          const LaniCkbMaterialLocalizationsDelegate(),
          ...FLocalizations.localizationsDelegates,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: LaniColors.overlayOf(context),
          child: DesktopWindowScope(
            child: BuyerDesktopChrome(
              title: 'Lani Center',
              child: LaniAppShell(
                brightness: Theme.of(context).brightness,
                fontFamily: uiFont.packageFamily,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        ),
        home: const _BootSplash(),
      ),
      error: (err, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        darkTheme: darkTheme,
        themeMode: ThemeMode.system,
        locale: const Locale('en'),
        supportedLocales: const [Locale('ckb'), Locale('ar'), Locale('en')],
        localizationsDelegates: <LocalizationsDelegate<dynamic>>[
          const LaniCkbWidgetsLocalizationsDelegate(),
          const LaniCkbMaterialLocalizationsDelegate(),
          ...FLocalizations.localizationsDelegates,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: LaniColors.overlayOf(context),
          child: DesktopWindowScope(
            child: BuyerDesktopChrome(
              title: 'Lani Center',
              child: LaniAppShell(
                brightness: Theme.of(context).brightness,
                fontFamily: uiFont.packageFamily,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        ),
        home: Scaffold(
          backgroundColor: Theme.of(context).colorScheme.surface,
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BrandMark(size: 80, asAppIcon: true),
                  const SizedBox(height: 16),
                  Text(
                    'هەڵە لە بارکردنی زمان\nتعذر تحميل اللغة\nFailed to load language\n\n$err',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      data: (strings) {
        ref.read(apiClientProvider).dio.options.headers['Accept-Language'] =
            lang.code;

        Widget wrap(BuildContext host, Widget? child) {
          // Restore edge-to-edge padding from viewPadding so SafeArea works.
          // Do NOT invent large floors — that paints empty white bands.
          // Desktop: custom Lani title bar owns the top inset — no phone floors.
          final mq = MediaQuery.of(host);
          MediaQueryData floored;
          if (isDesktopOs) {
            floored = mq;
          } else {
            var top = mq.viewPadding.top;
            var bottom = mq.viewPadding.bottom;
            if (mq.padding.top > top) top = mq.padding.top;
            if (mq.padding.bottom > bottom) bottom = mq.padding.bottom;
            if (top < 1) top = 24;
            if (bottom < 1) bottom = 16;
            floored = mq.copyWith(
              padding: mq.padding.copyWith(top: top, bottom: bottom),
              viewPadding: mq.viewPadding.copyWith(top: top, bottom: bottom),
            );
          }

          final brightness = Theme.of(host).brightness;
          final appTitle = strings.t('app_name');
          Widget body = MediaQuery(
            data: floored,
            child: LaniAppShell(
              brand: LaniAppBrand.buyer,
              brightness: brightness,
              fontFamily: uiFont.packageFamily,
              child: Directionality(
                textDirection: lang.direction,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          );
          // iOS only: Fresnel scope for optional optical panes (not the dock —
          // dock is SwiftUI UiKitView). Android never enters this branch.
          if (LaniLiquidGlassGate.useRealAppleGlass) {
            body = FresnelScope(
              path: GlassRenderPath.auto,
              theme: brightness == Brightness.dark
                  ? FresnelThemeData.dark()
                  : FresnelThemeData.light(),
              child: body,
            );
          }
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: LaniColors.overlayOf(host),
            child: DesktopWindowScope(
              child: BuyerDesktopChrome(
                title: appTitle == 'app_name' ? 'Lani Center' : appTitle,
                subtitle: 'Buyer',
                child: body,
              ),
            ),
          );
        }

        final delegates = <LocalizationsDelegate<dynamic>>[
          const LaniCkbWidgetsLocalizationsDelegate(),
          const LaniCkbMaterialLocalizationsDelegate(),
          ...FLocalizations.localizationsDelegates,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ];
        const supported = [Locale('ckb'), Locale('ar'), Locale('en')];

        if (_onboardingDone == null) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: theme,
            darkTheme: darkTheme,
            themeMode: ThemeMode.system,
            scrollBehavior: const LaniBuyerScrollBehavior(),
            locale: _materialLocale,
            supportedLocales: supported,
            localizationsDelegates: delegates,
            builder: (context, child) => wrap(context, child),
            home: const _BootSplash(),
          );
        }

        if (_onboardingDone == false) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: theme,
            darkTheme: darkTheme,
            themeMode: ThemeMode.system,
            scrollBehavior: const LaniBuyerScrollBehavior(),
            locale: _materialLocale,
            supportedLocales: supported,
            localizationsDelegates: delegates,
            builder: (context, child) => wrap(context, child),
            home: OnboardingScreen(
              onFinished: () => setState(() => _onboardingDone = true),
            ),
          );
        }

        return MaterialApp.router(
          title: strings.t('app_name'),
          debugShowCheckedModeBanner: false,
          theme: theme,
          darkTheme: darkTheme,
          themeMode: ThemeMode.system,
          scrollBehavior: const LaniBuyerScrollBehavior(),
          locale: _materialLocale,
          supportedLocales: supported,
          localizationsDelegates: delegates,
          // FlutterFragmentActivity + ShellRoute otherwise tells Android that
          // Flutter will NOT handle back → Honor finishes the Activity.
          onNavigationNotification: laniForceFrameworkHandlesBack,
          builder: (context, child) => wrap(context, child),
          routerConfig: _router,
        );
      },
    );
  }
}

class _BootSplash extends StatefulWidget {
  const _BootSplash();

  @override
  State<_BootSplash> createState() => _BootSplashState();
}

class _BootSplashState extends State<_BootSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: Center(
        child: FadeTransition(
          opacity: Tween<double>(
            begin: 0.72,
            end: 1,
          ).animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BrandMark(size: 96, asAppIcon: true),
              SizedBox(height: 18),
              BrandWordmark(height: 36, maxWidth: 200),
            ],
          ),
        ),
      ),
    );
  }
}
