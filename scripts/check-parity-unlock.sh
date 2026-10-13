#!/usr/bin/env bash
# Parity unlock gate for supplier ↔ POS LIVE activation.
# Exit 0 only when automated unlock criteria pass.
# Physical Android + Windows Phase E DoD still require human evidence
# (see docs/POS_PHONE_PC_PARITY.md + docs/supplier-pos-bridge/HUMAN_UNLOCK_HANDOFF.md).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

FAIL=0
SKIP_FLUTTER="${SKIP_FLUTTER:-0}"

echo "== Parity unlock gate =="
echo "Root: $ROOT"
echo

# --- 0.4 Main API /api/pos Content-Type proxy ---
echo "-- 0.4 verify-pos-api-proxy.sh --"
if bash scripts/verify-pos-api-proxy.sh; then
  echo "PASS  proxy gate"
else
  echo "FAIL  proxy gate (redeploy lanicenter-api; Content-Type login must be 401 not 404)"
  FAIL=1
fi
echo

# --- Doc markers: must NOT claim unlock while still blocked ---
echo "-- docs unlock markers --"
phase_e="$ROOT/docs/PHASE_E_SMOKE_EVIDENCE.md"
parity="$ROOT/docs/POS_PHONE_PC_PARITY.md"
integ="$ROOT/docs/POS_SUPPLIER_DB_INTEGRATION.md"

if [[ -f "$phase_e" ]] && rg -q 'Parity complete\?\*\* \*\*NO\*\*|Parity complete\? \*\*NO\*\*' "$phase_e"; then
  echo "FAIL  PHASE_E still says Parity complete? NO (physical DoD missing)"
  FAIL=1
elif [[ -f "$phase_e" ]] && rg -q 'CATALOG_BRIDGE_PARITY_UNLOCKED=YES' "$phase_e"; then
  echo "PASS  PHASE_E has CATALOG_BRIDGE_PARITY_UNLOCKED=YES"
else
  echo "FAIL  PHASE_E missing CATALOG_BRIDGE_PARITY_UNLOCKED=YES"
  FAIL=1
fi

if [[ ! -f "$integ" ]]; then
  echo "INFO  POS_SUPPLIER_DB_INTEGRATION.md absent on this tip (supplier bridge branch has it)"
elif rg -q 'STILL_BLOCKED' "$integ"; then
  echo "FAIL  POS_SUPPLIER_DB_INTEGRATION still STILL_BLOCKED"
  FAIL=1
elif rg -q 'CATALOG_BRIDGE_PARITY_UNLOCKED=YES|Decision: `UNLOCKED`' "$integ"; then
  echo "PASS  POS_SUPPLIER_DB_INTEGRATION unlock claimed"
else
  echo "FAIL  POS_SUPPLIER_DB_INTEGRATION unlock not claimed"
  FAIL=1
fi

if [[ -f "$parity" ]] && rg -q 'Definition of done' "$parity"; then
  echo "INFO  POS_PHONE_PC_PARITY.md present (human must mark Phase E rows Pass on device)"
fi
echo

# --- Automated Flutter contracts (agent-proven; not physical DoD) ---
if [[ "$SKIP_FLUTTER" == "1" ]]; then
  echo "-- Flutter Phase E / parity (SKIP_FLUTTER=1) --"
else
  echo "-- Flutter Phase E / parity contracts --"
  if (
    cd packages/lani_pos &&
      flutter test test/phase_e_contract_test.dart test/phase_e_phone_shell_test.dart test/*parity*.dart
  ); then
    echo "PASS  Flutter Phase E + phone-shell + parity"
  else
    echo "FAIL  Flutter Phase E / parity suite"
    FAIL=1
  fi
fi
echo

# --- Human DoD reminders (never auto-pass) ---
echo "-- Human DoD (must be done outside this script) --"
echo "TODO  Physical Android Phase E Pass (E1–E10 + E12)"
echo "TODO  Windows Setup.exe Phase E Pass (incl E11 stickers)"
echo "TODO  Record Pass rows in docs/POS_PHONE_PC_PARITY.md + PHASE_E_SMOKE_EVIDENCE.md"
echo "TODO  Only then: docs/supplier-pos-bridge/ACTIVATE_AFTER_PARITY.md"
echo

if [[ "$FAIL" -ne 0 ]]; then
  echo "RESULT: FAIL — supplier LIVE stays queued (CATALOG_BRIDGE_ENABLED must stay off)"
  exit 1
fi

echo "RESULT: PASS (automated gates only)"
echo "Still required before LIVE: physical Android + Windows Phase E evidence in docs."
exit 0
