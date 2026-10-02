# Lani Kyant Glass

Shared Flutter plugin for Kyant liquid-glass PlatformViews used across Lani apps.

## Android viewTypes

| View | viewType |
|------|----------|
| Button | `com.lanicenter.glass/button` |
| Toggle | `com.lanicenter.glass/toggle` |
| Slider | `com.lanicenter.glass/slider` |
| Tab bar | `com.lanicenter.glass/tab_bar` |

## MethodChannels

| Channel | Methods |
|---------|---------|
| `com.lanicenter.glass/lab` | `open` |
| `com.lanicenter.glass/dialog` | `showConfirm` |

## Dart API

```dart
import 'package:lani_kyant_glass/lani_kyant_glass.dart';

LaniLiquidGlassGate.useGlassChrome;
await LaniGlassLabLauncher.open();
await NativeGlassDialog.showConfirm(title: 'Delete?', message: '…');
```
