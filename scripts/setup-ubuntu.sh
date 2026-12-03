#!/usr/bin/env bash

# Ubuntu 24.04 workstation setup for these dotfiles.
#
# Every step checks the current state first, so re-running is safe: installed
# components are skipped, files are backed up before being replaced, and
# nothing is appended twice. The macOS counterpart is scripts/setup-macos.sh.
#
# Usage:
#   ./scripts/setup-ubuntu.sh                  # base stages
#   ./scripts/setup-ubuntu.sh --android        # base stages + Android stage
#   ./scripts/setup-ubuntu.sh --only android   # only the listed stage(s)
#   ./scripts/setup-ubuntu.sh --skip shell,docker
#
# Stages, in order:
#   packages  apt packages: compiler, make, Python, curl, unzip, zsh, tmux, CLI tools
#   locale    en_US.UTF-8 (used by ~/.zshrc)
#   dotfiles  ./install: back up conflicts, link configs, zgen, tpm, agent settings
#   shell     zsh as login shell
#   node      nvm, Node.js, Yarn
#   agents    Claude Code, Codex CLI, their settings, restrictions and MCP servers
#   docker    checks the existing Docker Desktop / Compose; installs nothing
#   android   opt-in (--android): Android Studio check, Java, SDK, adb, KVM
#
# Versions confirmed on the Mac this setup comes from; override via env, e.g.
# NODE_VERSION=24 ./scripts/setup-ubuntu.sh --only node
NVM_VERSION="${NVM_VERSION:-v0.40.2}"
NODE_VERSION="${NODE_VERSION:-22}"
YARN_VERSION="${YARN_VERSION:-1.22.22}"
CLAUDE_CODE_VERSION="${CLAUDE_CODE_VERSION:-2.1.319}" # then auto-updates
CODEX_VERSION="${CODEX_VERSION:-0.167.0}"
# Android inputs. NovaPay's requirements are unknown, so nothing is guessed:
#   ANDROID_STUDIO_DIR    Android Studio location, if not a standard one
#   ANDROID_JDK_PACKAGE   apt JDK to install, e.g. openjdk-17-jdk (default: none)
#   ANDROID_SDK_PACKAGES  extra sdkmanager packages, e.g. "platforms;android-35"

set -eo pipefail
shopt -s inherit_errexit

export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
export COREPACK_ENABLE_DOWNLOAD_PROMPT=0 # never block on a Corepack download prompt
USER="${USER:-$(id -un)}"
DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

BASE_STAGES=(packages locale dotfiles shell node agents docker)
ALL_STAGES=("${BASE_STAGES[@]}" android)

REQUIRED_PACKAGES=(
  build-essential make pkg-config
  curl wget ca-certificates gnupg unzip zip file less jq openssl
  git git-lfs
  zsh tmux vim ncurses-term locales
  python3 python3-pip python3-venv python3-dev
  bubblewrap # sandbox that enforces the Codex permission profile
)
# Installed when the Ubuntu archive has them; skipped with a note otherwise.
OPTIONAL_PACKAGES=(
  fzf bat eza zoxide ripgrep fd-find git-delta direnv tree gh tealdeer
  wl-clipboard xclip
)

NOTES=()
CURRENT_STAGE=preflight
SUDO_READY=0

# ------------------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------------------

esc=$'\033'
info() { printf '%s\n' "${esc}[0;96m==> $*${esc}[0m"; }
ok() { printf '%s\n' "${esc}[0;92m  ✓ $*${esc}[0m"; }
warn() {
  printf '%s\n' "${esc}[0;93m  ! $*${esc}[0m" >&2
  NOTES+=("$*")
}
note() { NOTES+=("$*"); }
die() {
  printf '%s\n' "${esc}[0;91mERROR: $*${esc}[0m" >&2
  exit 1
}
has() { command -v "$1" >/dev/null 2>&1; }

