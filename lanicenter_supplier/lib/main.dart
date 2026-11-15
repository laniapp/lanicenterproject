import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/app_router.dart';
import 'package:lanicenter_supplier/core/constants/api_constants.dart';
import 'package:lanicenter_supplier/core/debug/device_log.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/providers/live_alarm_provider.dart';
import 'package:lanicenter_supplier/providers/theme_provider.dart';
import 'package:lanicenter_supplier/services/desktop_window.dart';
import 'package:lanicenter_supplier/services/push_bootstrap.dart';
import 'package:lanicenter_supplier/widgets/supplier_desktop_chrome.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

Future<void> main() async {
  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    PaintingBinding.instance.imageCache.maximumSize = 120;
    PaintingBinding.instance.imageCache.maximumSizeBytes = 80 << 20;
    await LiquidGlassWidgets.initialize(enablePerformanceMonitor: false);
    DeviceLog.install();
    await dotenv.load(fileName: '.env');
    await ApiConstants.loadRemoteConfig();
    await DesktopWindow.init(title: 'Lani Center Supplier');
    unawaited(
      PushBootstrap.instance.init().timeout(
        const Duration(seconds: 8),
        onTimeout: () {
          DeviceLog.info('Push init timed out (non-fatal)');
        },
      ).catchError((e, st) {
        DeviceLog.error('Push', '$e', st.toString());
      }),
    );
    runApp(
      LiquidGlassWidgets.wrap(
        brightnessResolver: Theme.maybeBrightnessOf,
        adaptiveQuality: false,
        child: const ProviderScope(child: SupplierApp()),
      ),
    );
  }, (error, stack) {
    DeviceLog.error('Zone', '$error', stack.toString());
  });
}

class SupplierApp extends ConsumerWidget {
  const SupplierApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final lang = ref.watch(localeProvider);
    ref.watch(appThemeProvider);
    final uiFont = ref.watch(uiFontProvider).forLang(lang.code);
    final title = ref.watch(stringsProvider).tr('app_name');

    ref.watch(liveAlarmBootstrapProvider);

    ref.listen<AppLang>(localeProvider, (_, next) {
      ref.read(apiClientProvider).dio.options.headers['Accept-Language'] =
          next.code;
    });

    final themed = AppTheme.lightFor(rtl: lang.isRtl);

    final frameworkLocale = switch (lang) {
      AppLang.en => const Locale('en'),
      AppLang.ar || AppLang.ckb || AppLang.bad => const Locale('ar'),
    };

    // Light-only — dark / appearance switching removed (buggy Forui panels).
    return MaterialApp.router(
      title: title == 'app_name' ? 'Lani Supplier' : title,
      theme: themed,
      themeMode: ThemeMode.light,
      routerConfig: router,
      locale: frameworkLocale,
      supportedLocales: FLocalizations.supportedLocales,
      localizationsDelegates: const [
        ...FLocalizations.localizationsDelegates,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final appTitle = title == 'app_name' ? 'Lani Center Supplier' : title;
        return DesktopWindowScope(
          child: LaniAppShell(
            brightness: Brightness.light,
            brand: LaniAppBrand.supplier,
            fontFamily: uiFont.packageFamily,
            child: SupplierDesktopChrome(
              title: appTitle,
              subtitle: 'Supplier',
              child: Directionality(
                textDirection: lang.direction,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        );
      },
      debugShowCheckedModeBanner: false,
    );
  }
}
