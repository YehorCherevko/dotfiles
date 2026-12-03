#!/usr/bin/env python3
"""Apply the Claude Code and Codex settings kept in agents/ to this machine.

What is written (nothing else under ~/.claude, ~/.codex or ~/.agents):

- ~/.claude/settings.json: merged. Permission rules and hooks from
  agents/claude/settings.json are added when missing (existing ones are kept);
  other keys are set only when absent.
- ~/.codex/config.toml: merged. `default_permissions` and the
  [permissions.novapay] profile from agents/codex/config.toml are enforced;
  extra entries already in the profile are kept only when they cannot re-open
  a protected path; other top-level keys are set only when absent.
- Files listed in agents/files.toml (instructions, hooks, skills, Codex
  rules): copied. An existing file with other content is replaced only when
  this script installed it and it was not edited since (install record:
  ~/.local/state/dotfiles/agent-files.json). Otherwise the run stops.

Safety:
- Everything is planned and checked first. Any problem stops the run with
  exit code 2 before a single file is written: Codex sandbox settings that
  would switch the profile off, a grant that could re-open a protected path,
  a symbolic link on the way to a target, a file you changed, a file that
  looks like a secret.
- Writes stay inside the home directory (or --home DIR) and never follow or
  remove symbolic links. Replaced files are first copied to
  ~/.dotfiles-backup/<timestamp>/.
- Re-running is a no-op when everything is in place.

Usage: agent-config.py [--check] [--home DIR]
  --check     plan and check only; exit 1 when something would change
  --home DIR  treat DIR as the home directory; all writes are confined to it

Exit codes: 0 done or up to date, 1 changes pending (--check), 2 stopped.
"""

import argparse
import copy
import hashlib
import json
import os
import re
import shutil
import sys
import tempfile
import time
from dataclasses import dataclass
from pathlib import Path, PurePosixPath

# Python 3.11+ that may not be the first `python3` on PATH (macOS: the Command
# Line Tools' 3.9 comes first in shells without Homebrew, e.g. GUI apps).
PYTHON_CANDIDATES = (
  '/opt/homebrew/opt/python@3.13/bin/python3',
  '/usr/local/opt/python@3.13/bin/python3',
  'python3.13', 'python3.12', 'python3.11',
)
REEXEC_MARK = 'DOTFILES_AGENT_CONFIG_REEXEC'


def reexec_with_newer_python():
  """Run this script again with Python 3.11+ when started by an older one."""
  if sys.version_info >= (3, 11) or os.environ.get(REEXEC_MARK):
    return
  for candidate in PYTHON_CANDIDATES:
    path = candidate if os.path.isabs(candidate) else shutil.which(candidate)
    if path and os.access(path, os.X_OK):
      os.environ[REEXEC_MARK] = '1'
      os.execv(path, [path, os.path.abspath(__file__)] + sys.argv[1:])


reexec_with_newer_python()

try:
  import tomllib
except ModuleNotFoundError:  # Python < 3.11 and no newer one found
  tomllib = None

REPO = Path(__file__).resolve().parent.parent
AGENTS = REPO / 'agents'
PROFILE = 'novapay'
MANAGED_TABLES = {('permissions', PROFILE), ('permissions', PROFILE, 'filesystem')}
# Managed profile keys that may differ locally and are simply updated.
UPDATABLE_PROFILE_KEYS = {'description'}
BEGIN = '# >>> dotfiles: managed Codex permission profile (agents/codex/config.toml) >>>'
END = '# <<< dotfiles: managed Codex permission profile <<<'
HEADER = re.compile(r'^\[(?!\[)(.*?)\]\s*(#.*)?$')
ARRAY_HEADER = re.compile(r'^\[\[')
GLOB_CHARS = set('*?[{')
# Codex setting in [permissions.<name>.filesystem], not an access rule: how deep
# deny-read globs are expanded on Linux. Must be an integer >= 1.
DEPTH_KEY = 'glob_scan_max_depth'
# Set on Linux when neither ~/.codex/config.toml nor agents/codex/config.toml
# has a value: deep enough for every ** deny glob under ~/Projects/Job/NovaPay.
# Not set on macOS, where Seatbelt matches the globs itself.
LINUX_DEFAULT_DEPTH = 16

