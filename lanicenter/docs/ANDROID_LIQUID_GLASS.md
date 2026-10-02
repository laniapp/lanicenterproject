# Android — no Liquid Glass (by design)

Apple Liquid Glass **does not exist** on Android. Lani does **not** fake it.

Use **solid Lani + Material 3** for the best Android product UI.

## Links to design the best Android Lani UI

| Topic | Link |
|-------|------|
| M3 color / surface roles | https://m3.material.io/styles/color/roles |
| Tone-based surfaces | https://m3.material.io/blog/tone-based-surface-color-m3 |
| Elevation | https://m3.material.io/styles/elevation |
| Applying elevation | https://m3.material.io/styles/elevation/applying-elevation |
| Motion | https://m3.material.io/styles/motion |
| Android look & feel | https://developer.android.com/develop/ui/views/theming/look-and-feel |
| Flutter Material 3 | https://docs.flutter.dev/ui/design/material |

## Code

- Shared design: `packages/lani_design`
- M3 + Lani merge: [ANDROID_M3.md](ANDROID_M3.md) (`LaniM3`, `LaniScrollBehavior`, soft springs)
- Gate: `LaniLiquidGlassGate.useGlassChrome` → **false** on Android
- Debug label: `android-solid-lani-design`

See [LIQUID_GLASS_BOTH.md](LIQUID_GLASS_BOTH.md) for the full platform policy (iOS real glass vs Android solid).
