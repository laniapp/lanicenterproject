#!/usr/bin/env bash
# Start local QA stack on the Linux server — detached from Cursor terminals.
# Usage:
#   ./scripts/qa-dev-stack.sh start|stop|status
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SERVER="$(cd "$ROOT/../server" && pwd)"
RUN_DIR="${LANI_QA_RUN_DIR:-/tmp/lani-qa-stack}"
mkdir -p "$RUN_DIR"

_api_pid() { [ -f "$RUN_DIR/api.pid" ] && cat "$RUN_DIR/api.pid" || true; }
_web_pid() { [ -f "$RUN_DIR/web.pid" ] && cat "$RUN_DIR/web.pid" || true; }
_xvfb_pid() { [ -f "$RUN_DIR/xvfb.pid" ] && cat "$RUN_DIR/xvfb.pid" || true; }
_linux_pid() { [ -f "$RUN_DIR/linux.pid" ] && cat "$RUN_DIR/linux.pid" || true; }

_alive() {
  local pid="$1"
  [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null
}

_stop_pid() {
  local name="$1" pid="$2"
  if _alive "$pid"; then
    kill "$pid" 2>/dev/null || true
    sleep 1
    kill -9 "$pid" 2>/dev/null || true
    echo "stopped $name ($pid)"
  fi
}

cmd_stop() {
  _stop_pid api "$(_api_pid)"
  _stop_pid web "$(_web_pid)"
  _stop_pid linux "$(_linux_pid)"
  _stop_pid xvfb "$(_xvfb_pid)"
  rm -f "$RUN_DIR"/*.pid
  # Also free ports if something else holds them
  fuser -k 3010/tcp 2>/dev/null || true
  fuser -k 5180/tcp 2>/dev/null || true
}

cmd_start() {
  cmd_stop
  mkdir -p "$RUN_DIR"

  # API (PAYMENTS_DEMO=0 in .env)
  if [ -x "$SERVER/deploy/scripts/ops-ctl.sh" ]; then
    bash "$SERVER/deploy/scripts/ops-ctl.sh" start >/dev/null 2>&1 || true
  fi
  if ss -ltn 2>/dev/null | grep -q ':3010 '; then
    pid="$(ss -ltnp 2>/dev/null | awk '/:3010 /{match($0,/pid=([0-9]+)/,a); if(a[1]) print a[1]; exit}')"
    [ -n "${pid:-}" ] && echo "$pid" >"$RUN_DIR/api.pid"
    echo "api :3010 (pid ${pid:-systemd})"
  else
    (
      cd "$SERVER"
      export PORT=3010 NODE_ENV=production
      # shellcheck source=/dev/null
      [ -f .env ] && set -a && source <(grep -v '^#' .env | sed 's/\r$//') && set +a
      nohup node dist/server.js >>"$RUN_DIR/api.log" 2>&1 &
      echo $! >"$RUN_DIR/api.pid"
    )
    sleep 2
    echo "api :3010 (pid $(cat "$RUN_DIR/api.pid"))"
  fi

  # Buyer web static (build/web)
  if [ ! -d "$ROOT/build/web" ]; then
    echo "warn: $ROOT/build/web missing — run: flutter build web"
  fi
  (
    cd "$ROOT"
    nohup python3 -m http.server 5180 --bind 0.0.0.0 --directory build/web \
      >>"$RUN_DIR/web.log" 2>&1 &
    echo $! >"$RUN_DIR/web.pid"
  )
  echo "web :5180 (pid $(cat "$RUN_DIR/web.pid"))"

  # Xvfb + Linux buyer (optional visual QA)
  if command -v Xvfb >/dev/null 2>&1 || [ -x "$HOME/.local/xvfb/usr/bin/Xvfb" ]; then
    export PATH="$HOME/.local/xvfb/usr/bin:$PATH"
    if ! xdpyinfo -display :99 >/dev/null 2>&1; then
      nohup Xvfb :99 -screen 0 1280x800x24 >>"$RUN_DIR/xvfb.log" 2>&1 &
      echo $! >"$RUN_DIR/xvfb.pid"
      sleep 0.5
    fi
    (
      cd "$ROOT"
      export DISPLAY=:99
      nohup flutter run -d linux --release >>"$RUN_DIR/linux.log" 2>&1 &
      echo $! >"$RUN_DIR/linux.pid"
    )
    echo "linux+Xvfb DISPLAY=:99 (pid $(cat "$RUN_DIR/linux.pid"))"
  else
    echo "skip linux (no Xvfb)"
  fi

  echo "logs: $RUN_DIR"
}

cmd_status() {
  echo "=== lani QA dev stack ($RUN_DIR) ==="
  for pair in api:3010 web:5180; do
    name="${pair%%:*}"; port="${pair##*:}"
    pid_file="$RUN_DIR/${name}.pid"
    if ss -ltn 2>/dev/null | grep -q ":$port "; then
      echo "$name :$port listening"
    else
      echo "$name :$port down"
    fi
    [ -f "$pid_file" ] && echo "  pid $(cat "$pid_file")"
  done
  if xdpyinfo -display :99 >/dev/null 2>&1; then
    echo "xvfb :99 up (pid $(_xvfb_pid))"
  else
    echo "xvfb :99 down"
  fi
  lp="$(_linux_pid)"
  if _alive "$lp"; then
    echo "linux flutter pid $lp"
  else
    echo "linux flutter not running"
  fi
}

case "${1:-status}" in
  start) cmd_start ;;
  stop) cmd_stop ;;
  status|*) cmd_status ;;
esac
