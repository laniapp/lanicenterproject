#!/usr/bin/env bash
# Authenticated checkout smoke: COD + QI + ZAIN against a running storefront API.
# Usage: ./scripts/buyer-checkout-smoke.sh [API_BASE]
# Env: BUYER_EMAIL BUYER_PASSWORD (defaults to local QA smoke buyer)
set -euo pipefail
API="${1:-http://127.0.0.1:3010}"
EMAIL="${BUYER_EMAIL:-qa-buyer-smoke@lanicenter.local}"
PASS="${BUYER_PASSWORD:-QaSmoke99!}"
HDR=(-H 'Accept: application/json' -H 'X-Client: lanicenter' -H 'Content-Type: application/json')

pass=0
fail=0
check() {
  local name="$1"
  shift
  if "$@"; then
    echo "✓ $name"
    pass=$((pass + 1))
  else
    echo "✗ $name"
    fail=$((fail + 1))
  fi
}

# Prefer `python` on Windows Git Bash (python3 often Store stub).
PYTHON_BIN="${PYTHON_BIN:-}"
if [[ -z "$PYTHON_BIN" ]]; then
  if command -v python >/dev/null 2>&1 && python -c 'import sys' >/dev/null 2>&1; then
    PYTHON_BIN=python
  elif command -v python3 >/dev/null 2>&1 && python3 -c 'import sys' >/dev/null 2>&1; then
    PYTHON_BIN=python3
  else
    echo "✗ need python or python3 on PATH"
    exit 1
  fi
fi
py() { "$PYTHON_BIN" "$@"; }

echo "Buyer checkout smoke → $API ($EMAIL)"

LOGIN="$(curl -s "${HDR[@]}" -X POST "$API/api/storefront/auth/login" \
  -d "{\"identifier\":\"$EMAIL\",\"password\":\"$PASS\"}")"
TOKEN="$(echo "$LOGIN" | py -c "import sys,json; d=json.load(sys.stdin); print(d.get('accessToken') or d.get('token') or '')" 2>/dev/null || true)"
if [[ -z "$TOKEN" ]]; then
  echo "✗ login failed: ${LOGIN:0:200}"
  exit 1
fi
echo "✓ login"
pass=$((pass + 1))
AUTH=(-H "Authorization: Bearer $TOKEN" "${HDR[@]}")

# Clear cart by setting qty 0 for known items, then add one in-stock product.
PROD="$(curl -s "${AUTH[@]}" "$API/api/storefront/products?pageSize=20" \
  | py -c "
import sys,json
d=json.load(sys.stdin)
for p in d.get('items') or []:
  if p.get('inStock') or (p.get('stockTotal') or 0) > 0:
    vids=p.get('variants') or []
    vid=''
    for v in vids:
      if (v.get('stock') or 0) > 0 and v.get('isAvailable', True):
        vid=v.get('id') or ''
        break
    print(p['id'] + '|' + vid)
    break
")"
PID="${PROD%%|*}"
VID="${PROD#*|}"
if [[ -z "$PID" || "$PID" == "$PROD" ]]; then
  echo "✗ no in-stock product"
  exit 1
fi
echo "✓ product $PID variant=${VID:-none}"
pass=$((pass + 1))

# Upsert cart
CART_BODY="{\"productId\":\"$PID\",\"quantity\":1"
if [[ -n "$VID" ]]; then CART_BODY+=",\"variantId\":\"$VID\""; fi
CART_BODY+="}"
curl -s "${AUTH[@]}" -X PUT "$API/api/storefront/cart" -d "$CART_BODY" >/dev/null
CART="$(curl -s "${AUTH[@]}" "$API/api/storefront/cart")"
check "cart has items" bash -c "echo '$CART' | grep -q '\"items\"' && echo '$CART' | py -c \"import sys,json; d=json.load(sys.stdin); assert len(d.get('items') or [])>=1\""