on_exit() {
  [ "$1" -eq 0 ] && return 0
  printf '%s\n' "${esc}[0;91mStage '$CURRENT_STAGE' failed (exit $1).${esc}[0m" >&2
  printf 'Fix the cause and re-run; finished steps are skipped next time.\n' >&2
}
trap 'on_exit $?' EXIT

need_sudo() {
  [ "$SUDO_READY" -eq 1 ] && return 0
  has sudo || die "sudo is required"
  info "sudo is needed for the next step"
  sudo -v
  # Keep the sudo timestamp fresh while this script runs.
  (while kill -0 "$$" 2>/dev/null; do
    sudo -n true 2>/dev/null
    sleep 50
  done) &
  SUDO_READY=1
}

apt_install() {
  need_sudo
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$@"
}

# LC_ALL=C: apt and dpkg translate their output ("Candidate:", "(none)") in
# other locales, which would make every package look unavailable.
pkg_installed() {
  LC_ALL=C dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q 'install ok installed'
}

pkg_available() {
  local policy
  policy="$(LC_ALL=C apt-cache policy "$1" 2>/dev/null || true)"
  grep -q 'Candidate: [^(]' <<<"$policy"
}

# Download an installer to a temp file first, so a dropped connection never
# runs half a script. Prints the file name.
fetch_installer() {
  local out
  out="$(mktemp)"
  if ! curl -fsSL --retry 3 "$1" -o "$out"; then
    rm -f "$out"
    return 1
  fi
  printf '%s' "$out"
}

in_group() { id -nG "$USER" | tr ' ' '\n' | grep -qx "$1"; }

# First line of a command's output, or "?" when it fails.
first_line() { { "$@" 2>&1 || true; } | head -n1; }

# ------------------------------------------------------------------------------
# Preflight
# ------------------------------------------------------------------------------

preflight() {
  local id="" version="" std resolved
  [ "$(uname -s)" = Linux ] || die "This script is for Ubuntu Linux."
  [ "$EUID" -ne 0 ] || die "Run it as your normal user, not root; sudo is used where needed."
  has apt-get || die "apt-get not found"

  if [ -r /etc/os-release ]; then
    id="$(. /etc/os-release && echo "${ID:-}")"
    version="$(. /etc/os-release && echo "${VERSION_ID:-}")"
  fi
  if [ "$id" != ubuntu ] || [ "$version" != 24.04 ]; then
    warn "Written for Ubuntu 24.04, found ${id:-unknown} ${version:-?}; continuing."
  fi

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

  # The Codex and Claude Code installers append a PATH block to ~/.zshrc when
  # ~/.local/bin is missing from PATH. ~/.zshrc links into this repo, so make
  # sure they never need to (~/.zshrc already adds ~/.local/bin itself).
  mkdir -p "$HOME/.local/bin"
  case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) export PATH="$HOME/.local/bin:$PATH" ;;
  esac
}

# ------------------------------------------------------------------------------
# Stage: packages
# ------------------------------------------------------------------------------

# Ubuntu ships some tools under other names; give them their usual ones.
link_debian_name() {
  local name="$1" debian_name="$2" target link="$HOME/.local/bin/$1"
  has "$name" && return 0
  target="$(command -v "$debian_name" || true)"
  [ -n "$target" ] || return 0
  if [ -e "$link" ] || [ -L "$link" ]; then
    warn "$link exists but is not a working '$name'; left untouched"
    return 0
  fi
  ln -s "$target" "$link"
  ok "Linked $link -> $target"
}