BACKUPS = PurePosixPath('.dotfiles-backup')
INSTALL_RECORD = PurePosixPath('.local/state/dotfiles/agent-files.json')
ALLOWED_TARGET_ROOTS = {'.claude', '.codex', '.agents'}
RESERVED_TARGETS = {
  '.claude/settings.json', '.claude/settings.local.json', '.claude/.credentials.json',
  '.codex/config.toml', '.codex/auth.json', '.codex/rules/default.rules',
}
SENSITIVE_PARTS = {
  'projects', 'sessions', 'session-env', 'shell-snapshots', 'shell_snapshots',
  'file-history', 'cache', 'logs', 'backups', 'plugins', 'ide', 'state',
  'attachments', 'memories', 'todos', 'statsig',
}
SENSITIVE_NAME = re.compile(
  r'(^\.env|auth\.json$|credential|\.pem$|\.key$|^id_(rsa|dsa|ecdsa|ed25519)'
  r'|history|\.log$|\.sqlite|\.db$|\.jsonl$)', re.IGNORECASE)
SECRET_CONTENT = re.compile(
  r'(-----BEGIN [A-Z ]*PRIVATE KEY-----|sk-ant-[A-Za-z0-9_-]{10,}|sk-[A-Za-z0-9_-]{20,}'
  r'|gh[pousr]_[A-Za-z0-9]{20,}|xox[abprs]-[A-Za-z0-9-]{10,}|AKIA[0-9A-Z]{16})')


class Failure(Exception):
  """One or more problems that stop the run before anything is written."""

  def __init__(self, problems):
    self.problems = [problems] if isinstance(problems, str) else list(problems)
    super().__init__('; '.join(self.problems))


@dataclass
class Write:
  path: Path
  text: str
  mode: int
  label: str


def sha256(data):
  return hashlib.sha256(data if isinstance(data, bytes) else data.encode('utf-8')).hexdigest()


def require_tomllib():
  if tomllib is None:
    raise Failure('Python 3.11+ (tomllib) is required')


class Context:
  def __init__(self, home, check):
    self.home = home
    self.check = check
    stamp = time.strftime('%Y%m%d-%H%M%S')
    self.backup_dir = home / BACKUPS / f'{stamp}-{os.getpid()}'
    self.notices = []

  def show(self, path):
    try:
      return '~/' + str(Path(path).relative_to(self.home))
    except ValueError:
      return str(path)

  def check_writable(self, path):
    """Refuse targets outside home, symlinks on the way, and non-files."""
    path = Path(os.path.normpath(path))
    if path == self.home or not path.is_relative_to(self.home):
      raise Failure(f'{path} is outside {self.home}; refusing to write there')
    current = self.home
    for part in path.relative_to(self.home).parts:
      current = current / part
      if current.is_symlink():
        kind = 'file' if current == path else 'directory'
        raise Failure(
          f'{self.show(current)} is a symbolic link to {os.readlink(current)}. '
          f'It is not followed and not removed: replace it with a real {kind} '
          f'by hand (keep its content), then re-run.')
      if current != path and current.exists() and not current.is_dir():
        raise Failure(f'{self.show(current)} is not a directory')
    if path.exists() and not path.is_file():
      raise Failure(f'{self.show(path)} exists but is not a regular file')

  def backup_path(self, path):
    return self.backup_dir / Path(path).relative_to(self.home)

  def make_dirs(self, directory):
    # New directories are private: ~/.claude and ~/.codex later hold history
    # and auth files.
    missing = []
    while not directory.exists():
      missing.append(directory)
      directory = directory.parent
    for item in reversed(missing):
      item.mkdir(mode=0o700)

  def apply(self, write):
    self.check_writable(write.path)  # again, right before writing
    self.make_dirs(write.path.parent)
    if write.path.exists():
      backup = self.backup_path(write.path)
      self.check_writable(backup)
      self.make_dirs(backup.parent)
      os.chmod(self.home / BACKUPS, 0o700)
      shutil.copy2(write.path, backup, follow_symlinks=False)
      print(f'  backup {self.show(backup)}')
    fd, tmp = tempfile.mkstemp(dir=write.path.parent, prefix=f'.{write.path.name}.')
    try:
      with os.fdopen(fd, 'w', encoding='utf-8') as handle:
        handle.write(write.text)
      os.chmod(tmp, write.mode)
      os.replace(tmp, write.path)
    except BaseException:
      Path(tmp).unlink(missing_ok=True)
      raise
    print(f'  wrote  {self.show(write.path)}')


