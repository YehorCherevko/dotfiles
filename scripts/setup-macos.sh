#!/usr/bin/env bash

# macOS (Apple Silicon) workstation setup for these dotfiles.
#
# Every step checks the current state first, so re-running is safe: installed
# components are skipped, existing settings are kept (a conflict is reported,
# never overwritten) and nothing is appended twice.
#
# Usage:
#   ./scripts/setup-macos.sh                     # base stages
#   ./scripts/setup-macos.sh --mobile            # base stages + xcode, ios
#   ./scripts/setup-macos.sh --xcode --ios       # base stages + the named opt-in stages
#   ./scripts/setup-macos.sh --only xcode,ios    # only the listed stage(s)
#   ./scripts/setup-macos.sh --skip vscode,docker
#   ./scripts/setup-macos.sh --report            # print what is installed; change nothing
#
# Base stages, in order:
#   clt       Xcode Command Line Tools
#   homebrew  Homebrew in /opt/homebrew
#   packages  Brewfile: Git, Python, build deps, CLI tools, Claude Code, Codex,
#             VS Code, Docker Desktop, apps (missing entries only, no upgrades)
#   dotfiles  ./install: back up conflicts, link configs, zgen, tpm, ~/Projects,
#             Claude Code and Codex settings
#   shell     zsh as login shell (the macOS default)
#   node      nvm, Node.js versions, nvm default, global npm packages, Yarn check
#   ruby      rbenv, Ruby, CocoaPods
#   agents    Claude Code and Codex: settings, restrictions, MCP servers
#   vscode    VS Code extensions and user settings
#   docker    checks Docker Desktop, CLI, Compose, Buildx; starts nothing
# Opt-in stages (--xcode, --ios, --mobile = both, --android, or --only):
#   xcode     Xcode $XCODE_VERSION with xcodes (Apple ID), license, first launch
#   ios       iOS simulator runtimes $IOS_RUNTIMES, simulator $IOS_SIMULATOR_DEVICE
#             (iOS $IOS_SIMULATOR_OS; created, not started), CocoaPods check
#   android   checks only Android Studio (never installs it), then JDK on request,
#             SDK platform-tools and requested SDK packages
#
# Versions found on the old Mac (2026-12-03); override via env, e.g.
# NODE_VERSIONS="24.22.2" ./scripts/setup-macos.sh --only node
NVM_VERSION="${NVM_VERSION:-v0.40.2}"
NODE_VERSIONS="${NODE_VERSIONS:-22.22.2 24.11.1 24.22.2}"
NODE_DEFAULT="${NODE_DEFAULT:-22}"
NPM_GLOBAL_PACKAGES="${NPM_GLOBAL_PACKAGES-@nestjs/cli@11.0.21}" # into NODE_DEFAULT; "" for none
YARN_VERSION="${YARN_VERSION:-1.22.22}"                          # Homebrew yarn, checked only
RUBY_INSTALL_VERSION="${RUBY_INSTALL_VERSION:-3.1.2}"
COCOAPODS_VERSION="${COCOAPODS_VERSION:-1.17.0}"
XCODE_VERSION="${XCODE_VERSION:-27.2}" # build 27B52 on the old Mac
IOS_RUNTIMES="${IOS_RUNTIMES:-26.5}"   # space-separated; iOS 26.5 (23F77) on the old Mac
IOS_SIMULATOR_DEVICE="${IOS_SIMULATOR_DEVICE:-iPhone 17 Pro}" # created if missing, never booted
IOS_SIMULATOR_OS="${IOS_SIMULATOR_OS:-26.5}"
CODEX_MIN_VERSION=0.167.0              # the NovaPay permission profile was tested with it
# Other inputs (nothing is guessed when they are empty):
#   XCODE_XIP             a downloaded Xcode .xip to install instead of signing in with xcodes
#   ANDROID_JDK_CASK      JDK cask to install, e.g. zulu@17 (default: Android Studio's JBR)
#   ANDROID_SDK_PACKAGES  extra sdkmanager packages, e.g. "platforms;android-36 build-tools;36.0.0"
#
# Written for the macOS /bin/bash (3.2): no associative arrays, no mapfile.

set -eo pipefail

export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
export COREPACK_ENABLE_DOWNLOAD_PROMPT=0 # never block on a Corepack download prompt
export HOMEBREW_NO_ENV_HINTS=1
USER="${USER:-$(id -un)}"
DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
BREWFILE="$DOTFILES_DIR/Brewfile"

BASE_STAGES=(clt homebrew packages dotfiles shell node ruby agents vscode docker)
MOBILE_STAGES=(xcode ios) # --mobile
ALL_STAGES=("${BASE_STAGES[@]}" "${MOBILE_STAGES[@]}" android)
# A failure in these is reported and the run continues; any other stage stops it.
SOFT_STAGES=(ruby vscode docker xcode ios android)

# Stages run in subshells (so `set -e` works inside them); notes and the sudo
# state are shared through files.
STATE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-setup.XXXXXX")"
NOTES_FILE="$STATE_DIR/notes"
SUDO_MARK="$STATE_DIR/sudo"
: >"$NOTES_FILE"
CURRENT_STAGE=arguments

# shellcheck source=scripts/bootstrap-macos.sh
. "$DOTFILES_DIR/scripts/bootstrap-macos.sh" # clt_installed, clt_version, ensure_clt

