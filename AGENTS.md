# Agents Repository Guidelines

## Project Structure & Module Organization

- `home/`: source of symlinked dotfiles (for example `home/.zshrc`, `home/.gitconfig`), shared by macOS and Linux; OS differences are handled with `$OSTYPE` checks inside the files.
- `lib/`: shared Zsh modules loaded by shell config (`aliases.zsh`, `tools.zsh`, `android.zsh`, `macos.zsh`, `smartdots.zsh`).
- `Brewfile`: macOS Homebrew packages and apps, installed by `scripts/setup-macos.sh`.
- `vscode/`: VS Code extension list and user settings, applied by `scripts/vscode-setup.sh` (copied, never linked).
- `bin/`: small executable utilities available on PATH (`git-upstream`, `git-cleanup`, `password`).
- `agents/`: Claude Code and Codex settings and restrictions, merged into `~/.claude` and `~/.codex` by `scripts/agent-config.py` (never linked); Claude Code MCP servers in `agents/claude/mcp.json`, added by `scripts/agent-mcp.py`.
- `scripts/`: setup and maintenance scripts (`bootstrap-macos.sh`, `setup-macos.sh`, `setup-ubuntu.sh`, `update.sh`, `backup-links.sh`, `agent-config.py`, `agent-mcp.py`, `vscode-setup.sh`, `verify-agent-restrictions.sh`, `projects.sh`, `zgen.sh`, `tpm.sh`).
- `custom/`: machine- or user-specific overrides and notes.
- `dotbot/`: vendored Dotbot submodule used by `./install` to create links from `install.conf.yaml`.

## Build, Test, and Development Commands

- `./install`: back up conflicting files, apply the explicit links in `install.conf.yaml`, run shell steps.
- `./install --except shell`: relink dotfiles without running shell steps (used during updates).
- `./scripts/bootstrap-macos.sh`: new Mac entry point: Command Line Tools, clone to `~/.dotfiles`, then `setup-macos.sh`.
- `./scripts/setup-macos.sh`: macOS (Apple Silicon) setup in stages (`--xcode`, `--ios`, `--android`, `--mobile`, `--only`, `--skip`, `--report`).
- `./scripts/setup-ubuntu.sh`: Ubuntu 24.04 setup in stages (`--android`, `--only`, `--skip`).
- `./scripts/update.sh`: pull latest dotfiles, re-apply agent settings, update Zsh plugins and Homebrew (macOS) or apt (Ubuntu) packages.
- `./scripts/agent-mcp.py [--check]`: add the MCP servers from `agents/claude/mcp.json` with `claude mcp add --scope user`.
- `./scripts/vscode-setup.sh [--check]`: install VS Code extensions, copy settings when none exist.
- `./scripts/agent-config.py [--check] [--home DIR]`: merge `agents/` settings into the Claude Code / Codex config files and copy the files listed in `agents/files.toml`; writes nothing if any check fails.
- `./scripts/verify-agent-restrictions.sh [static|canaries|sandbox|prompts|cleanup]`: check the agent restrictions (macOS and Linux).
- `./scripts/projects.sh`: create `~/Projects/{Repos,Forks,Job,Playground}`.
- `./scripts/zgen.sh`: clone or update `~/.zgen` plugin manager.

## Safety Rules for Links and Agent Settings

- Link single files in `install.conf.yaml`, one `~/target: source` per line. Never use `force`, and never link whole `~/.config`, `~/.claude` or `~/.codex`.
- Do not weaken entries in `agents/` (deny rules, `default_permissions`, forbidden rules) without the owner asking for it.
- Never put tokens, auth files, `.env` files, chat history or logs into this repository.

## Workflow

- `README.md` should always be up-to-date with the codebase.
- When changes made to configuration in `home`, `bin` or `lib`, keep `README.md` updated to reflect these changes.

## Coding Style & Naming Conventions

- Follow `.editorconfig`: UTF-8, LF endings, final newline, spaces with 2-space indent by default.
- Python files use 2-space indentation.
- Prettier config enforces single quotes (`.prettierrc`).
- Keep shell scripts POSIX/Bash-friendly, executable, and lowercase-named (for example `scripts/update.sh`).
- Scripts that run on macOS must work with `/bin/bash` 3.2 (no associative arrays, `mapfile`, `${var,,}` or `inherit_errexit`; guard empty arrays under `set -u`) and with BSD `sed`/`awk` (no `sed -i` without a suffix argument, no GNU-only flags). Python run before Homebrew exists (`agent-mcp.py`) must work with Python 3.9.
- Prefer descriptive function names in scripts: `stage_packages`, `update_dotfiles`.

## Testing Guidelines

- There is no top-level automated test suite for dotfiles changes.
- For script/config changes, validate in a throwaway Ubuntu 24.04 VM or macOS VM / new macOS user account. Pointing `HOME` at a temporary directory is not isolation: the scripts still run as the user, with the whole filesystem, network and `sudo`.
- Read-only checks: `bash -n` (with `/bin/bash` on macOS), `zsh -n` for `home/.zshrc` and `lib/*.zsh`, `./scripts/setup-macos.sh --report`, `--check` of `agent-config.py`, `agent-mcp.py` and `vscode-setup.sh`, `./scripts/backup-links.sh --dry-run`.
- `./scripts/agent-config.py --check` plans and checks without writing; it stops (exit 2) on conflicts instead of resolving them.

## Commit & Pull Request Guidelines

- Match existing history: Conventional Commit style, e.g. `feat(zshrc): ...`, `fix: ...`, `chore: ...`, `refactor: ...`.
- Keep commits focused by area (`zsh`, `gitconfig`, `agents`, `scripts`).
- PRs should include:
  - clear summary of behavior changes,
  - related issue/context,
  - before/after snippets for prompt, alias, or terminal UX updates,
  - manual verification steps executed.

## Security & Configuration Tips

- Never commit machine-specific secrets; keep identity in `~/.gitlocal` and shell overrides in `~/.zshlocal`.
- Review `install.conf.yaml` carefully before adding new links that target home-directory files.