def file_mode(path, default):
  return path.stat().st_mode & 0o777 if path.exists() else default


# ------------------------------------------------------------------------------
# Claude Code settings
# ------------------------------------------------------------------------------

def set_if_absent(target, key, value, changes, prefix=''):
  if key not in target:
    target[key] = copy.deepcopy(value)
    changes.append(f'set {prefix}{key}')
  elif isinstance(target[key], dict) and isinstance(value, dict):
    for sub_key, sub_value in value.items():
      set_if_absent(target[key], sub_key, sub_value, changes, f'{prefix}{key}.')


def merge_claude(current, managed):
  changes = []
  for key, value in managed.items():
    if key not in ('permissions', 'hooks'):
      set_if_absent(current, key, value, changes)
      continue
    section = current.setdefault(key, {})
    if not isinstance(section, dict):
      raise Failure(f'"{key}" in ~/.claude/settings.json is not an object')
    for sub_key, sub_value in value.items():
      if not isinstance(sub_value, list):
        if sub_key not in section:
          section[sub_key] = copy.deepcopy(sub_value)
          changes.append(f'set {key}.{sub_key}')
        continue
      items = section.setdefault(sub_key, [])
      if not isinstance(items, list):
        raise Failure(f'"{key}.{sub_key}" in ~/.claude/settings.json is not a list')
      added = [item for item in sub_value if item not in items]
      items.extend(copy.deepcopy(added))
      if added:
        changes.append(f'{len(added)} added to {key}.{sub_key}')
  return changes


def plan_claude(ctx):
  managed = json.loads((AGENTS / 'claude' / 'settings.json').read_text(encoding='utf-8'))
  path = ctx.home / '.claude' / 'settings.json'
  ctx.check_writable(path)
  current = {}
  if path.exists():
    try:
      current = json.loads(path.read_text(encoding='utf-8') or '{}')
    except json.JSONDecodeError as error:
      raise Failure(f'{ctx.show(path)} is not valid JSON ({error}); fix it by hand') from None
    if not isinstance(current, dict):
      raise Failure(f'{ctx.show(path)} does not contain a JSON object')

  merged = copy.deepcopy(current)
  changes = merge_claude(merged, managed)
  for kind, rules in managed.get('permissions', {}).items():
    if isinstance(rules, list) and any(rule not in merged['permissions'][kind] for rule in rules):
      raise Failure(f'internal error: permissions.{kind} incomplete after merge')

  if merged == current and path.exists():
    return []
  text = json.dumps(merged, indent=2, ensure_ascii=False) + '\n'
  label = ', '.join(changes) or 'create'
  return [Write(path, text, file_mode(path, 0o644), label)]


# ------------------------------------------------------------------------------
# Codex config.toml
# ------------------------------------------------------------------------------

def toml_key(key):
  return key if re.fullmatch(r'[A-Za-z0-9_-]+', key) else json.dumps(key, ensure_ascii=False)