# ------------------------------------------------------------------------------
# Helpers (replace the ones from bootstrap-macos.sh)
# ------------------------------------------------------------------------------

esc=$'\033'
info() { printf '%s\n' "${esc}[0;96m==> $*${esc}[0m"; }
ok() { printf '%s\n' "${esc}[0;92m  ✓ $*${esc}[0m"; }
warn() {
  printf '%s\n' "${esc}[0;93m  ! $*${esc}[0m" >&2
  printf '%s\n' "$*" >>"$NOTES_FILE"
}
note() { printf '%s\n' "$*" >>"$NOTES_FILE"; }
die() {
  printf '%s\n' "${esc}[0;91mERROR: $*${esc}[0m" >&2
  exit 1
}
has() { command -v "$1" >/dev/null 2>&1; }

on_exit() {
  local status="$1"
  rm -rf "$STATE_DIR"
  [ "$status" -eq 0 ] && return 0
  printf '%s\n' "${esc}[0;91mStage '$CURRENT_STAGE' failed (exit $status).${esc}[0m" >&2
  printf 'Fix the cause and re-run; finished steps are skipped next time.\n' >&2
}
trap 'on_exit $?' EXIT

need_sudo() {
  [ -f "$SUDO_MARK" ] && sudo -n true 2>/dev/null && return 0
  info "An administrator password is needed for the next step"
  sudo -v
  # Keep the sudo timestamp fresh while this script runs.
  (while kill -0 "$$" 2>/dev/null; do
    sudo -n true 2>/dev/null
    sleep 50
  done) >/dev/null 2>&1 &
  touch "$SUDO_MARK"
}

# Download an installer to a temp file first, so a dropped connection never
# runs half a script. Prints the file name.
fetch_installer() {
  local out
  out="$(mktemp "$STATE_DIR/installer.XXXXXX")"
  if ! curl -fsSL --retry 3 "$1" -o "$out"; then
    rm -f "$out"
    return 1
  fi
  printf '%s' "$out"
}

# First line of a command's output; nothing when the command is missing.
first_line() {
  has "$1" || return 0
  { "$@" 2>&1 || true; } | head -n 1
}

# True when version $1 >= $2 (numeric x.y.z).
version_ge() {
  [ "$(printf '%s\n%s\n' "$1" "$2" | sort -t. -k1,1n -k2,2n -k3,3n | head -n 1)" = "$2" ]
}

contains() {
  local item="$1" candidate
  shift
  for candidate in "$@"; do
    [ "$candidate" = "$item" ] && return 0
  done
  return 1
}

# Homebrew on PATH, plus Homebrew Python 3.13 as `python3` (as ~/.zshrc does).
load_brew_env() {
  local brew_bin python_bin
  for brew_bin in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [ -x "$brew_bin" ]; then
      eval "$("$brew_bin" shellenv)"
      python_bin="$HOMEBREW_PREFIX/opt/python@3.13/bin"
      case ":$PATH:" in
        *":$python_bin:"*) ;;
        *) [ -d "$python_bin" ] && export PATH="$python_bin:$PATH" ;;
      esac
      return 0
    fi
  done
  return 1
}

require_brew() {
  load_brew_env || die "Homebrew is missing; run the 'homebrew' stage first"
}

python_ok() {
  "$1" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' 2>/dev/null
}

# agent-config.py needs Python 3.11+ (tomllib) as `python3`. load_brew_env
# puts $HOMEBREW_PREFIX/opt/python@3.13/bin first; ~/.zshrc does the same for
# new terminals, and agent-config.py finds it on its own when started otherwise.
ensure_python() {
  load_brew_env || true
  python_ok python3 && return 0
  die "Python 3.11+ is required as python3: brew install python@3.13 (packages stage), then re-run"
}

# Version of an app bundle, or nothing.
app_version() {
  /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$1/Contents/Info.plist" 2>/dev/null || true
}

# ------------------------------------------------------------------------------
# Preflight
# ------------------------------------------------------------------------------

preflight() {
  local std resolved
  [ "$(uname -s)" = Darwin ] || die "This script is for macOS. On Ubuntu use scripts/setup-ubuntu.sh."
  [ "$EUID" -ne 0 ] || die "Run it as your normal user, not root; sudo is used where needed."
  if [ "$(uname -m)" != arm64 ]; then
    if [ "$(sysctl -in sysctl.proc_translated 2>/dev/null)" = 1 ]; then
      die "This shell runs under Rosetta (x86_64). Start a native terminal and re-run."
    fi
    warn "Written for Apple Silicon; found $(uname -m). Homebrew then lives in /usr/local."
  fi
  ok "macOS $(sw_vers -productVersion) ($(uname -m)), user $USER"

  # ~/.zshrc expects the repo at ~/.dotfiles (default $DOTFILES).
  std="$HOME/.dotfiles"
  if [ -e "$std" ] || [ -L "$std" ]; then
    resolved="$(cd "$std" 2>/dev/null && pwd -P)" || die "$std exists but is not a directory"
    [ "$resolved" = "$DOTFILES_DIR" ] ||
      die "$std is $resolved, but this script is in $DOTFILES_DIR. Keep one checkout."
  else
    ln -s "$DOTFILES_DIR" "$std"
    ok "Linked $std -> $DOTFILES_DIR"
  fi
  export DOTFILES="$std"

  # Installers append a PATH block to ~/.zshrc when ~/.local/bin is missing
  # from PATH. ~/.zshrc links into this repo, so make sure they never need to.
  mkdir -p "$HOME/.local/bin"
  case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) export PATH="$HOME/.local/bin:$PATH" ;;
  esac
  load_brew_env || true
}