stage_packages() {
  local pkg missing=() optional=() available=() unavailable=()
  for pkg in "${REQUIRED_PACKAGES[@]}"; do
    pkg_installed "$pkg" || missing+=("$pkg")
  done
  for pkg in "${OPTIONAL_PACKAGES[@]}"; do
    pkg_installed "$pkg" || optional+=("$pkg")
  done

  if [ ${#missing[@]} -eq 0 ] && [ ${#optional[@]} -eq 0 ]; then
    ok "All packages already installed"
  else
    need_sudo
    info "Updating apt package lists"
    # Third-party repos (Chrome, VS Code, TeamViewer, Docker) can make this
    # report errors; the Ubuntu archive is what matters here.
    sudo apt-get update || warn "apt-get update reported errors; continuing with current lists"
    if [ ${#missing[@]} -gt 0 ]; then
      info "Installing: ${missing[*]}"
      apt_install "${missing[@]}"
    fi
    for pkg in "${optional[@]}"; do
      if pkg_available "$pkg"; then available+=("$pkg"); else unavailable+=("$pkg"); fi
    done
    if [ ${#available[@]} -gt 0 ]; then
      info "Installing optional: ${available[*]}"
      apt_install "${available[@]}" || warn "Some optional packages failed: ${available[*]}"
    fi
    if [ ${#unavailable[@]} -gt 0 ]; then
      warn "Not in the apt archive, skipped: ${unavailable[*]}"
    fi
  fi

  link_debian_name bat batcat
  link_debian_name fd fdfind
  if ! has delta; then
    warn "git-delta is missing but ~/.gitconfig uses it as pager: install it (.deb from https://github.com/dandavison/delta/releases) or set core.pager in ~/.gitlocal"
  fi
}

# ------------------------------------------------------------------------------
# Stage: locale
# ------------------------------------------------------------------------------

stage_locale() {
  if locale -a 2>/dev/null | grep -qiE '^en_US\.utf-?8$'; then
    ok "en_US.UTF-8 locale present"
    return 0
  fi
  need_sudo
  sudo locale-gen en_US.UTF-8
}

# ------------------------------------------------------------------------------
# Stage: dotfiles
# ------------------------------------------------------------------------------

stage_dotfiles() {
  has git || die "git is required (packages stage)"
  has python3 || die "python3 is required (packages stage)"
  info "Running ./install (conflicting files are moved to ~/.dotfiles-backup)"
  (cd "$DOTFILES_DIR" && ./install)
  if [ ! -f "$HOME/.gitlocal" ]; then
    note "Set your Git identity: git config -f ~/.gitlocal user.name 'Name'; git config -f ~/.gitlocal user.email 'you@example.com'"
  fi
}

# ------------------------------------------------------------------------------
# Stage: shell
# ------------------------------------------------------------------------------

stage_shell() {
  local zsh_path current
  zsh_path="$(command -v zsh || true)"
  [ -n "$zsh_path" ] || die "zsh is not installed (packages stage)"
  current="$(getent passwd "$USER" | cut -d: -f7)"
  if [ "$(basename "$current")" = zsh ]; then
    ok "Login shell is already zsh ($current)"
    return 0
  fi
  grep -qx "$zsh_path" /etc/shells || die "$zsh_path is not listed in /etc/shells"
  need_sudo
  sudo chsh -s "$zsh_path" "$USER"
  ok "Login shell changed to $zsh_path"
  note "Log out and back in to start using zsh."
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

stage_node() {
  local wanted default_version active yarn_line
  if [ -s "$NVM_DIR/nvm.sh" ]; then
    ok "nvm already installed ($NVM_DIR)"
  else
    [ ! -e "$NVM_DIR" ] || die "$NVM_DIR exists without nvm.sh; move it away and re-run"
    info "Installing nvm $NVM_VERSION (git checkout; no shell profile is edited)"
    git clone --quiet --depth 1 --branch "$NVM_VERSION" https://github.com/nvm-sh/nvm.git "$NVM_DIR"
  fi

  # Yarn classic, as on the Mac. nvm installs every package listed here into
  # each Node.js version it installs later (e.g. from a project's .nvmrc).
  # An existing, different yarn line is left alone.
  touch "$NVM_DIR/default-packages"
  yarn_line="$(grep -m1 -E '^yarn(@|$)' "$NVM_DIR/default-packages" || true)"
  if [ "$yarn_line" = "yarn@$YARN_VERSION" ]; then
    ok "yarn@$YARN_VERSION listed in $NVM_DIR/default-packages"
  elif [ -n "$yarn_line" ]; then
    warn "$NVM_DIR/default-packages lists '$yarn_line', not yarn@$YARN_VERSION; left unchanged"
  else
    echo "yarn@$YARN_VERSION" >>"$NVM_DIR/default-packages"
    ok "Added yarn@$YARN_VERSION to $NVM_DIR/default-packages"
  fi

  set +e +o pipefail
  # shellcheck source=/dev/null
  . "$NVM_DIR/nvm.sh" --no-use
  set -e -o pipefail
  has nvm || die "nvm did not load from $NVM_DIR/nvm.sh"

  wanted="$(run_nvm version "$NODE_VERSION" 2>/dev/null || true)"
  if [[ "$wanted" == v* ]]; then
    ok "Node.js $wanted already installed (NODE_VERSION=$NODE_VERSION)"
  else
    info "Installing Node.js $NODE_VERSION"
    run_nvm install "$NODE_VERSION" || die "nvm install $NODE_VERSION failed"
    wanted="$(run_nvm version "$NODE_VERSION" 2>/dev/null || true)"
    [[ "$wanted" == v* ]] || die "nvm cannot resolve NODE_VERSION=$NODE_VERSION after installing it"
  fi

  # The default alias is set only when there is none; an existing one stays.
  if [ -s "$NVM_DIR/alias/default" ]; then
    default_version="$(run_nvm version default 2>/dev/null || true)"
    if [ "$default_version" = "$wanted" ]; then
      ok "nvm default: $default_version"
    else
      warn "nvm default is '$(cat "$NVM_DIR/alias/default")' (${default_version:-unresolved}), not NODE_VERSION=$NODE_VERSION ($wanted). Left unchanged: new shells start with the default unless a project has .nvmrc. To switch: nvm alias default $NODE_VERSION"
    fi
  else
    run_nvm alias default "$NODE_VERSION" || die "nvm alias default $NODE_VERSION failed"
    ok "nvm default set to $NODE_VERSION ($wanted)"
  fi

  # Use the selected version for the rest of this stage and check it is active.
  run_nvm use "$NODE_VERSION" >/dev/null || die "nvm use $NODE_VERSION failed"
  active="$(node --version 2>/dev/null || true)"
  [ "$active" = "$wanted" ] ||
    die "Active Node.js is '${active:-none}', expected $wanted (NODE_VERSION=$NODE_VERSION)"
  ok "Active Node.js $active ($(command -v node))"

  ensure_yarn
}

# Yarn $YARN_VERSION for the active Node.js: installed when missing; a different
# version is reported with the options, never replaced silently.
ensure_yarn() {
  local bin_dir yarn_path version
  bin_dir="$(dirname "$(command -v node)")"
  yarn_path="$bin_dir/yarn"
  if [ ! -e "$yarn_path" ] && [ ! -L "$yarn_path" ]; then
    info "Installing Yarn $YARN_VERSION for Node.js $(node --version)"
    npm install -g "yarn@$YARN_VERSION"
    [ -x "$yarn_path" ] || die "npm did not install yarn into $bin_dir"
  fi
  if [ -L "$yarn_path" ] && readlink -f "$yarn_path" | grep -q corepack; then
    warn "yarn in $bin_dir is the Corepack shim, not Yarn $YARN_VERSION from npm; left as is (projects then get the Yarn version from their packageManager field)"
    return 0
  fi
  # Ask from $HOME, so no project's packageManager field changes the answer.
  version="$(cd "$HOME" && "$yarn_path" --version 2>/dev/null || true)"
  if [ "$version" != "$YARN_VERSION" ]; then
    warn "Yarn in $bin_dir is '${version:-unknown}', expected YARN_VERSION=$YARN_VERSION. Not replaced. To keep it: re-run with YARN_VERSION=${version:-<version>}. To replace it: npm install -g yarn@$YARN_VERSION (with Node.js $(node --version) active)."
    return 0
  fi
  ok "Yarn $version ($yarn_path)"
  if [ "$(command -v yarn || true)" != "$yarn_path" ]; then
    warn "'yarn' on PATH is $(command -v yarn || echo nothing), not $yarn_path"
  fi
}

# ------------------------------------------------------------------------------
# Stage: agents
# ------------------------------------------------------------------------------

check_userns() {
  local restricted
  restricted="$(cat /proc/sys/kernel/apparmor_restrict_unprivileged_userns 2>/dev/null || echo n/a)"
  if unshare --user --map-root-user --mount true 2>/dev/null; then
    ok "Unprivileged user namespaces work (needed by the Codex sandbox)"
  else
    warn "Unprivileged user namespaces are blocked (apparmor_restrict_unprivileged_userns=$restricted). Codex enforces the NovaPay deny rules with bubblewrap and may be unable to run the 'novapay' profile: check with ./scripts/verify-agent-restrictions.sh. Relaxing the kernel setting is a security decision and is not done here."
  fi
}

stage_agents() {
  local installer
  if has claude; then
    ok "Claude Code already installed ($(first_line claude --version))"
  else
    info "Installing Claude Code ${CLAUDE_CODE_VERSION:-latest} (native installer)"
    installer="$(fetch_installer https://claude.ai/install.sh)"
    bash "$installer" ${CLAUDE_CODE_VERSION:+"$CLAUDE_CODE_VERSION"}
    rm -f "$installer"
    hash -r
    has claude || die "claude is not in PATH after install (expected ~/.local/bin/claude)"
  fi

  if has codex; then
    ok "Codex already installed ($(first_line codex --version))"
  else
    info "Installing Codex CLI ${CODEX_VERSION:-latest} (standalone installer)"
    installer="$(fetch_installer https://chatgpt.com/codex/install.sh)"
    env CODEX_NON_INTERACTIVE=1 CODEX_RELEASE="${CODEX_VERSION:-latest}" sh "$installer"
    rm -f "$installer"
    hash -r
    has codex || die "codex is not in PATH after install (expected ~/.local/bin/codex)"
  fi

  info "Applying Claude Code and Codex settings"
  # Stops (exit 2) without writing anything on conflicting Codex sandbox
  # settings, grants that could re-open protected paths, symlinks on the way
  # or files you changed; the messages say what to fix by hand.
  "$DOTFILES_DIR/scripts/agent-config.py" ||
    die "Agent settings were not applied (see the STOP lines above); fix them and re-run --only agents"
  "$DOTFILES_DIR/scripts/agent-mcp.py" ||
    warn "MCP servers were not added (see above); re-run: ./scripts/agent-mcp.py"
  check_userns
  note "Sign in once: run 'claude' and 'codex'. Then test the restrictions: ./scripts/verify-agent-restrictions.sh"
}

# ------------------------------------------------------------------------------
# Stage: docker (checks only)
# ------------------------------------------------------------------------------

check_kvm() {
  if [ ! -e /dev/kvm ]; then
    warn "/dev/kvm is missing ($1 needs it): enable virtualization (VT-x/AMD-V) in firmware"
    return 1
  fi
  if [ -r /dev/kvm ] && [ -w /dev/kvm ]; then
    ok "KVM accessible ($1)"
    return 0
  fi
  if in_group kvm; then
    warn "In group 'kvm' but /dev/kvm is not accessible yet: log out and back in"
  else
    warn "No access to /dev/kvm ($1 needs it); the Android stage adds you to group 'kvm'"
  fi
  return 1
}

stage_docker() {
  local context
  if ! has docker; then
    warn "Docker CLI not found. Install Docker Desktop manually; this script never installs or replaces Docker engines."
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
  if systemctl --user is-active --quiet docker-desktop 2>/dev/null; then
    ok "Docker Desktop service is running"
  else
    warn "Docker Desktop is not running (start it from the app menu; not started here)"
  fi
  if timeout 20 docker info >/dev/null 2>&1; then
    ok "Docker engine reachable through context '$context'"
  else
    warn "Docker engine not reachable through context '$context'"
  fi
  if systemctl is-active --quiet docker 2>/dev/null; then
    warn "A system Docker Engine (docker.service) runs next to Docker Desktop; 'docker context ls' shows which one you use"
  fi
  check_kvm "Docker Desktop" || true
}

# ------------------------------------------------------------------------------
# Stage: android (opt-in; never fails the base setup)
# ------------------------------------------------------------------------------

find_android_studio() {
  local dir
  for dir in "${ANDROID_STUDIO_DIR:-}" /opt/android-studio "$HOME/android-studio" \
    /usr/local/android-studio /snap/android-studio/current/android-studio \
    /snap/android-studio/current "$HOME/.local/share/JetBrains/Toolbox/apps/android-studio"; do
    if [ -n "$dir" ] && { [ -x "$dir/bin/studio.sh" ] || [ -x "$dir/bin/studio" ]; }; then
      printf '%s' "$dir"
      return 0
    fi
  done
  return 1
}

install_sdk_packages() {
  local sdk="$1" sdkmanager="$2" jdk="$3" pkg missing=()
  # platform-tools (adb) is always needed; anything else must be requested.
  # shellcheck disable=SC2086 # ANDROID_SDK_PACKAGES is a space-separated list
  for pkg in platform-tools ${ANDROID_SDK_PACKAGES:-}; do
    if [ -f "$sdk/${pkg//;//}/package.xml" ]; then
      ok "SDK package $pkg"
    else
      missing+=("$pkg")
    fi
  done
  [ ${#missing[@]} -eq 0 ] && return 0
  info "Installing SDK packages: ${missing[*]} (accept the licenses when asked)"
  JAVA_HOME="${jdk:-${JAVA_HOME:-}}" "$sdkmanager" --sdk_root="$sdk" "${missing[@]}"
}

stage_android() {
  local studio="" jdk="" sdk="${ANDROID_HOME:-$HOME/Android/Sdk}" sdkmanager

  # 1. Android Studio: detected only; installing it stays manual.
  if studio="$(find_android_studio)"; then
    ok "Android Studio: $studio"
  else
    studio=""
    warn "Android Studio not found. Install it (e.g. 'sudo snap install android-studio --classic' or the tar.gz into /opt/android-studio), finish its setup wizard, then run ./scripts/setup-ubuntu.sh --only android. Set ANDROID_STUDIO_DIR for other locations."
  fi

  # 2. Java: an explicitly requested apt JDK, JAVA_HOME, or Studio's bundled JBR.
  if [ -n "${ANDROID_JDK_PACKAGE:-}" ]; then
    if pkg_installed "$ANDROID_JDK_PACKAGE"; then
      ok "$ANDROID_JDK_PACKAGE installed"
    else
      apt_install "$ANDROID_JDK_PACKAGE" || warn "Could not install $ANDROID_JDK_PACKAGE"
    fi
  fi
  if [ -n "${JAVA_HOME:-}" ] && [ -x "$JAVA_HOME/bin/java" ]; then
    jdk="$JAVA_HOME"
  elif [ -n "$studio" ] && [ -x "$studio/jbr/bin/java" ]; then
    jdk="$studio/jbr"
  fi
  if [ -n "$jdk" ]; then
    ok "JDK: $jdk ($(first_line "$jdk/bin/java" -version))"
  elif has java; then
    ok "java on PATH: $(first_line java -version); set JAVA_HOME in ~/.zshlocal if Gradle needs it"
  else
    warn "No JDK found. The JDK version NovaPay needs is unknown: re-run with ANDROID_JDK_PACKAGE=openjdk-<version>-jdk or set JAVA_HOME in ~/.zshlocal."
  fi

  # 3. SDK and sdkmanager.
  if [ ! -d "$sdk" ]; then
    warn "Android SDK not found at $sdk: install it with Android Studio's SDK Manager (or set ANDROID_HOME), then re-run --only android."
  else
    ok "Android SDK: $sdk"
    sdkmanager="$sdk/cmdline-tools/latest/bin/sdkmanager"
    if [ -x "$sdkmanager" ]; then
      install_sdk_packages "$sdk" "$sdkmanager" "$jdk" || warn "sdkmanager failed; re-run --only android"
    else
      warn "sdkmanager missing: Android Studio > Settings > Android SDK > SDK Tools > 'Android SDK Command-line Tools (latest)'"
    fi
  fi

  # 4. adb and USB device access.
  if [ -x "$sdk/platform-tools/adb" ]; then
    ok "$(first_line "$sdk/platform-tools/adb" version)"
  else
    warn "adb not found in $sdk/platform-tools"
  fi
  if [ -x /usr/bin/adb ]; then
    warn "/usr/bin/adb from apt also exists; lib/android.zsh puts the SDK adb first. Remove the apt one to avoid adb server version clashes."
  fi
  if pkg_installed android-sdk-platform-tools-common; then
    ok "udev rules for Android devices installed"
  elif pkg_available android-sdk-platform-tools-common; then
    apt_install android-sdk-platform-tools-common || warn "Could not install Android udev rules"
  else
    warn "android-sdk-platform-tools-common (udev rules for USB debugging) not available"
  fi

  # 5. KVM for the emulator.
  if ! check_kvm "Android emulator" && [ -e /dev/kvm ] && ! in_group kvm; then
    if ! getent group kvm >/dev/null; then
      warn "Group 'kvm' does not exist; check the QEMU/KVM installation"
    elif need_sudo && sudo usermod -aG kvm "$USER"; then
      ok "Added $USER to group 'kvm'"
      note "Log out and back in so group 'kvm' applies (Android emulator, Docker Desktop)."
    else
      warn "Could not add $USER to group 'kvm'"
    fi
  fi

  ok "New shells get ANDROID_HOME, SDK tools on PATH and JAVA_HOME (if unset) from lib/android.zsh"
}

# ------------------------------------------------------------------------------
# Main
# ------------------------------------------------------------------------------

usage() {
  sed -n '3,/^set -eo/{/^set -eo/d;s/^# \{0,1\}//;p;}' "${BASH_SOURCE[0]}"
}

contains() {
  local item="$1" candidate
  shift
  for candidate in "$@"; do
    [ "$candidate" = "$item" ] && return 0
  done
  return 1
}

main() {
  local stages=("${BASE_STAGES[@]}") skip=() list=() stage item
  while [ $# -gt 0 ]; do
    case "$1" in
      --android) stages=("${ALL_STAGES[@]}") ;;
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

  preflight

  for stage in "${ALL_STAGES[@]}"; do
    contains "$stage" "${stages[@]}" || continue
    if contains "$stage" "${skip[@]}"; then
      info "Skipping stage: $stage"
      continue
    fi
    CURRENT_STAGE="$stage"
    info "Stage: $stage"
    if [ "$stage" = android ]; then
      # Run as a condition: errors inside only produce notes.
      stage_android || warn "Android stage incomplete; re-run: ./scripts/setup-ubuntu.sh --only android"
    else
      "stage_$stage"
    fi
  done
  CURRENT_STAGE=summary

  echo
  info "Finished stages: ${stages[*]}"
  if ! contains android "${stages[@]}"; then
    note "Android is a separate stage: ./scripts/setup-ubuntu.sh --only android"
  fi
  if [ ${#NOTES[@]} -gt 0 ]; then
    info "Manual steps and warnings:"
    for item in "${NOTES[@]}"; do
      printf '  - %s\n' "$item"
    done
  fi
}

main "$@"
