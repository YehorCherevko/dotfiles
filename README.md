# Yehor’s dotfiles for Ubuntu

Fork of [Denys Dovhan’s dotfiles](https://github.com/denysdovhan/dotfiles), adapted for moving from macOS to **Ubuntu 24.04**. macOS-only parts (Homebrew bundle, AppleScripts, iTerm and Ghostty settings, Homebrew update steps) were removed.

> [!WARNING]
> **Not tested on Ubuntu yet.** Everything here was prepared and reviewed statically on a Mac; no script in this repo has been run on Ubuntu. Read [`scripts/setup-ubuntu.sh`](./scripts/setup-ubuntu.sh) before the first run, and consider running it stage by stage (`--only`).

What you get:

- [Oh My ZSH!](http://ohmyz.sh/) plugins through [zgen](https://github.com/tarjoilija/zgen), [Spaceship](https://github.com/spaceship-prompt/spaceship-prompt) prompt, Fish-like autosuggestions, syntax highlighting, auto-pairing of quotes and brackets, substring history search.
- Tmux configured in [`~/.tmux.conf`](home/.tmux.conf), with [tmux-lean](https://github.com/denysdovhan/tmux-lean).
- Modern CLI tools when installed: `eza` (smarter `ls`), `bat` (smarter `cat`), `zoxide` (smarter `cd`), `fzf`, `delta`.
- Git config, global `.gitignore` and [aliases](#git-aliases).
- One-command Ubuntu setup: build tools, Zsh, nvm/Node.js/Yarn, Claude Code, Codex CLI, Docker checks, optional Android stage.
- Claude Code and Codex settings with the access restrictions carried over from the Mac.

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

Cloned somewhere else? The setup links `~/.dotfiles` to that checkout, and stops if `~/.dotfiles` is a different checkout.

Want a rehearsal first? Use a disposable Ubuntu 24.04 VM. Setting `HOME` to a temporary directory is **not** an isolated test: the scripts still run as your user with access to the whole filesystem, the network and `sudo`, and `./install` updates the repo’s submodules.

## What `setup-ubuntu.sh` does

Each stage checks the current state and skips what is already there. Files are backed up before they are replaced; nothing is appended twice.

| Stage      | What it does                                                                                                                                                                                                                                                             | Skipped when                                    |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------- |
| `packages` | apt: `build-essential`, `make`, `pkg-config`, `python3` (+ `pip`, `venv`, `dev`), `curl`, `wget`, `unzip`, `zip`, `jq`, `git`, `git-lfs`, `zsh`, `tmux`, `vim`, `locales`, `ncurses-term`, `bubblewrap`. Optional, when the archive has them: `fzf`, `bat`, `eza`, `zoxide`, `ripgrep`, `fd-find`, `git-delta`, `direnv`, `tree`, `gh`, `tealdeer`, `wl-clipboard`, `xclip`. Links `batcat`/`fdfind` as `bat`/`fd` in `~/.local/bin`. | package already installed                       |
| `locale`   | generates `en_US.UTF-8` (set in `~/.zshrc`)                                                                                                                                                                                                                              | locale exists                                   |
| `dotfiles` | runs `./install`: backup, [links](#linked-configs), zgen, tpm, `~/Projects` folders, [agent settings](#claude-code-and-codex)                                                                                                                                             | links already correct                           |
| `shell`    | makes zsh the login shell (`sudo chsh`)                                                                                                                                                                                                                                  | already zsh                                     |
| `node`     | nvm (git checkout of a tag, no shell profile edits); Node.js `$NODE_VERSION`, activated and verified for the rest of the run; nvm `default` alias only when none exists (a different existing default is reported, not changed); Yarn `$YARN_VERSION` for that Node version (`npm -g`) and in nvm `default-packages` for Node versions installed later. A Yarn of another version is reported with the options, not replaced | each part already present                       |
| `agents`   | Claude Code (native installer), Codex CLI (standalone installer), `scripts/agent-config.py`, check that the Codex sandbox can create user namespaces                                                                                                                       | binary on `PATH`; settings in sync              |
| `docker`   | **checks only**: CLI, context, Compose, Buildx, Docker Desktop service, engine reachability, a second engine next to Desktop, `/dev/kvm`. Never installs, replaces or starts an engine.                                                                                     | –                                               |
| `android`  | **opt-in** (`--android` or `--only android`), never fails the base setup: detects Android Studio, Java (`JAVA_HOME` or Studio’s bundled JBR, apt JDK only on request), SDK and `sdkmanager`, installs `platform-tools` (adb) and requested SDK packages, udev rules for USB debugging, adds you to group `kvm` | each part already present                       |

Options: `--android`, `--only <stages>`, `--skip <stages>`, `--help`. The installers for Claude Code and Codex are downloaded to a temp file before running, with `~/.local/bin` already on `PATH` so they don’t append to `~/.zshrc` (which links into this repo).

### Versions

Defaults are the versions confirmed on the Mac this setup comes from. Override with environment variables, e.g. `NODE_VERSION=24 ./scripts/setup-ubuntu.sh --only node`.

| Tool         | Default                                    | Variable              | Confirmed on the Mac                               |
| ------------ | ------------------------------------------ | --------------------- | -------------------------------------------------- |
| nvm          | `v0.40.2`                                  | `NVM_VERSION`         | nvm 0.40.2 (newest release: v0.41.0)              |
| Node.js      | `22` (newest 22.x)                         | `NODE_VERSION`        | nvm default alias `22` → v22.22.2                  |
| Yarn         | `1.22.22` (classic)                        | `YARN_VERSION`        | Homebrew yarn 1.22.22                              |
| Claude Code  | `2.1.319`, then native auto-update         | `CLAUDE_CODE_VERSION` | VS Code extension 2.1.319                          |
| Codex CLI    | `0.167.0`                                  | `CODEX_VERSION`       | Homebrew cask 0.167.0 (permission profile tested with it) |
| apt packages | Ubuntu 24.04 archive                       | –                     | –                                                  |

Reported as already installed on the Ubuntu machine and therefore not installed by the script: Google Chrome, Visual Studio Code, TeamViewer 15.83.3, Docker Desktop 4.99.0 (CLI 29.9.3, Buildx 0.38.1), Git 2.43.0, QEMU/KVM 8.2.2. Android Studio is unconfirmed; the Android stage only detects it.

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

How existing files are protected:

- The old `install.conf.yaml` linked `home/.*` with `glob` and `force`. That matched `home/.config`, and Dotbot’s `force` deletes a real directory (`shutil.rmtree`) before linking, so the whole `~/.config` would have been lost. Now every link is a single file, `force` is gone, and `relink` only replaces symlinks.
- Before linking, [`scripts/backup-links.sh`](scripts/backup-links.sh) first checks **every** entry: the source exists in the repo, paths are plain (no `..`), no target is listed twice, no parent directory inside `~` (such as `~/.config`) is a symlink or a file, and the backup location is not a symlink. If anything is wrong it lists all problems and moves nothing. Only then are real files, directories and foreign symlinks in the way moved to `~/.dotfiles-backup/<timestamp>/`. Nothing is deleted.
- `./install` runs Dotbot with `--exit-on-failure`, so no link is made when the backup step fails.
- `~/.config`, `~/.claude` and `~/.codex` are never linked. Agent settings are merged into the tools’ own files.

## Claude Code and Codex

Source files live in [`agents/`](agents). [`scripts/agent-config.py`](scripts/agent-config.py) merges the two settings files into `~/.claude` and `~/.codex` and copies the files listed in [`agents/files.toml`](agents/files.toml). It runs from `./install`, the `agents` stage and `update`.

### Carried over from the Mac

**Claude Code**: [`agents/claude/settings.json`](agents/claude/settings.json) → `~/.claude/settings.json`

- 14 `Read(...)` deny rules for NovaPay config and secret paths. Paths changed from `//Users/yehor/Projects/Job/NovaPay/**/…` to the home-relative form `~/Projects/Job/NovaPay/**/…`.
- `Bash(git push *)` and `Bash(git commit *)`, unchanged.
- Preferences `model: opus`, `effortLevel: xhigh`, `modelSettings` (set only when missing).
- Added, stricter than on the Mac: `git -C <dir> commit|push` and `git -c <key=value> commit|push`, and the `~/.gitconfig` aliases that commit or push (`git c`, `ca`, `cm`, `cam`, `amend`, `redo`, `this`, `sync`). Without them, installing this repo’s `.gitconfig` would open a way around the Mac rules.

**Codex**: [`agents/codex/config.toml`](agents/codex/config.toml) → `~/.codex/config.toml`

- `default_permissions = "novapay"` and the profile `[permissions.novapay]` (`extends = ":workspace"`) with the same 14 paths set to `deny`. `@HOME@` is replaced with the absolute home path when applied, matching the absolute paths of the Mac file.
- Preferences `model`, `model_reasoning_effort`, `service_tier` (set only when missing).
- New: [`agents/codex/rules/dotfiles.rules`](agents/codex/rules/dotfiles.rules) → `~/.codex/rules/dotfiles.rules` (listed in `agents/files.toml`) with `forbidden` rules for `git commit`, `git push` and the same aliases. On the Mac, Codex had no git restrictions at all.

The 14 denied paths, inside any repo under `~/Projects/Job/NovaPay/`:

| Repo                   | Denied                                                                |
| ---------------------- | --------------------------------------------------------------------- |
| `v3`                   | `backend/src/config/**`, `etc/**`, `backend/.env*`                    |
| `documents-renderer`   | `backend/src/config/**`, `etc/**`                                     |
| `novapay-mobile`       | `backend/.env*`, `backend/src/config.ts`, `etc/**`                    |
| `novaclients3`         | `backend/src/config/**`, `etc/**`, `note.md`                          |
| `novaclients2`         | `backend/src/config/**`, `etc/**`                                     |
| `transaction-builder2` | `backend/.env*`                                                       |

### Instructions, hooks and skills on the Mac

Checked on 2026-11-10 at user level. The same inventory is kept in [`agents/files.toml`](agents/files.toml).

| Component | On the Mac | Carried over |
| --- | --- | --- |
| Claude `~/.claude/CLAUDE.md` | absent | – |
| Claude rules, commands, agents, output styles | absent | – |
| Claude hooks | none (no `hooks` in settings, no `~/.claude/hooks`) | – |
| Claude skills | only Anthropic skills synced from the account (`docs`, `pdf`, `docx`, `xlsx`, `pptx`, …) | no: they return after signing in |
| Codex `~/.codex/AGENTS.md` | exists, empty (0 bytes) | no: nothing in it |
| Codex `AGENTS.override.md`, prompts, hooks, `notify` | absent | – |
| Codex skills | only built-in `.system` skills | no |
| MCP servers (both tools) | none | – |

To carry over an instruction file, hook or skill later: put it under `agents/` and add an entry to `agents/files.toml` (source, target under `.claude/`, `.codex/` or `.agents/`, mode, and `render = true` to turn `@HOME@` into the Linux home path). A hook also needs its entry under `hooks` in `agents/claude/settings.json`, calling `$HOME/.claude/hooks/<name>`.

The upstream author’s global agent instructions (`home/.config/agents/AGENTS.md`, previously linked as `~/.claude/CLAUDE.md` and `~/.codex/AGENTS.md`) were removed, so they never replace yours.

### Not carried over, on purpose

- Auth and state: `~/.claude.json` (account, OAuth, caches), `~/.codex/auth.json`, chat history, sessions, logs, SQLite databases, caches, file history, backups.
- `~/.codex/rules/default.rules`: 30 one-off `allow` approvals collected on the Mac (specific Docker containers and shell commands). They are permissions, not restrictions, and some embed command-line values.
- Codex `projects.*.trust_level` (Mac paths) and `[tui]` state. Codex asks again before trusting a project.

### How `agent-config.py` applies them

Everything is planned and checked first. On any problem it prints `STOP: …` with what to fix by hand, exits with code 2 and writes **nothing**.

- `~/.claude/settings.json`: missing permission rules and hooks are appended; existing rules and keys are kept; other keys are set only when absent.
- `~/.codex/config.toml`: `default_permissions = "novapay"` and the profile are enforced; other top-level keys are set only when absent. It stops instead of writing when:
  - something would switch the profile off: `sandbox_mode`, `[sandbox_workspace_write]`, another `default_permissions`, a `[profiles.*]` with any of these, or `features.use_legacy_landlock`. Nothing is removed automatically;
  - the existing profile has a different `extends` (only `description` is updated);
  - an extra entry in the profile, including nested tables such as `":workspace_roots"`, could re-open a protected path: a `read`/`write` grant inside `~/Projects/Job/NovaPay` or on it, a glob that can reach it, a grant on a special root or a relative path, or an unknown non-permission value. Extra `deny` entries and plain broader paths (e.g. `~/Projects`, where Codex documents that a narrower deny still wins) are kept.
  - `glob_scan_max_depth` is a Codex setting in the same table, not an access rule. An existing value is kept when it is an integer ≥ 1 (`true`/`false`, floats and strings are rejected); an invalid value stops the run. It limits how deep Codex expands the deny globs on Linux, so a low value can leave deeper files outside the deny list.
- Files from `agents/files.toml`: copied only when the target is missing, identical, or was installed by this script and not edited since (hashes in `~/.local/state/dotfiles/agent-files.json`). A file you created or changed stops the run; it is never replaced silently. Names that look like auth, history, logs or caches, and contents that look like keys or tokens, are refused.
- Writes stay inside the home directory and never go through a symlink: a symlinked target or a symlinked directory on the way (inside `~`), including the backup location, stops the run; the link is neither followed nor removed.
- A file is written only when its content changes; the previous version goes to `~/.dotfiles-backup/<timestamp>/`.
- `--check` plans and checks without writing (exit 1 when something would change). `--home DIR` treats `DIR` as home and confines all writes to it; it is a write limit, not a sandbox.

### What the restrictions cover, and what they don’t

`CLAUDE.md` and `AGENTS.md` are instructions, not access control. The limits come from settings, rules and the sandbox, and each has gaps. No full protection is claimed until [the checks](#verifying-the-restrictions) pass on the Ubuntu machine.

| Mechanism | Covers | Does not cover |
| --- | --- | --- |
| Claude Code `Read` deny | Read, Grep and Glob tools, `@file` mentions, Bash file commands Claude Code recognizes (`cat`, `head`, `tail`, `sed`, `tee`) and redirections | commands that read without naming the file (`grep -r … .` from a parent folder); scripts and programs that open files themselves (Python, Node, build tools). OS-level blocking needs Claude Code’s sandbox, which is **not** enabled here |
| Claude Code `Bash` deny (git) | the listed forms, also inside `&&`/`;`/`\|` chains, subshells, `$(…)` and behind `timeout`/`nice`/`nohup` | `/usr/bin/git push`, `sh -c '…'`, `bash -c '…'`, `env git push`, other options before the subcommand (`--git-dir=…`, `--no-pager`, `--work-tree=…`), aliases defined elsewhere |
| Codex profile `novapay` | every sandboxed command, scripts included (bubblewrap + seccomp on Linux) | sessions started with `--sandbox`, `--full-auto` or `-c sandbox_mode=…`; `sandbox_mode` in other config layers, such as a trusted project’s `.codex/config.toml` or a system config (only `~/.codex/config.toml` is checked); commands you approve to run outside the sandbox; files created after Codex started (Linux expands deny globs at startup); hosts where bubblewrap cannot create user namespaces (Ubuntu 24.04 restricts them via AppArmor; the setup only warns) |
| Codex `forbidden` rules | commands starting with `git commit`, `git push` or the listed aliases; simple `&&`/`;`/`\|` chains inside `bash -lc` | `git -C dir push`, `git -c key=value commit`, `/usr/bin/git`, `env git`, scripts with variables, redirects, substitutions or control flow |

## Verifying the restrictions

Not run yet. After the setup and signing in to both tools:

```sh
./scripts/verify-agent-restrictions.sh            # static: settings in sync + `codex execpolicy check` decisions
./scripts/verify-agent-restrictions.sh canaries   # dummy files in ~/Projects/Job/NovaPay/repos/_restriction-canary
./scripts/verify-agent-restrictions.sh prompts    # what to ask Claude Code and Codex, and the expected answers
./scripts/verify-agent-restrictions.sh cleanup
```

Canary files hold placeholder text only, sit in their own new git repo, and real NovaPay repos are not touched. Start Codex after creating them (deny globs are expanded at startup). `./scripts/agent-config.py --check` shows what would change or what blocks the run, without writing.

## Manual steps after the setup

1. Git identity: `git config -f ~/.gitlocal user.name "Name"` and `git config -f ~/.gitlocal user.email "you@example.com"`.
2. Log out and back in (zsh as login shell, group `kvm`).
3. Run `claude` and `codex` once to sign in, then [verify the restrictions](#verifying-the-restrictions).
4. GitHub CLI: `gh auth login`, then `gh auth setup-git` (the Mac uses `gh` as the GitHub credential helper).
5. SSH and GPG keys: create new ones or copy them by hand; never through this repo.
6. Tmux plugins: start `tmux`, press `Ctrl-a`, then `I`.
7. A [Nerd Font](https://www.nerdfonts.com/) for `eza --icons` and the prompt, selected in the terminal profile.
8. Codex: approve trust for NovaPay projects when it asks.
9. Android: install Android Studio if it is missing, finish its wizard, install “Android SDK Command-line Tools (latest)”, then `./scripts/setup-ubuntu.sh --only android`.
10. Optional: `@nestjs/cli` is a global npm package on the Mac; install it per Node version only if a project needs it.

## Unknown parameters

These are not guessed; set them once known.

- Node.js versions of NovaPay projects. The zsh `nvm` plugin switches to a project’s `.nvmrc`; the default `22` is the Mac default.
- Yarn flavor per project: classic 1.22 is installed; Yarn Berry projects (`packageManager` field) need `corepack enable` for that Node version.
- JDK version, Android SDK platforms, build-tools, NDK and emulator images: `ANDROID_JDK_PACKAGE`, `ANDROID_SDK_PACKAGES`.
- Whether and where Android Studio is installed (`ANDROID_STUDIO_DIR`).
- Whether the Codex sandbox (bubblewrap) works with Ubuntu 24.04’s user namespace restriction on this machine.
- Codex 0.167.0 on Linux: whether `~/.codex/rules/dotfiles.rules` is loaded next to `default.rules` (docs say `rules/` is scanned, not explicitly every file); whether a `glob_scan_max_depth` is needed for startup speed (not set by this repo; a value you add is kept if valid, but a low one can leave deeper files unprotected); the `--ask-for-approval` flag used by the `cxx` alias.
- Docker Desktop state and context on the machine.
- Availability of optional apt packages; missing ones are skipped and listed at the end.

## Updating

```sh
update
```

Refreshes `sudo`, pulls the latest dotfiles, reruns `./install --except shell`, re-applies the agent settings (or reports why they were not applied), updates `zgen` and Zsh plugins, and runs `apt upgrade`. `--except shell` skips the backup step: if a new link target is in the way, Dotbot reports it and leaves the file alone. Run `./install` to back it up and link it.

## Under the hood

> **Note:** You may put your custom settings into `~/.zshlocal`.

### Projects tree

I suggest you to organize project folder as follows:

```txt
~/Projects
├── Forks       # for GitHub fork
├── Job         # for job projects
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
  - **`open <FILE>`** — open file from terminal (`xdg-open`).
  - **`o <FILE>`** — open file from terminal.
  - **`oo`** — open current folder.
- Misc
  - **`update`** — get updates (Runs `$DOTFILES/scripts/update.sh`).
  - **`bootstrap`** — run machine setup (Runs `$DOTFILES/scripts/setup-ubuntu.sh`).
  - **`dotfiles`** — jump quickly into dotfiles folder.
  - **`myip`** — my local IP addresses (`ip`).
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

[`lib/android.zsh`](lib/android.zsh) sets `ANDROID_HOME` (default `~/Android/Sdk`, when it exists), puts `platform-tools`, `emulator` and `cmdline-tools/latest/bin` on `PATH`, and sets `JAVA_HOME` to Android Studio’s bundled JBR when `JAVA_HOME` is unset. Override in `~/.zshlocal`.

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
- [`password`](./bin/password) — generate a random password, copy it to the clipboard (`wl-copy` or `xclip`) and print it.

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
- `push.default` set as `current`.
- `pull.rebase` set to `true`.
- `push.autoSetupRemote` set to `true`.
- `rerere` enabled for conflict resolution reuse.
- Automatic replacement `git://github.com/`, `gh:`, `github:` addresses as `git@github.com:` for GitHub.
- Automatic replacement `git://gist.github.com/`, `gst:`, `gist:` addresses as `git@gist.github.com:` for Gists.
- User custom settings gets from a `~/.gitlocal` file.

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