# ------------------------------------------------------------------------------
# Stage: clt
# ------------------------------------------------------------------------------

stage_clt() {
  ensure_clt
}

# ------------------------------------------------------------------------------
# Stage: homebrew
# ------------------------------------------------------------------------------

stage_homebrew() {
  local installer
  if load_brew_env; then
    ok "$(first_line brew --version) in $(brew --prefix)"
  else
    clt_installed || die "Command Line Tools are missing (clt stage)"
    need_sudo
    info "Installing Homebrew (official installer, non-interactive)"
    installer="$(fetch_installer https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" ||
      die "Could not download the Homebrew installer"
    NONINTERACTIVE=1 /bin/bash "$installer"
    rm -f "$installer"
    load_brew_env || die "brew not found after installing Homebrew"
    ok "$(first_line brew --version) in $(brew --prefix)"
  fi
  if [ "$(uname -m)" = arm64 ] && [ "$(brew --prefix)" != /opt/homebrew ]; then
    warn "Homebrew prefix is $(brew --prefix), not /opt/homebrew (the Apple Silicon default)"
  fi
  # No ~/.zprofile edit: ~/.zshrc (from this repo) loads `brew shellenv`.
}

# ------------------------------------------------------------------------------
# Stage: packages
# ------------------------------------------------------------------------------

stage_packages() {
  local tool missing=()
  require_brew
  [ -f "$BREWFILE" ] || die "$BREWFILE not found"
  if brew bundle check --no-upgrade --file="$BREWFILE" >/dev/null 2>&1; then
    ok "Everything in Brewfile is installed"
  else
    # Some casks run installers that ask for an administrator password.
    need_sudo
    info "Installing missing Brewfile entries (installed ones are not upgraded)"
    if ! brew bundle install --no-upgrade --file="$BREWFILE"; then
      warn "Some Brewfile entries failed (listed above). An app that already exists outside Homebrew is left as it is; install the rest with: brew bundle install --no-upgrade --file=$BREWFILE"
    fi
  fi

  hash -r
  for tool in git git-lfs gh tmux delta eza bat fzf zoxide rbenv xcodes yarn; do
    has "$tool" || missing+=("$tool")
  done
  [ ${#missing[@]} -eq 0 ] || die "Missing after brew bundle: ${missing[*]}"
  ensure_python
  ok "$(first_line git --version), $(first_line git-lfs --version | cut -d' ' -f1), $(first_line python3 --version)"
}

# ------------------------------------------------------------------------------
# Stage: dotfiles
# ------------------------------------------------------------------------------

stage_dotfiles() {
  require_brew
  ensure_python
  info "Running ./install (conflicting files are moved to ~/.dotfiles-backup)"
  (cd "$DOTFILES_DIR" && ./install)
  if [ ! -f "$HOME/.gitlocal" ]; then
    note "Set your Git identity: git config -f ~/.gitlocal user.name 'Name'; git config -f ~/.gitlocal user.email 'you@example.com' (work identity for ~/Projects/Job: ~/.gitlocal-job)"
  fi
}

# ------------------------------------------------------------------------------
# Stage: shell
# ------------------------------------------------------------------------------

stage_shell() {
  local current
  current="$(dscl . -read "/Users/$USER" UserShell 2>/dev/null | awk '{print $2}')"
  if [ "$(basename "${current:-none}")" = zsh ]; then
    ok "Login shell is already zsh ($current)"
    return 0
  fi
  grep -qx /bin/zsh /etc/shells || die "/bin/zsh is not listed in /etc/shells"
  info "Changing the login shell to /bin/zsh (asks for your password)"
  chsh -s /bin/zsh
  ok "Login shell changed to /bin/zsh"
  note "Open a new terminal window to start using zsh."
}

# ------------------------------------------------------------------------------
# Stage: node
# ------------------------------------------------------------------------------

# nvm breaks under errexit/pipefail: call it only through this wrapper.
run_nvm() {
  local status
  set +e +o pipefail
  nvm "$@"
  status=$?
  set -e -o pipefail
  return $status
}

load_nvm() {
  [ -s "$NVM_DIR/nvm.sh" ] || return 1
  set +e +o pipefail
  # shellcheck source=/dev/null
  . "$NVM_DIR/nvm.sh" --no-use
  set -e -o pipefail
  has nvm
}

# npm package spec -> package name: "@scope/pkg@1.2" -> "@scope/pkg", "pkg@1" -> "pkg"
npm_name() {
  local rest="${1#@}"
  case "$rest" in
    *@*) printf '%s' "${1%@*}" ;;
    *) printf '%s' "$1" ;;
  esac
}

