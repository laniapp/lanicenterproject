#!/usr/bin/env bash
# Verify production /api/pos proxy: Flutter-like health + Content-Type-only login.
# Exit 0 only when both probes PASS. Non-zero on FAIL (redeploy may be needed).
set -euo pipefail

BASE="${POS_API_BASE:-https://api.lanicenter.com/api/pos}"
FAIL=0

echo "== POS API proxy verify =="
echo "Base: $BASE"
echo

# 1) Flutter-like GET /health — expect 200
health_code="$(
  curl -sS -o /tmp/pos-proxy-health.body -w '%{http_code}' \
    -H 'Accept: application/json' \
    -H 'X-Client: LaniCenter-POS' \
    -H 'User-Agent: LaniCenter-POS' \
    "${BASE}/health" || echo "000"
)"
if [[ "$health_code" == "200" ]]; then
  echo "PASS  GET /health (Flutter headers) → $health_code"
else
  echo "FAIL  GET /health (Flutter headers) → $health_code (expected 200)"
  FAIL=1
fi

# 2) Content-Type-only POST /auth/login — expect 401 (Nest); 404 = redeploy needed
login_code="$(
  curl -sS -o /tmp/pos-proxy-login.body -w '%{http_code}' \
    -X POST \
    -H 'Content-Type: application/json' \
    -d '{"username":"x","password":"y"}' \
    "${BASE}/auth/login" || echo "000"
)"
if [[ "$login_code" == "401" ]]; then
  echo "PASS  POST /auth/login (Content-Type only) → $login_code (Nest reached)"
elif [[ "$login_code" == "404" ]]; then
  echo "FAIL  POST /auth/login (Content-Type only) → $login_code (redeploy needed)"
  FAIL=1
else
  echo "FAIL  POST /auth/login (Content-Type only) → $login_code (expected 401; 404 = redeploy needed)"
  FAIL=1
fi

echo
if [[ "$FAIL" -ne 0 ]]; then
  echo "RESULT: FAIL"
  exit 1
fi
echo "RESULT: PASS"
exit 0
