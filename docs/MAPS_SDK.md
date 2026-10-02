# Google Maps SDK (free SKU) — Lani Center

Buyer checkout / addresses and supplier pin pickers use **`google_maps_flutter`**
via `packages/lani_map` (`LaniPinPicker`, `LaniMapView`).

## Stay on the free SKU

- Use **Maps SDK for Android** + **Maps SDK for iOS**.
- **Do not** set `GoogleMap.cloudMapId` / Map ID in Dart (that bills as Dynamic Maps).
- Our widgets never pass a Map ID.

Reverse-geocode hints still use free Nominatim (not Places / Geocoding API).

## API key (not Gemini)

Create or reuse a **Maps-restricted** key on the Google Cloud project that already
has Maps APIs enabled (your “other Google services” key — **not** the Gemini key).

Recommended restrictions:

| Platform | Application restriction | API restriction |
|----------|-------------------------|-----------------|
| Android buyer | package `com.lanicenter.app` + SHA-1 | Maps SDK for Android |
| Android supplier | package `com.lanicenter.supplier` + SHA-1 | Maps SDK for Android |
| iOS buyer | bundle `com.lanicenter.app` | Maps SDK for iOS |
| iOS supplier | bundle `com.lanicenter.lanicenterSupplier` | Maps SDK for iOS |

You can use one key with multiple Android/iOS restrictions, or separate keys.

Enable only:

- Maps SDK for Android
- Maps SDK for iOS

Do **not** enable Dynamic Maps / Map Tiles / Places unless you intentionally want paid APIs.

## Android setup

In each app’s `android/local.properties` (gitignored) **or** env:

```properties
GOOGLE_MAPS_API_KEY=AIza...your-maps-key...
```

Gradle injects it into:

```xml
<meta-data
    android:name="com.google.android.geo.API_KEY"
    android:value="${GOOGLE_MAPS_API_KEY}" />
```

Apps wired:

- `lanicenter/android/...`
- `lanicenter_supplier/android/...`

## iOS setup

1. Copy `ios/Flutter/MapsSecrets.xcconfig.example` → `MapsSecrets.xcconfig`
2. Set `GOOGLE_MAPS_API_KEY=...`
3. `AppDelegate` calls `GMSServices.provideAPIKey` from Info.plist `GMSApiKey`

`MapsSecrets.xcconfig` is gitignored.

## Where it shows up

| Flow | Entry |
|------|--------|
| Buyer checkout pin | `LaniPinPicker.open` in `checkout_widgets.dart` |
| Buyer saved addresses | `addresses_screen.dart` |
| Supplier store / order pins | supplier settings / orders screens |

No Flutter code changes needed at call sites — shared picker was swapped under the hood.

## Smoke check

1. Set the Maps key (Android `local.properties` is enough for device builds).
2. `flutter pub get` in `lanicenter/`
3. Open Checkout → pin location — Google tiles should load (not OSM).
4. Confirm gray/blank map → key missing, wrong package restriction, or Maps SDK API not enabled.