stage_node() {
  local version resolved had_default=0 default_version active pkg name root yarn_version
  if [ -s "$NVM_DIR/nvm.sh" ]; then
    ok "nvm already installed ($NVM_DIR)"
  else
    [ ! -e "$NVM_DIR" ] || die "$NVM_DIR exists without nvm.sh; move it away and re-run"
    info "Installing nvm $NVM_VERSION (git checkout; no shell profile is edited)"
    git clone --quiet --depth 1 --branch "$NVM_VERSION" https://github.com/nvm-sh/nvm.git "$NVM_DIR"
  fi
  load_nvm || die "nvm did not load from $NVM_DIR/nvm.sh"
  [ -s "$NVM_DIR/alias/default" ] && had_default=1

  for version in $NODE_VERSIONS $NODE_DEFAULT; do
    resolved="$(run_nvm version "$version" 2>/dev/null || true)"
    if [[ "$resolved" == v* ]]; then
      ok "Node.js $resolved installed"
      continue
    fi
    info "Installing Node.js $version"
    run_nvm install "$version" || die "nvm install $version failed"
    resolved="$(run_nvm version "$version" 2>/dev/null || true)"
    [[ "$resolved" == v* ]] || die "nvm cannot resolve $version after installing it"
    ok "Node.js $resolved installed"
  done

  # The default alias is set only when there was none before this run (nvm
  # install creates one on its own); an existing one stays.
  resolved="$(run_nvm version "$NODE_DEFAULT")"
  if [ "$had_default" -eq 0 ]; then
    run_nvm alias default "$NODE_DEFAULT" >/dev/null || die "nvm alias default $NODE_DEFAULT failed"
    ok "nvm default set to $NODE_DEFAULT ($resolved)"
  else
    default_version="$(run_nvm version default 2>/dev/null || true)"
    if [ "$default_version" = "$resolved" ]; then
      ok "nvm default: $default_version"
    else
      warn "nvm default is '$(cat "$NVM_DIR/alias/default")' (${default_version:-unresolved}), not NODE_DEFAULT=$NODE_DEFAULT ($resolved). Left unchanged. To switch: nvm alias default $NODE_DEFAULT"
    fi
  fi

  run_nvm use "$NODE_DEFAULT" >/dev/null || die "nvm use $NODE_DEFAULT failed"
  active="$(node --version 2>/dev/null || true)"
  [ "$active" = "$resolved" ] || die "Active Node.js is '${active:-none}', expected $resolved"

  # Global npm packages found on the old Mac, for the default Node.js only.
  root="$(npm root -g)"
  for pkg in $NPM_GLOBAL_PACKAGES; do
    name="$(npm_name "$pkg")"
    if [ -d "$root/$name" ]; then
      ok "npm -g $name ($active)"
    else
      info "Installing $pkg for Node.js $active"
      npm install -g "$pkg" || warn "npm install -g $pkg failed"
    fi
  done

  # Yarn classic comes from Homebrew (as on the old Mac) and runs with the
  # active Node.js. Asked from $HOME so no packageManager field interferes.
  if ! has yarn; then
    warn "yarn is missing; the packages stage installs it (brew \"yarn\")"
  else
    yarn_version="$(cd "$HOME" && yarn --version 2>/dev/null || true)"
    if [ "$yarn_version" = "$YARN_VERSION" ]; then
      ok "Yarn $yarn_version ($(command -v yarn))"
    else
      warn "Yarn on PATH is '${yarn_version:-unknown}' ($(command -v yarn)), expected $YARN_VERSION. Not changed."
    fi
  fi
}

# ------------------------------------------------------------------------------
# Stage: ruby (rbenv, Ruby, CocoaPods)
# ------------------------------------------------------------------------------

stage_ruby() {
  local global_file="${RBENV_ROOT:-$HOME/.rbenv}/version" pod_version
  require_brew
  if ! has rbenv || ! has ruby-build; then
    info "Installing rbenv and ruby-build"
    brew install rbenv ruby-build
  fi
  eval "$(rbenv init - --no-rehash bash)"

  if grep -qx "$RUBY_INSTALL_VERSION" <<<"$(rbenv versions --bare 2>/dev/null || true)"; then
    ok "Ruby $RUBY_INSTALL_VERSION (rbenv)"
  else
    info "Building Ruby $RUBY_INSTALL_VERSION with rbenv (takes several minutes)"
    rbenv install "$RUBY_INSTALL_VERSION"
  fi
  if [ ! -s "$global_file" ]; then
    rbenv global "$RUBY_INSTALL_VERSION"
    ok "rbenv global set to $RUBY_INSTALL_VERSION"
  elif [ "$(cat "$global_file")" != "$RUBY_INSTALL_VERSION" ]; then
    warn "rbenv global is $(cat "$global_file"), not $RUBY_INSTALL_VERSION; left unchanged (CocoaPods below goes into $RUBY_INSTALL_VERSION)"
  fi

  export RBENV_VERSION="$RUBY_INSTALL_VERSION"
  if rbenv exec gem list -i cocoapods -v "$COCOAPODS_VERSION" >/dev/null 2>&1; then
    ok "CocoaPods $COCOAPODS_VERSION gem installed"
  else
    info "Installing CocoaPods $COCOAPODS_VERSION into Ruby $RUBY_INSTALL_VERSION"
    rbenv exec gem install cocoapods -v "$COCOAPODS_VERSION" --no-document
    rbenv rehash
  fi
  pod_version="$(rbenv exec pod --version 2>/dev/null || true)"
  [ -n "$pod_version" ] || die "pod does not run under Ruby $RUBY_INSTALL_VERSION"
  ok "pod $pod_version (Ruby $(rbenv exec ruby -e 'print RUBY_VERSION'))"
  note "Ruby $RUBY_INSTALL_VERSION matches the old Mac but is past end of life; per project, 'bundle install' (in ios/) installs the gems a Gemfile.lock pins."
}