def toml_value(value):
  if isinstance(value, bool):
    return 'true' if value else 'false'
  if isinstance(value, (int, float)):
    return repr(value)
  if isinstance(value, str):
    return json.dumps(value, ensure_ascii=False)
  if isinstance(value, list):
    return '[' + ', '.join(toml_value(item) for item in value) + ']'
  if isinstance(value, dict):
    items = ', '.join(f'{toml_key(k)} = {toml_value(v)}' for k, v in value.items())
    return '{ ' + items + ' }'
  raise Failure(f'cannot rewrite TOML value {value!r}; merge ~/.codex/config.toml by hand')


def header_path(line):
  """Return the key path of a `[table]` header line, or None."""
  match = HEADER.match(line)
  if not match:
    return None
  try:
    node = tomllib.loads(f'[{match.group(1)}]\n')
  except tomllib.TOMLDecodeError:
    return None
  path = []
  while isinstance(node, dict) and len(node) == 1:
    key = next(iter(node))
    path.append(key)
    node = node[key]
  return tuple(path)


def is_header(line):
  return bool(HEADER.match(line) or ARRAY_HEADER.match(line))


def split_managed(lines):
  """Split lines into (kept lines, lines of the managed tables)."""
  kept, managed = [], []
  dropping = False

  def return_trailing_comments():
    # Comments and blank lines right before the next table belong to that
    # table (or to the end of the file), not to the table being dropped.
    tail = []
    while managed and (not managed[-1].strip() or managed[-1].lstrip().startswith('#')):
      tail.insert(0, managed.pop())
    kept.extend(tail)

  for line in lines:
    if is_header(line):
      managed_table = header_path(line) in MANAGED_TABLES
      if dropping and not managed_table:
        return_trailing_comments()
      dropping = managed_table
    (managed if dropping else kept).append(line)
  if dropping:
    return_trailing_comments()
  return kept, managed


def codex_conflicts(data):
  """Settings that would make the novapay profile inactive or unusable."""
  problems = []
  fix = 'Not changed automatically; edit ~/.codex/config.toml by hand and re-run.'
  if 'sandbox_mode' in data:
    problems.append(
      f'sandbox_mode = {data["sandbox_mode"]!r} is set: Codex then uses the legacy '
      f'sandbox settings and ignores default_permissions, so the "{PROFILE}" deny rules '
      f'would be inactive. Remove sandbox_mode. {fix}')
  if 'sandbox_workspace_write' in data:
    problems.append(
      '[sandbox_workspace_write] is a legacy sandbox setting; Codex documents that it must '
      f'not be combined with default_permissions. Remove it. {fix}')
  selected = data.get('default_permissions')
  if selected not in (None, PROFILE):
    problems.append(
      f'default_permissions = {selected!r} selects another profile. It is not replaced '
      f'silently: set it to "{PROFILE}", or move what that profile needs into '
      f'agents/codex/config.toml. {fix}')
  profiles = data.get('profiles', {})
  if isinstance(profiles, dict):
    for name, config in profiles.items():
      if not isinstance(config, dict):
        continue
      if data.get('profile') == name:
        how = f'by default (profile = "{name}")'
      else:
        how = f'with `codex --profile {name}`'
      for key in ('sandbox_mode', 'sandbox_workspace_write'):
        if key in config:
          problems.append(
            f'[profiles.{name}] sets {key}: running Codex {how} ignores the "{PROFILE}" '
            f'deny rules. Remove {key} from that profile. {fix}')
      if config.get('default_permissions') not in (None, PROFILE):
        problems.append(
          f'[profiles.{name}] sets default_permissions = {config["default_permissions"]!r}: '
          f'running Codex {how} would not use "{PROFILE}". {fix}')
  features = data.get('features', {})
  if isinstance(features, dict) and features.get('use_legacy_landlock'):
    problems.append(
      'features.use_legacy_landlock is on: Codex rejects legacy Landlock for '
      f'filesystem-restricted profiles, so "{PROFILE}" could not run. Turn it off. {fix}')
  return problems


