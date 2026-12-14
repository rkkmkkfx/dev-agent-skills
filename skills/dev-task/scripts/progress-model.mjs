// Pure projections shared by the CLI and Claude's non-Node mod runtime.
export const PHASES = ['Scout', 'Roast', 'Spec', 'Plan', 'Build', 'Verify/UAT', 'Review/Learn', 'Teardown'];
export const validId = value => typeof value === 'string' && /^[a-zA-Z0-9][\w.-]{0,100}$/.test(value);
export function validate(state) {
  if (!state || state.schema !== 1 || !validId(state.task) || typeof state.title !== 'string' ||
      !Number.isInteger(state.revision) || state.revision < 1 || typeof state.updatedAt !== 'string' ||
      !Array.isArray(state.phases) || state.phases.length !== PHASES.length) throw Error('Invalid progress state');
  let active = 0;
  state.phases.forEach((phase, index) => {
    if (phase.name !== PHASES[index] || !['pending', 'running', 'blocked', 'done', 'skipped'].includes(phase.status) ||
        typeof phase.evidence !== 'string' || typeof phase.reason !== 'string') throw Error('Invalid phase');
    if (['running', 'blocked'].includes(phase.status)) active++;
    if (phase.status === 'done' && !phase.evidence.trim()) throw Error('Completion needs evidence');
    if (['blocked', 'skipped'].includes(phase.status) && !phase.reason.trim()) throw Error('Status needs reason');
  });
  if (active > 1) throw Error('Multiple active phases');
  if (!Array.isArray(state.checks) || state.checks.length > 100) throw Error('Invalid checks');
  const names = new Set();
  for (const check of state.checks) {
    if (typeof check.name !== 'string' || !check.name.trim() || names.has(check.name) ||
        !['pending', 'passed', 'failed'].includes(check.status) || typeof check.evidence !== 'string' ||
        (check.status !== 'pending' && !check.evidence.trim())) throw Error('Invalid check');
    names.add(check.name);
  }
  return state;
}
const clean = value => String(value).replace(/[\x00-\x1f\x7f-\x9f]/g, ' ').slice(0, 500);
export function lines(state) {
  validate(state);
  const current = state.phases.find(p => ['running', 'blocked'].includes(p.status));
  return [
    `${clean(state.task)}: ${clean(state.title)}`,
    state.phases.map(p => `${p.name} [${p.status}]`).join(' → '),
    current ? `Current: ${current.name}${current.reason ? ' — ' + clean(current.reason) : ''}` : 'No phase running',
    `Checks: ${state.checks.filter(c => c.status === 'passed').length} passed · ${state.checks.filter(c => c.status === 'failed').length} failed · ${state.checks.filter(c => c.status === 'pending').length} pending`,
    ...state.checks.map(c => `${clean(c.name)}: ${c.status}${c.evidence ? ' — ' + clean(c.evidence) : ''}`),
    `Recorded: ${clean(state.updatedAt)} · revision ${state.revision}`,
    'Recorded status; evidence remains in the handoffs. No activity-based completion.',
  ];
}
export function codex(state) {
  validate(state);
  return {
    explanation: lines(state).slice(2, 4).join('. '),
    plan: state.phases.map(p => ({
      step: p.name + (p.status === 'blocked' ? ` (blocked: ${clean(p.reason)})` : p.status === 'skipped' ? ` (skipped: ${clean(p.reason)})` : ''),
      status: ['done', 'skipped'].includes(p.status) ? 'completed' : ['running', 'blocked'].includes(p.status) ? 'in_progress' : 'pending',
    })),
  };
}
