---
name: ai-debugging-playbook
description: >-
  Evidence-first debugging for every Lani app. Use when a bug is reported,
  a screen looks wrong, a crash needs a report, or the user pastes an error.
---

# AI debugging playbook

Use one prompt. Fill the blanks from the chat, the screenshot, or the log. Do not invent the missing facts.

Source: Nuhu Shaik, The AI Debugging Playbook. Lani bindings are in `.cursor/rules/ai-debugging-playbook.mdc`.

## Before any prompt

Write down only what you actually know:

- What is wrong
- How to make it happen
- How often
- What should happen
- What happens instead
- Where it crashed (file and line, or unknown)
- What changed
- Setup (app, platform, version)
- What fixed means

If a line is unknown, leave it unknown.

## Backend (server, POS API)

```text
My backend breaks when I <what you did>. Don't fix anything yet. The error: <full error and stack>. Add temporary logs starting with [debug] where the data comes in, where it's loaded, and right before the line that fails. Log types and keys only, never passwords or tokens. Run it and tell me which value is wrong first. Then explain the cause, make the smallest fix and remove the logs.
```

Lani: buyer checkout and catalog live in `server/src`. Seller staff routes use the seller session. Platform operator routes are separate. Money writes stay on `WalletLedgerEntry` and `OrderSettlement`.

## Frontend (buyer, supplier, admin, POS, site)

```text
Image 1 is my <page> now. Image 2 is how it should look. Look closely at the part that's wrong.
1. List every difference you can see.
2. Check the console and network first: is any of it a data problem?
3. Fix only those differences. Don't restyle anything else.
4. Screenshot the page again and compare it with image 2.
```

Match a design:

```text
Make my <screen> look like the image I've attached. Keep my own logo, colours and words.
1. Describe the image first: layout, spacing, type, colours, corners, shadows.
2. List what's different on my screen today.
3. Change only that. Reuse my existing components.
4. If you can open the page, screenshot it, compare and fix what's still off.
```

Lani chrome stays on `package:lani_design`. Kurdish and Arabic stay RTL. Do not commit the proof screenshots.

## Production (stored reports)

```text
Here are my app's latest crash reports: <paste, or say ops_tickets / Services screen>.
1. Group them by root cause, and rank the groups by how many people each one hits.
2. For the top one, show me the error, the line in my code and what users did just before.
3. Write a test that fails because of it, then make the smallest fix.
4. Run the tests and show me the output. Don't merge anything: I review first.
```

Where each app already stores or shows a report:

| App | Today |
|-----|--------|
| Buyer | `lanicenter/lib/screens/report_bug_screen.dart` → `POST /api/storefront/ops/tickets`. `Telemetry` in `lanicenter/lib/services/telemetry.dart` logs to `/api/storefront/telemetry` and is not the inbox. |
| Supplier | `lanicenter_supplier/lib/screens/report_bug_screen.dart` → `POST /api/admin/ops/tickets`. `DeviceLog` prints `[LANI_ERR]`. |
| Admin | `lanicenter_admin/lib/screens/services_screen.dart` lists and patches `/api/platform/ops-tickets`. |
| POS | No report screen and no `FlutterError.onError` handler. |
| Server | `OpsTicket` / `OpsServiceEvent` in `server/prisma`. Create path: `server/src/modules/opsServicesController.ts`. |

A one-tap “Send report / Not now” dialog is not on admin or POS. Buyer and supplier ask from the Report bug screen, not from the crash itself. Add that dialog only in the app’s own area chat, and send only after Send. The body is stack, route breadcrumbs, platform, and app version. No token, OTP, or full phone.

## After the fix

Remove `[debug]` logs. Run the check for the files you touched (`npx tsc --noEmit` or `dart analyze`). Say Fixed only after that check, or after the second screenshot matches image 2.
