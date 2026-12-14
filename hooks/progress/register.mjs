import { validate, lines, validId } from '../../skills/dev-task/scripts/progress-model.mjs';

const PANE = 'dev-progress';
// Read only: never intercept permissions, change calls, or infer phase completion.
async function refresh($, ctx) {
  if (ctx.busy) return;
  ctx.busy = true;
  try {
    const root = await $.session.cwd();
    const roots = [root];
    {
      const entries = await $.fs.list(root + '/.worktrees').catch(() => []);
      for (const entry of entries.slice(0, 32)) {
        if (entry.kind === 'dir' && validId(entry.name)) roots.push(root + '/.worktrees/' + entry.name);
      }
    }
    const found = [];
    let unreadable = false;
    for (const candidate of roots) {
      const files = await $.fs.list(candidate + '/.agent/progress').catch(() => []);
      for (const file of files.slice(0, 32)) {
        if (file.kind !== 'file' || !file.name.endsWith('.json') || !validId(file.name.slice(0, -5))) continue;
        try {
          const state = validate(JSON.parse(await $.fs.read(candidate + '/.agent/progress/' + file.name, { length: 131072 })));
          if (state.task !== file.name.slice(0, -5)) throw Error('Progress task ID mismatch');
          found.push({ state, root: candidate });
        } catch { unreadable = true; }
      }
    }
    // Keep every discovered task labelled; no user command is needed to resolve lanes.
    ctx.snapshots = found;
    ctx.message = unreadable ? 'Some progress data is unavailable. Task updates continue in chat.' : '';
    if (ctx.snapshots.length && ctx.visible && !ctx.opened) {
      ctx.opened = (await $.ui.open({ id: PANE, title: 'Development progress', rows: 16, columns: 72, closeOnEscape: true })).isPlaced;
    }
  } catch {
    ctx.snapshots = [];
    ctx.message = 'Progress display unavailable. Task updates continue in chat.';
  } finally {
    ctx.busy = false;
    try { $.ui.invalidate('ui.render'); } catch { /* Headless/unsupported UI. */ }
  }
}
async function attach($, event, next, ctx) {
  const result = await next(event);
  try {
    if (ctx.visible) { await refresh($, ctx); ctx.timer ??= $.clock.every(2000, () => refresh($, ctx)); }
  } catch { /* Unsupported UI must never fail session startup. */ }
  return result;
}
export function register(on, options) {
  if (options.live_progress === false) return;
  const ctx = { snapshots: [], message: '', timer: undefined, busy: false, visible: true, opened: false };
  on('session.start', async ($, event, next) => attach($, event, next, ctx));
  on('session.attach', async ($, event, next) => attach($, event, next, ctx));
  on('session.detach', async ($, event, next) => {
    ctx.timer?.cancel(); ctx.timer = undefined;
    return next(event);
  });
  on('ui.close', { id: PANE }, async ($, event, next) => {
    const result = await next(event); ctx.opened = false; ctx.visible = false;
    ctx.timer?.cancel(); ctx.timer = undefined; $.ui.invalidate('ui.render'); return result;
  });
  on('ui.render', { component: 'Pane', requestId: PANE }, ($, event, next) => {
    if (!ctx.visible) return next(event);
    const ui = $.ui.resolve(event);
    const rows = ctx.snapshots.length ? ctx.snapshots.flatMap(({state, root}) => [
      ...lines(state), 'Worktree: ' + root, '',
    ]) : [ctx.message || 'Waiting for task progress'];
    if (ctx.message && ctx.snapshots.length) rows.push(ctx.message);
    return h(ui.Box, { flexDirection: 'column' }, ...rows.slice(0, 100).map(text => h(ui.Text, {}, text)),
      ...(rows.length > 100 ? [h(ui.Text, {}, 'Additional task details continue in chat.')] : []));
  });
  on('ui.render', { component: 'AbovePrompt' }, ($, event, next) => {
    if (!ctx.visible || ctx.opened || event.props?.hasSurvey || (!ctx.snapshots.length && !ctx.message)) return next(event);
    const ui = $.ui.resolve(event);
    return h(ui.Text, { wrap: 'truncate' }, ctx.snapshots.length ? ctx.snapshots.map(({state}) => state.task + ': ' + lines(state)[2]).join(' · ') : ctx.message);
  });
}