# ------------------------------------------------------------------------------
# Stage: agents
# ------------------------------------------------------------------------------

stage_agents() {
  local cask codex_version
  require_brew
  for cask in claude-code codex; do
    if brew list --cask "$cask" >/dev/null 2>&1; then
      continue
    fi
    if [ "$cask" = claude-code ] && has claude; then continue; fi
    if [ "$cask" = codex ] && has codex; then continue; fi
    info "Installing $cask (Homebrew cask)"
    brew install --cask "$cask"
  done
  hash -r
  has claude || die "claude is not on PATH"
  has codex || die "codex is not on PATH"
  ok "Claude Code $(first_line claude --version)"
  codex_version="$(first_line codex --version | awk '{print $NF}')"
  if version_ge "${codex_version:-0}" "$CODEX_MIN_VERSION"; then
    ok "Codex $codex_version"
  else
    warn "Codex $codex_version is older than $CODEX_MIN_VERSION, which the 'novapay' permission profile was tested with: brew upgrade --cask codex"
  fi

  ensure_python
  info "Applying Claude Code and Codex settings"
  # Stops (exit 2) without writing anything on conflicting Codex sandbox
  # settings, grants that could re-open protected paths, symlinks on the way
  # or files you changed; the messages say what to fix by hand.
  "$DOTFILES_DIR/scripts/agent-config.py" ||
    die "Agent settings were not applied (see the STOP lines above); fix them and re-run --only agents"
  "$DOTFILES_DIR/scripts/agent-mcp.py" ||
    warn "MCP servers were not added (see above); re-run: ./scripts/agent-mcp.py"
  note "Sign in once: run 'claude' and 'codex'. Then test the restrictions: ./scripts/verify-agent-restrictions.sh (see README)."
}

# ------------------------------------------------------------------------------
# Stage: vscode
# ------------------------------------------------------------------------------

stage_vscode() {
  require_brew
  "$DOTFILES_DIR/scripts/vscode-setup.sh"
}

# ------------------------------------------------------------------------------
# Stage: docker (checks only)
# ------------------------------------------------------------------------------

stage_docker() {
  local app=/Applications/Docker.app context
  if [ -d "$app" ]; then
    ok "Docker Desktop $(app_version "$app")"
  else
    warn "Docker Desktop is not installed (Brewfile: cask \"docker-desktop\"). Not installed by this stage."
    return 0
  fi
  [ -x "$HOME/.docker/bin/docker" ] && export PATH="$PATH:$HOME/.docker/bin"
  if ! has docker; then
    warn "docker CLI not on PATH yet: start Docker Desktop once, accept the terms and let it install its CLI tools"
    return 0
  fi
  context="$(docker context show 2>/dev/null || echo unknown)"
  ok "Docker CLI $(first_line docker version --format '{{.Client.Version}}'), context '$context'"
  if docker compose version >/dev/null 2>&1; then
    ok "Docker Compose $(first_line docker compose version --short)"
  else
    warn "'docker compose' plugin not found"
  fi
  if docker buildx version >/dev/null 2>&1; then
    ok "$(first_line docker buildx version)"
  else
    warn "'docker buildx' plugin not found"
  fi
  if docker info >/dev/null 2>&1; then
    ok "Docker engine reachable through context '$context'"
  else
    warn "Docker engine not reachable through context '$context': start Docker Desktop (not started here)"
  fi
}

# ------------------------------------------------------------------------------
# Stage: xcode (opt-in)
# ------------------------------------------------------------------------------

# Path of an installed Xcode with version $1, or nothing.
find_xcode() {
  local app
  for app in /Applications/Xcode*.app "$HOME"/Applications/Xcode*.app; do
    [ -d "$app" ] || continue
    if [ "$(app_version "$app")" = "$1" ]; then
      printf '%s' "$app"
      return 0
    fi
  done
  return 1
}

