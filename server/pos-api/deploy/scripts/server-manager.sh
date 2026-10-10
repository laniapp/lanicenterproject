#!/usr/bin/env bash
# Lani Center Server Manager — persistent terminal control panel for POS API + tunnel
#
# Open in a NEW window (recommended):
#   ./deploy/scripts/open-server-manager.sh
#   or double-click “Lani Center Server Manager” on the Desktop
#
# In current terminal:
#   ./server-manager
#
# One-shot:
#   ./server-manager status|start|stop|restart|logs|health|install

set +e
set -u

# Resolve real script path (works when invoked via ./server-manager symlink)
_SRC="${BASH_SOURCE[0]:-$0}"
while [ -L "$_SRC" ]; do
  _DIR="$(cd -P "$(dirname "$_SRC")" && pwd)"
  _SRC="$(readlink "$_SRC")"
  [[ "$_SRC" != /* ]] && _SRC="$_DIR/$_SRC"
done
_SCRIPT_DIR="$(cd -P "$(dirname "$_SRC")" && pwd)"
ROOT="$(cd "$_SCRIPT_DIR/../.." && pwd)"  # …/server/pos-api
DEPLOY="$ROOT/deploy"
# Prefer current units; fall back to pre-Lani names if still installed on the host.
API_UNIT="lanicenter-pos-api"
TUNNEL_UNIT="cloudflared"
if ! systemctl list-unit-files "${API_UNIT}.service" 2>/dev/null | grep -q "${API_UNIT}.service"; then
  if systemctl list-unit-files sana-center-api.service 2>/dev/null | grep -q sana-center-api.service; then
    API_UNIT="sana-center-api"
  fi
fi
if ! systemctl list-unit-files "${TUNNEL_UNIT}.service" 2>/dev/null | grep -q "${TUNNEL_UNIT}.service"; then
  if systemctl list-unit-files sana-center-tunnel.service 2>/dev/null | grep -q sana-center-tunnel.service; then
    TUNNEL_UNIT="sana-center-tunnel"
  fi
fi
PORT="${PORT:-3000}"
PUBLIC_URL="${PUBLIC_API_URL:-https://api.lanicenter.com/api/pos}"

# Colors (safe if stdout is not a TTY)
if [ -t 1 ]; then
  C_RESET=$'\033[0m'
  C_BOLD=$'\033[1m'
  C_DIM=$'\033[2m'
  C_CYAN=$'\033[36m'
  C_GREEN=$'\033[32m'
  C_YELLOW=$'\033[33m'
  C_RED=$'\033[31m'
  C_BLUE=$'\033[34m'
  C_MAGENTA=$'\033[35m'
  C_WHITE=$'\033[97m'
else
  C_RESET= C_BOLD= C_DIM= C_CYAN= C_GREEN= C_YELLOW= C_RED= C_BLUE= C_MAGENTA= C_WHITE=
fi

if [ ! -f "$DEPLOY/scripts/install-autostart.sh" ]; then
  echo "ERROR: cannot find install script at $DEPLOY/scripts/install-autostart.sh"
  echo "Resolved ROOT=$ROOT"
  read -r -p "Press Enter to close…" _
  exit 1
fi

_pause() {
  echo
  read -r -p "  ${C_DIM}Press Enter to return to the menu…${C_RESET} " _
}

_sys() {
  if [ "$(id -u)" -eq 0 ]; then
    systemctl "$@"
  else
    sudo systemctl "$@"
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

_badge() {
  local s="$1"
  case "$s" in
    active|running) printf '%s● LIVE%s' "$C_GREEN$C_BOLD" "$C_RESET" ;;
    inactive|failed) printf '%s● DOWN%s' "$C_RED$C_BOLD" "$C_RESET" ;;
    activating|deactivating|reloading) printf '%s● …%s' "$C_YELLOW$C_BOLD" "$C_RESET" ;;
    not-installed) printf '%s○ not installed%s' "$C_DIM" "$C_RESET" ;;
    *) printf '%s● %s%s' "$C_YELLOW" "$s" "$C_RESET" ;;
  esac
}

_health() {
  local local_body pub_body
  echo
  echo "  ${C_CYAN}${C_BOLD}── Health ────────────────────────────────${C_RESET}"
  local_body="$(curl -fsS --max-time 3 "http://127.0.0.1:${PORT}/health" 2>/dev/null || true)"
  if echo "$local_body" | grep -q '"status"'; then
    echo "  Local  : ${C_GREEN}OK${C_RESET}   http://127.0.0.1:${PORT}/health"
    echo "           ${C_DIM}${local_body}${C_RESET}"
  else
    echo "  Local  : ${C_RED}FAIL${C_RESET} http://127.0.0.1:${PORT}/health"
  fi
  pub_body="$(curl -fsS --max-time 5 "${PUBLIC_URL}/health" 2>/dev/null || true)"
  if echo "$pub_body" | grep -q '"status"'; then
    echo "  Public : ${C_GREEN}OK${C_RESET}   ${PUBLIC_URL}/health"
    echo "           ${C_DIM}${pub_body}${C_RESET}"
  else
    echo "  Public : ${C_RED}FAIL${C_RESET} ${PUBLIC_URL}/health"
  fi
  echo "  ${C_CYAN}──────────────────────────────────────────${C_RESET}"
}

_status() {
  echo
  echo "  ${C_CYAN}${C_BOLD}── Status ────────────────────────────────${C_RESET}"
  echo "  API unit    : $API_UNIT → $(_badge "$(_unit_state "$API_UNIT")")"
  echo "  Tunnel unit : $TUNNEL_UNIT → $(_badge "$(_unit_state "$TUNNEL_UNIT")")"
  echo "  Server dir  : ${C_DIM}$ROOT${C_RESET}"
  _health
  if _has_unit "$API_UNIT"; then
    echo
    systemctl --no-pager -l status "$API_UNIT" 2>/dev/null | head -n 14 || true
  else
    echo
    echo "  ${C_YELLOW}API systemd unit not installed yet.${C_RESET}"
    echo "  Choose ${C_BOLD}7)${C_RESET} Install / repair autostart"
  fi
}

_start() {
  if ! _has_unit "$API_UNIT"; then
    echo "  ${C_YELLOW}Units missing — choose menu 7 to install autostart first.${C_RESET}"
    return 1
  fi
  if [ ! -f "$ROOT/dist/main.js" ]; then
    echo "  Building API…"
    (cd "$ROOT" && npm run build) || return 1
  fi
  echo "  Starting API…"
  _sys start "$API_UNIT"
  if _has_unit "$TUNNEL_UNIT"; then
    echo "  Starting tunnel…"
    _sys start "$TUNNEL_UNIT"
  fi
  sleep 1
  _health
}

_stop() {
  echo "  Stopping tunnel…"
  _has_unit "$TUNNEL_UNIT" && _sys stop "$TUNNEL_UNIT"
  echo "  Stopping API…"
  _has_unit "$API_UNIT" && _sys stop "$API_UNIT"
  if ss -tlnp 2>/dev/null | grep -q ":${PORT} "; then
    echo "  ${C_YELLOW}Note: port ${PORT} still in use (maybe npm run dev in another terminal).${C_RESET}"
  else
    echo "  ${C_GREEN}API stopped.${C_RESET}"
  fi
}

_restart() {
  if ! _has_unit "$API_UNIT"; then
    echo "  ${C_YELLOW}Units missing — choose menu 7 to install autostart first.${C_RESET}"
    return 1
  fi
  echo "  Rebuilding API…"
  (cd "$ROOT" && npm run build) || return 1
  echo "  Restarting API…"
  _sys restart "$API_UNIT"
  if _has_unit "$TUNNEL_UNIT"; then
    echo "  Restarting tunnel…"
    _sys restart "$TUNNEL_UNIT"
  fi
  sleep 1
  _health
}

_logs() {
  echo "  ${C_DIM}Live logs — press Ctrl+C to return to the menu${C_RESET}"
  echo
  if _has_unit "$TUNNEL_UNIT"; then
    sudo journalctl -u "$API_UNIT" -u "$TUNNEL_UNIT" -f -n 40
  else
    sudo journalctl -u "$API_UNIT" -f -n 40
  fi
}

_draw_header() {
  clear 2>/dev/null || true
  local api_st tun_st
  api_st="$(_unit_state "$API_UNIT")"
  tun_st="$(_unit_state "$TUNNEL_UNIT")"
  cat <<EOF
${C_CYAN}${C_BOLD}
   ╔══════════════════════════════════════════════════════════╗
   ║                                                          ║
   ║              LANI CENTER — SERVER MANAGER                ║
   ║         Lani Center POS API + Cloudflare Tunnel          ║
   ║                                                          ║
   ╚══════════════════════════════════════════════════════════╝
${C_RESET}
  ${C_BOLD}API${C_RESET}      $(_badge "$api_st")   ${C_DIM}${API_UNIT}${C_RESET}
  ${C_BOLD}Tunnel${C_RESET}   $(_badge "$tun_st")   ${C_DIM}${TUNNEL_UNIT}${C_RESET}
  ${C_BOLD}Port${C_RESET}     ${C_WHITE}${PORT}${C_RESET}
  ${C_BOLD}Cloud${C_RESET}    ${C_BLUE}${PUBLIC_URL}${C_RESET}

  ${C_GREEN}${C_BOLD}1)${C_RESET}  Status + health
  ${C_GREEN}${C_BOLD}2)${C_RESET}  Start hosting     ${C_DIM}(API + tunnel)${C_RESET}
  ${C_YELLOW}${C_BOLD}3)${C_RESET}  Restart hosting   ${C_DIM}(rebuild + API + tunnel)${C_RESET}
  ${C_RED}${C_BOLD}4)${C_RESET}  Stop / shutdown
  ${C_MAGENTA}${C_BOLD}5)${C_RESET}  Live logs         ${C_DIM}(Ctrl+C back to menu)${C_RESET}
  ${C_CYAN}${C_BOLD}6)${C_RESET}  Health check only
  ${C_BOLD}7)${C_RESET}  Install / repair autostart ${C_DIM}(sudo)${C_RESET}
  ${C_DIM}0)${C_RESET}  Quit

EOF
}

_menu() {
  while true; do
    _draw_header
    read -r -p "  ${C_BOLD}Choose [0-7]:${C_RESET} " choice
    echo
    case "$choice" in
      1) _status; _pause ;;
      2) _start; _pause ;;
      3) _restart; _pause ;;
      4) _stop; _pause ;;
      5) _logs; _pause ;;
      6) _health; _pause ;;
      7)
        sudo "$DEPLOY/scripts/install-autostart.sh"
        _pause
        ;;
      0|q|Q)
        echo "  ${C_DIM}Closing Lani Center Server Manager.${C_RESET}"
        echo
        read -r -p "  Press Enter to close this window…" _
        exit 0
        ;;
      *)
        echo "  ${C_YELLOW}Invalid choice.${C_RESET}"
        sleep 1
        ;;
    esac
  done
}

cmd="${1:-}"
case "$cmd" in
  ""|menu|app) _menu ;;
  status) _status ;;
  start) _start ;;
  stop|shutdown) _stop ;;
  restart) _restart ;;
  logs) _logs ;;
  health) _health ;;
  install) sudo "$DEPLOY/scripts/install-autostart.sh" ;;
  *)
    echo "Usage: $0 [menu|status|start|stop|restart|logs|health|install]"
    echo "ROOT=$ROOT"
    exit 1
    ;;
esac
