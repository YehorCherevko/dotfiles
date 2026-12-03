# Homebrew Bundle for macOS on Apple Silicon
# https://docs.brew.sh/Brew-Bundle-and-Brewfile
#
# Installed by `./scripts/setup-macos.sh` (stage `packages`) with
# `brew bundle install --no-upgrade`: entries already installed are left as
# they are. `update` (scripts/update.sh) upgrades them later.
#
# Homebrew always installs the current release of a formula or cask; it cannot
# pin old versions. The comments give the version found on the old Mac
# (2026-12-03) for comparison. Version-sensitive tools (Node.js, Ruby, Xcode,
# iOS runtimes) are not installed from here: see scripts/setup-macos.sh.
#
# Not carried over from the old Mac, on purpose: go, grpcurl, llvm (no use
# found), Rust/Solana toolchains (personal experiments), corporate apps that
# IT installs and manages (VPN client, security agents, Microsoft Office).

# ------------------------------------------------------------------------------
# Core and build tools
# ------------------------------------------------------------------------------
brew "git"                # old Mac: Apple git from the Command Line Tools
brew "git-lfs"
brew "python@3.13"        # 3.13.2; scripts/agent-config.py needs 3.11+
brew "python-setuptools"  # 84.2.1; node-gyp on Python 3.12+ has no distutils
brew "pkgconf"            # 3.0.10; pkg-config for native Node.js modules
brew "openssl@3"          # used by ruby-build
brew "libyaml"            # used by ruby-build (psych)
brew "rbenv"              # 1.3.2
brew "ruby-build"         # Ruby versions for rbenv
brew "xcodes"             # 2.1.0; Xcode and simulator runtime installer
brew "uv"                 # 0.13.7; Python tool runner used by Claude Code plugins

# ------------------------------------------------------------------------------
# Shell and CLI tools used by ~/.zshrc, ~/.gitconfig and lib/*.zsh
# ------------------------------------------------------------------------------
brew "tmux"
brew "eza"        # better ls
brew "bat"        # better cat
brew "zoxide"     # better cd
brew "fzf"        # fuzzy finder (fzf-tab, OMZ fzf plugin)
brew "git-delta"  # Git pager set in ~/.gitconfig
brew "ripgrep"
brew "fd"
brew "tealdeer"   # tldr
brew "direnv"
brew "tree"
brew "wget"       # `getpage` alias
brew "gh"         # 2.89.0; GitHub CLI, also the Git credential helper

# ------------------------------------------------------------------------------
# Node.js
# ------------------------------------------------------------------------------
# Node.js itself comes from nvm (stage `node`). Yarn classic from Homebrew, as
# on the old Mac; it runs with whichever Node.js nvm has active.
brew "yarn"       # 1.22.22

# ------------------------------------------------------------------------------
# Native dependencies of work projects
# ------------------------------------------------------------------------------
# node-canvas build (cairo, pango, pixman, jpeg, giflib), PDF and image
# processing, PostgreSQL client. Same set as on the old Mac.
brew "cairo"        # 1.18.6
brew "pango"        # 1.58.2
brew "pixman"       # 0.46.4
brew "jpeg"         # 10
brew "giflib"       # 6.1.3
brew "imagemagick"  # 7.1.2-36
brew "ghostscript"  # 10.08.0
brew "poppler"      # 26.11.0
brew "p7zip"        # 17.06
brew "libpq"        # 18.7; keg-only, lib/macos.zsh puts psql on PATH

# ------------------------------------------------------------------------------
# Apps
# ------------------------------------------------------------------------------
cask "claude-code"         # 2.1.311 (VS Code extension: 2.1.335)
cask "codex"               # 0.167.0; the NovaPay permission profile was tested with it
cask "visual-studio-code"  # 1.149.0; extensions: stage `vscode`
cask "docker-desktop"      # 4.98.0 (CLI 29.9.2, Compose v5.6.1, Buildx 0.38.1)
cask "google-chrome"
cask "tableplus"
cask "teamviewer"
cask "ngrok"               # 3.39.1
cask "font-fira-code-nerd-font"  # icons for eza and the prompt; select it in the terminal

# Personal apps found on the old Mac. Uncomment to install them too.
# (PDFgear has no cask: App Store or its website.)
# cask "discord"
# cask "spotify"
