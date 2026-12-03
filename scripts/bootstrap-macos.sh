#!/usr/bin/env bash

# First step on a new Mac: Command Line Tools (for git), a clone of this repo
# in ~/.dotfiles, then scripts/setup-macos.sh with the same arguments.
#
# Meant to be downloaded and run on its own (a new Mac has no git yet):
#   curl -fsSL https://raw.githubusercontent.com/YehorCherevko/dotfiles/master/scripts/bootstrap-macos.sh -o /tmp/dotfiles-bootstrap.sh
#   bash /tmp/dotfiles-bootstrap.sh [setup-macos.sh options]
#
# Safe to re-run: an existing ~/.dotfiles checkout is used as it is (never
# pulled, reset or replaced); anything else at that path stops the script.
# scripts/setup-macos.sh sources this file for its `clt` stage.
#
# Written for the macOS /bin/bash (3.2).

DOTFILES_REPO="${DOTFILES_REPO:-https://github.com/YehorCherevko/dotfiles.git}"
CLT_DIR=/Library/Developer/CommandLineTools

# Helpers; scripts/setup-macos.sh replaces them with its own when it sources
# this file.
esc=$'\033'
info() { printf '%s\n' "${esc}[0;96m==> $*${esc}[0m"; }
ok() { printf '%s\n' "${esc}[0;92m  ✓ $*${esc}[0m"; }
warn() { printf '%s\n' "${esc}[0;93m  ! $*${esc}[0m" >&2; }
die() {
  printf '%s\n' "${esc}[0;91mERROR: $*${esc}[0m" >&2
  exit 1
}
need_sudo() { sudo -v; }

clt_installed() {
  [ -x "$CLT_DIR/usr/bin/git" ] && [ -x "$CLT_DIR/usr/bin/clang" ]
}

clt_version() {
  pkgutil --pkg-info=com.apple.pkg.CLTools_Executables 2>/dev/null | awk '/^version:/ {print $2}'
}

# Same approach as the Homebrew installer: make softwareupdate list the
# Command Line Tools, install the newest label, fall back to the GUI dialog.
install_clt() {
  local placeholder=/tmp/.com.apple.dt.CommandLineTools.installondemand.in-progress label
  info "Installing the Xcode Command Line Tools (needs an administrator password)"
  need_sudo
  touch "$placeholder"
  label="$(softwareupdate -l 2>/dev/null |
    grep -B 1 -E 'Command Line Tools' |
    awk -F'*' '/^ *\*/ {print $2}' |
    sed -e 's/^ *Label: //' -e 's/^ *//' |
    sort -V |
    tail -n 1 || true)"
  if [ -n "$label" ]; then
    sudo softwareupdate -i "$label" || warn "softwareupdate could not install '$label'"
  fi
  rm -f "$placeholder"

  if ! clt_installed; then
    warn "Falling back to the installer dialog: click Install and wait until it finishes."
    xcode-select --install >/dev/null 2>&1 || true
    printf 'Press Enter when the Command Line Tools installation has finished... '
    read -r _ </dev/tty || true
  fi
  clt_installed || die "Command Line Tools are still missing; install them (xcode-select --install) and re-run"
  ok "Command Line Tools $(clt_version)"
}

ensure_clt() {
  if clt_installed; then
    ok "Command Line Tools $(clt_version) ($CLT_DIR)"
  else
    install_clt
  fi
}

bootstrap_main() {
  local dest="$HOME/.dotfiles"
  set -eo pipefail
  [ "$(uname -s)" = Darwin ] || die "This script is for macOS. On Ubuntu use scripts/setup-ubuntu.sh."
  [ "$EUID" -ne 0 ] || die "Run it as your normal user, not root; sudo is used where needed."

  ensure_clt

  if [ -e "$dest" ] || [ -L "$dest" ]; then
    if [ -x "$dest/scripts/setup-macos.sh" ] && git -C "$dest" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
      ok "Using the existing checkout in $dest (not updated; run 'update' for that)"
    else
      die "$dest exists but is not a checkout of these dotfiles. Move it away and re-run."
    fi
  else
    info "Cloning $DOTFILES_REPO into $dest"
    git clone --recurse-submodules "$DOTFILES_REPO" "$dest"
  fi

  exec /bin/bash "$dest/scripts/setup-macos.sh" "$@"
}

# Run only when executed (also as `curl ... | bash`), not when sourced by
# scripts/setup-macos.sh.
if [ "${BASH_SOURCE[0]:-}" = "$0" ] || [ -z "${BASH_SOURCE[0]:-}" ]; then
  bootstrap_main "$@"
fi