def literal_prefix(path):
  """Path components before the first glob character, and whether one exists."""
  parts = []
  for part in PurePosixPath(path).parts:
    if GLOB_CHARS & set(part):
      return PurePosixPath(*parts), True
    parts.append(part)
  return PurePosixPath(*parts), False


def grant_problems(key, value, bases, home, where=''):
  """Why keeping `key = value` could re-open a protected path, if it could."""
  name = f'{where}"{key}"'
  if value == 'deny':
    return []
  if isinstance(value, dict):
    # Nested table, e.g. ":workspace_roots" = { ... }: entries are relative to a
    # root that changes per session, so only denies are provably safe.
    return [
      f'{name} -> "{sub_key}" = {sub_value!r}: relative to {key}, which may be a '
      f'NovaPay repo; whether it re-opens a protected path cannot be determined'
      for sub_key, sub_value in value.items() if sub_value != 'deny']
  if value not in ('read', 'write'):
    return [
      f'{name} = {value!r} is not a read/write/deny entry; its effect on the deny rules '
      f'cannot be determined. Set it in agents/codex/config.toml deliberately instead']
  if key.startswith(':'):
    return [f'{name} = "{value}" grants access to special root {key}; overlap with the '
            f'protected paths cannot be determined']
  if key == '~' or key.startswith('~/'):
    path = PurePosixPath(os.path.normpath(str(home) + key[1:]))
  elif key.startswith('/'):
    path = PurePosixPath(os.path.normpath(key))
  else:
    return [f'{name} = "{value}" is a relative path; it cannot be resolved reliably']
  prefix, has_glob = literal_prefix(path)
  for base in bases:
    if prefix.is_relative_to(base) and prefix != base:
      return [f'{name} = "{value}" is inside the protected {base}: a narrower grant '
              f're-opens what the deny rules close']
    if prefix == base:
      return [f'{name} = "{value}" covers the protected {base} at the same level as the '
              f'deny globs; which one wins is not documented']
    if base.is_relative_to(prefix) and has_glob:
      return [f'{name} = "{value}" is a glob that can match files under {base}; how it '
              f'ranks against the deny globs is not documented']
  # A plain broader path (e.g. ~/Projects) is fine: Codex documents that a
  # narrower deny still applies inside a broader read/write grant.
  return []


def depth_problem(value, where):
  """Message when a glob_scan_max_depth value is invalid, else None."""
  # bool is a subclass of int in Python; `true` must not pass as 1.
  if type(value) is int and value >= 1:
    return None
  return (f'{where}{DEPTH_KEY} = {value!r} is invalid: Codex requires an integer >= 1. '
          f'Fix it in ~/.codex/config.toml (or agents/codex/config.toml) by hand, then re-run.')


def fs_problems(filesystem, wanted_fs, home):
  bases = {literal_prefix(pattern)[0] for pattern in wanted_fs}
  where = f'[permissions.{PROFILE}.filesystem] '
  problems = []
  for key, value in filesystem.items():
    if key == DEPTH_KEY:
      problem = depth_problem(value, where)  # a setting, not an access rule
      if problem:
        problems.append(problem)
      continue
    if key in wanted_fs:
      continue  # managed entry, checked to be "deny"
    problems += grant_problems(key, value, bases, home, where)
  return problems


