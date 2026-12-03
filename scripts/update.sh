#!/usr/bin/env bash

# Get System Updates, update NPM packages and dotfiles
# Source: https://github.com/sapegin/dotfiles/blob/master/setup/update.sh
#
# macOS: Homebrew (update, upgrade, missing Brewfile entries, cleanup).
# Ubuntu: apt. Both: dotfiles, agent settings, zgen and Zsh plugins.
# Runs with the macOS /bin/bash 3.2.

trap on_error SIGTERM

e='\033'
RESET="${e}[0m"
BOLD="${e}[1m"
CYAN="${e}[0;96m"
RED="${e}[0;91m"
YELLOW="${e}[0;93m"
GREEN="${e}[0;92m"

_exists() {
  command -v "$1" > /dev/null 2>&1
}

# Success reporter
info() {
  echo -e "${CYAN}${*}${RESET}"
}

# Error reporter
error() {
  echo -e "${RED}${*}${RESET}"
}

# Success reporter
success() {
  echo -e "${GREEN}${*}${RESET}"
}

# End section
finish() {
  success "Done!"
  echo
  sleep 1
}

# Set directory
export DOTFILES=${1:-"$HOME/.dotfiles"}
OS="$(uname -s)"

# Homebrew is not on PATH when this runs outside a login zsh.
if [ "$OS" = Darwin ] && ! _exists brew; then
  for _brew in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [ -x "$_brew" ]; then
      eval "$("$_brew" shellenv)"
      break
    fi
  done
  unset _brew
fi
# Homebrew Python 3.13 as `python3` for scripts/agent-config.py (as ~/.zshrc).
if [ "$OS" = Darwin ] && [ -n "$HOMEBREW_PREFIX" ] && [ -d "$HOMEBREW_PREFIX/opt/python@3.13/bin" ]; then
  case ":$PATH:" in
    *":$HOMEBREW_PREFIX/opt/python@3.13/bin:"*) ;;
    *) export PATH="$HOMEBREW_PREFIX/opt/python@3.13/bin:$PATH" ;;
  esac
fi

on_start() {
  info '           __        __   ____ _  __            '
  info '      ____/ /____   / /_ / __/(_)/ /___   _____ '
  info '     / __  // __ \ / __// /_ / // // _ \ / ___/ '
  info '  _ / /_/ // /_/ // /_ / __// // //  __/(__  )  '
  info ' (_)\__,_/ \____/ \__//_/  /_//_/ \___//____/   '
  info '                                                '
  info '              by @denysdovhan                   '
  info '                                                '
}

update_dotfiles() {
  info "Updating dotfiles..."

  cd "$DOTFILES" || exit
  git pull origin master
  ./install --except shell
  # Shell steps are skipped above; re-apply restrictions that may have changed.
  # On a conflict it stops without writing anything and explains the fix.
  ./scripts/agent-config.py || error "Agent settings were NOT applied: fix the problems above and run ./scripts/agent-config.py"
  cd - > /dev/null 2>&1 || exit

  finish
}

update_zgen() {
  info "Updating Zgen and Zsh plugins..."

  local zgen_source="${HOME}/.zgen/zgen.zsh"

  if [[ ! -f "$zgen_source" ]]; then
    "$DOTFILES/scripts/zgen.sh"
  fi

  zsh -c 'source "${HOME}/.zgen/zgen.zsh" && zgen selfupdate && zgen update'
}

update_brew() {
  if [ "$OS" != Darwin ] || ! _exists brew; then
    return
  fi

  info "Updating Homebrew and installed packages..."

  brew update
  brew upgrade
  # Entries added to the Brewfile since the last run; installed ones stay as they are.
  brew bundle install --no-upgrade --file="$DOTFILES/Brewfile" ||
    error "Some Brewfile entries failed; see above (apps installed outside Homebrew are left as they are)"
  brew cleanup

  finish
}

update_apt() {
  if [ "$OS" != Linux ] || ! _exists apt-get; then
    return
  fi

  info "Updating Ubuntu and installed packages..."

  sudo apt update
  sudo apt upgrade -y
  sudo apt autoremove -y
  sudo apt autoclean -y

  finish
}

on_finish() {
  success "Done!"
  success "Happy Coding!"
  echo
  echo -ne "$RED"'-_-_-_-_-_-_-_-_-_-_-_-_-_-_'
  echo -e  "$RESET""$BOLD"',------,'"$RESET"
  echo -ne "$YELLOW"'-_-_-_-_-_-_-_-_-_-_-_-_-_-_'
  echo -e  "$RESET""$BOLD"'|   /\_/\\'"$RESET"
  echo -ne "$GREEN"'-_-_-_-_-_-_-_-_-_-_-_-_-_-'
  echo -e  "$RESET""$BOLD"'~|__( ^ .^)'"$RESET"
  echo -ne "$CYAN"'-_-_-_-_-_-_-_-_-_-_-_-_-_-_'
  echo -e  "$RESET""$BOLD"'""  ""'"$RESET"
  echo
}

on_error() {
  error "Wow... Something serious happened!"
  error "Though, I don't know what really happened :("
  exit 1
}

main() {
  echo "Before we proceed, please type your sudo password:"
  sudo -v

  on_start "$*"
  update_dotfiles "$*"
  update_zgen "$*"
  update_brew "$*"
  update_apt "$*"
  on_finish "$*"
}

main "$*"
