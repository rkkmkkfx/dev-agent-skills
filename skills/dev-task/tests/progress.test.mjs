import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, readFile, writeFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { run } from '../scripts/progress.mjs';
import { PHASES } from '../scripts/progress-model.mjs';
import { register } from '../../../hooks/progress/register.mjs';

async function fixture(t) {
  const root = await mkdtemp(path.join(tmpdir(), 'dev progress '));
  t.after(() => rm(root, { recursive: true, force: true }));
  return { root, call: (command, fields = {}) => run({ command, root, task: 'test-task', ...fields }), file: path.join(root, '.agent/progress/test-task.json') };
}
test('durable lifecycle, blocking, checks, and native plan projection', async t => {
  const { call, file } = await fixture(t);
  await call('ensure', { title: 'Progress' });
  const initial = await readFile(file, 'utf8');
  await call('ensure', { title: 'Must not overwrite' });
  assert.equal(await readFile(file, 'utf8'), initial);
  await call('start', { phase: 'Build' });
  await assert.rejects(call('start', { phase: 'Plan' }), /current phase/);
  await assert.rejects(call('done', { phase: 'Build' }), /evidence/);
  await call('block', { phase: 'Build', reason: 'Waiting for dependency' });
  const plan = JSON.parse(await call('codex'));
  assert.equal(plan.plan[4].status, 'in_progress');
  assert.match(plan.plan[4].step, /blocked/);
  await call('start', { phase: 'Build' });
  await call('done', { phase: 'Build', evidence: 'diff reviewed' });
  await call('start', { phase: 'Verify/UAT' });
  await call('check', { name: 'unit tests', status: 'failed', evidence: 'exit 1' });
  await assert.rejects(call('done', { phase: 'Verify/UAT', evidence: 'guess' }), /not all passed/);
  await call('check', { name: 'unit tests', status: 'passed', evidence: 'node --test: exit 0' });
  await call('done', { phase: 'Verify/UAT', evidence: 'UAT recorded in verify.md' });
  const state = JSON.parse(await call('json'));
  assert.equal(state.checks.length, 1);
  assert.equal(state.checks[0].status, 'passed');
  await assert.rejects(call('skip', { phase: 'Teardown', reason: 'no time' }), /cannot be skipped/);
  for (const phase of PHASES.filter(p => !['Build', 'Verify/UAT', 'Teardown'].includes(p))) await call('skip', { phase, reason: 'Abandoned task; retained evidence in handoff' });
  await call('start', { phase: 'Teardown' });
  await call('done', { phase: 'Teardown', evidence: 'worktree cleanup recorded' });
  assert.ok(JSON.parse(await call('codex')).plan.every(p => p.status === 'completed'));
});
test('invalid IDs, corrupt state and concurrent writers preserve data', async t => {
  const { root, call, file } = await fixture(t);
  await assert.rejects(run({ command: 'ensure', task: '../escape', root, title: 'x' }), /Invalid task/);
  await call('ensure', { title: 'x' });
  await writeFile(file + '.lock', '');
  await assert.rejects(call('start', { phase: 'Scout' }), /locked/);
  await rm(file + '.lock');
  await writeFile(file, '{broken');
  await assert.rejects(call('ensure', { title: 'x' }));
  assert.equal(await readFile(file, 'utf8'), '{broken');
  await assert.rejects(call('unknown'), /Unknown command/);
});
test('Claude panel refreshes recorded data, never changes calls, clears stale state', async t => {
  const { call } = await fixture(t);
  await call('ensure', { title: 'A task' });
  let data = await call('json');
  let hasState = false;
  const handlers = [], invalidations = [], opens = [];
  let tick;
  const on = (name, filter, handler) => handlers.push({ name, filter: typeof filter === 'function' ? {} : filter, handler: handler || filter });
  register(on, {});
  const $ = {
    session: { cwd: async () => '/repo' },
    fs: { list: async p => hasState && p.endsWith('/.agent/progress') ? [{ name: 'test-task.json', kind: 'file' }] : [], read: async () => data },
    command: { register: async () => {} },
    clock: { every: (ms, fn) => { tick = fn; return { cancel() { tick = undefined; } }; } },
    ui: { open: async arg => { opens.push(arg); return { isPlaced: true }; }, close: async () => {}, invalidate: site => invalidations.push(site), resolve: () => ({ Box: 'Box', Text: 'Text' }) },
  };
  globalThis.h = (type, props, ...children) => ({ type, props, children });
  t.after(() => { delete globalThis.h; });
  const invoke = (name, filter, event = {}) => handlers.find(x => x.name === name && (!filter || x.filter.component === filter)).handler($, event, async () => ({ untouched: true }));
  assert.deepEqual(await invoke('session.start'), { untouched: true });
  assert.equal(opens.length, 0, 'install/startup needs no existing task');
  hasState = true;
  await tick();
  assert.equal(opens.length, 1, 'panel opens when the agent creates task state, without a user command');
  const render = () => JSON.stringify(handlers.find(x => x.filter.component === 'Pane').handler($, {}, () => null));
  assert.match(render(), /A task/);
  await call('start', { phase: 'Build' }); data = await call('json'); await tick();
  assert.match(render(), /Build \[running\]/);
  data = '{bad'; await tick();
  assert.match(render(), /progress data is unavailable/);
  assert.doesNotMatch(render(), /A task/);
  await invoke('session.detach'); assert.equal(tick, undefined);
  assert.ok(invalidations.length);
  assert.ok(!handlers.some(h => h.name === 'tool.call'), 'UI has no tool interception');
});
test('disabled Claude UI registers nothing', () => {
  register(() => assert.fail('registered disabled module'), { live_progress: false });
});
test('Claude discovers and shows multiple worktrees without user commands', async t => {
  const { call } = await fixture(t);
  await call('ensure', { title: 'Lane A' });
  const data = await call('json');
  const handlers = [];
  let two = false, selected, callback;
  register((name, filter, handler) => handlers.push({ name, filter: typeof filter === 'function' ? {} : filter, handler: handler || filter }), {});
  const $ = {
    session: { cwd: async () => '/repo' },
    fs: {
      list: async p => {
        if (p === '/repo/.worktrees') return [{ name: 'a', kind: 'dir' }, ...(two ? [{ name: 'b', kind: 'dir' }] : [])];
        return p.startsWith('/repo/.worktrees/') && p.endsWith('/.agent/progress') ? [{ name: 'test-task.json', kind: 'file' }] : [];
      },
      read: async p => { selected = p; return data; },
    },
    command: { register: async () => {} },
    clock: { every: (ms, fn) => { callback = fn; return { cancel() { callback = undefined; } }; } },
    ui: { open: async () => ({ isPlaced: false }), close: async () => {}, invalidate: () => {}, resolve: () => ({ Text: 'Text' }) },
  };
  globalThis.h = (type, props, ...children) => ({ type, props, children });
  t.after(() => { delete globalThis.h; });
  await handlers.find(x => x.name === 'session.start').handler($, {}, async () => ({}));
  assert.match(selected, /\.worktrees\/a\//);
  const band = handlers.find(x => x.filter.component === 'AbovePrompt').handler;
  assert.match(JSON.stringify(band($, {}, () => null)), /No phase running/);
  two = true; await callback();
  const pane = handlers.find(x => x.filter.component === 'Pane').handler;
  const rendered = JSON.stringify(pane($, {}, () => null));
  assert.match(rendered, /Worktree: \/repo\/.worktrees\/a/);
  assert.match(rendered, /Worktree: \/repo\/.worktrees\/b/);
  assert.ok(!handlers.some(x => x.name === 'command.run'));
  await handlers.find(x => x.name === 'ui.close').handler($, {}, async () => ({}));
  assert.equal(callback, undefined);
  assert.equal(band($, {}, () => null), null);
});

test('reopening completed work invalidates later completion and passing checks', async t => {
  const { call } = await fixture(t);
  await call('ensure', { title: 'Rework' });
  for (const phase of ['Build', 'Verify/UAT']) {
    await call('start', { phase });
    await call('done', { phase, evidence: 'recorded evidence' });
  }
  await call('check', { name: 'tests', status: 'passed', evidence: 'exit 0' });
  await call('start', { phase: 'Build' });
  const state = JSON.parse(await call('json'));
  assert.equal(state.phases[5].status, 'pending');
  assert.equal(state.phases[5].evidence, '');
  assert.equal(state.checks[0].status, 'pending');
});