stage_xcode() {
  local app selected build
  require_brew
  if app="$(find_xcode "$XCODE_VERSION")"; then
    ok "Xcode $XCODE_VERSION: $app"
  else
    has xcodes || brew install xcodes
    if [ -n "${XCODE_XIP:-}" ]; then
      info "Installing Xcode $XCODE_VERSION from $XCODE_XIP"
      xcodes install "$XCODE_VERSION" --path "$XCODE_XIP" --experimental-unxip
    else
      info "Installing Xcode $XCODE_VERSION with xcodes: sign in with your Apple ID when asked (about 10 GB download)"
      xcodes install "$XCODE_VERSION" --experimental-unxip
    fi
    app="$(find_xcode "$XCODE_VERSION")" || die "Xcode $XCODE_VERSION not found after xcodes install"
    ok "Xcode $XCODE_VERSION installed: $app"
  fi
  build="$(/usr/libexec/PlistBuddy -c 'Print :ProductBuildVersion' "$app/Contents/version.plist" 2>/dev/null || true)"

  # Select it only when no Xcode is selected yet (CLT or nothing); a different
  # selected Xcode is reported, not switched.
  selected="$(xcode-select -p 2>/dev/null || true)"
  if [ "$selected" = "$app/Contents/Developer" ]; then
    ok "Selected: $selected (build ${build:-?})"
  elif [ -z "$selected" ] || [ "$selected" = "$CLT_DIR" ]; then
    need_sudo
    sudo xcode-select --switch "$app/Contents/Developer"
    ok "Selected $app (build ${build:-?})"
  else
    warn "Selected developer directory is $selected, not $app; left unchanged. To switch: sudo xcode-select --switch '$app/Contents/Developer'"
  fi

  export DEVELOPER_DIR="$app/Contents/Developer"
  if xcodebuild -license check >/dev/null 2>&1; then
    ok "Xcode license accepted"
  else
    need_sudo
    info "Accepting the Xcode license"
    sudo env DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild -license accept
  fi
  if xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1; then
    ok "Xcode first-launch components installed"
  else
    need_sudo
    info "Installing Xcode first-launch components"
    sudo env DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild -runFirstLaunch
  fi
  ok "$(xcodebuild -version | tr '\n' ' ')"
}

# ------------------------------------------------------------------------------
# Stage: ios (opt-in)
# ------------------------------------------------------------------------------

has_ios_runtime() {
  local list
  list="$(xcrun simctl list runtimes 2>/dev/null || true)"
  grep -q "^iOS $1 " <<<"$list"
}

# Decide what to do for simulator "$1" on iOS "$2". Prints one of:
#   exists <udid> | create <device type id> <runtime id> |
#   no-runtime | no-devicetype | unsupported
simulator_plan() {
  xcrun simctl list -j runtimes devicetypes devices 2>/dev/null | /usr/bin/python3 -c '
import json, sys
name, version = sys.argv[1], sys.argv[2]
data = json.load(sys.stdin)
runtime = next((r for r in data.get("runtimes", [])
                if r.get("name") == "iOS " + version and r.get("isAvailable")), None)
if runtime is None:
  print("no-runtime"); sys.exit()
dtype = next((t for t in data.get("devicetypes", []) if t.get("name") == name), None)
if dtype is None:
  print("no-devicetype"); sys.exit()
supported = [t.get("identifier") for t in runtime.get("supportedDeviceTypes", [])]
if supported and dtype["identifier"] not in supported:
  print("unsupported"); sys.exit()
for device in data.get("devices", {}).get(runtime["identifier"], []):
  if device.get("name") == name and device.get("isAvailable"):
    print("exists", device["udid"]); sys.exit()
print("create", dtype["identifier"], runtime["identifier"])
' "$1" "$2"
}

# Create the simulator when the runtime and device type are there. Never boots it.
ensure_simulator() {
  local name="$1" version="$2" plan udid
  plan="$(simulator_plan "$name" "$version" || true)"
  case "$plan" in
    exists\ *) ok "Simulator '$name' (iOS $version): ${plan#exists }" ;;
    create\ *)
      set -- $plan # create <device type id> <runtime id>
      udid="$(xcrun simctl create "$name" "$2" "$3")" ||
        { warn "Could not create simulator '$name' (iOS $version)"; return 0; }
      ok "Created simulator '$name' (iOS $version): $udid (not started)"
      ;;
    no-runtime) warn "Simulator '$name' not created: the iOS $version runtime is not available" ;;
    no-devicetype) warn "Simulator '$name' not created: this Xcode has no device type '$name' (xcrun simctl list devicetypes)" ;;
    unsupported) warn "Simulator '$name' not created: the iOS $version runtime does not support '$name'" ;;
    *) warn "Could not read the simulator list (xcrun simctl list -j)" ;;
  esac
}

stage_ios() {
  local version pod_version
  xcrun --find simctl >/dev/null 2>&1 || die "simctl not found: run the xcode stage first (Xcode must be selected)"
  ok "Xcode: $(xcodebuild -version 2>/dev/null | head -n 1) ($(xcode-select -p))"
  for version in $IOS_RUNTIMES; do
    if has_ios_runtime "$version"; then
      ok "iOS $version simulator runtime"
      continue
    fi
    info "Downloading the iOS $version simulator runtime (several GB)"
    xcodebuild -downloadPlatform iOS -buildVersion "$version" ||
      warn "Could not download iOS $version: try 'xcodes runtimes install \"iOS $version\"' or Xcode > Settings > Components"
    if has_ios_runtime "$version"; then
      ok "iOS $version simulator runtime installed"
    else
      warn "iOS $version simulator runtime is still missing"
    fi
  done
  xcrun simctl list runtimes 2>/dev/null | grep '^iOS' | sed 's/^/    /' || true
  ensure_simulator "$IOS_SIMULATOR_DEVICE" "$IOS_SIMULATOR_OS"

  load_brew_env || true
  if has rbenv; then eval "$(rbenv init - --no-rehash bash)"; fi
  pod_version="$(pod --version 2>/dev/null || true)"
  if [ -n "$pod_version" ]; then
    ok "CocoaPods $pod_version"
  else
    warn "pod not found: run the ruby stage (./scripts/setup-macos.sh --only ruby)"
  fi
}

