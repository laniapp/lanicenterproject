#!/usr/bin/env bash
# Lani Center Server Manager — thin TUI wrapper around ops-ctl.sh
# Prefer the Lani Control desktop app (tools/lani_control).

set +e
set -u

_SRC="${BASH_SOURCE[0]:-$0}"
while [ -L "$_SRC" ]; do
  _DIR="$(cd -P "$(dirname "$_SRC")" && pwd)"
  _SRC="$(readlink "$_SRC")"
  [[ "$_SRC" != /* ]] && _SRC="$_DIR/$_SRC"
done
_SCRIPT_DIR="$(cd -P "$(dirname "$_SRC")" && pwd)"
OPS="$_SCRIPT_DIR/ops-ctl.sh"
# shellcheck source=./load-paths.sh
source "$_SCRIPT_DIR/load-paths.sh" >/dev/null 2>&1 || true

PORT="${PORT:-3010}"
PUBLIC_URL="${PUBLIC_API_URL:-https://api.lanicenter.com}"

if [ -t 1 ]; then
  C_RESET=$'\033[0m'
  C_BOLD=$'\033[1m'
  C_DIM=$'\033[2m'
  C_CYAN=$'\033[36m'
  C_GREEN=$'\033[32m'
  C_YELLOW=$'\033[33m'
  C_RED=$'\033[31m'
  C_MAGENTA=$'\033[35m'
  C_BLUE=$'\033[34m'
  C_WHITE=$'\033[97m'
else
  C_RESET= C_BOLD= C_DIM= C_CYAN= C_GREEN= C_YELLOW= C_RED= C_MAGENTA= C_BLUE= C_WHITE=
fi

_pause() {
  echo
  read -r -p "  ${C_DIM}Press Enter to return to the menu…${C_RESET} " _
}

_run() {
  bash "$OPS" "$@"
}

_draw_header() {
  clear 2>/dev/null || true
  cat <<EOF
${C_CYAN}${C_BOLD}
   ╔══════════════════════════════════════════════════════════╗
   ║           LANI CENTER  ·  SERVER MANAGER                 ║
   ║   (legacy TUI — use Lani Control desktop app)            ║
   ╚══════════════════════════════════════════════════════════╝
${C_RESET}
  ${C_BOLD}Port${C_RESET}     ${C_WHITE}${PORT}${C_RESET}
  ${C_BOLD}Cloud${C_RESET}    ${C_BLUE}${PUBLIC_URL}${C_RESET}
  ${C_DIM}ops: $OPS${C_RESET}

  ${C_GREEN}${C_BOLD}1)${C_RESET}  Status + health
  ${C_GREEN}${C_BOLD}2)${C_RESET}  Start hosting
  ${C_YELLOW}${C_BOLD}3)${C_RESET}  Restart hosting
  ${C_RED}${C_BOLD}4)${C_RESET}  Stop API
  ${C_MAGENTA}${C_BOLD}5)${C_RESET}  Show recent logs
  ${C_CYAN}${C_BOLD}6)${C_RESET}  Health check only
  ${C_BOLD}7)${C_RESET}  Install / repair autostart
  ${C_RED}${C_BOLD}8)${C_RESET}  Stop Cloudflare tunnel
  ${C_DIM}0)${C_RESET}  Quit

EOF
}

_menu() {
  while true; do
    _draw_header
    read -r -p "  ${C_BOLD}Choose [0-8]:${C_RESET} " choice
    echo
    case "$choice" in
      1) _run status; _pause ;;
      2) _run start; _pause ;;
      3) _run restart; _pause ;;
      4) _run stop-api; _pause ;;
      5) _run logs; _pause ;;
      6) _run health; _pause ;;
      7) _run autostart; _pause ;;
      8) _run stop-tunnel; _pause ;;
      0|q|Q)
        echo "  ${C_DIM}Closing.${C_RESET}"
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
  status|health|start|restart|logs) _run "$cmd" ;;
  stop|shutdown|stop-api) _run stop-api ;;
  stop-tunnel) _run stop-tunnel ;;
  install|autostart) _run autostart ;;
  status-json) _run status-json ;;
  *)
    echo "Usage: $0 [menu|status|start|stop|restart|logs|health|install|stop-tunnel]"
    echo "Prefer: tools/lani_control (Lani Control desktop app)"
    exit 1
    ;;
esac
