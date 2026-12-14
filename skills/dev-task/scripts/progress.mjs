#!/usr/bin/env node
import { readFile, writeFile, mkdir, rename, open, unlink } from 'node:fs/promises';
import { randomUUID } from 'node:crypto';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { PHASES, validId, validate, lines, codex } from './progress-model.mjs';
const commands = ['ensure', 'start', 'done', 'block', 'skip', 'check', 'status', 'codex', 'json'];
const required = (value, label) => {
  if (typeof value !== 'string' || !value.trim() || value.length > 2000) throw Error(`${label} required (max 2000 characters)`);
  return value.trim();
};
export async function run(options) {
  if (!commands.includes(options.command)) throw Error('Unknown command');
  if (!validId(options.task)) throw Error('Invalid task ID');
  const file = path.join(path.resolve(options.root || '.'), '.agent/progress', options.task + '.json');
  const readOnly = ['status', 'codex', 'json'].includes(options.command);
  let lock;
  if (!readOnly) {
    await mkdir(path.dirname(file), { recursive: true });
    try { lock = await open(file + '.lock', 'wx', 0o600); }
    catch (error) { if (error.code === 'EEXIST') throw Error('Concurrent writer: progress is locked'); throw error; }
  }
  try {
    let state;
    try { state = validate(JSON.parse(await readFile(file, 'utf8'))); }
    catch (error) { if (error.code !== 'ENOENT') throw error; }
    if (state && state.task !== options.task) throw Error('Task ID mismatch');
    if (options.command === 'ensure') {
      if (state) return lines(state).join('\n') + '\n';
      state = { schema: 1, task: options.task, title: required(options.title, 'Title'), revision: 0,
        updatedAt: '', phases: PHASES.map(name => ({ name, status: 'pending', evidence: '', reason: '' })), checks: [] };
    } else if (!state) throw Error('Progress missing; use ensure first');
    else if (options.command === 'check') {
      const name = required(options.name, 'Check name');
      if (!['pending', 'passed', 'failed'].includes(options.status)) throw Error('Invalid check status');
      const evidence = options.status === 'pending' ? '' : required(options.evidence, 'Check evidence');
      const check = { name, status: options.status, evidence };
      const index = state.checks.findIndex(c => c.name === name);
      if (index < 0) state.checks.push(check); else state.checks[index] = check;
    } else if (!readOnly) {
      const phase = state.phases.find(p => p.name === options.phase);
      if (!phase) throw Error('Unknown phase');
      if (options.command === 'start') {
        if (state.phases.some(p => p !== phase && ['running', 'blocked'].includes(p.status))) throw Error('Finish or skip the current phase first');
        // Rework invalidates downstream completion and verification, preserving evidence in handoffs.
        if (['done', 'skipped'].includes(phase.status)) {
          for (const later of state.phases.slice(state.phases.indexOf(phase) + 1)) {
            later.status = 'pending'; later.reason = ''; later.evidence = '';
          }
          for (const check of state.checks) { check.status = 'pending'; check.evidence = ''; }
        }
        phase.status = 'running'; phase.reason = ''; phase.evidence = '';
      } else if (options.command === 'done') {
        if (phase.status !== 'running') throw Error('Only a running phase can complete');
        if (['Verify/UAT', 'Teardown'].includes(phase.name) && state.checks.some(c => c.status !== 'passed')) throw Error('Checks are not all passed');
        if (phase.name === 'Teardown' && state.phases.some(p => p !== phase && !['done', 'skipped'].includes(p.status))) throw Error('Account for unfinished phases before Teardown completion');
        phase.evidence = required(options.evidence, 'Completion evidence'); phase.status = 'done'; phase.reason = '';
      } else if (options.command === 'block') {
        if (phase.status !== 'running') throw Error('Only a running phase can block');
        phase.reason = required(options.reason, 'Block reason'); phase.status = 'blocked';
      } else if (options.command === 'skip') {
        if (phase.name === 'Teardown') throw Error('Teardown cannot be skipped');
        if (!['pending', 'running', 'blocked'].includes(phase.status)) throw Error('Only unfinished phases can be skipped');
        phase.reason = required(options.reason, 'Skip reason'); phase.status = 'skipped'; phase.evidence = '';
      }
    }
    if (!readOnly) {
      state.revision++; state.updatedAt = new Date().toISOString(); validate(state);
      if (Buffer.byteLength(JSON.stringify(state, null, 2) + '\n') > 131072) throw Error('Progress exceeds display size limit; shorten evidence');
      const temporary = file + '.' + randomUUID() + '.tmp';
      try { await writeFile(temporary, JSON.stringify(state, null, 2) + '\n', { flag: 'wx', mode: 0o600 }); await rename(temporary, file); }
      finally { await unlink(temporary).catch(error => { if (error.code !== 'ENOENT') throw error; }); }
    }
    if (options.command === 'json') return JSON.stringify(state, null, 2) + '\n';
    if (options.command === 'codex') return JSON.stringify(codex(state), null, 2) + '\n';
    return lines(state).join('\n') + '\n';
  } finally { if (lock) { await lock.close(); await unlink(file + '.lock'); } }
}
if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2), options = { command: args[0] };
  const allowed = ['task', 'root', 'title', 'phase', 'reason', 'evidence', 'name', 'status'];
  try {
    for (let i = 1; i < args.length; i += 2) {
      const key = args[i].slice(2);
      if (!args[i].startsWith('--') || !allowed.includes(key) || args[i + 1] === undefined || key in options) throw Error('Expected unique --option value');
      options[key] = args[i + 1];
    }
    process.stdout.write(await run(options));
  } catch (error) { console.error('dev-progress: ' + error.message); process.exitCode = 1; }
}
