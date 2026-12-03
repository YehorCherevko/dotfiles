#
# macOS-only environment. Does nothing on other systems.
#
# Homebrew itself is set up early in ~/.zshrc (`brew shellenv`), before the
# plugins load.

[[ "$OSTYPE" == darwin* ]] || return 0

# PostgreSQL client tools (psql, pg_dump) from the keg-only libpq formula
if [[ -n "$HOMEBREW_PREFIX" ]]; then
  _extend_path "$HOMEBREW_PREFIX/opt/libpq/bin"
fi

# Docker Desktop CLI tools when installed per user (Settings > Advanced > User)
_extend_path "$HOME/.docker/bin"
