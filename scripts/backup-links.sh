#!/usr/bin/env bash

# Back up everything that would block the links in install.conf.yaml.
#
# Pass 1 checks every `~/target: source` entry of the `- link:` block: the
# source exists in this repo, both paths are plain relative paths, no target
# is listed twice, and no parent directory of a target inside ~ is a symlink
# or a file. All problems are reported together and nothing is moved.
#
# Pass 2 runs only when pass 1 found no problem. A target that is a regular
# file, a directory or a symlink pointing somewhere else is moved to
# ~/.dotfiles-backup/<timestamp>/<path relative to ~>. Nothing is deleted.
# Targets that already link to this repo are left alone, so re-runs are no-ops.
#
# Usage: ./scripts/backup-links.sh [--dry-run]
#
# Runs on macOS (/bin/bash 3.2, BSD awk/readlink) and Linux.

set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
CONFIG="$DOTFILES_DIR/install.conf.yaml"
BACKUP_ROOT="${DOTFILES_BACKUP_DIR:-$HOME/.dotfiles-backup}"
BACKUP_DIR="$BACKUP_ROOT/$(date +%Y%m%d-%H%M%S)-$$"
DRY_RUN=0
ERRORS=()
TARGETS=()
SOURCES=()

if [ "${1:-}" = "--dry-run" ]; then
  DRY_RUN=1
fi

# Print "target<TAB>source" for each entry of the `- link:` block.
link_entries() {
  awk '
    /^- link:/ { in_link = 1; next }
    /^- / { in_link = 0 }
    in_link && /^[[:space:]]+~\/[^:]+:[[:space:]]+[^[:space:]#]+/ {
      line = $0
      sub(/^[[:space:]]+/, "", line)
      sub(/[[:space:]]*(#.*)?$/, "", line)
      split(line, parts, /:[[:space:]]+/)
      print parts[1] "\t" parts[2]
    }
  ' "$CONFIG"
}

# True when $1 is a non-empty relative path without "." or ".." parts.
plain_relative() {
  case "/$1/" in
    // | /\/* | *//* | */./* | */../*) return 1 ;;
  esac
}

# Pass 1 for one entry; problems go to ERRORS.
check_entry() {
  local target="$1" source="$2" rel parent seen
  rel="${target#\~/}"
  if [ "$rel" = "$target" ] || ! plain_relative "$rel"; then
    ERRORS+=("$target: target must look like ~/path, without '.' or '..' parts")
    return
  fi
  if ! plain_relative "$source"; then
    ERRORS+=("$target: source '$source' must be a relative path inside the repo")
    return
  fi
  if [ -L "$DOTFILES_DIR/$source" ] || [ ! -f "$DOTFILES_DIR/$source" ]; then
    ERRORS+=("$target: source '$source' is missing or not a regular file")
  fi
  # ${a[@]+...}: bash 3.2 (macOS) treats an empty array as unset under `set -u`.
  for seen in ${TARGETS[@]+"${TARGETS[@]}"}; do
    if [ "$seen" = "$target" ]; then
      ERRORS+=("$target: listed twice")
    fi
  done
  # A symlinked parent (e.g. ~/.config -> <dotfiles>/home/.config from the old
  # `glob: home/.*` config) would make the link land somewhere else.
  parent="$(dirname "$HOME/$rel")"
  while [ "$parent" != "${HOME%/}" ] && [ "$parent" != "/" ]; do
    if [ -L "$parent" ]; then
      ERRORS+=("$target: parent $parent is a symlink to $(readlink "$parent"); replace it with a real directory by hand (keep its contents)")
    elif [ -e "$parent" ] && [ ! -d "$parent" ]; then
      ERRORS+=("$target: parent $parent is not a directory")
    fi
    parent="$(dirname "$parent")"
  done
}

check_backup_root() {
  local dir="$BACKUP_ROOT"
  while [ "$dir" != "${HOME%/}" ] && [ "$dir" != "/" ]; do
    if [ -L "$dir" ]; then
      ERRORS+=("backup location $dir is a symlink; replace it with a real directory")
    fi
    dir="$(dirname "$dir")"
  done
  if [ -e "$BACKUP_ROOT" ] && [ ! -d "$BACKUP_ROOT" ]; then
    ERRORS+=("backup location $BACKUP_ROOT is not a directory")
  fi
}

# Pass 2 for one entry: move it aside when it is in the way.
backup_target() {
  local target="$1" source="$2" dest backup
  dest="$HOME/${target#\~/}"

  if [ -L "$dest" ]; then
    if [ "$(readlink -f "$dest" 2>/dev/null || true)" = "$(readlink -f "$DOTFILES_DIR/$source")" ]; then
      return 0
    fi
  elif [ ! -e "$dest" ]; then
    return 0
  fi

  backup="$BACKUP_DIR/${dest#"$HOME"/}"
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "Would move $dest -> $backup"
    return 0
  fi
  mkdir -p "$(dirname "$backup")"
  chmod 700 "$BACKUP_ROOT"
  mv "$dest" "$backup"
  echo "Moved $dest -> $backup"
}

main() {
  local target source i
  while IFS=$'\t' read -r target source; do
    check_entry "$target" "$source"
    TARGETS+=("$target")
    SOURCES+=("$source")
  done < <(link_entries)

  if [ ${#TARGETS[@]} -eq 0 ]; then
    ERRORS+=("no link entries found in $CONFIG")
  fi
  check_backup_root

  if [ ${#ERRORS[@]} -gt 0 ]; then
    echo "ERROR: install.conf.yaml links cannot be set up safely:" >&2
    printf '  - %s\n' "${ERRORS[@]}" >&2
    echo "Nothing was moved." >&2
    exit 1
  fi

  for i in "${!TARGETS[@]}"; do
    backup_target "${TARGETS[$i]}" "${SOURCES[$i]}"
  done
}

main