ADDR='{"customerName":"QA Smoke","phone":"07700000099","governorate":"Erbil","district":"Center","landmark":"QA landmark"}'

checkout_one() {
  local method="$1"
  local body
  body="$(py -c "import json; print(json.dumps({**json.loads('''$ADDR'''), 'paymentMethod':'$method', 'appChannel':True, 'clientChannel':'app'}))")"
  # Ensure cart has item before each wallet checkout (COD may clear cart)
  curl -s "${AUTH[@]}" -X PUT "$API/api/storefront/cart" -d "$CART_BODY" >/dev/null
  local res
  res="$(curl -s "${AUTH[@]}" -X POST "$API/api/storefront/checkout" -d "$body")"
  echo "$res" | py -c "
import sys,json
d=json.load(sys.stdin)
orders=d.get('orders') or ([d['order']] if d.get('order') else [])
assert orders, d
o=orders[0]
oid=o.get('id') or ''
assert oid, d
pay=d.get('payment') or o.get('payment') or {}
print(oid)
print(json.dumps({'paymentStatus': o.get('paymentStatus') or pay.get('paymentStatus'), 'payUrl': pay.get('payUrl') or d.get('payUrl'), 'provider': pay.get('provider') or '$method'}))
" 2>/dev/null
}

# COD
COD_OUT="$(checkout_one COD || true)"
COD_ID="$(echo "$COD_OUT" | head -1)"
if [[ -n "$COD_ID" && "$COD_ID" != *"Error"* ]]; then
  echo "✓ COD order $COD_ID"
  pass=$((pass + 1))
  DETAIL="$(curl -s "${AUTH[@]}" "$API/api/storefront/orders/$COD_ID")"
  check "COD order readable" bash -c "echo '$DETAIL' | grep -q '$COD_ID'"
else
  echo "✗ COD checkout: ${COD_OUT:0:240}"
  fail=$((fail + 1))
fi

# QI
QI_OUT="$(checkout_one QI || true)"
QI_ID="$(echo "$QI_OUT" | head -1)"
QI_META="$(echo "$QI_OUT" | tail -1)"
if [[ -n "$QI_ID" && ${#QI_ID} -gt 8 ]]; then
  echo "✓ QI order $QI_ID meta=$QI_META"
  pass=$((pass + 1))
  PS="$(curl -s "${AUTH[@]}" "$API/api/storefront/orders/$QI_ID/payment-status")"
  check "QI payment-status endpoint" bash -c "echo '$PS' | grep -qiE 'paymentStatus|PENDING|PAID|status'"
else
  echo "✗ QI checkout: ${QI_OUT:0:300}"
  fail=$((fail + 1))
fi

# ZAIN
ZAIN_OUT="$(checkout_one ZAIN || true)"
ZAIN_ID="$(echo "$ZAIN_OUT" | head -1)"
ZAIN_META="$(echo "$ZAIN_OUT" | tail -1)"
if [[ -n "$ZAIN_ID" && ${#ZAIN_ID} -gt 8 ]]; then
  echo "✓ ZAIN order $ZAIN_ID meta=$ZAIN_META"
  pass=$((pass + 1))
  PS="$(curl -s "${AUTH[@]}" "$API/api/storefront/orders/$ZAIN_ID/payment-status")"
  check "ZAIN payment-status endpoint" bash -c "echo '$PS' | grep -qiE 'paymentStatus|PENDING|PAID|status'"
else
  echo "✗ ZAIN checkout: ${ZAIN_OUT:0:300}"
  fail=$((fail + 1))
fi

# Auth gate proxy: orders list requires token
UNAUTH="$(curl -s -o /dev/null -w '%{http_code}' -H 'Accept: application/json' -H 'X-Client: lanicenter' "$API/api/storefront/orders")"
check "orders require auth (401/403)" bash -c "[[ '$UNAUTH' == '401' || '$UNAUTH' == '403' ]]"

echo "---"
echo "Passed: $pass  Failed: $fail"
[[ "$fail" -eq 0 ]]