# ------------------------------------------------------------------------------
# Stage: android (opt-in)
# ------------------------------------------------------------------------------

find_android_studio() {
  local app
  for app in "${ANDROID_STUDIO_APP:-}" "/Applications/Android Studio.app" "$HOME/Applications/Android Studio.app"; do
    if [ -n "$app" ] && [ -d "$app" ]; then
      printf '%s' "$app"
      return 0
    fi
  done
  return 1
}

stage_android() {
  local studio="" jdk="" sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}" sdkmanager pkg missing=()
  require_brew

  # 1. Android Studio: detected only, never installed by this script (it was
  #    not on the old Mac). Install it yourself when Android work starts.
  if studio="$(find_android_studio)"; then
    ok "Android Studio $(app_version "$studio"): $studio"
  else
    studio=""
    warn "Android Studio not found (not installed by this script). When needed: install it (developer.android.com/studio or 'brew install --cask android-studio'), finish its setup wizard, then re-run --only android. Other location: ANDROID_STUDIO_APP='/path/Android Studio.app'"
  fi

  # 2. Java: an explicitly requested JDK cask, JAVA_HOME, an installed JDK, or Studio's JBR.
  if [ -n "${ANDROID_JDK_CASK:-}" ]; then
    if brew list --cask "$ANDROID_JDK_CASK" >/dev/null 2>&1; then
      ok "$ANDROID_JDK_CASK installed"
    else
      brew install --cask "$ANDROID_JDK_CASK" || warn "Could not install $ANDROID_JDK_CASK"
    fi
  fi
  if [ -n "${JAVA_HOME:-}" ] && [ -x "$JAVA_HOME/bin/java" ]; then
    jdk="$JAVA_HOME"
  elif jdk="$(/usr/libexec/java_home 2>/dev/null)"; then
    :
  elif [ -n "$studio" ] && [ -x "$studio/Contents/jbr/Contents/Home/bin/java" ]; then
    jdk="$studio/Contents/jbr/Contents/Home"
  else
    jdk=""
  fi
  if [ -n "$jdk" ]; then
    ok "JDK: $jdk ($(first_line "$jdk/bin/java" -version))"
  else
    warn "No JDK found. Pick the version your project needs (see its .java-version / Gradle docs): re-run with ANDROID_JDK_CASK=zulu@<version>."
  fi

  # 3. SDK, created by Android Studio's setup wizard.
  if [ ! -d "$sdk" ]; then
    warn "Android SDK not found at $sdk: open Android Studio, finish its setup wizard, then re-run --only android."
    return 0
  fi
  ok "Android SDK: $sdk"
  sdkmanager="$sdk/cmdline-tools/latest/bin/sdkmanager"
  if [ ! -x "$sdkmanager" ]; then
    warn "sdkmanager missing: Android Studio > Settings > Languages & Frameworks > Android SDK > SDK Tools > 'Android SDK Command-line Tools (latest)'"
  else
    # shellcheck disable=SC2086 # ANDROID_SDK_PACKAGES is a space-separated list
    for pkg in platform-tools ${ANDROID_SDK_PACKAGES:-}; do
      if [ -f "$sdk/${pkg//;//}/package.xml" ]; then
        ok "SDK package $pkg"
      else
        missing+=("$pkg")
      fi
    done
    if [ ${#missing[@]} -gt 0 ]; then
      info "Installing SDK packages: ${missing[*]} (accept the licenses when asked)"
      JAVA_HOME="$jdk" "$sdkmanager" --sdk_root="$sdk" "${missing[@]}" || warn "sdkmanager failed; re-run --only android"
    fi
  fi

  # 4. adb.
  if [ -x "$sdk/platform-tools/adb" ]; then
    ok "$(first_line "$sdk/platform-tools/adb" version)"
  else
    warn "adb not found in $sdk/platform-tools"
  fi
  ok "New shells get ANDROID_HOME, SDK tools on PATH and JAVA_HOME (if unset) from lib/android.zsh"
}

# ------------------------------------------------------------------------------
# Report: what is installed (read-only)
# ------------------------------------------------------------------------------

report_line() { printf '  %-22s %s\n' "$1" "${2:--}"; }

print_report() {
  local nvm_versions="" xcode_dir runtimes studio code_bin extensions agent_status=0
  load_brew_env || true
  if load_nvm 2>/dev/null; then
    nvm_versions="$(run_nvm ls --no-colors --no-alias 2>/dev/null | grep -o 'v[0-9][0-9.]*' | sort -u | tr '\n' ' ' || true)"
    nvm_versions="$nvm_versions(default $(run_nvm version default 2>/dev/null || echo none))"
  fi
  if has rbenv; then eval "$(rbenv init - --no-rehash bash)"; fi
  xcode_dir="$(xcode-select -p 2>/dev/null || true)"
  runtimes="$(xcrun simctl list runtimes 2>/dev/null | grep '^iOS' | sed -E 's/ \(.*//' | tr '\n' ' ' || true)"
  studio="$(find_android_studio || true)"
  code_bin="$(command -v code || true)"
  [ -z "$code_bin" ] && [ -x "/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code" ] &&
    code_bin="/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code"
  [ -n "$code_bin" ] && extensions="$("$code_bin" --list-extensions 2>/dev/null | wc -l | tr -d ' ') extensions"

  info "Installed versions"
  report_line macOS "$(sw_vers -productVersion) ($(uname -m))"
  report_line "Command Line Tools" "$(clt_version)"
  report_line Homebrew "$(first_line brew --version)"
  report_line git "$(first_line git --version)"
  report_line git-lfs "$(first_line git-lfs --version)"
  report_line python3 "$(first_line python3 --version)"
  report_line zsh "$(first_line zsh --version)"
  report_line tmux "$(first_line tmux -V)"
  report_line gh "$(first_line gh --version)"
  report_line nvm "$([ -s "$NVM_DIR/nvm.sh" ] && first_line run_nvm --version)"
  report_line Node.js "$nvm_versions"
  report_line Yarn "$(cd "$HOME" && first_line yarn --version)"
  report_line Ruby "$(has rbenv && first_line rbenv version)"
  report_line CocoaPods "$(has pod && first_line pod --version)"
  report_line Xcode "$(has xcodebuild && [ -n "$xcode_dir" ] && [ "$xcode_dir" != "$CLT_DIR" ] && xcodebuild -version 2>/dev/null | tr '\n' ' ') ${xcode_dir}"
  report_line "iOS runtimes" "$runtimes"
  report_line "Android Studio" "${studio:+$(app_version "$studio")}"
  report_line "Android SDK" "$([ -d "${ANDROID_HOME:-$HOME/Library/Android/sdk}" ] && echo "${ANDROID_HOME:-$HOME/Library/Android/sdk}")"
  report_line "Docker Desktop" "$([ -d /Applications/Docker.app ] && app_version /Applications/Docker.app)"
  report_line docker "$(has docker && first_line docker version --format '{{.Client.Version}}')"
  report_line "docker compose" "$(has docker && first_line docker compose version --short)"
  report_line "VS Code" "${code_bin:+$(first_line "$code_bin" --version), $extensions}"
  report_line "Claude Code" "$(has claude && first_line claude --version)"
  report_line Codex "$(has codex && first_line codex --version)"
  if python_ok python3 && [ -x "$DOTFILES_DIR/scripts/agent-config.py" ]; then
    "$DOTFILES_DIR/scripts/agent-config.py" --check >/dev/null 2>&1 || agent_status=$?
    case "$agent_status" in
      0) report_line "Agent settings" "in sync with agents/" ;;
      1) report_line "Agent settings" "out of sync: run ./scripts/agent-config.py" ;;
      *) report_line "Agent settings" "conflict: run ./scripts/agent-config.py --check" ;;
    esac
  fi
}

