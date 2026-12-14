#!/usr/bin/env python3
"""Run the shipped Stop and UserPromptSubmit commands against a disposable repository."""
import json
import os
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
manifest = json.loads((root / '.codex-plugin/plugin.json').read_text())
claude = json.loads((root / '.claude-plugin/plugin.json').read_text())
marketplace = json.loads((root / '.claude-plugin/marketplace.json').read_text())
assert manifest['version'] == claude['version'] == marketplace['plugins'][0]['version']
assert manifest['skills'] == ['./skills/']
assert manifest['hooks'] == './hooks/codex.json'
claude_hooks = json.loads((root / 'hooks/hooks.json').read_text())
assert claude_hooks['modules'] == ['./progress/register.mjs']
assert 'modules' not in json.loads((root / manifest['hooks']).read_text())
# Claude Code auto-loads hooks/hooks.json. Re-listing it in the manifest
# is a duplicate-file error and the plugin fails to load any hooks.
assert 'hooks' not in claude
hooks = json.loads((root / manifest['hooks']).read_text())['hooks']
assert hooks == claude_hooks['hooks'], 'portable hooks must stay in sync'
assert set(hooks) == {'Stop', 'UserPromptSubmit', 'SessionStart', 'PreCompact', 'PostCompact'}
for event in ('SessionStart', 'PreCompact', 'PostCompact'):
    assert hooks[event][0]['hooks'][0]['type'] == 'command'
    assert 'dev-spine/scripts/hook.mjs' in hooks[event][0]['hooks'][0]['command']

stop = hooks['Stop'][0]['hooks'][0]
assert stop['type'] == 'command'
assert stop['timeout'] == 30

submit = hooks['UserPromptSubmit'][0]['hooks'][0]
assert submit['type'] == 'command'
assert submit['timeout'] == 10
assert 'on-prompt-submit.sh' in submit['command']

with tempfile.TemporaryDirectory(prefix='dev-learn hook ') as tmp:
    repo = Path(tmp) / 'repo'
    repo.mkdir()
    # Exercise plugin paths containing spaces, independently of the checkout path.
    plugin = Path(tmp) / 'plugin path'
    plugin.symlink_to(root, target_is_directory=True)
    env = dict(os.environ, CLAUDE_PLUGIN_ROOT=str(plugin))

    def run(*args):
        return subprocess.run(args, cwd=repo, env=env, check=True,
                              capture_output=True, text=True)

    def stop_hook():
        subprocess.run(['bash', '-c', stop['command']], cwd=repo, env=env,
                       input='{"hook_event_name":"Stop"}', text=True,
                       check=True, capture_output=True, timeout=30)

    def submit_hook(payload):
        return subprocess.run(['bash', '-c', submit['command']], cwd=repo, env=env,
                              input=payload, text=True, check=True,
                              capture_output=True, timeout=10)

    stop_hook()  # Outside git: no-op.
    assert not (repo / '.agent').exists()
    run('git', 'init', '-q')
    run('git', '-c', 'user.name=Test', '-c', 'user.email=test@example.invalid',
        '-c', 'commit.gpgsign=false', 'commit', '--allow-empty', '-qm', 'feat: initial')
    stop_hook()  # Git repo that never opted in: the hook must leave no trace.
    assert not (repo / '.agent').exists(), 'Stop hook wrote to a repo without .agent/config.yml'
    (repo / '.agent').mkdir()
    (repo / '.agent/config.yml').write_text('')
    stop_hook()
    observations = repo / '.agent/observations.jsonl'
    first = observations.read_text()
    assert len(first.splitlines()) == 1
    assert json.loads(first)['commit_convention'] == 'conventional'
    assert (repo / '.agent/state.md').is_file()
    stop_hook()
    assert observations.read_text() == first, 'duplicate capture on unchanged HEAD'

    tagged = submit_hook('{"hook_event_name":"UserPromptSubmit","prompt":"[web] [bug] Fix foo"}')
    data = json.loads(tagged.stdout)
    ctx = data['hookSpecificOutput']['additionalContext']
    assert data['hookSpecificOutput']['hookEventName'] == 'UserPromptSubmit'
    assert 'Tagged task detected: [web] [bug]' in ctx
    assert 'Do not rewrite the raw request.' in ctx
    assert (plugin / 'skills/dev-task/SKILL.md').as_posix() in ctx.replace('\\', '/')
    untagged = submit_hook('{"prompt":"hello without tags"}')
    assert untagged.stdout == '', untagged.stdout

print('plugin Stop + UserPromptSubmit hooks: PASS')
