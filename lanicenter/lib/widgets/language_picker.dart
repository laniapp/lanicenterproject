// File: lib/widgets/language_picker.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/widgets/language_flag.dart';
import 'package:lanicenter/widgets/native_glass/native_liquid_glass.dart';

/// Buyer-facing locales only (Sorani, Badînî, Arabic, English).
const kBuyerLangs = <AppLang>[
  AppLang.ckb,
  AppLang.bad,
  AppLang.ar,
  AppLang.en,
];

String languageShortCode(AppLang lang) => switch (lang) {
      AppLang.en => 'EN',
      AppLang.ar => 'ع',
      AppLang.bad => 'باد',
      AppLang.ckb => 'کو',
      AppLang.kmr => 'KU',
      AppLang.hac => 'ھەو',
    };

class LanguagePickerButton extends ConsumerWidget {
  const LanguagePickerButton({super.key});

  Future<AppLang?> _pickLanguage(
    BuildContext context,
    WidgetRef ref,
    AppLang lang,
    AsyncValue<AppStrings> strings,
  ) async {
    // Prefer native Liquid Glass sheet on iOS (real glass when SDK flag on).
    if (LaniLiquidGlassGate.useRealAppleGlass && LiquidGlassChannel.isIos) {
      final labels = [for (final language in kBuyerLangs) language.nativeLabel];
      final result = await NativeGlassSheet.pickIndexDetailed(
        title: strings.tr('language'),
        items: labels,
        selectedIndex: kBuyerLangs.indexOf(lang).clamp(0, kBuyerLangs.length - 1),
      );
      if (result.usedNative) {
        if (result.cancelled || result.index == null) return null;
        final idx = result.index!;
        if (idx >= 0 && idx < kBuyerLangs.length) return kBuyerLangs[idx];
        return null;
      }
    }

    if (!context.mounted) return null;
    return showLaniSheet<AppLang>(
      context: context,
      title: strings.tr('language'),
      mainAxisMaxRatio: 0.55,
      builder: (ctx) {
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(0, 4, 0, 20),
          itemCount: kBuyerLangs.length,
          itemBuilder: (_, i) {
            final value = kBuyerLangs[i];
            final selected = value == lang;
            return LaniTgCell(
              title: value.nativeLabel,
              leading: LanguageFlag(value, size: value == AppLang.ar ? 44 : 28),
              showDivider: i < kBuyerLangs.length - 1,
              trailing: selected
                  ? Icon(
                      FLucideIcons.check,
                      color: Theme.of(context).colorScheme.primary,
                      size: 20,
                    )
                  : const SizedBox.shrink(),
              onTap: () {
                LaniMotion.lightHaptic();
                Navigator.of(ctx).pop(value);
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(localeProvider);
    final strings = ref.watch(stringsProvider);

    return LaniBarIcon(
      tooltip: strings.tr('language'),
      padding: const EdgeInsets.all(LaniSpace.md),
      onTap: () async {
        final picked = await _pickLanguage(context, ref, lang, strings);
        if (!context.mounted || picked == null) return;
        await ref.read(localeProvider.notifier).setLang(picked);
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LanguageFlag(lang, size: 18),
          const SizedBox(width: 4),
          Text(
            languageShortCode(lang),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 12,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}