def plan_codex_config(ctx):
  require_tomllib()
  template = (AGENTS / 'codex' / 'config.toml').read_text(encoding='utf-8')
  wanted = tomllib.loads(template.replace('@HOME@', str(ctx.home)))
  wanted_profile = wanted['permissions'][PROFILE]
  # Access rules only; glob_scan_max_depth is a setting and handled on its own.
  wanted_fs = {k: v for k, v in wanted_profile['filesystem'].items() if k != DEPTH_KEY}
  wanted_depth = wanted_profile['filesystem'].get(DEPTH_KEY)
  if wanted_depth is None and sys.platform.startswith('linux'):
    wanted_depth = LINUX_DEFAULT_DEPTH
  wanted_keys = {k: v for k, v in wanted_profile.items() if k != 'filesystem'}
  preferences = {k: v for k, v in wanted.items() if k not in ('permissions', 'default_permissions')}

  path = ctx.home / '.codex' / 'config.toml'
  ctx.check_writable(path)
  text = path.read_text(encoding='utf-8') if path.exists() else ''
  try:
    current = tomllib.loads(text)
  except tomllib.TOMLDecodeError as error:
    raise Failure(f'{ctx.show(path)} is not valid TOML ({error}); fix it by hand') from None

  problems = codex_conflicts(current)
  if problems:
    raise Failure(problems)

  lines = [line for line in text.splitlines() if line.strip() not in (BEGIN, END)]
  lines, managed_lines = split_managed(lines)
  try:
    old = tomllib.loads('\n'.join(managed_lines) + '\n')
  except tomllib.TOMLDecodeError as error:
    raise Failure(f'cannot read the existing [permissions.{PROFILE}] tables ({error}); '
                  f'merge by hand') from None
  old_profile = old.get('permissions', {}).get(PROFILE, {})
  old_fs = old_profile.get('filesystem', {})

  for key, value in wanted_keys.items():
    if key not in old_profile or old_profile[key] == value:
      continue
    if key in UPDATABLE_PROFILE_KEYS:
      ctx.notices.append(f'permissions.{PROFILE}.{key} updated to {value!r}')
    else:
      problems.append(
        f'[permissions.{PROFILE}] {key} = {old_profile[key]!r} differs from {value!r} in '
        f'agents/codex/config.toml. Not replaced silently: make them match, then re-run.')
  for key, value in old_fs.items():
    if key in wanted_fs and value != 'deny':
      ctx.notices.append(f'"{key}" was {value!r}, now "deny" (stricter)')
  # A valid existing glob_scan_max_depth is kept; the template only fills a gap.
  where = f'[permissions.{PROFILE}.filesystem] '
  if DEPTH_KEY in old_fs:
    depth = old_fs[DEPTH_KEY]
    problem = depth_problem(depth, f'~/.codex/config.toml {where}')
    if sys.platform == 'darwin' and not problem:
      ctx.notices.append(f'{DEPTH_KEY} = {depth!r} kept; it only applies on Linux (ignored on macOS)')
  else:
    depth = wanted_depth
    problem = None if depth is None else depth_problem(depth, f'agents/codex/config.toml {where}')
  if problem:
    problems.append(problem)
  if problems:
    raise Failure(problems)

  # Top-level keys live before the first table header.
  first_table = next((i for i, line in enumerate(lines) if is_header(line)), len(lines))
  root, tables = lines[:first_table], lines[first_table:]
  root = [line for line in root if not re.match(r'\s*default_permissions\s*=', line)]
  head = [f'default_permissions = {toml_value(PROFILE)}  # enforced by ~/.dotfiles/scripts/agent-config.py']
  head += [f'{k} = {toml_value(v)}' for k, v in preferences.items() if k not in current]

  block = [BEGIN, f'[permissions.{PROFILE}]']
  block += [f'{toml_key(k)} = {toml_value(v)}' for k, v in wanted_keys.items()]
  block += [f'{toml_key(k)} = {toml_value(v)}' for k, v in old_profile.items()
            if k != 'filesystem' and k not in wanted_keys]
  block += ['', f'[permissions.{PROFILE}.filesystem]']
  if depth is not None:
    block.append(f'{DEPTH_KEY} = {toml_value(depth)}')
  block += [f'{toml_key(k)} = {toml_value(v)}' for k, v in wanted_fs.items()]
  extra_fs = [k for k in old_fs if k not in wanted_fs and k != DEPTH_KEY]
  if extra_fs:
    block.append('# Added on this machine; kept because it cannot re-open a protected path:')
    block += [f'{toml_key(k)} = {toml_value(old_fs[k])}' for k in extra_fs]
  block.append(END)

  body = '\n'.join(head + root + tables).rstrip('\n')
  new_text = body + '\n\n' + '\n'.join(block) + '\n'

  try:
    merged = tomllib.loads(new_text)
  except tomllib.TOMLDecodeError as error:
    raise Failure(f'merged {ctx.show(path)} would be invalid ({error}); '
                  f'merge agents/codex/config.toml by hand') from None
  profile = merged.get('permissions', {}).get(PROFILE, {})
  filesystem = profile.get('filesystem', {})
  if merged.get('default_permissions') != PROFILE:
    problems.append('internal error: default_permissions not set')
  problems += [f'internal error: {k} not set' for k, v in wanted_keys.items() if profile.get(k) != v]
  problems += [f'internal error: "{k}" not denied' for k in wanted_fs if filesystem.get(k) != 'deny']
  if depth is not None and filesystem.get(DEPTH_KEY) != depth:
    problems.append(f'internal error: {DEPTH_KEY} not kept')
  # Checked on the merged result, so entries kept in their own sections, e.g.
  # [permissions.novapay.filesystem.":workspace_roots"], are covered too.
  problems += fs_problems(filesystem, wanted_fs, ctx.home)
  problems += codex_conflicts(merged)
  if problems:
    raise Failure(problems)

  if merged == current and path.exists():
    return []
  return [Write(path, new_text, file_mode(path, 0o600), 'merge agents/codex/config.toml')]


