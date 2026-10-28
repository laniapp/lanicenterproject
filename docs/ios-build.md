# iOS builds (prefer this Mac)

You are on a Mac with Xcode — **build and run locally**. GitHub Actions / Sideloadly are only fallbacks when there is no Mac.

## Personal Team (current — no paid Apple Developer yet)

Buyer signing uses **Personal Team** `J788G4YFDV` (Rand Bahadin) with Automatic signing.

| Constraint | Behavior |
|------------|----------|
| Associated Domains / Universal Links | **Not allowed** on Personal Team — kept **out** of [`lanicenter/ios/Runner/Runner.entitlements`](../lanicenter/ios/Runner/Runner.entitlements) |
| Device install | Unlock phone, trust Mac, Team selected in Xcode |
| Home-screen launch | Use **`--profile`** or **`--release`** — debug builds only launch from Flutter tooling / Xcode |
| Restore Universal Links | After purchasing Apple Developer Program, re-add `applinks:lanicenter.com` (and www/app) to entitlements |

```bash
# Preferred on a connected physical iPhone (home-screen OK):
cd lanicenter
flutter devices   # note the device id
flutter run -d <device-id> --profile
```

## Fastest local run (this Mac)

| Target | Command | Notes |
|--------|---------|-------|
| **Profile (no phone)** | `cd lanicenter && ./scripts/run-profile.sh` | **macOS `--profile`** — AOT, phone-free. Prefer this when you have no iPhone. |
| **Physical iPhone** | `cd lanicenter && flutter run --profile` (or `--release`) | Personal Team OK; home-screen icon works |
| **iOS Simulator** | `cd lanicenter && flutter run` | **Debug only** — Flutter’s AOT pipeline rejects profile/release for simulators (upstream; not fixable in-app). |
| **macOS release** | `cd lanicenter && flutter build macos --release && open build/macos/Build/Products/Release/lanicenter.app` | Local AOT. Use `flutter config --enable-macos-arm64-only` if Xcode crashes on dual-arch. |
| **Release archive** | `cd lanicenter && flutter build ios --release` | Local Xcode/IPA path — no GitHub. |

Helpers: `lanicenter/scripts/run-profile.sh` (macOS profile), `lanicenter/scripts/run-ios-release.sh` (iPhone `--release`, else Simulator debug).

## Bundle IDs

| App | Folder | Bundle ID |
|-----|--------|-----------|
| Buyer | `lanicenter/` | `com.lanicenter.app` |
| Supplier | `lanicenter_supplier/` | `com.lanicenter.lanicenterSupplier` |
| Admin | `lanicenter_admin/` | `com.lanicenter.lanicenterAdmin` |

## Path A — Free Sideloadly (no Apple Developer) — real iPhone

**Recommended for physical phone:** GitHub Actions free cloud Mac (workflow `iOS IPA (Sideloadly)`). Builds unsigned IPAs on `macos-latest`; install with Sideloadly on Windows.

1. **Build an unsigned IPA** (pick one):
   - **GitHub Actions (recommended for now):** Actions → **iOS IPA (Sideloadly)** → Run workflow → choose app → download artifact.
     - Or from this machine: `./scripts/ios/trigger-github-sideload.sh lanicenter` (or `lanicenter_supplier` / `lanicenter_admin` / `all`).
   - **Codemagic (optional backup):** [codemagic.io](https://codemagic.io) → add this Git repo → start **Buyer / Supplier / Admin iOS → Sideloadly** → download `*-sideload.ipa`.
2. On **Windows**, install [Sideloadly](https://sideloadly.io).
3. Plug in iPhone (USB), trust the computer.
4. Open Sideloadly → select the IPA → Apple ID (can be free) → Start.
5. On iPhone: **Settings → General → VPN & Device Management** → trust the developer profile.
6. Re-sign about every **7 days** with a free Apple ID (app expires).

Notes:
- Push notifications / some plugins may not work on free sideloads.
- Public repos get free Actions minutes; **private** repos bill macOS minutes against your GitHub quota.
- Codemagic personal accounts get ~**500 free macOS minutes**/month (handy if Actions quota is tight).

Config: [`.github/workflows/ios-sideload.yml`](../.github/workflows/ios-sideload.yml), [`codemagic.yaml`](../codemagic.yaml).

## Path A2 — Free browser “emulator” (Appetize.io)

Random “free online Mac” websites **cannot** run our Sideloadly `.ipa` files. Use **[Appetize.io](https://appetize.io)** free tier instead (iOS Simulator in the browser; limited minutes/month).

1. Build simulator zip: Actions → **iOS Simulator (Appetize)** → Run workflow  
   or `./scripts/ios/trigger-github-simulator.sh all`
2. Download `*-simulator.zip` (or from `build/ios-simulator/`).
3. Free signup → [Upload](https://appetize.io/upload) → open the link in your browser.
4. Optional auto-upload: create an Appetize API token →  
   `gh secret set APPETIZE_API_TOKEN` → re-run the workflow (prints the preview URL).

Config: [`.github/workflows/ios-simulator-appetize.yml`](../.github/workflows/ios-simulator-appetize.yml).

## Linux machine tooling (this PC)

Installed under `~/Documents/programs/` (no sudo). New shells load `scripts/ios/env.sh` via `~/.bashrc`.

| Tool | Path / command |
|------|----------------|
| GitHub CLI | `gh` → `~/Documents/programs/bin/gh` |
| Codemagic CLI tools | `app-store-connect`, `xcode-project`, … (venv) |
| Sideloadly installer (Windows) | `~/Documents/programs/sideloadly/SideloadlySetup64.exe` |
| Wine AppImage (optional) | `wine-appimage` — Sideloadly on Linux is unreliable; prefer Windows |
| Trigger IPA build | `./scripts/ios/trigger-github-sideload.sh lanicenter` or `... all` |

One-time: `gh auth login`, then push repo and run the trigger script (or the Actions UI).

Copy `SideloadlySetup64.exe` to your **Windows** PC for real iPhone installs.

## Path B — TestFlight (needs Apple Developer ~$99/year)

1. Enroll: [developer.apple.com/programs](https://developer.apple.com/programs/).
2. App Store Connect → create the three apps (bundle IDs above).
3. Codemagic → **Integrations → App Store Connect** (API key).
4. Codemagic → enable **code signing** for those bundle IDs.
5. In [`codemagic.yaml`](../codemagic.yaml), uncomment `integrations` / `publishing` on the `*-ios-testflight` workflows and set the integration name.
6. Run **Buyer iOS → TestFlight** (etc.) → invite testers in App Store Connect.

TestFlight is **not** available with only a free Apple ID.

## Local script (only works on a Mac)

```bash
./scripts/ios/package-unsigned-ipa.sh lanicenter
./scripts/ios/package-unsigned-ipa.sh lanicenter_supplier
./scripts/ios/package-unsigned-ipa.sh lanicenter_admin
```

## What this repo cannot do

- Build iOS on Linux/Windows alone (no Xcode).
- Free permanent install / free TestFlight.
