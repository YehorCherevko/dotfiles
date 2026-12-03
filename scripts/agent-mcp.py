#!/usr/bin/env python3
"""Add the MCP servers listed in agents/claude/mcp.json to Claude Code.

Each server is added with `claude mcp add`, so Claude Code writes its own
~/.claude.json (this script never edits that file: it also holds the sign-in
and app state). Two scopes, to keep each server as wide as on the old Mac:

- "scope": "user"   available in every folder;
- "scope": "local"  only when Claude Code runs in one of the folders in
                    "projects" (home-relative: "~" or "~/path"). The command
                    runs in that folder; a missing folder is skipped.

- A server that is missing is added.
- A server with the same name, type and URL is left alone.
- A server with the same name but another configuration is kept and reported.
- Only remote servers (`"type": "http"` or `"sse"`, https URL) without
  headers, env or other values are accepted, so no secret can sit in the repo.
  Sign-in (OAuth) happens later in Claude Code: /mcp.

Usage: agent-mcp.py [--check]
  --check  report only; exit 1 when a server would be added

Exit codes: 0 done or up to date, 1 changes pending (--check), 2 problem.
Works with the Python 3.9 of the macOS Command Line Tools.
"""

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
MANIFEST = REPO / 'agents' / 'claude' / 'mcp.json'
ALLOWED_KEYS = {'type', 'url', 'scope', 'projects'}
ALLOWED_TYPES = {'http', 'sse'}
ALLOWED_SCOPES = {'user', 'local'}


def claude_json():
  config_dir = os.environ.get('CLAUDE_CONFIG_DIR')
  if config_dir:
    return Path(config_dir).expanduser() / '.claude.json'
  return Path.home() / '.claude.json'


def project_dir(entry):
  """Absolute folder for a home-relative "projects" entry, or None if invalid."""
  if entry == '~':
    return Path.home()
  if not entry.startswith('~/'):
    return None
  parts = Path(entry[2:]).parts
  if not parts or '..' in parts or '.' in parts:
    return None
  return Path.home().joinpath(*parts)


def wanted_servers():
  data = json.loads(MANIFEST.read_text(encoding='utf-8'))
  servers = data.get('mcpServers', {})
  problems = []
  for name, config in servers.items():
    extra = set(config) - ALLOWED_KEYS
    if extra:
      problems.append(f'{name}: only {sorted(ALLOWED_KEYS)} are allowed, found {sorted(extra)}')
    if config.get('type') not in ALLOWED_TYPES:
      problems.append(f'{name}: type must be one of {sorted(ALLOWED_TYPES)}')
    if not str(config.get('url', '')).startswith('https://'):
      problems.append(f'{name}: url must start with https://')
    scope = config.get('scope', 'user')
    if scope not in ALLOWED_SCOPES:
      problems.append(f'{name}: scope must be one of {sorted(ALLOWED_SCOPES)}')
    projects = config.get('projects')
    if scope == 'local':
      if not isinstance(projects, list) or not projects:
        problems.append(f'{name}: scope "local" needs a non-empty "projects" list')
      elif any(not isinstance(p, str) or project_dir(p) is None for p in projects):
        problems.append(f'{name}: "projects" entries must be "~" or "~/path"')
    elif projects is not None:
      problems.append(f'{name}: "projects" is only used with scope "local"')
  return servers, problems


def read_state(path):
  if not path.exists():
    return {}
  try:
    data = json.loads(path.read_text(encoding='utf-8') or '{}')
  except json.JSONDecodeError as error:
    raise SystemExit(f'STOP: {path} is not valid JSON ({error}); nothing added') from None
  return data if isinstance(data, dict) else {}


def existing_server(state, name, folder):
  """The server config at user scope (folder None) or local scope of folder."""
  if folder is None:
    servers = state.get('mcpServers') or {}
  else:
    projects = state.get('projects') or {}
    entry = projects.get(str(folder)) or projects.get(os.path.realpath(folder)) or {}
    servers = entry.get('mcpServers') or {}
  return servers.get(name) if isinstance(servers, dict) else None


def main():
  check = '--check' in sys.argv[1:]
  servers, problems = wanted_servers()
  if problems:
    for problem in problems:
      print(f'  STOP: agents/claude/mcp.json: {problem}', file=sys.stderr)
    return 2
  state = read_state(claude_json())
  claude = shutil.which('claude')
  pending, failed = False, False

  print('Claude Code MCP servers')
  for name, config in servers.items():
    scope = config.get('scope', 'user')
    folders = [None] if scope == 'user' else [project_dir(p) for p in config['projects']]
    for folder in folders:
      where = 'user scope' if folder is None else f'local scope, {folder}'
      if folder is not None and not folder.is_dir():
        print(f'  skip   {name} ({where}): folder does not exist')
        continue
      have = existing_server(state, name, folder)
      if have is not None:
        if have.get('type') == config['type'] and have.get('url') == config['url']:
          print(f'  ok     {name} ({where}, {config["url"]})')
        else:
          shown = {k: v for k, v in have.items() if k in ('type', 'url')}
          print(f'  kept   {name} ({where}): yours is {shown}, agents/claude/mcp.json has '
                f'{config["type"]} {config["url"]}. Not changed; remove yours with '
                f'`claude mcp remove --scope {scope} {name}` to use the repo one.')
        continue
      if check:
        print(f'  add    {name} ({where}, {config["url"]})')
        pending = True
        continue
      if not claude:
        print(f'  STOP: claude is not on PATH; cannot add {name}', file=sys.stderr)
        failed = True
        continue
      command = [claude, 'mcp', 'add', '--scope', scope, '--transport', config['type'],
                 name, config['url']]
      result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                              text=True, cwd=str(folder) if folder else None)
      if result.returncode == 0:
        print(f'  added  {name} ({where}, {config["url"]}); sign in from Claude Code with /mcp')
      else:
        print(f'  ERROR  {name} ({where}): {result.stdout.strip()}', file=sys.stderr)
        failed = True

  if failed:
    return 2
  return 1 if pending else 0


if __name__ == '__main__':
  sys.exit(main())