# ------------------------------------------------------------------------------
# Files listed in agents/files.toml
# ------------------------------------------------------------------------------

def checked_relative(value, field):
  rel = PurePosixPath(str(value))
  if not rel.parts or rel.is_absolute() or '..' in rel.parts or '.' in rel.parts:
    raise Failure(f'agents/files.toml: {field} "{value}" must be a plain relative path')
  return rel


def parse_entry(entry):
  if not isinstance(entry, dict) or 'source' not in entry or 'target' not in entry:
    raise Failure('agents/files.toml: every [[file]] needs "source" and "target"')
  source = checked_relative(entry['source'], 'source')
  target = checked_relative(entry['target'], 'target')
  if target.parts[0] not in ALLOWED_TARGET_ROOTS:
    raise Failure(f'agents/files.toml: target "{target}" must be inside '
                  f'{", ".join(sorted(ALLOWED_TARGET_ROOTS))}')
  if str(target) in RESERVED_TARGETS:
    raise Failure(f'agents/files.toml: target "{target}" is a settings or auth file; '
                  f'it is merged separately or never copied')
  for part in source.parts + target.parts:
    if part in SENSITIVE_PARTS or SENSITIVE_NAME.search(part):
      raise Failure(f'agents/files.toml: "{part}" in {source} -> {target} looks like auth, '
                    f'history, logs or cache; such files are never copied')
  path = AGENTS / source
  if path.is_symlink() or not path.is_file():
    raise Failure(f'agents/{source} is missing or not a regular file')
  try:
    mode = int(str(entry.get('mode', '0644')), 8)
  except ValueError:
    raise Failure(f'agents/files.toml: mode of {source} must be an octal string') from None
  if mode & ~0o777 or mode & 0o022:
    raise Failure(f'agents/files.toml: mode of {source} must not be group/world-writable')
  return source, target, mode, bool(entry.get('render', False))


