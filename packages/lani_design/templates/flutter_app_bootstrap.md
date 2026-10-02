# Flutter app bootstrap — Lani Design Pack

Use this when creating any new Lani Center Flutter app (or resetting theme wiring). Matches the **buyer** app pattern.

## 1. `pubspec.yaml`

```yaml
dependencies:
  flutter:
    sdk: flutter
  forui: # version resolved via lani_design
  lani_design:
    path: ../packages/lani_design  # adjust relative path
```

## 2. `lib/core/theme/app_theme.dart`

```dart
import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';

export 'package:lani_design/lani_design.dart';

/// App color aliases → Ocean (buyer SoT).
abstract final class LaniColors {
  static const Color primary = LaniOcean.primary;
  static const Color accent = LaniOcean.sky;
  static const Color accentSoft = LaniOcean.primarySoft2;
  static const Color background = LaniOcean.canvas;
  static const Color surface = LaniOcean.surface;
  static const Color surfaceMuted = LaniOcean.surface2;
  static const Color text = LaniOcean.ink;
  static const Color textMuted = LaniOcean.muted;
  static const Color danger = LaniOcean.danger;
  static const Color success = LaniOcean.success;
  static const Color border = LaniOcean.line;
  static const Color shadow = LaniFather.shadow;
  static const Color primarySoft = LaniOcean.primarySoft;
}

abstract final class AppTheme {
  static const double radius = LaniSpace.radiusLg;
  static const double radiusSm = LaniSpace.radiusMd;
  static const double radiusLg = LaniSpace.radiusXl;

  static ThemeData get light => lightFor();

  static ThemeData lightFor({bool rtl = false}) {
    final base = LaniTheme.lightTouch.toApproximateMaterialTheme();
    return laniApplyMaterialChrome(base);
  }

  static ThemeData darkFor({bool rtl = false}) {
    final base = LaniTheme.darkTouch.toApproximateMaterialTheme();
    return laniApplyMaterialChrome(base, dark: true);
  }
}
```

## 3. `MaterialApp` / `MaterialApp.router`

```dart
import 'package:lani_design/lani_design.dart';
import 'core/theme/app_theme.dart';

MaterialApp.router(
  theme: AppTheme.light,
  darkTheme: AppTheme.darkFor(),
  themeMode: ThemeMode.system,
  localizationsDelegates: [
    ...FLocalizations.localizationsDelegates,
    // ...app delegates
  ],
  supportedLocales: FLocalizations.supportedLocales,
  builder: (context, child) => LaniAppShell(child: child ?? const SizedBox.shrink()),
  routerConfig: router,
);
```

## 4. First screen chrome

```dart
LaniPage(
  title: 'Home',
  child: ListView(
    padding: const EdgeInsets.all(LaniSpace.lg),
    children: [
      LaniPrimaryButton(label: 'Continue', onPress: () {}),
      const LaniFieldGap(),
      const LaniTextField(label: 'Email', hint: 'you@example.com'),
      const LaniFieldGap(),
      LaniPanel(
        child: Text('Content', style: LaniText.body(context)),
      ),
    ],
  ),
);
```

## 5. Do not

- Copy forest/gold themes from old docs
- Add `lib/widgets/my_button.dart` chrome wrappers
- Use Material `ElevatedButton` / bare `TextField` for new UI
