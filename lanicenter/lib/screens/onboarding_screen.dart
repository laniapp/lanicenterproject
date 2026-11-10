// File: lib/screens/onboarding_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/brand_logo.dart';
import 'package:lanicenter/widgets/language_flag.dart';
import 'package:lanicenter/widgets/supplier_apply_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OnboardingPrefs {
  static const key = 'lani_onboarding_done_v5';
  static const _legacyV3 = 'lani_onboarding_done_v3';

  static Future<bool>? _done;

  static Future<bool> isDone() => _done ??= _read();

  static Future<bool> _read() async {
    final prefs = await SharedPreferences.getInstance();
    // v4 used the 6-lang picker — force language page once after the 4-lang+flags fix.
    return prefs.getBool(key) == true || prefs.getBool(_legacyV3) == true;
  }

  static Future<void> markDone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, true);
  }
}

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, required this.onFinished});

  final VoidCallback onFinished;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _page = PageController();
  int _index = 0;

  Future<void> _finish() async {
    HapticFeedback.mediumImpact();
    await OnboardingPrefs.markDone();
    widget.onFinished();
  }

  static const _last = 5;

  void _next() {
    if (_index >= _last) {
      _finish();
      return;
    }
    _page.nextPage(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);

    return Scaffold(
      backgroundColor: LaniColors.canvasOf(context),
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: LaniSpringTap(
                onTap: _finish,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(
                    s.tr('onboarding_skip'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
            const BrandMark(size: 72, asAppIcon: true)
                .animate()
                .fadeIn(duration: 400.ms)
                .slideY(begin: 0.08, end: 0),
            const SizedBox(height: 10),
            const BrandWordmark(height: 36, maxWidth: 200)
                .animate()
                .fadeIn(duration: 400.ms),
            const SizedBox(height: 12),
            Expanded(
              child: PageView(
                controller: _page,
                onPageChanged: (i) => setState(() => _index = i),
                children: [
                  _LangPage(
                    lang: lang,
                    strings: s,
                    onPick: (l) =>
                        ref.read(localeProvider.notifier).setLang(l),
                  ),
                  _CurrencyPage(
                    currency: ref.watch(displayCurrencyProvider),
                    strings: s,
                    onPick: (c) => ref
                        .read(displayCurrencyProvider.notifier)
                        .setCurrency(c),
                  ),
                  _FontPage(
                    selected: ref.watch(uiFontProvider) ??
                        LaniUiFont.defaultForLang(lang.code).id,
                    strings: s,
                    onPick: (f) => ref
                        .read(uiFontProvider.notifier)
                        .setFont(f, lang: lang.code),
                  ),
                  _InfoPage(
                    icon: FLucideIcons.compass,
                    title: s.tr('onboarding_shop_title'),
                    body: s.tr('onboarding_shop_body'),
                  ),
                  _InfoPage(
                    icon: FLucideIcons.factory,
                    title: s.tr('onboarding_track_title'),
                    body: s.tr('onboarding_track_body'),
                  ),
                  _SupplierInvitePage(strings: s),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(6, (i) {
                final on = i == _index;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: on ? 20 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: on ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(99),
                  ),
                );
              }),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              child: LaniPrimaryButton(
                icon: FLucideIcons.arrowRight,
                label: _index == _last
                    ? s.tr('onboarding_start')
                    : s.tr('onboarding_next'),
                onPress: _next,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LangPage extends StatelessWidget {
  const _LangPage({
    required this.lang,
    required this.strings,
    required this.onPick,
  });

  final AppLang lang;
  final AsyncValue<AppStrings> strings;
  final ValueChanged<AppLang> onPick;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            strings.tr('onboarding_lang_title'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w900,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            strings.tr('onboarding_lang_body'),
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.4),
          ),
          const SizedBox(height: 28),
          // Buyer langs only: Sorani, Badînî, Arabic, English — with flags.
          for (final l in const [
            AppLang.ckb,
            AppLang.bad,
            AppLang.ar,
            AppLang.en,
          ]) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SizedBox(
                width: double.infinity,
                child: LaniSelectChip(
                  label: l.nativeLabel,
                  leading: LanguageFlag(l, size: 28),
                  selected: lang == l,
                  expand: true,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onPick(l);
                  },
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CurrencyPage extends StatelessWidget {
  const _CurrencyPage({
    required this.currency,
    required this.strings,
    required this.onPick,
  });

  final String currency;
  final AsyncValue<AppStrings> strings;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            strings.tr('onboarding_currency_title'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w900,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            strings.tr('onboarding_currency_body'),
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.4),
          ),
          const SizedBox(height: 28),
          for (final code in const ['IQD', 'USD', 'EUR']) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Align(
                alignment: Alignment.center,
                child: LaniSelectChip(
                  label: strings.tr('currency_${code.toLowerCase()}'),
                  selected: currency == code,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onPick(code);
                  },
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FontPage extends StatelessWidget {
  const _FontPage({
    required this.selected,
    required this.strings,
    required this.onPick,
  });

  final String selected;
  final AsyncValue<AppStrings> strings;
  final ValueChanged<LaniUiFont> onPick;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            strings.tr('onboarding_font_title'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w900,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            strings.tr('onboarding_font_body'),
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.4),
          ),
          const SizedBox(height: 28),
          for (final font in LaniUiFont.settingsChoices) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Align(
                alignment: Alignment.center,
                child: LaniSelectChip(
                  label: font.id,
                  selected: selected == font.id,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onPick(font);
                  },
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoPage extends StatelessWidget {
  const _InfoPage({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 40, 32, 8),
      child: Column(
        children: [
          Container(
            width: 96,
            height: 96,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: LaniColors.primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
              boxShadow: LaniSurfaces.elevationSoft,
            ),
            child: Icon(icon, size: 44, color: LaniColors.primary),
          )
              .animate()
              .fadeIn(duration: 350.ms)
              .scale(begin: const Offset(0.92, 0.92), end: const Offset(1, 1)),
          const SizedBox(height: 28),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            body,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.45,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }
}

class _SupplierInvitePage extends StatelessWidget {
  const _SupplierInvitePage({required this.strings});

  final AsyncValue<AppStrings> strings;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 32, 32, 8),
      child: Column(
        children: [
          Container(
            width: 96,
            height: 96,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: LaniColors.primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
              boxShadow: LaniSurfaces.elevationSoft,
            ),
            child: Icon(
              FLucideIcons.handshake,
              size: 44,
              color: Theme.of(context).colorScheme.primary,
            ),
          )
              .animate()
              .fadeIn(duration: 350.ms)
              .scale(begin: const Offset(0.92, 0.92), end: const Offset(1, 1)),
          const SizedBox(height: 28),
          Text(
            strings.tr('onboarding_supplier_title'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            strings.tr('onboarding_supplier_body'),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.45,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 28),
          LaniSpringTap(
            onTap: () {
              HapticFeedback.selectionClick();
              showSupplierApplySheet(context);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                strings.tr('onboarding_supplier_cta'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w700,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            strings.tr('onboarding_supplier_cta_hint'),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}
