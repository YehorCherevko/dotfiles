#!/usr/bin/env bash

# VS Code: install the extensions listed in vscode/extensions.txt and copy
# vscode/settings.json when there is no user settings file yet. macOS and Linux.
#
# An existing settings.json is never replaced or merged (VS Code allows
# comments in it, and Settings Sync may own it): a difference is reported.
# Copied, not linked: VS Code writes to settings.json, and a link would make
# it write into this repo.
#
# Usage: ./scripts/vscode-setup.sh [--check]
#   --check  report only; exit 1 when something would change
#
# Written for the macOS /bin/bash (3.2).

set -eo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
EXTENSIONS_FILE="$DOTFILES_DIR/vscode/extensions.txt"
SETTINGS_SOURCE="$DOTFILES_DIR/vscode/settings.json"
CHECK=0
PENDING=0
FAILED=0

[ "${1:-}" = --check ] && CHECK=1

ok() { printf '  ✓ %s\n' "$*"; }
warn() { printf '  ! %s\n' "$*" >&2; }

find_code() {
  local candidate
  for candidate in "$(command -v code || true)" \
    "/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code" \
    "$HOME/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code" \
    /usr/bin/code /snap/bin/code; do
    if [ -n "$candidate" ] && [ -x "$candidate" ]; then
      printf '%s' "$candidate"
      return 0
    fi
  done
  return 1
}

user_dir() {
  case "$(uname -s)" in
    Darwin) printf '%s' "$HOME/Library/Application Support/Code/User" ;;
    *) printf '%s' "${XDG_CONFIG_HOME:-$HOME/.config}/Code/User" ;;
  esac
}

install_extensions() {
  local code="$1" installed ext
  installed="$("$code" --list-extensions 2>/dev/null | tr '[:upper:]' '[:lower:]' || true)"
  while IFS= read -r ext; do
    ext="${ext%%#*}"
    ext="$(printf '%s' "$ext" | tr -d '[:space:]')"
    [ -n "$ext" ] || continue
    if grep -qx "$(printf '%s' "$ext" | tr '[:upper:]' '[:lower:]')" <<<"$installed"; then
      ok "$ext"
    elif [ "$CHECK" -eq 1 ]; then
      warn "$ext: not installed"
      PENDING=1
    elif "$code" --install-extension "$ext" >/dev/null; then
      ok "$ext (installed)"
    else
      warn "$ext: installation failed"
      FAILED=1
    fi
  done <"$EXTENSIONS_FILE"
}

copy_settings() {
  local dir target
  dir="$(user_dir)"
  target="$dir/settings.json"
  if [ -L "$target" ]; then
    warn "$target is a symbolic link; left untouched"
  elif [ ! -e "$target" ]; then
    if [ "$CHECK" -eq 1 ]; then
      warn "$target missing; would copy vscode/settings.json"
      PENDING=1
    else
      mkdir -p "$dir"
      cp "$SETTINGS_SOURCE" "$target"
      chmod 644 "$target"
      ok "Copied vscode/settings.json to $target"
    fi
  elif cmp -s "$SETTINGS_SOURCE" "$target"; then
    ok "$target matches vscode/settings.json"
  else
    warn "$target exists with other content; kept as it is. Compare: diff '$target' '$SETTINGS_SOURCE'"
  fi
}

main() {
  local code
  if ! code="$(find_code)"; then
    warn "VS Code CLI 'code' not found. Install VS Code (macOS: Brewfile cask \"visual-studio-code\"), then re-run."
    exit 2
  fi
  echo "VS Code $("$code" --version 2>/dev/null | head -n 1) ($code)"
  echo "Extensions (vscode/extensions.txt)"
  install_extensions "$code"
  echo "User settings"
  copy_settings
  [ "$FAILED" -eq 0 ] || exit 2
  [ "$CHECK" -eq 1 ] && [ "$PENDING" -eq 1 ] && exit 1
  exit 0
}

main "$@"