# ------------------------------------------------------------------------------
# Main
# ------------------------------------------------------------------------------

usage() {
  sed -n '3,/^set -eo/{/^set -eo/d;s/^# \{0,1\}//;p;}' "${BASH_SOURCE[0]}"
}

main() {
  local stages=("${BASE_STAGES[@]}") skip=() list=() stage status
  while [ $# -gt 0 ]; do
    case "$1" in
      --xcode | --ios | --android) stages+=("${1#--}") ;;
      --mobile) stages+=("${MOBILE_STAGES[@]}") ;;
      --only)
        [ -n "${2:-}" ] || die "--only needs a stage list"
        IFS=, read -r -a stages <<<"$2"
        shift
        ;;
      --skip)
        [ -n "${2:-}" ] || die "--skip needs a stage list"
        IFS=, read -r -a list <<<"$2"
        skip+=("${list[@]}")
        shift
        ;;
      --report)
        [ "$(uname -s)" = Darwin ] || die "This script is for macOS."
        CURRENT_STAGE=report
        print_report
        exit 0
        ;;
      -h | --help)
        usage
        exit 0
        ;;
      *) die "Unknown option: $1 (see --help)" ;;
    esac
    shift
  done
  for stage in "${stages[@]}" "${skip[@]}"; do
    contains "$stage" "${ALL_STAGES[@]}" || die "Unknown stage: $stage"
  done

  CURRENT_STAGE=preflight
  preflight

  for stage in "${ALL_STAGES[@]}"; do
    contains "$stage" "${stages[@]}" || continue
    if contains "$stage" "${skip[@]}"; then
      info "Skipping stage: $stage"
      continue
    fi
    CURRENT_STAGE="$stage"
    info "Stage: $stage"
    # A subshell outside any condition, so `set -e` stays active inside it.
    set +e
    (
      set -e
      "stage_$stage"
    )
    status=$?
    set -e
    if [ "$status" -ne 0 ]; then
      contains "$stage" "${SOFT_STAGES[@]}" || exit "$status"
      warn "Stage '$stage' incomplete (exit $status); re-run: ./scripts/setup-macos.sh --only $stage"
    fi
  done
  CURRENT_STAGE=summary

  echo
  print_report
  echo
  info "Finished stages: ${stages[*]}"
  for stage in "${MOBILE_STAGES[@]}"; do
    contains "$stage" "${stages[@]}" ||
      note "Opt-in stage '$stage' was not run: ./scripts/setup-macos.sh --only $stage"
  done
  if [ -s "$NOTES_FILE" ]; then
    info "Manual steps and warnings:"
    awk '!seen[$0]++ { print "  - " $0 }' "$NOTES_FILE"
  fi
}

main "$@"
