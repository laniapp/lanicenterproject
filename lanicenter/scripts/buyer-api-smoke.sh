#!/usr/bin/env bash
# API-level smoke checks for buyer QA matrix (no device required).
# Usage: ./scripts/buyer-api-smoke.sh [API_BASE]
set -euo pipefail
API="${1:-https://api.lanicenter.com}"
HDR=(-H 'Accept: application/json' -H 'X-Client: lanicenter')

pass=0
fail=0
check() {
  local name="$1" url="$2" expect="$3"
  local body code
  body="$(curl -s "${HDR[@]}" -w '\n%{http_code}' "$url")"
  code="${body##*$'\n'}"
  body="${body%$'\n'*}"
  if [[ "$code" == "200" ]] && echo "$body" | grep -qF "$expect"; then
    echo "✓ $name"
    pass=$((pass + 1))
  else
    echo "✗ $name (HTTP $code)"
    echo "  expected substring: $expect"
    echo "  body: ${body:0:200}"
    fail=$((fail + 1))
  fi
}

echo "Buyer API smoke → $API"
check health "$API/api/health" '"status":"online"'
check version "$API/api/health" 'publishedAppVersion'
check discovery "$API/api/storefront/discovery" '"brand"'
check products "$API/api/storefront/products?pageSize=1" '"items"'
check payments "$API/api/storefront/payment-methods" '"COD"'
check payments_qi "$API/api/storefront/payment-methods" '"QI"'
check payments_zain "$API/api/storefront/payment-methods" '"ZAIN"'
check chrome "$API/api/storefront/chrome" '"languages"'
check order_protection "$API/api/storefront/order-protection" '"sections"'

echo "---"
echo "Passed: $pass  Failed: $fail"
[[ "$fail" -eq 0 ]]
