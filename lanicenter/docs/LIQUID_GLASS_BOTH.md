# Platform glass policy (honest)

## Rule

| Platform | What Lani ships |
|----------|-----------------|
| **iOS 26+** (Xcode 26 + `LANI_LIQUID_GLASS_SDK`) | **Real** Apple Liquid Glass — `.glassEffect` / UIKit glass |
| **iOS &lt; 26** | Solid Lani chrome (no fake glass) |
| **Android** | **Solid Lani design** — Material 3 surfaces, elevation, motion. **Not** Liquid Glass |

Apple Liquid Glass is an Apple OS material. It **cannot** be created on Android.
Do not ship milky `BackdropFilter` / Impeller “lookalikes” labeled as Liquid Glass.

Gate: `LaniLiquidGlassGate` / `LaniImpellerGlassGate`  
→ `useGlassChrome == true` **only** when `useRealAppleGlass` (iOS 26+).

---

## iOS — fully real Liquid Glass

### Official Apple

1. [Adopting Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass)
2. [Applying Liquid Glass to custom views](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views) (`.glassEffect`, `GlassEffectContainer`)
3. [Meet Liquid Glass — WWDC25](https://developer.apple.com/videos/play/wwdc2025/219/)
4. [UIGlassEffect (UIKit)](https://developer.apple.com/documentation/uikit/uiglasseffect)

### Lani code map

- Runner: `lanicenter/ios/Runner/LaniGlassChrome/` (`GlassEffectViews.swift`, tab / sheet hosts)
- Flag: `SWIFT_ACTIVE_COMPILATION_CONDITIONS = LANI_LIQUID_GLASS_SDK`
- Flutter host: `lanicenter/lib/widgets/native_glass/`
- CI: `.github/workflows/ios-liquid-glass.yml`

### Build

```bash
# Mac + Xcode 26+, iOS 26 device/simulator
cd lanicenter
# Ensure LANI_LIQUID_GLASS_SDK is set in Runner build settings
flutter run -d <ios-device>
```

Expect debug label: `ios-native-apple-glass`.

---

## Android — best Lani design (no Liquid Glass)

Build a **premium Material 3 / Lani** product UI: tonal surfaces, clear elevation,
strong type, Ocean brand accents — not a fake iOS glass clone.

### Design system links

1. [Material 3 — Color roles / surfaces](https://m3.material.io/styles/color/roles)
2. [Material 3 — Tone-based surfaces](https://m3.material.io/blog/tone-based-surface-color-m3)
3. [Material 3 — Elevation](https://m3.material.io/styles/elevation)
4. [Applying elevation](https://m3.material.io/styles/elevation/applying-elevation)
5. [Material 3 — Motion](https://m3.material.io/styles/motion)
6. [Android Developer — Material Design](https://developer.android.com/develop/ui/views/theming/look-and-feel)
7. [Flutter Material 3](https://docs.flutter.dev/ui/design/material)

### Lani implementation (Android)

| Piece | Where |
|-------|--------|
| Tokens / surfaces | `packages/lani_design` — `LaniSurfaces`, `LaniGlass` radii (layout only), kit |
| Tab / chrome | Solid `Lani` bars / Forui scaffold — **not** glass PlatformViews |
| Brand | Ocean / Coral tokens in `lani_design` |
| Gate | `debugLabel == android-solid-lani-design` |

### Android design checklist

1. **Surface hierarchy** — `surface` vs `surfaceContainer*` (M3 tones), not blur plates  
2. **Elevation** — tonal difference first; soft shadow only when needed  
3. **Contrast** — WCAG for labels on Ocean-tinted CTAs  
4. **Motion** — short springs (`LaniMotion` / M3 emphasized easing), no jelly glass fakes  
5. **Floating chrome** — opaque or lightly translucent **solid** pills OK; never call them Liquid Glass  
6. **RTL / ckb** — keep NRT + Peshang fonts and RTL layout intact  

---

## What we stopped doing

- Android Kyant Compose PlatformViews as product chrome  
- Impeller / `liquid_glass_widgets` sold as “exact iOS Liquid Glass on Android”  
- Milky `BackdropFilter` “glassmorphism” as a substitute  

`liquid_glass_flutter` catalog remains a **lab / reference** only — not buyer product chrome.