def plan_files(ctx):
  require_tomllib()
  manifest = tomllib.loads((AGENTS / 'files.toml').read_text(encoding='utf-8'))
  record_path = ctx.home / INSTALL_RECORD
  ctx.check_writable(record_path)
  record = {}
  if record_path.exists():
    try:
      record = json.loads(record_path.read_text(encoding='utf-8'))
    except json.JSONDecodeError:
      raise Failure(f'{ctx.show(record_path)} is not valid JSON; fix or remove it') from None
    if not isinstance(record, dict):
      raise Failure(f'{ctx.show(record_path)} does not contain a JSON object')
  new_record = dict(record)
  writes, problems, seen = [], [], set()

  for entry in manifest.get('file', []):
    try:
      source, target, mode, render = parse_entry(entry)
      dest = ctx.home / target
      ctx.check_writable(dest)
    except Failure as error:
      problems += error.problems
      continue
    if str(target) in seen:
      problems.append(f'agents/files.toml: target "{target}" is listed twice')
      continue
    seen.add(str(target))

    try:
      text = (AGENTS / source).read_text(encoding='utf-8')
    except UnicodeDecodeError:
      problems.append(f'agents/{source} is not UTF-8 text; only text files are supported')
      continue
    if render:
      text = text.replace('@HOME@', str(ctx.home))
    if SECRET_CONTENT.search(text):
      problems.append(f'agents/{source} contains something that looks like a key or token; '
                      f'not copied. Remove it from the repo')
      continue

    key = str(target)
    if dest.exists():
      existing = dest.read_bytes()
      if existing == text.encode('utf-8'):
        new_record[key] = sha256(existing)
        continue
      if record.get(key) != sha256(existing):
        problems.append(
          f'{ctx.show(dest)} already exists with different content (yours, or edited after '
          f'it was installed). Not replaced: compare it with agents/{source}, keep one version '
          f'(copy yours into agents/ or move the file away), then re-run.')
        continue
    writes.append(Write(dest, text, mode, f'from agents/{source}'))
    new_record[key] = sha256(text)

  if problems:
    raise Failure(problems)
  if new_record != record:
    text = json.dumps(new_record, indent=2, sort_keys=True) + '\n'
    writes.append(Write(record_path, text, 0o600, 'install record (hashes of copied files)'))
  return writes


# ------------------------------------------------------------------------------

STEPS = (
  ('Claude Code: ~/.claude/settings.json', plan_claude),
  ('Codex: ~/.codex/config.toml', plan_codex_config),
  ('Files from agents/files.toml', plan_files),
)


def print_problems(problems):
  for problem in problems:
    print(f'  STOP: {problem}', file=sys.stderr)


def main():
  parser = argparse.ArgumentParser(description=__doc__.split('\n', 1)[0])
  parser.add_argument('--check', action='store_true', help='plan and check only')
  parser.add_argument('--home', help='treat this directory as home; writes stay inside it')
  args = parser.parse_args()

  home = Path(args.home).expanduser().resolve() if args.home else Path.home()
  home = Path(os.path.normpath(home))
  if not home.is_dir():
    print(f'ERROR: home directory {home} does not exist', file=sys.stderr)
    return 2
  ctx = Context(home, args.check)
  writes, stopped = [], False

  # 1. Plan and check everything; nothing is written in this phase.
  for title, step in STEPS:
    print(title)
    try:
      planned = step(ctx)
    except Failure as error:
      print_problems(error.problems)
      stopped = True
      continue
    for write in planned:
      print(f'  change {ctx.show(write.path)}: {write.label}')
    if not planned:
      print('  up to date')
    writes += planned

  # 2. Every target and backup location: inside home, no symlinks on the way.
  for write in writes:
    try:
      ctx.check_writable(write.path)
      if write.path.exists():
        ctx.check_writable(ctx.backup_path(write.path))
    except Failure as error:
      print_problems(error.problems)
      stopped = True

  for notice in ctx.notices:
    print(f'NOTE: {notice}')
  if stopped:
    print('Stopped before writing anything. Fix the problems above by hand and re-run.',
          file=sys.stderr)
    return 2
  if args.check:
    return 1 if writes else 0

  # 3. Apply.
  for write in writes:
    try:
      ctx.apply(write)
    except (Failure, OSError) as error:
      print(f'ERROR while writing {ctx.show(write.path)}: {error}', file=sys.stderr)
      print('Files listed as "wrote" above were changed; their previous versions are in '
            f'{ctx.show(ctx.backup_dir)}.', file=sys.stderr)
      return 2
  return 0


if __name__ == '__main__':
  sys.exit(main())
