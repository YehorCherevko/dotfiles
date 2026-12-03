# Yehor’s dotfiles for macOS and Ubuntu

Fork of [Denys Dovhan’s dotfiles](https://github.com/denysdovhan/dotfiles), adapted to set up the same work environment on a **MacBook with Apple Silicon** and on **Ubuntu 24.04**.

Status:

- **Ubuntu 24.04**: installed with [`scripts/setup-ubuntu.sh`](scripts/setup-ubuntu.sh); the Claude Code and Codex restrictions were checked on it.
- **macOS**: [`scripts/setup-macos.sh`](scripts/setup-macos.sh) was written from an inventory of the old Mac (2026-12-03) and checked statically there: syntax with the macOS `/bin/bash` 3.2, the read-only `--report`, the backup and agent-settings scripts against a throwaway home directory, and the Codex `novapay` profile with Seatbelt on dummy files. It has not run on a new Mac yet: read it before the first run, or go stage by stage (`--only`).

What you get:

- [Oh My ZSH!](http://ohmyz.sh/) plugins through [zgen](https://github.com/tarjoilija/zgen), [Spaceship](https://github.com/spaceship-prompt/spaceship-prompt) prompt, Fish-like autosuggestions, syntax highlighting, auto-pairing of quotes and brackets, substring history search.
- Tmux configured in [`~/.tmux.conf`](home/.tmux.conf), with [tmux-lean](https://github.com/denysdovhan/tmux-lean).
- Modern CLI tools: `eza` (smarter `ls`), `bat` (smarter `cat`), `zoxide` (smarter `cd`), `fzf`, `delta`, `ripgrep`, `fd`.
- Git config, global `.gitignore` and [aliases](#git-aliases).
- One-command machine setup for macOS and Ubuntu: build tools, Zsh, nvm/Node.js/Yarn, Claude Code, Codex, Docker, and separate stages for Xcode and iOS simulators (macOS) and Android (Ubuntu installs the SDK tools; macOS only checks an Android setup you installed yourself).
- Claude Code and Codex settings with the access restrictions carried over from the old Mac, and scripts to verify them on dummy files.

## Quick start on a new MacBook (Apple Silicon)

One command in Terminal (a new Mac has no `git` yet, so the bootstrap script installs the Command Line Tools first, clones this repo to `~/.dotfiles` and starts `setup-macos.sh`):

```sh
curl -fsSL https://raw.githubusercontent.com/YehorCherevko/dotfiles/master/scripts/bootstrap-macos.sh -o /tmp/dotfiles-bootstrap.sh && bash /tmp/dotfiles-bootstrap.sh
```

With Xcode and the iOS Simulator (runtime and device) in the same run, add `--mobile`:

```sh
bash /tmp/dotfiles-bootstrap.sh --mobile
```

Or later, one stage at a time:

```sh
~/.dotfiles/scripts/setup-macos.sh --only xcode   # asks for your Apple ID (xcodes)
~/.dotfiles/scripts/setup-macos.sh --only ios
```

Android is not part of `--mobile` and Android Studio is never installed by the macOS setup. After you install Android Studio yourself, `--only android` checks it and adds SDK packages (see the `android` row below).

During the run you are asked for: your macOS password (`sudo`: Command Line Tools, Homebrew, some app installers; `chsh` only if zsh is not your shell yet), and, in the `xcode` stage, your Apple ID. Everything else is non-interactive. Re-running is safe: finished steps are skipped.

Prefer to read the script first? `curl … -o /tmp/dotfiles-bootstrap.sh`, read it, then `bash /tmp/dotfiles-bootstrap.sh`. Or clone by hand (needs `git`, i.e. the Command Line Tools): `git clone --recurse-submodules https://github.com/YehorCherevko/dotfiles.git ~/.dotfiles && ~/.dotfiles/scripts/setup-macos.sh`.

`~/.zshrc` expects the repo at `~/.dotfiles`. Cloned somewhere else? The setup links `~/.dotfiles` to that checkout, and stops if `~/.dotfiles` is a different checkout.

## What `setup-macos.sh` does

Each stage checks the current state and skips what is already there. Existing settings are kept: when a file differs from this repo, the script reports it and leaves it alone (or stops before writing anything, for the agent restrictions). Nothing under `~/.config`, `~/.claude`, `~/.codex` or `~/Library` is replaced wholesale.

| Stage      | What it does                                                                                                                                                                                                                             | Skipped when                             |
| ---------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------- |
| `clt`      | Xcode Command Line Tools through `softwareupdate` (the installer dialog as fallback)                                                                                                                                                     | installed                                |
| `homebrew` | Homebrew in `/opt/homebrew` (official installer, downloaded to a temp file first). No `~/.zprofile` edit: `~/.zshrc` runs `brew shellenv`                                                                                              | `brew` exists                            |
| `packages` | `brew bundle install --no-upgrade` with the [`Brewfile`](Brewfile), then checks that Git, Git LFS, Python 3.11+, tmux, gh, delta, eza, bat, fzf, zoxide, rbenv, xcodes and Yarn are there                                                | `brew bundle check` passes               |
| `dotfiles` | runs `./install`: backup, [links](#linked-configs), zgen, tpm, `~/Projects` folders (including `~/Projects/Job/NovaPay/repos`), [agent settings](#claude-code-and-codex)                                                                  | links already correct                    |
| `shell`    | zsh (`/bin/zsh`) as login shell                                                                                                                                                                                                          | already zsh (the macOS default)          |
| `node`     | nvm (git checkout of a tag, no shell profile edits), the Node.js versions in `NODE_VERSIONS`, nvm `default` only when none exists, global npm packages for the default version, Yarn version check                                      | each part already present                |
| `ruby`     | rbenv Ruby `RUBY_INSTALL_VERSION` (built from source), `rbenv global` only when unset, CocoaPods `COCOAPODS_VERSION`                                                                                                                     | each part already present                |
| `agents`   | Claude Code and Codex (Homebrew casks, as on the old Mac) when missing, Codex version check, `scripts/agent-config.py`, `scripts/agent-mcp.py`. No AppArmor or bubblewrap step: macOS sandboxes Codex with Seatbelt                      | binaries present; settings in sync       |
| `vscode`   | `scripts/vscode-setup.sh`: extensions from [`vscode/extensions.txt`](vscode/extensions.txt); [`vscode/settings.json`](vscode/settings.json) copied only when you have no `settings.json`                                                  | each extension present; settings exist   |
| `docker`   | **checks only**: Docker Desktop app, CLI, context, Compose, Buildx, engine. Never starts Docker                                                                                                                                         | –                                        |
| `xcode`    | **opt-in**: Xcode `XCODE_VERSION` with `xcodes` (Apple ID sign-in, or `XCODE_XIP=/path/Xcode.xip`), selects it only when no Xcode is selected yet, accepts the license, installs first-launch components                                | that Xcode version is installed          |
| `ios`      | **opt-in**: iOS simulator runtimes `IOS_RUNTIMES` with `xcodebuild -downloadPlatform iOS`; simulator `IOS_SIMULATOR_DEVICE` on iOS `IOS_SIMULATOR_OS` created with `xcrun simctl create` when missing and when that runtime and device type exist (never booted); CocoaPods check | runtime / simulator present              |
| `android`  | **opt-in, only with `--android` or `--only android`** (not in `--mobile`): checks for Android Studio and **never installs it**; a JDK cask only on request (`ANDROID_JDK_CASK`), otherwise Studio’s JBR; SDK `platform-tools` and the packages in `ANDROID_SDK_PACKAGES`. The SDK itself comes from Studio’s setup wizard | each part already present                |

Options: `--xcode`, `--ios`, `--mobile` (`xcode` + `ios`), `--android`, `--only <stages>`, `--skip <stages>`, `--report`, `--help`. A failure in `ruby`, `vscode`, `docker`, `xcode`, `ios` or `android` is reported and the run goes on; a failure in any other stage stops it. At the end the script prints the installed versions and a list of manual steps.

### Versions on macOS

Defaults are what the old Mac had (checked 2026-12-03). Override with environment variables, e.g. `NODE_VERSIONS="24.22.2" ./scripts/setup-macos.sh --only node`. Homebrew cannot pin versions: Brewfile entries install the current release (the [`Brewfile`](Brewfile) comments list the old Mac’s versions).

| Tool                     | Installed by                        | Default                                         | Variable                        | On the old Mac                                                        |
| ------------------------ | ----------------------------------- | ----------------------------------------------- | ------------------------------- | --------------------------------------------------------------------- |
| Command Line Tools       | `softwareupdate`                    | newest for the macOS version                    | –                               | 27.2                                                                  |
| Homebrew                 | official installer                  | current                                         | –                               | 7.0.14                                                                |
| Git, Git LFS             | Brewfile                            | current                                         | –                               | Apple Git 2.54.0 (no Git LFS)                                         |
| Python                   | Brewfile `python@3.13`, always on `PATH` | 3.13.x                                     | –                               | 3.13.2                                                                |
| nvm                      | git tag                             | `v0.40.2`                                       | `NVM_VERSION`                   | 0.40.2                                                                |
| Node.js                  | nvm                                 | `22.22.2 24.11.1 24.22.2`, default `22`          | `NODE_VERSIONS`, `NODE_DEFAULT` | 20.18.3, 20.19.0, 22.22.2 (default), 23.10.0, 24.11.1, 24.15.0, 24.22.2 |
| Global npm packages      | `npm -g` (default Node.js)          | `@nestjs/cli@11.0.21`                           | `NPM_GLOBAL_PACKAGES`           | same, on 22.22.2                                                      |
| Yarn                     | Brewfile (classic)                  | checked: `1.22.22`                              | `YARN_VERSION`                  | Homebrew 1.22.22                                                      |
| Ruby                     | rbenv + ruby-build                  | `3.1.2`                                         | `RUBY_INSTALL_VERSION`          | rbenv 3.1.2                                                           |
| CocoaPods                | `gem install`                       | `1.17.0`                                        | `COCOAPODS_VERSION`             | 1.17.0                                                                |
| xcodes                   | Brewfile                            | current                                         | –                               | 2.1.0                                                                 |
| Xcode                    | xcodes (opt-in)                     | `27.2`                                          | `XCODE_VERSION`, `XCODE_XIP`    | 27.2 (27B52)                                                          |
| iOS simulator runtime    | `xcodebuild` (opt-in)               | `26.5`                                          | `IOS_RUNTIMES`                  | iOS 26.5 (23F77)                                                      |
| iOS simulator            | `xcrun simctl create` (opt-in)      | `iPhone 17 Pro` on iOS `26.5`                   | `IOS_SIMULATOR_DEVICE`, `IOS_SIMULATOR_OS` | iPhone 17 Pro, iOS 26.5 (with 17, 17 Pro Max, 17e)          |
| Android Studio           | not installed; checked by `android` | –                                               | `ANDROID_STUDIO_APP`            | not installed                                                         |
| JDK                      | cask, only on request               | none (Studio’s JBR)                             | `ANDROID_JDK_CASK`              | not installed                                                         |
| Android SDK packages     | `sdkmanager`                        | `platform-tools`                                | `ANDROID_SDK_PACKAGES`          | not installed                                                         |
| Claude Code              | Brewfile cask                       | current                                         | –                               | 2.1.311 (VS Code extension 2.1.335)                                   |
| Codex CLI                | Brewfile cask                       | current; warns below `0.167.0`                  | –                               | 0.167.0                                                               |
| VS Code                  | Brewfile cask                       | current, 18 extensions                          | –                               | 1.149.0, 40 extensions                                                |
| Docker Desktop           | Brewfile cask                       | current                                         | –                               | 4.98.0 (CLI 29.9.2, Compose v5.6.1, Buildx 0.38.1)                    |

Why only three Node.js versions: they are the ones the work projects’ `.nvmrc` files resolve to. Node.js 20 and 23 are past end of life and 24.15.0 is used by no project. A project whose `.nvmrc` names another version gets it installed by the zsh `nvm` plugin on `cd` (`autoload` is on).

Also in the Brewfile: `tmux`, `ripgrep`, `fd`, `tealdeer`, `direnv`, `tree`, `wget`, `gh`, `uv`, `pkgconf`, `python-setuptools`, `openssl@3`, `libyaml`; the native build dependencies of the work projects (`cairo`, `pango`, `pixman`, `jpeg`, `giflib`, `imagemagick`, `ghostscript`, `poppler`, `p7zip`, `libpq`); apps: Google Chrome, TablePlus, TeamViewer, ngrok, Fira Code Nerd Font.

### Not carried over from the old Mac

- Tools with no use found: `go`, `grpcurl`, `llvm`; Rust, Solana and Anchor toolchains (`~/.cargo`, `~/.avm`); Node.js 20.x, 23.10.0, 24.15.0.
- The old `~/.zshrc` (it set `GEM_HOME=~/.gem`; with rbenv, gems now live in the Ruby version) and `~/.zshenv`.
- VS Code: 22 extensions (listed, with reasons, at the end of [`vscode/extensions.txt`](vscode/extensions.txt)) and two settings that pointed to old paths (`git.sshCommand` with a Windows key path, `yaml.schemas` with an old extension folder). No keybindings or snippets existed.
- Slack, personal apps (Discord, Spotify; commented out in the Brewfile) and apps that IT installs and manages (VPN client, endpoint security, Microsoft 365). Install Slack yourself if you need it.
- Android Studio (it was not on the old Mac either).
- Docker Desktop settings and images, simulator devices, caches.

## Quick start on Ubuntu 24.04

```sh
# 1. Clone to the standard path (~/.zshrc expects ~/.dotfiles)
git clone https://github.com/YehorCherevko/dotfiles.git ~/.dotfiles
cd ~/.dotfiles

# 2. Base environment (asks for sudo; safe to re-run)
./scripts/setup-ubuntu.sh

# 3. Later, when Android work starts
./scripts/setup-ubuntu.sh --only android
```

Want a rehearsal first? Use a disposable VM. Setting `HOME` to a temporary directory is **not** an isolated test: the scripts still run as your user with access to the whole filesystem, the network and `sudo`, and `./install` updates the repo’s submodules.

## What `setup-ubuntu.sh` does

Each stage checks the current state and skips what is already there. Files are backed up before they are replaced; nothing is appended twice.

| Stage      | What it does                                                                                                                                                                                                                                                             | Skipped when                                    |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------- |
| `packages` | apt: `build-essential`, `make`, `pkg-config`, `python3` (+ `pip`, `venv`, `dev`), `curl`, `wget`, `unzip`, `zip`, `jq`, `git`, `git-lfs`, `zsh`, `tmux`, `vim`, `locales`, `ncurses-term`, `bubblewrap`. Optional, when the archive has them (checked with `LC_ALL=C apt-cache policy`, so a translated apt output does not hide them): `fzf`, `bat`, `eza`, `zoxide`, `ripgrep`, `fd-find`, `git-delta`, `direnv`, `tree`, `gh`, `tealdeer`, `wl-clipboard`, `xclip`. Links `batcat`/`fdfind` as `bat`/`fd` in `~/.local/bin`. | package already installed                       |
| `locale`   | generates `en_US.UTF-8` (set in `~/.zshrc`)                                                                                                                                                                                                                              | locale exists                                   |
| `dotfiles` | runs `./install`: backup, [links](#linked-configs), zgen, tpm, `~/Projects` folders, [agent settings](#claude-code-and-codex)                                                                                                                                             | links already correct                           |
| `shell`    | makes zsh the login shell (`sudo chsh`)                                                                                                                                                                                                                                  | already zsh                                     |
| `node`     | nvm (git checkout of a tag, no shell profile edits); Node.js `$NODE_VERSION`, activated and verified for the rest of the run; nvm `default` alias only when none exists (a different existing default is reported, not changed); Yarn `$YARN_VERSION` for that Node version (`npm -g`) and in nvm `default-packages` for Node versions installed later. A Yarn of another version is reported with the options, not replaced | each part already present                       |
| `agents`   | Claude Code (native installer), Codex CLI (standalone installer), `scripts/agent-config.py`, `scripts/agent-mcp.py`, check that the Codex sandbox can create user namespaces                                                                                              | binary on `PATH`; settings in sync              |
| `docker`   | **checks only**: CLI, context, Compose, Buildx, Docker Desktop service, engine reachability, a second engine next to Desktop, `/dev/kvm`. Never installs, replaces or starts an engine.                                                                                     | –                                               |
| `android`  | **opt-in** (`--android` or `--only android`), never fails the base setup: detects Android Studio, Java (`JAVA_HOME` or Studio’s bundled JBR, apt JDK only on request), SDK and `sdkmanager`, installs `platform-tools` (adb) and requested SDK packages, udev rules for USB debugging, adds you to group `kvm` | each part already present                       |

Options: `--android`, `--only <stages>`, `--skip <stages>`, `--help`. The installers for Claude Code and Codex are downloaded to a temp file before running, with `~/.local/bin` already on `PATH` so they don’t append to `~/.zshrc` (which links into this repo). VS Code extensions and settings: run `./scripts/vscode-setup.sh` by hand.

### Versions on Ubuntu

Override with environment variables, e.g. `NODE_VERSION=24 ./scripts/setup-ubuntu.sh --only node`.

| Tool         | Default                                    | Variable              | Source                                             |
| ------------ | ------------------------------------------ | --------------------- | -------------------------------------------------- |
| nvm          | `v0.40.2`                                  | `NVM_VERSION`         | nvm 0.40.2 on the old Mac                          |
| Node.js      | `22` (newest 22.x)                         | `NODE_VERSION`        | nvm default alias `22` → v22.22.2                  |
| Yarn         | `1.22.22` (classic)                        | `YARN_VERSION`        | Homebrew yarn 1.22.22                              |
| Claude Code  | `2.1.319`, then native auto-update         | `CLAUDE_CODE_VERSION` | VS Code extension 2.1.319                          |
| Codex CLI    | `0.167.0`                                  | `CODEX_VERSION`       | Homebrew cask 0.167.0 (permission profile tested with it) |
| apt packages | Ubuntu 24.04 archive                       | –                     | –                                                  |

Not installed by the script (already on the Ubuntu machine): Google Chrome, Visual Studio Code, TeamViewer 15.83.3, Docker Desktop 4.99.0 (CLI 29.9.3, Buildx 0.38.1), Git 2.43.0, QEMU/KVM 8.2.2.

## Linked configs

| Link                       | Source                                                        |
| -------------------------- | ------------------------------------------------------------- |
| `~/.zshrc`                 | [`home/.zshrc`](home/.zshrc)                                  |
| `~/.gitconfig`             | [`home/.gitconfig`](home/.gitconfig)                          |
| `~/.gitignore`             | [`home/.gitignore`](home/.gitignore)                          |
| `~/.tmux.conf`             | [`home/.tmux.conf`](home/.tmux.conf)                          |
| `~/.vimrc`                 | [`home/.vimrc`](home/.vimrc)                                  |
| `~/.config/gh/config.yml`  | [`home/.config/gh/config.yml`](home/.config/gh/config.yml)    |
| `~/.config/husky/init.sh`  | [`home/.config/husky/init.sh`](home/.config/husky/init.sh) (loads nvm for Git hooks run from GUI clients) |
| `~/.config/yazi/yazi.toml` | [`home/.config/yazi/yazi.toml`](home/.config/yazi/yazi.toml)  |

The same links on both systems. Differences between macOS and Linux are handled inside the files (`$OSTYPE` checks in `~/.zshrc` and `lib/*.zsh`), not with separate copies. Copied instead of linked, because the tools write to them: the Claude Code and Codex settings ([below](#claude-code-and-codex)) and VS Code’s `settings.json`.

How existing files are protected:

- Every link is a single file, without Dotbot’s `force` (which deletes a real directory before linking); `relink` only replaces symlinks.
- Before linking, [`scripts/backup-links.sh`](scripts/backup-links.sh) first checks **every** entry: the source exists in the repo, paths are plain (no `..`), no target is listed twice, no parent directory inside `~` (such as `~/.config`) is a symlink or a file, and the backup location is not a symlink. If anything is wrong it lists all problems and moves nothing. Only then are real files, directories and foreign symlinks in the way moved to `~/.dotfiles-backup/<timestamp>/`. Nothing is deleted. It runs with the macOS `/bin/bash` 3.2 and BSD tools as well as on Linux.
- `./install` runs Dotbot with `--exit-on-failure`, so no link is made when the backup step fails.
- `~/.config`, `~/.claude` and `~/.codex` are never linked. Agent settings are merged into the tools’ own files.

## Claude Code and Codex

Source files live in [`agents/`](agents). [`scripts/agent-config.py`](scripts/agent-config.py) merges the two settings files into `~/.claude` and `~/.codex` and copies the files listed in [`agents/files.toml`](agents/files.toml); [`scripts/agent-mcp.py`](scripts/agent-mcp.py) adds the MCP servers. They run from `./install` (`agent-config.py`), the `agents` stage of both setup scripts and `update`. Paths are written as `~/…` (Claude Code) or `@HOME@` (Codex, replaced with `/Users/<name>` or `/home/<name>`), so nothing depends on the user name.

### Carried over from the old Mac

**Claude Code**: [`agents/claude/settings.json`](agents/claude/settings.json) → `~/.claude/settings.json`

- 14 `Read(...)` deny rules for NovaPay config and secret paths. On the old Mac they were absolute (`//Users/<name>/Projects/Job/NovaPay/**/…`); here they use the home-relative form `~/Projects/Job/NovaPay/**/…`.
- `Bash(git push *)` and `Bash(git commit *)`, unchanged.
- Added, stricter than on the old Mac: `git -C <dir> commit|push` and `git -c <key=value> commit|push`, and the `~/.gitconfig` aliases that commit or push (`git c`, `ca`, `cm`, `cam`, `amend`, `redo`, `this`, `sync`). Without them, installing this repo’s `.gitconfig` would open a way around the old rules.
- Five read-only `allow` rules for the Atlassian MCP server (Jira/Confluence reads), as on the old Mac.
- Preferences, set only when missing: `model: opus`, `effortLevel: xhigh`, `modelSettings` (effort `high` for `claude-opus-5-5`, `claude-sonnet-5-5`, `claude-fable-5-2`, as on the old Mac on 2026-12-03), `theme: auto`.

**Claude Code MCP servers**: [`agents/claude/mcp.json`](agents/claude/mcp.json) → `claude mcp add --scope user`

- `atlassian` (`https://mcp.atlassian.com/v2/mcp`): user scope, as on the old Mac.
- `figma` (`https://mcp.figma.com/mcp`): local scope for the home folder only (`claude mcp add --scope local`, run in `~`), as on the old Mac, so it is not available in other folders. On the old Mac it was also set for one work repo; that repo is not named in this public repo: in it, run `claude mcp add --transport http figma https://mcp.figma.com/mcp` if you need Figma there.
- Remote servers only; sign in with `/mcp` inside Claude Code. `agent-mcp.py` never edits `~/.claude.json` and refuses entries with headers, env values, absolute or `..` folders.

**Codex**: [`agents/codex/config.toml`](agents/codex/config.toml) → `~/.codex/config.toml`

- `default_permissions = "novapay"` and the profile `[permissions.novapay]` (`extends = ":workspace"`) with the same 14 paths set to `deny`.
- Preferences, set only when missing: `model = "gpt-6.1-sol"`, `model_reasoning_effort = "medium"` (the old Mac’s current value), `service_tier = "priority"`.
- [`agents/codex/rules/dotfiles.rules`](agents/codex/rules/dotfiles.rules) → `~/.codex/rules/dotfiles.rules` (listed in `agents/files.toml`) with `forbidden` rules for `git commit`, `git push` and the same aliases. On the old Mac, Codex had no git restrictions at all.
- `glob_scan_max_depth` is Linux-only: on Linux `agent-config.py` sets it to **16** when it is missing (enough for every `**` deny glob under `~/Projects/Job/NovaPay`); on macOS it is never set. A valid value you set (integer ≥ 1) is kept on both systems; on macOS a note says it is ignored there.
- Nothing Linux-specific is applied on macOS: the AppArmor / user-namespace check for bubblewrap is only in `setup-ubuntu.sh`. On macOS Codex sandboxes commands with Seatbelt.

The 14 denied paths, inside any repo under `~/Projects/Job/NovaPay/` (work repos go to `~/Projects/Job/NovaPay/repos/<repo>`):

| Repo                   | Denied                                                                |
| ---------------------- | --------------------------------------------------------------------- |
| `v3`                   | `backend/src/config/**`, `etc/**`, `backend/.env*`                    |
| `documents-renderer`   | `backend/src/config/**`, `etc/**`                                     |
| `novapay-mobile`       | `backend/.env*`, `backend/src/config.ts`, `etc/**`                    |
| `novaclients3`         | `backend/src/config/**`, `etc/**`, `note.md`                          |
| `novaclients2`         | `backend/src/config/**`, `etc/**`                                     |
| `transaction-builder2` | `backend/.env*`                                                       |

### Instructions, hooks, skills and plugins on the old Mac

Checked on 2026-11-10 and again on 2026-12-03, at user level. The same inventory is kept in [`agents/files.toml`](agents/files.toml).

| Component | On the old Mac | Carried over |
| --- | --- | --- |
| Claude `~/.claude/CLAUDE.md`, rules, commands, agents, output styles, keybindings | absent | – |
| Claude hooks | none | – |
| Claude skills | only Anthropic skills synced from the account | no: they return after signing in |
| Claude plugins | one work plugin from a local marketplace inside a work repo, with its own config file | no: it is set up from the work repo (its own setup skill), never from this public repo |
| Claude MCP servers | `atlassian` (user scope), `figma` (local scope: home folder and one work repo) | yes, same scopes: `agents/claude/mcp.json` (the work repo by hand) |
| Codex `~/.codex/AGENTS.md` | exists, empty (0 bytes) | no: nothing in it |
| Codex `AGENTS.override.md`, prompts, hooks, `notify`, MCP servers | absent | – |
| Codex skills and plugins | built-in `.system` skills, curated plugin cache | no |

To carry over an instruction file, hook or skill later: put it under `agents/` and add an entry to `agents/files.toml` (source, target under `.claude/`, `.codex/` or `.agents/`, mode, and `render = true` to turn `@HOME@` into the home path). A hook also needs its entry under `hooks` in `agents/claude/settings.json`, calling `$HOME/.claude/hooks/<name>`.

The upstream author’s global agent instructions (`home/.config/agents/AGENTS.md`, previously linked as `~/.claude/CLAUDE.md` and `~/.codex/AGENTS.md`) were removed, so they never replace yours.

### Not carried over, on purpose

- Auth and state: `~/.claude.json` (account, OAuth, caches), `~/.codex/auth.json`, chat history, sessions, logs, SQLite databases, caches, file history, backups, plugin config files.
- `~/.codex/rules/default.rules`: 30 one-off `allow` approvals collected on the old Mac (specific Docker containers and shell commands). They are permissions, not restrictions, and some embed command-line values.
- Codex `projects.*.trust_level` (old paths) and `[tui]` state. Codex asks again before trusting a project.
- Work plugin settings in `~/.claude/settings.json` (`enabledPlugins`, `extraKnownMarketplaces`) and their tool `allow` rules: they come back when the plugin is set up from the work repo.

### How `agent-config.py` applies them

Everything is planned and checked first. On any problem it prints `STOP: …` with what to fix by hand, exits with code 2 and writes **nothing**.

- `~/.claude/settings.json`: missing permission rules and hooks are appended; existing rules and keys are kept; other keys are set only when absent.
- `~/.codex/config.toml`: `default_permissions = "novapay"` and the profile are enforced; other top-level keys are set only when absent. It stops instead of writing when:
  - something would switch the profile off: `sandbox_mode`, `[sandbox_workspace_write]`, another `default_permissions`, a `[profiles.*]` with any of these, or `features.use_legacy_landlock`. Nothing is removed automatically;
  - the existing profile has a different `extends` (only `description` is updated);
  - an extra entry in the profile, including nested tables such as `":workspace_roots"`, could re-open a protected path: a `read`/`write` grant inside `~/Projects/Job/NovaPay` or on it, a glob that can reach it, a grant on a special root or a relative path, or an unknown non-permission value. Extra `deny` entries and plain broader paths (e.g. `~/Projects`, where Codex documents that a narrower deny still wins) are kept.
  - `glob_scan_max_depth` is a Codex setting in the same table, not an access rule. An existing value is kept when it is an integer ≥ 1 (`true`/`false`, floats and strings are rejected); an invalid value stops the run; a missing one becomes 16 on Linux only. It limits how deep Codex expands the deny globs on Linux, so a low value can leave deeper files outside the deny list.
- Files from `agents/files.toml`: copied only when the target is missing, identical, or was installed by this script and not edited since (hashes in `~/.local/state/dotfiles/agent-files.json`). A file you created or changed stops the run; it is never replaced silently. Names that look like auth, history, logs or caches, and contents that look like keys or tokens, are refused.
- Writes stay inside the home directory and never go through a symlink: a symlinked target or a symlinked directory on the way (inside `~`), including the backup location, stops the run; the link is neither followed nor removed.
- A file is written only when its content changes; the previous version goes to `~/.dotfiles-backup/<timestamp>/`.
- `--check` plans and checks without writing (exit 1 when something would change). `--home DIR` treats `DIR` as home and confines all writes to it; it is a write limit, not a sandbox.

### What the restrictions cover, and what they don’t

`CLAUDE.md` and `AGENTS.md` are instructions, not access control. The limits come from settings, rules and the sandbox, and each has gaps. Run [the checks](#verifying-the-installation-and-the-restrictions) on every new machine.

| Mechanism | Covers | Does not cover |
| --- | --- | --- |
| Claude Code `Read` deny | Read, Grep and Glob tools, `@file` mentions, Bash file commands Claude Code recognizes (`cat`, `head`, `tail`, `sed`, `tee`) and redirections | commands that read without naming the file (`grep -r … .` from a parent folder); scripts and programs that open files themselves (Python, Node, build tools). OS-level blocking needs Claude Code’s sandbox, which is **not** enabled here |
| Claude Code `Bash` deny (git) | the listed forms, also inside `&&`/`;`/`\|` chains, subshells, `$(…)` and behind `timeout`/`nice`/`nohup` | `/usr/bin/git push`, `sh -c '…'`, `bash -c '…'`, `env git push`, other options before the subcommand (`--git-dir=…`, `--no-pager`, `--work-tree=…`), aliases defined elsewhere |
| Codex profile `novapay` | every sandboxed command, scripts included (Seatbelt on macOS; bubblewrap + seccomp on Linux) | sessions started with `--sandbox`, `--full-auto` or `-c sandbox_mode=…`; `sandbox_mode` in other config layers, such as a trusted project’s `.codex/config.toml` or a system config (only `~/.codex/config.toml` is checked); commands you approve to run outside the sandbox; on Linux, files created after Codex started (deny globs are expanded at startup) and hosts where bubblewrap cannot create user namespaces |
| Codex `forbidden` rules | commands starting with `git commit`, `git push` or the listed aliases; simple `&&`/`;`/`\|` chains inside `bash -lc` | `git -C dir push`, `git -c key=value commit`, `/usr/bin/git`, `env git`, scripts with variables, redirects, substitutions or control flow |

## Verifying the installation and the restrictions

Installation (macOS; read-only, also prints whether the agent settings are in sync):

```sh
~/.dotfiles/scripts/setup-macos.sh --report
```

Each stage can be re-run on its own as a check: `./scripts/setup-macos.sh --only node,ruby` reports `✓` for what is already there and installs only what is missing. `./scripts/vscode-setup.sh --check` and `./scripts/agent-mcp.py --check` change nothing.

Restrictions, on both systems, after the setup and signing in to both tools:

```sh
./scripts/verify-agent-restrictions.sh            # static: settings in sync, `codex execpolicy check` decisions, glob_scan_max_depth
./scripts/verify-agent-restrictions.sh canaries   # dummy files in ~/Projects/Job/NovaPay/repos/_restriction-canary
./scripts/verify-agent-restrictions.sh sandbox    # `cat` each dummy file inside the Codex sandbox (profile novapay): denials must be confirmed by the OS
./scripts/verify-agent-restrictions.sh prompts    # what to ask Claude Code and Codex, and the expected answers
./scripts/verify-agent-restrictions.sh cleanup
```

Canary files hold placeholder text only, sit in their own new git repo, and real NovaPay repos are not touched. The `sandbox` mode needs no sign-in and no model call. It first checks that all 15 canary files exist (otherwise it fails and asks to re-run `canaries`), then reads the control file (allowed), so a broken sandbox is not mistaken for a working deny rule. A denied file passes only when `cat` fails with an OS refusal (`Operation not permitted` or `Permission denied`); any other failure, such as `No such file or directory` or an empty successful read, is a FAIL. The static mode also reports `glob_scan_max_depth`: on Linux it must be set (16 by default), on macOS it is not needed; it finds a Python 3.11+ even when `python3` is the system 3.9. On Linux, start Codex sessions only after creating the canaries (deny globs are expanded at startup). `./scripts/agent-config.py --check` shows what would change or what blocks the run, without writing.

On the old Mac (2026-12-03), with a throwaway home directory: `static` passed (10 rule decisions, 3 known gaps) and `sandbox` passed (all files present, control readable, all 14 canary paths refused with `Operation not permitted` by Seatbelt, Codex 0.167.0); with one canary removed, `sandbox` failed as it should.

## Manual steps after the setup

On both systems:

1. Git identity: `git config -f ~/.gitlocal user.name "Name"` and `git config -f ~/.gitlocal user.email "you@example.com"`. Work identity for repos under `~/Projects/Job/`: the same commands with `-f ~/.gitlocal-job` (`~/.gitconfig` includes it there). Neither file is in this repo.
2. GitHub CLI: `gh auth login` (HTTPS). `~/.gitconfig` already uses `gh` as the GitHub credential helper; don’t run `gh auth setup-git`, it would write into this repo’s `home/.gitconfig` through the link.
3. Run `claude` and `codex` once to sign in, then [verify the restrictions](#verifying-the-installation-and-the-restrictions). In Claude Code, sign in to the MCP servers with `/mcp`.
4. SSH and GPG keys: create new ones or copy them by hand; never through this repo.
5. Tmux plugins: start `tmux`, press `Ctrl-a`, then `I`.
6. A [Nerd Font](https://www.nerdfonts.com/) for `eza --icons` and the prompt, selected in the terminal profile (macOS: Fira Code Nerd Font from the Brewfile).
7. Codex: approve trust for NovaPay projects when it asks.
8. Work access (corporate, not automated): VPN client and other managed apps from IT, cloning the work repositories into `~/Projects/Job/NovaPay/repos/`, the work Claude Code plugin from its repo, project `.env` files and configs.

macOS only:

1. Open a new terminal window (or `exec zsh`) so `~/.zshrc` loads Homebrew, nvm and rbenv.
2. Docker Desktop: start it once, accept the terms, allow its privileged helper (CLI links in `/usr/local/bin`) and sign in if needed. Then `./scripts/setup-macos.sh --only docker`.
3. VS Code: sign in to Settings Sync if you use it. When `vscode-setup.sh` reports that your `settings.json` differs from `vscode/settings.json`, merge by hand.
4. Xcode: Apple ID sign-in for `xcodes` during the `xcode` stage (or download the `.xip` yourself: `XCODE_XIP=~/Downloads/Xcode_27.2.xip ./scripts/setup-macos.sh --only xcode`). Signing in to Xcode > Settings > Accounts with the team account (certificates, provisioning) is manual.
5. Android, when needed: install Android Studio yourself (from developer.android.com/studio or `brew install --cask android-studio`), finish its setup wizard (it creates `~/Library/Android/sdk`), install “Android SDK Command-line Tools (latest)”, then `./scripts/setup-macos.sh --only android` with the project’s versions, e.g. `ANDROID_JDK_CASK=zulu@17 ANDROID_SDK_PACKAGES="platforms;android-36 build-tools;36.0.0"`.
6. Project gems: `bundle install` in a project’s `ios/` folder installs what its `Gemfile.lock` pins (e.g. fastlane).

Ubuntu only:

1. Log out and back in (zsh as login shell, group `kvm`).
2. Android: install Android Studio if it is missing, finish its wizard, install “Android SDK Command-line Tools (latest)”, then `./scripts/setup-ubuntu.sh --only android`.
3. Optional: `@nestjs/cli` is a global npm package on the old Mac; install it per Node version only if a project needs it.

## Unknown parameters

These are not guessed; set them once known.

- JDK version, Android SDK platforms, build-tools, NDK and emulator images: nothing Android was installed on the old Mac. Take them from the project (`.java-version`, `android/build.gradle`) and pass `ANDROID_JDK_CASK` / `ANDROID_JDK_PACKAGE` and `ANDROID_SDK_PACKAGES`.
- Yarn flavor per project: classic 1.22 is installed; Yarn Berry projects (`packageManager` field) need `corepack enable` for that Node version.
- Whether Ruby 3.1.2 (past end of life) still builds with the new Mac’s compiler. If not, use a newer Ruby: `RUBY_INSTALL_VERSION=3.3.x ./scripts/setup-macos.sh --only ruby` (the projects’ Gemfiles accept it).
- Whether `xcodebuild -downloadPlatform iOS -buildVersion 26.5` finds the runtime for Xcode 27.2 on the first try (the old Mac has exactly this pair). Fallback: `xcodes runtimes install "iOS 26.5"`.
- Ubuntu: Docker Desktop state and context; availability of optional apt packages (missing ones are skipped and listed at the end).

## Updating

```sh
update
```

Refreshes `sudo`, pulls the latest dotfiles, reruns `./install --except shell`, re-applies the agent settings (or reports why they were not applied), updates `zgen` and Zsh plugins, then on macOS runs `brew update`, `brew upgrade`, installs new Brewfile entries and `brew cleanup`, and on Ubuntu `apt upgrade`. `--except shell` skips the backup step: if a new link target is in the way, Dotbot reports it and leaves the file alone. Run `./install` to back it up and link it. Node.js, Ruby, Xcode and simulator runtimes are not upgraded by `update`.

## Under the hood

> **Note:** You may put your custom settings into `~/.zshlocal`.

### Projects tree

I suggest you to organize project folder as follows:

```txt
~/Projects
├── Forks       # for GitHub fork
├── Job         # for job projects (work repos: Job/NovaPay/repos/<repo>)
├── Playground  # for short-term experiments
└── Repos       # for long-term projects
```

### Aliases

Aliases are going to make your work fast and enjoyable. See code in `$DOTFILES/lib/aliases.zsh`. Here is what's included:

- Aliases from Oh-My-Zsh. See [Oh-My-Zsh Cheatsheet](https://github.com/robbyrussell/oh-my-zsh/wiki/Cheatsheet#commands) for more.
- Easier navigation
  - **`..`** → `cd ..`
  - **`...`** → `cd ../..`
  - **`....`** → `cd ../../..`
  - **`.....`** → `cd ../../../..`
  - **`~`** → `cd ~`
  - **`-`** → `cd -`
- Folders shortcuts
  - **`dl`** → `cd ~/Downloads`
  - **`dt`** → `cd ~/Desktop`
  - **`pj`** → `cd ~/Projects`
  - **`pjr`** → `cd ~/Projects/Repos`
  - **`pjf`** → `cd ~/Projects/Forks`
  - **`pjj`** → `cd ~/Projects/Job`
  - **`pjl`** → `cd ~/Projects/Playground`
- Commands Shortcuts
  - **`e`** → `$EDITOR`
  - **`+x`** → `chmod +x`
  - **`x+`** → `chmod +x`
  - **`reload`** → reload `~/.zshrc`
  - **`clr`** → `clear`
- Open
  - **`open <FILE>`** — open file from terminal (macOS `open`; on Linux OMZ’s `open_command`, i.e. `xdg-open`).
  - **`o <FILE>`** — open file from terminal.
  - **`oo`** — open current folder.
- Misc
  - **`update`** — get updates (Runs `$DOTFILES/scripts/update.sh`).
  - **`bootstrap`** — run machine setup (`$DOTFILES/scripts/setup-macos.sh` on macOS, `setup-ubuntu.sh` on Linux).
  - **`dotfiles`** — jump quickly into dotfiles folder.
  - **`myip`** — my local IP addresses (`ifconfig` on macOS, `ip` on Linux).
  - **`password`** — generate random password, copies it into clipboard and outputs it to terminal.
  - **`path`** — print $PATH in readable view.
  - **`getpage`** — download web page with all assets.
  - **`get`** — download file with original filename.
  - **`git-root`** — jump to the current repo root.
  - **`help`** — use `tldr` when available.
  - **`lg`** — open `lazygit` when available.
  - **`cc`** / **`ccx`** — `claude` / `claude` in `~/Projects/Playground` with `--permission-mode auto`.
  - **`cx`** / **`cxx`** — `codex` / `codex` in `~/Projects/Playground`. `cxx` no longer passes `--full-auto`, which would make Codex ignore the permission profile.

Depending on installed tools, `ls` uses `eza`, `cat` uses `bat`, `cd` uses `zoxide`, and `rm` uses `trash`.

### Android environment

[`lib/android.zsh`](lib/android.zsh) sets `ANDROID_HOME` (default `~/Library/Android/sdk` on macOS, `~/Android/Sdk` on Linux, when it exists), puts `platform-tools`, `emulator` and `cmdline-tools/latest/bin` on `PATH`, and sets `JAVA_HOME` when it is unset: on macOS to an installed JDK (`/usr/libexec/java_home`) or else Android Studio’s bundled JBR, on Linux to Studio’s JBR. Override in `~/.zshlocal`.

### macOS environment

- `~/.zshrc` loads `brew shellenv` first (`/opt/homebrew` on Apple Silicon, `/usr/local` on Intel), so Homebrew tools are on `PATH` before the plugins load, and adds the OMZ `macos` and `brew` plugins. The ssh-agent plugin reads key passphrases from the macOS keychain.
- [`lib/macos.zsh`](lib/macos.zsh) puts `psql` from the keg-only `libpq` and Docker Desktop’s per-user `~/.docker/bin` on `PATH`. It does nothing on Linux.
- [`lib/tools.zsh`](lib/tools.zsh) initializes `rbenv` when it is installed.
- Scripts run with the macOS `/bin/bash` 3.2 and BSD tools (`sed`, `awk`, `readlink`).
- Python: `scripts/agent-config.py` needs 3.11+, but without Homebrew on `PATH` macOS finds the Command Line Tools’ 3.9 first. So `$HOMEBREW_PREFIX/opt/python@3.13/bin` is put first on `PATH` by `~/.zshrc` (every new terminal), `scripts/update.sh` and `scripts/setup-macos.sh`, and `agent-config.py` started by an older Python (from a GUI app, `/usr/bin/python3 …`, a bare `bash`) re-runs itself with Homebrew’s Python 3.13 (or any `python3.11+` on `PATH`).

### Oh-My-Zsh plugins

These OMZ plugins are included:

- [`git`](https://github.com/robbyrussell/oh-my-zsh/tree/master/plugins/git) — git aliases and functions.
- [`history-substring-search`](https://github.com/ohmyzsh/ohmyzsh/tree/master/plugins/history-substring-search) — browser-like history search.
- [`npm`](https://github.com/robbyrussell/oh-my-zsh/tree/master/plugins/npm) — provides completion as well as adding many useful aliases.
- [`yarn`](https://github.com/robbyrussell/oh-my-zsh/tree/master/plugins/yarn) — the same as for `npm`, but for `yarn`
- [`nvm`](https://github.com/robbyrussell/oh-my-zsh/tree/master/plugins/nvm) — auto-sourcing `nvm`, switching versions from `.nvmrc`.
- [`fnm`](https://github.com/ohmyzsh/ohmyzsh/tree/master/plugins/fnm) — `fnm` integration.
- [`pyenv`](https://github.com/ohmyzsh/ohmyzsh/tree/master/plugins/pyenv) — `pyenv` integration.
- [`gh`](https://github.com/ohmyzsh/ohmyzsh/tree/master/plugins/gh) — GitHub CLI aliases and completions.
- [`sudo`](https://github.com/robbyrussell/oh-my-zsh/tree/master/plugins/sudo) — `[Esc] [Esc]` to re-run previous command with sudo.
- [`ssh-agent`](https://github.com/robbyrussell/oh-my-zsh/tree/master/plugins/ssh-agent) — automatically starts ssh-agent to set up and load whichever credentials you want for ssh connections.
- [`gpg-agent`](https://github.com/robbyrussell/oh-my-zsh/tree/master/plugins/gpg-agent) — enables `gpg-agent` if it is not running.
- [`macos`](https://github.com/ohmyzsh/ohmyzsh/tree/master/plugins/macos) and [`brew`](https://github.com/ohmyzsh/ohmyzsh/tree/master/plugins/brew) — macOS only: Finder/Quick Look helpers, Homebrew aliases and completions.
- [`docker`](https://github.com/ohmyzsh/ohmyzsh/tree/master/plugins/docker) and [`docker-compose`](https://github.com/ohmyzsh/ohmyzsh/tree/master/plugins/docker-compose) — Docker helpers.
- [`fzf`](https://github.com/ohmyzsh/ohmyzsh/tree/master/plugins/fzf), [`direnv`](https://github.com/ohmyzsh/ohmyzsh/tree/master/plugins/direnv), [`bun`](https://github.com/ohmyzsh/ohmyzsh/tree/master/plugins/bun), [`deno`](https://github.com/ohmyzsh/ohmyzsh/tree/master/plugins/deno), and more.
- More are listed in `.zshrc` (it's hard to keep the list updated).

### Bin

Dotfiles also include some functions that will make your life easier. See code in [`bin/`](./bin).

- [`git-cleanup`](./bin/git-cleanup) — removes old Git branches and does other cleanup.
- [`git-fork`](./bin/git-fork) — add remote upstream.
- [`git-upstream`](./bin/git-upstream) — sync branch with upstream.
- [`gz`](./bin/gz) — get gzipped file size
- [`n`](./bin/n) — runs given command using binary in `node_modules/.bin` of the current project.
- [`nyan`](./bin/nyan) — print [nyan cat](https://www.youtube.com/watch?v=QH2-TGUlwu4).
- [`password`](./bin/password) — generate a random password, copy it to the clipboard (`pbcopy`, `wl-copy` or `xclip`) and print it.

### Git

> **Note:** Add your git user data and custom settings to `~/.gitlocal`.

#### Configuration

- UI color is `auto`.
- Default branch is `main`.
- Diff colors are:
  - `white bold` for meta information;
  - `cyan bold` for frag;
  - `red bold` for old lines;
  - `green bold` for new lines.
- Default editor is [Vim](http://www.vim.org/) instead of [Vi](http://www.tutorialspoint.com/unix/unix-vi-editor.htm).
- Pager is [`delta`](https://github.com/dandavison/delta) (`git-delta` package).
- GitHub HTTPS credentials come from the GitHub CLI (`gh auth git-credential`).
- `push.default` set as `current`.
- `pull.rebase` set to `true`.
- `push.autoSetupRemote` set to `true`.
- `rerere` enabled for conflict resolution reuse.
- Automatic replacement `git://github.com/`, `gh:`, `github:` addresses as `git@github.com:` for GitHub.
- Automatic replacement `git://gist.github.com/`, `gst:`, `gist:` addresses as `git@gist.github.com:` for Gists.
- User custom settings gets from a `~/.gitlocal` file; repos under `~/Projects/Job/` also read `~/.gitlocal-job` (work identity).

#### Git Aliases

- **`git a`** → `git add` — patch mode for specified files.
- **`git ua`** → `git reset HEAD` — unstage files.
- **`git b`** → `git branch` — list, create, or delete branches.
- **`git c`** → `git commit` — record changes to the repository.
- **`git m`** → `git merge` — merge branches.
- **`git mc`** → `git merge --continue` — continue merge after resolving conflicts.
- **`git co`** → `git checkout` — checkout a branch or paths to the working tree.
- **`git cb`** → `git checkout -b` — create and checkout branch.
- **`git sw`** → `git switch` — switch branches.
- **`git swc`** → `git switch -c` — create and switch branch.
- **`git ap`** → `git add -p` — add file contents to the index.
- **`git ca`** → `git commit -a` — commit with automatically stage files that have been modified and deleted.
- **`git cm`** → `git commit -m` — commit with commit message.
- **`git cam`** → `git commit -am` — add all files and commit with message.
- **`git s`** → `git status -sb` — short status with current branch.
- **`git main`** — go to `main` branch and pull from remote.
- **`git master`** — go to `master` branch and pull from remote.
- **`git develop`** — go to `develop` branch and pull from remote.
- **`git remain`** — fetch latest `main` and merge it into the current branch.
- **`git remaster`** — fetch latest `master` and merge it into the current branch.
- **`git git`** — do not complain about `git git`.
- **`git l`** — commits log with pretty single line format.
- **`git ll`** — log with list of changed files for each commit.
- **`git ignore`** — ignore files: append file to `.gitignore`.
- **`git this`** — initialize, add all files and commit.
- **`git amend`** — amend last commit.
- **`git redo`** — amend last commit with its original message.
- **`git undo`** → `reset --mixed HEAD^` — reset index changes, but not the working tree.
- **`git discard`** → `checkout --` — discard changes.
- **`git contrib`** — list of contributors and how many commits each person has.
- **`git today`** — see how many lines of code you have written today.
- **`git sync`** — pull and push changes from/to remote.
- **`git lazy`** — open `lazygit`.
- **`git-root`** — go to repo root.
- **`git-cleanup [--force]`** — removes old Git branches.
- **`git-fork <original-author>`** — add remote upstream.
- **`git-upstream [branch]`** — sync branch with upstream (defaults to `master`).

Claude Code and Codex are denied the aliases that commit or push (`c`, `ca`, `cm`, `cam`, `amend`, `redo`, `this`, `sync`); see [Claude Code and Codex](#claude-code-and-codex).

## Resources

Resources that I used to make these dotfiles better:

- [GitHub ❤ ~/](http://dotfiles.github.com/)
- [Mathias’s dotfiles](https://github.com/mathiasbynens/dotfiles)

## License

MIT © [Denys Dovhan](https://denysdovhan.com). This fork keeps the original license; scripts taken from other authors keep their headers (Artem Sapegin, sapegin.me).
