# Liquid Glass Flutter

Exact Flutter recreation of the Kyant **LiquidGlassApp** Compose catalog
(`../LiquidGlassApp`) — same destinations, labels, and demo structure.

## Optics

Kyant AGSL refraction (`backdrop/.../Shaders.kt`) is ported to Impeller as:

- `shaders/kyant_refraction.frag`
- `lib/kyant/kyant_liquid_glass.dart` (`KyantLiquidGlass`)
- `lib/kyant/interactive_highlight.dart` (press/drag jelly)

Components (`LiquidButton`, toggle, slider, bottom tabs) use this path.

## Run

```bash
cd liquid_glass_flutter
flutter pub get
flutter run
```

Buyer app **Liquid Glass Lab** opens this catalog via path dependency.

## Destinations (1:1 with Kyant)

- Components: Buttons, Toggle, Slider, Bottom tabs, Dialog
- System UIs: Lock screen, Control center, Magnifier, Music
- Experiments: Glass settings, Adaptive luminance, Progressive blur,
  Scroll / Lazy scroll

## Goal status

Catalog structure + Kyant lens shader are in; full pixel/behavior parity vs
the Compose reference is still the active goal (Control Center enter animation,
true SDF clock lens, damped-drag tabs, etc.).
