import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_admin/app_router.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/providers/auth_provider.dart';
import 'package:lanicenter_admin/services/desktop_window.dart';
import 'package:lanicenter_admin/widgets/admin_desktop_chrome.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSize = 120;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 80 << 20;
  await dotenv.load(fileName: '.env');
  await DesktopWindow.init(title: 'Lani Center Admin');
  runApp(const ProviderScope(child: LaniCenterAdminApp()));
}

class LaniCenterAdminApp extends ConsumerWidget {
  const LaniCenterAdminApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final lang = ref.watch(localeProvider);
    final title = ref.watch(stringsProvider).tr('app_name');

    ref.listen<AppLang>(localeProvider, (_, next) {
      ref.read(apiClientProvider).dio.options.headers['Accept-Language'] =
          next.code;
    });

    final frameworkLocale = switch (lang) {
      AppLang.en => const Locale('en'),
      AppLang.ar || AppLang.ckb || AppLang.bad => const Locale('ar'),
    };

    final themed = AppTheme.lightFor(rtl: lang.isRtl);

    return MaterialApp.router(
      title: title == 'app_name' ? 'Lani Center Admin' : title,
      debugShowCheckedModeBanner: false,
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
        final strings = ref.read(stringsProvider);
        final appTitle =
            title == 'app_name' ? 'Lani Center Admin' : title;
        final opsBadge = strings.tr('ops_badge');
        return DesktopWindowScope(
          child: LaniAppShell(
            brightness: Brightness.light,
            brand: LaniAppBrand.staff,
            fontFamily: LaniUiFont.defaultForLang(lang.code).packageFamily,
            child: AdminDesktopChrome(
              title: appTitle,
              subtitle: opsBadge == 'ops_badge' ? 'Staff' : opsBadge,
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: MediaQuery.of(context).textScaler.clamp(
                        minScaleFactor: 0.85,
                        maxScaleFactor: 1.3,
                      ),
                ),
                child: Directionality(
                  textDirection: lang.direction,
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
