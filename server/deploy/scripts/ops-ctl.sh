#!/usr/bin/env bash
# Lani Center ops control — non-interactive hosting CLI for Lani Control GUI / CI.
#
# Usage:
#   ops-ctl.sh status|health|start|restart|stop-api|stop-tunnel|autostart|logs|status-json
#
# Logs: prints last N lines (default 80) of API journal or manual log (non-follow).

set +e
set -u

_SRC="${BASH_SOURCE[0]:-$0}"
while [ -L "$_SRC" ]; do
  _DIR="$(cd -P "$(dirname "$_SRC")" && pwd)"
  _SRC="$(readlink "$_SRC")"
  [[ "$_SRC" != /* ]] && _SRC="$_DIR/$_SRC"
done
_SCRIPT_DIR="$(cd -P "$(dirname "$_SRC")" && pwd)"
# shellcheck source=./load-paths.sh
source "$_SCRIPT_DIR/load-paths.sh"
ROOT="$LANICENTER_SERVER_ROOT"
INSTALL_AUTOSTART="$_SCRIPT_DIR/install-autostart.sh"
RUN_DIR="$ROOT/deploy/run"
PID_FILE="$RUN_DIR/api.pid"
LOG_FILE="$RUN_DIR/api.log"
API_UNIT="lani-center-api"
TUNNEL_UNIT="cloudflared"
PORT="${PORT:-3010}"
PUBLIC_URL="${PUBLIC_API_URL:-https://api.lanicenter.com}"
HEALTH_PATH="/api/health"
WRAPPER_BIN="/usr/local/bin/lanicenter-api"
APPLY_BIN="/usr/local/bin/lanicenter-apply-paths"
LOG_LINES="${LOG_LINES:-80}"

mkdir -p "$RUN_DIR"

# Graphical sudo for GUI / non-TTY (Lani Control). Prefer SUDO_ASKPASS if set.
_ASKPASS="${SUDO_ASKPASS:-$_SCRIPT_DIR/sudo-askpass.sh}"
if [ -x "$_ASKPASS" ]; then
  export SUDO_ASKPASS="$_ASKPASS"
fi

_sudo() {
  if [ "$(id -u)" -eq 0 ]; then
    "$@"
    return $?
  fi
  # Already cached / NOPASSWD
  if sudo -n true >/dev/null 2>&1; then
    sudo "$@"
    return $?
  fi
  # GUI / no TTY: ask via askpass dialog
  if [ ! -t 0 ] || [ ! -t 1 ] || [ "${LANICENTER_ASKPASS:-0}" = "1" ]; then
    if [ -n "${SUDO_ASKPASS:-}" ] && [ -x "$SUDO_ASKPASS" ]; then
      sudo -A "$@"
      return $?
    fi
  fi
  sudo "$@"
}

_sys() {
  if [ "$(id -u)" -eq 0 ]; then
    systemctl "$@"
  else
    _sudo systemctl "$@"
  fi
}

_has_unit() {
  [ -f "/etc/systemd/system/${1}.service" ] \
    || systemctl list-unit-files "${1}.service" 2>/dev/null | grep -q "${1}.service"
}

_unit_state() {
  local u="$1"
  if ! _has_unit "$u"; then
    echo "not-installed"
    return
  fi
  systemctl is-active "$u" 2>/dev/null || true
}

_resolve_tunnel_unit() {
  if _has_unit cloudflared && [ "$(_unit_state cloudflared)" = "active" ]; then
    TUNNEL_UNIT="cloudflared"
    return
  fi
  if _has_unit cloudflared; then
    TUNNEL_UNIT="cloudflared"
    return
  fi
  # Pre-Lani tunnel unit name (only if still installed on the host).
  if _has_unit sana-center-tunnel; then
    TUNNEL_UNIT="sana-center-tunnel"
    return
  fi
  TUNNEL_UNIT="cloudflared"
}

_port_pid() {
  ss -tlnp 2>/dev/null | grep ":${PORT} " | sed -n 's/.*pid=\([0-9]*\).*/\1/p' | head -1
}

_manual_running() {
  if [ -f "$PID_FILE" ]; then
    local pid
    pid="$(cat "$PID_FILE" 2>/dev/null || true)"
    if [ -n "${pid:-}" ] && kill -0 "$pid" 2>/dev/null; then
      echo "$pid"
      return 0
    fi
  fi
  return 1
}

_api_mode() {
  local st
  st="$(_unit_state "$API_UNIT")"
  if [ "$st" = "active" ]; then
    echo "systemd"
  elif _manual_running >/dev/null; then
    echo "manual"
  elif [ -n "$(_port_pid)" ]; then
    echo "port"
  else
    echo "down"
  fi
}

_health_body() {
  curl -fsS --max-time "$1" -H 'Accept: application/json' -H 'X-Client: lani-ops-ctl' "$2" 2>/dev/null || true
}

_health_ok() {
  local body
  body="$(_health_body "$1" "$2")"
  echo "$body" | grep -qE '"status"[[:space:]]*:[[:space:]]*"(online|ok|OK)"'
}

_auto_heal_paths() {
  # shellcheck source=./load-paths.sh
  source "$_SCRIPT_DIR/load-paths.sh"
  ROOT="$LANICENTER_SERVER_ROOT"

  local need=0
  if [ ! -x "$WRAPPER_BIN" ]; then
    need=1
  fi
  if _has_unit "$API_UNIT"; then
    local unit_txt wd
    unit_txt="$(systemctl cat "$API_UNIT" 2>/dev/null || true)"
    if ! echo "$unit_txt" | grep -q "ExecStart=$WRAPPER_BIN"; then
      need=1
    fi
    wd="$(echo "$unit_txt" | sed -n 's/^WorkingDirectory=//p' | head -1)"
    if [ -n "$wd" ] && [ "$wd" != "$HOME" ] && [ ! -d "$wd/public" ] && [ ! -f "$wd/package.json" ]; then
      if [[ "$wd" == *server* ]] && [ ! -d "$wd" ]; then
        need=1
      fi
    fi
  fi

  if [ "$need" -eq 0 ]; then
    return 0
  fi

  echo "Paths/systemd out of date — auto-healing…"
  if [ -x "$APPLY_BIN" ] && sudo -n "$APPLY_BIN" >/tmp/lanicenter-apply-paths.log 2>&1; then
    echo "Auto-healed via $APPLY_BIN"
    return 0
  fi
  if sudo -n "$_SCRIPT_DIR/apply-paths.sh" >/tmp/lanicenter-apply-paths.log 2>&1; then
    echo "Auto-healed via apply-paths.sh"
    return 0
  fi
  # From Lani Control: prompt once via askpass, then heal
  if [ -x "$APPLY_BIN" ] && _sudo "$APPLY_BIN" >/tmp/lanicenter-apply-paths.log 2>&1; then
    echo "Auto-healed via $APPLY_BIN (sudo)"
    return 0
  fi
  if _sudo "$_SCRIPT_DIR/apply-paths.sh" >/tmp/lanicenter-apply-paths.log 2>&1; then
    echo "Auto-healed via apply-paths.sh (sudo)"
    return 0
  fi
  echo "Need one sudo to finish auto setup:"
  echo "  sudo $_SCRIPT_DIR/apply-paths.sh"
  return 1
}

_wait_for_health() {
  local url="$1"
  local timeout_s="${2:-25}"
  local per_try_timeout="${3:-3}"
  local started now
  started="$(date +%s)"
  while true; do
    if _health_ok "$per_try_timeout" "$url"; then
      return 0
    fi
    now="$(date +%s)"
    if [ $((now - started)) -ge "$timeout_s" ]; then
      return 1
    fi
    sleep 1
  done
}

_load_env_file() {
  local file="$1"
  [ -f "$file" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    [[ -z "$line" || "$line" =~ ^[[:space:]]*# ]] && continue
    if [[ "$line" =~ ^([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]]; then
      local key="${BASH_REMATCH[1]}"
      local val="${BASH_REMATCH[2]}"
      if [[ "$val" =~ ^\"(.*)\"$ ]]; then val="${BASH_REMATCH[1]}"; fi
      if [[ "$val" =~ ^\'(.*)\'$ ]]; then val="${BASH_REMATCH[1]}"; fi
      export "$key=$val"
    fi
  done <"$file"
}

_start_manual() {
  # shellcheck source=./load-paths.sh
  source "$_SCRIPT_DIR/load-paths.sh"
  ROOT="$LANICENTER_SERVER_ROOT"
  local old
  old="$(_port_pid)"
  if [ -n "$old" ]; then
    echo "Port ${PORT} busy (pid $old) — stopping it…"
    kill "$old" 2>/dev/null || true
    sleep 1
  fi
  echo "Starting API (manual) on :${PORT}…"
  (
    cd "$ROOT"
    _load_env_file "$ROOT/.env"
    export PORT="${PORT:-3010}"
    export NODE_ENV="${NODE_ENV:-production}"
    export LANICENTER_SERVER_ROOT="$ROOT"
    export LANICENTER_PROJECT_ROOT="$LANICENTER_PROJECT_ROOT"
    nohup npx tsx src/server.ts >>"$LOG_FILE" 2>&1 &
    echo $! >"$PID_FILE"
  )
  sleep 2
  if _manual_running >/dev/null || _health_ok 3 "http://127.0.0.1:${PORT}${HEALTH_PATH}"; then
    echo "API started (manual)."
    return 0
  fi
  sleep 2
  if _health_ok 3 "http://127.0.0.1:${PORT}${HEALTH_PATH}"; then
    echo "API started (manual)."
    return 0
  fi
  echo "API failed to start — see $LOG_FILE"
  tail -n 20 "$LOG_FILE" 2>/dev/null || true
  return 1
}

_stop_manual() {
  local pid
  if pid="$(_manual_running)"; then
    echo "Stopping manual API (pid $pid)…"
    kill "$pid" 2>/dev/null || true
    sleep 1
    kill -9 "$pid" 2>/dev/null || true
    rm -f "$PID_FILE"
  fi
  local p
  p="$(_port_pid)"
  if [ -n "$p" ]; then
    echo "Freeing port ${PORT} (pid $p)…"
    kill "$p" 2>/dev/null || true
    sleep 1
  fi
}

cmd_health() {
  echo "── Health ──"
  if _health_ok 3 "http://127.0.0.1:${PORT}${HEALTH_PATH}"; then
    echo "Local  : OK   http://127.0.0.1:${PORT}${HEALTH_PATH}"
    echo "         $(_health_body 3 "http://127.0.0.1:${PORT}${HEALTH_PATH}")"
  else
    echo "Local  : FAIL http://127.0.0.1:${PORT}${HEALTH_PATH}"
  fi
  if _health_ok 5 "${PUBLIC_URL}${HEALTH_PATH}"; then
    echo "Public : OK   ${PUBLIC_URL}${HEALTH_PATH}"
    echo "         $(_health_body 5 "${PUBLIC_URL}${HEALTH_PATH}")"
  else
    echo "Public : FAIL ${PUBLIC_URL}${HEALTH_PATH}"
  fi
}

cmd_status() {
  local mode api_st tun_st
  _resolve_tunnel_unit
  mode="$(_api_mode)"
  api_st="$(_unit_state "$API_UNIT")"
  tun_st="$(_unit_state "$TUNNEL_UNIT")"
  echo "── Status ──"
  echo "API unit    : $API_UNIT → $api_st"
  echo "Tunnel unit : $TUNNEL_UNIT → $tun_st"
  echo "Runtime     : $mode"
  echo "Server dir  : $ROOT"
  echo "Project     : $LANICENTER_PROJECT_ROOT"
  echo "Port        : $PORT"
  echo "Public URL  : $PUBLIC_URL"
  cmd_health
}

# Machine-readable one-line JSON for the GUI (no colors).
cmd_status_json() {
  _resolve_tunnel_unit
  local mode api_st tun_st local_ok public_ok local_body public_body
  mode="$(_api_mode)"
  api_st="$(_unit_state "$API_UNIT")"
  tun_st="$(_unit_state "$TUNNEL_UNIT")"
  local_body="$(_health_body 3 "http://127.0.0.1:${PORT}${HEALTH_PATH}")"
  public_body="$(_health_body 5 "${PUBLIC_URL}${HEALTH_PATH}")"
  local_ok=0
  public_ok=0
  echo "$local_body" | grep -qE '"status"[[:space:]]*:[[:space:]]*"(online|ok|OK)"' && local_ok=1
  echo "$public_body" | grep -qE '"status"[[:space:]]*:[[:space:]]*"(online|ok|OK)"' && public_ok=1
  python3 - <<PY
import json
print(json.dumps({
  "apiUnit": "$API_UNIT",
  "apiState": "$api_st",
  "tunnelUnit": "$TUNNEL_UNIT",
  "tunnelState": "$tun_st",
  "runtime": "$mode",
  "port": int("$PORT"),
  "serverRoot": r"""$ROOT""",
  "projectRoot": r"""$LANICENTER_PROJECT_ROOT""",
  "publicUrl": r"""$PUBLIC_URL""",
  "localHealth": bool($local_ok),
  "publicHealth": bool($public_ok),
  "logFile": r"""$LOG_FILE""",
}))
PY
}

cmd_start() {
  _resolve_tunnel_unit
  _auto_heal_paths || true
  if _has_unit "$API_UNIT"; then
    _stop_manual
    echo "Starting API (systemd)…"
    _sys start "$API_UNIT"
  else
    echo "systemd unit missing — starting in manual mode."
    _start_manual || return 1
  fi
  if _has_unit "$TUNNEL_UNIT"; then
    echo "Starting tunnel…"
    if _sys start "$TUNNEL_UNIT" 2>/dev/null; then
      echo "Tunnel start requested."
    else
      echo "Could not start tunnel via sudo (maybe already running)."
    fi
  else
    echo "Tunnel unit not found — API only (local)."
  fi
  _wait_for_health "http://127.0.0.1:${PORT}${HEALTH_PATH}" 25 3 >/dev/null 2>&1 || true
  _wait_for_health "${PUBLIC_URL}${HEALTH_PATH}" 30 5 >/dev/null 2>&1 || true
  cmd_health
}

cmd_stop_api() {
  if _has_unit "$API_UNIT"; then
    echo "Stopping systemd API…"
    _sys stop "$API_UNIT" 2>/dev/null || true
  fi
  _stop_manual
  if [ -z "$(_port_pid)" ]; then
    echo "API stopped."
  else
    echo "Port ${PORT} still in use."
    return 1
  fi
}

cmd_stop_tunnel() {
  _resolve_tunnel_unit
  if _has_unit "$TUNNEL_UNIT"; then
    echo "Stopping tunnel ($TUNNEL_UNIT)…"
    _sys stop "$TUNNEL_UNIT"
    echo "Tunnel stopped."
  else
    echo "Tunnel unit not installed."
    return 1
  fi
}

cmd_restart() {
  _resolve_tunnel_unit
  _auto_heal_paths || true
  echo "Rebuilding API…"
  (cd "$ROOT" && npm run build) || return 1
  if _has_unit "$API_UNIT"; then
    _stop_manual
    echo "Restarting API (systemd)…"
    _sys restart "$API_UNIT"
  else
    _stop_manual
    _start_manual || return 1
  fi
  if _has_unit "$TUNNEL_UNIT"; then
    echo "Restarting tunnel ($TUNNEL_UNIT)…"
    _sys restart "$TUNNEL_UNIT" 2>/dev/null \
      || echo "Tunnel restart needs sudo password in a real terminal."
  fi
  _wait_for_health "http://127.0.0.1:${PORT}${HEALTH_PATH}" 25 3 >/dev/null 2>&1 || true
  _wait_for_health "${PUBLIC_URL}${HEALTH_PATH}" 30 5 >/dev/null 2>&1 || true
  cmd_health
}

cmd_autostart() {
  if [ -f "$INSTALL_AUTOSTART" ]; then
    _sudo "$INSTALL_AUTOSTART"
  else
    echo "Missing install-autostart.sh at $INSTALL_AUTOSTART"
    return 1
  fi
}

cmd_logs() {
  _resolve_tunnel_unit
  if _has_unit "$API_UNIT" && [ "$(_unit_state "$API_UNIT")" = "active" ]; then
    if _has_unit "$TUNNEL_UNIT"; then
      journalctl -u "$API_UNIT" -u "$TUNNEL_UNIT" -n "$LOG_LINES" --no-pager 2>/dev/null \
        || _sudo journalctl -u "$API_UNIT" -u "$TUNNEL_UNIT" -n "$LOG_LINES" --no-pager
    else
      journalctl -u "$API_UNIT" -n "$LOG_LINES" --no-pager 2>/dev/null \
        || _sudo journalctl -u "$API_UNIT" -n "$LOG_LINES" --no-pager
    fi
  else
    touch "$LOG_FILE"
    tail -n "$LOG_LINES" "$LOG_FILE"
  fi
}

cmd="${1:-}"
case "$cmd" in
  status) cmd_status ;;
  status-json) cmd_status_json ;;
  health) cmd_health ;;
  start) cmd_start ;;
  restart) cmd_restart ;;
  stop-api|stop) cmd_stop_api ;;
  stop-tunnel) cmd_stop_tunnel ;;
  autostart|install) cmd_autostart ;;
  logs) cmd_logs ;;
  *)
    echo "Usage: $0 status|status-json|health|start|restart|stop-api|stop-tunnel|autostart|logs" >&2
    exit 1
    ;;
esac
