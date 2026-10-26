#!/usr/bin/env bash
# Create a standard macOS user for Lani Center workers. Run as admin (prompts sudo).
set -euo pipefail
USERNAME="${1:-laniworker}"
FULLNAME="${2:-Lani Worker}"
REPO_SRC="${3:-$HOME/Projects/lanicenterproject}"

if [[ "$(id -u)" -ne 0 ]]; then
  echo "Re-running with sudo..."
  exec sudo "$0" "$@"
fi

if id "$USERNAME" >/dev/null 2>&1; then
  echo "User $USERNAME already exists."
else
  # Find next free UID >= 505
  UID_NEW=505
  while dscl . -read "/Users/$UID_NEW" >/dev/null 2>&1 || id "$UID_NEW" >/dev/null 2>&1; do
    # check by UniqueID
    if dscl . -list /Users UniqueID | awk '{print $2}' | grep -qx "$UID_NEW"; then
      UID_NEW=$((UID_NEW + 1))
    else
      break
    fi
  done
  while dscl . -list /Users UniqueID | awk '{print $2}' | grep -qx "$UID_NEW"; do
    UID_NEW=$((UID_NEW + 1))
  done

  echo "Creating $USERNAME (UID $UID_NEW) ..."
  dscl . -create "/Users/$USERNAME"
  dscl . -create "/Users/$USERNAME" UserShell /bin/zsh
  dscl . -create "/Users/$USERNAME" RealName "$FULLNAME"
  dscl . -create "/Users/$USERNAME" UniqueID "$UID_NEW"
  dscl . -create "/Users/$USERNAME" PrimaryGroupID 20
  dscl . -create "/Users/$USERNAME" NFSHomeDirectory "/Users/$USERNAME"
  # Random temp password — change at first login
  TEMP_PASS=$(openssl rand -base64 12)
  dscl . -passwd "/Users/$USERNAME" "$TEMP_PASS"
  createhomedir -c -u "$USERNAME" >/dev/null
  echo "Created. Temporary password: $TEMP_PASS"
  echo "Have the worker change it at first login."
fi

WORKER_HOME="/Users/$USERNAME"
PROJECTS="$WORKER_HOME/Projects"
mkdir -p "$PROJECTS"
if [[ -d "$REPO_SRC/.git" ]]; then
  if [[ ! -d "$PROJECTS/lanicenterproject/.git" ]]; then
    echo "Cloning via local copy (file://) ..."
    git clone "$REPO_SRC" "$PROJECTS/lanicenterproject"
  fi
  chown -R "$USERNAME:staff" "$PROJECTS"
else
  echo "Repo source missing at $REPO_SRC — clone manually as $USERNAME:"
  echo "  git clone https://github.com/lanicenter/lanicenterproject.git ~/Projects/lanicenterproject"
fi

echo
echo "Next (log in as $USERNAME):"
echo "  1. Install Cursor; sign in with the WORKER Cursor account (not owner)."
echo "  2. Open ~/Projects/lanicenterproject"
echo "  3. cp docs/worker-account/permissions.json ~/.cursor/permissions.json"
echo "  4. Install ~/.cursor/hooks from docs/worker-account/"
echo "  5. echo 'export LANI_WORKER=1' >> ~/.zshrc"
echo "  6. Assign area in docs/AREA_WORKERS.md"
echo "See docs/WORKER_ACCOUNT_LOCKDOWN.md"
