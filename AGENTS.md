# Agents Repository Guidelines

## Project Structure & Module Organization

- `home/`: source of symlinked dotfiles (for example `home/.zshrc`, `home/.gitconfig`).
- `lib/`: shared Zsh modules loaded by shell config (`aliases.zsh`, `tools.zsh`, `android.zsh`, `smartdots.zsh`).
- `bin/`: small executable utilities available on PATH (`git-upstream`, `git-cleanup`, `password`).
- `agents/`: Claude Code and Codex settings and restrictions, merged into `~/.claude` and `~/.codex` by `scripts/agent-config.py` (never linked).
- `scripts/`: setup and maintenance scripts (`setup-ubuntu.sh`, `update.sh`, `backup-links.sh`, `agent-config.py`, `verify-agent-restrictions.sh`, `projects.sh`, `zgen.sh`, `tpm.sh`).
- `custom/`: machine- or user-specific overrides and notes.
- `dotbot/`: vendored Dotbot submodule used by `./install` to create links from `install.conf.yaml`.

## Build, Test, and Development Commands

- `./install`: back up conflicting files, apply the explicit links in `install.conf.yaml`, run shell steps.
- `./install --except shell`: relink dotfiles without running shell steps (used during updates).
- `./scripts/setup-ubuntu.sh`: Ubuntu 24.04 setup in stages (`--android`, `--only`, `--skip`).
- `./scripts/update.sh`: pull latest dotfiles, re-apply agent settings, update Zsh plugins and apt packages.
- `./scripts/agent-config.py [--check] [--home DIR]`: merge `agents/` settings into the Claude Code / Codex config files and copy the files listed in `agents/files.toml`; writes nothing if any check fails.
- `./scripts/verify-agent-restrictions.sh [static|canaries|prompts|cleanup]`: check the agent restrictions.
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
- Prefer descriptive function names in scripts: `stage_packages`, `update_dotfiles`.

## Testing Guidelines

- There is no top-level automated test suite for dotfiles changes.
- For script/config changes, validate in a throwaway Ubuntu 24.04 VM. Pointing `HOME` at a temporary directory is not isolation: the scripts still run as the user, with the whole filesystem, network and `sudo`.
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
