import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtemp,mkdir,writeFile,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import path from 'node:path';
import {execFileSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import {run} from '../scripts/spine.mjs';
const script=fileURLToPath(new URL('../scripts/hook.mjs',import.meta.url));
async function fixture(callback){
 const root=await mkdtemp(path.join(tmpdir(),'spine-hook-'));
 try{await mkdir(path.join(root,'.agent'),{recursive:true});
 await writeFile(path.join(root,'.agent','config.yml'),'version: 1\ndev-spine:\n  enabled: true\n  mode: always\n  min_complexity: medium\n  persistence: worktree\n');
 return await callback(root)}finally{await rm(root,{recursive:true,force:true})}
}
function hook(root,hook_event_name,extras={}){
 return execFileSync(process.execPath,[script],{input:JSON.stringify({cwd:root,hook_event_name,...extras}),encoding:'utf8'});
}
test('SessionStart restores persisted context',()=>fixture(async root=>{
 await run({command:'ensure',task:'t1',title:'Ship feature',root});
 await run({command:'open',task:'t1',id:'build',title:'Build',root});
 const out=JSON.parse(hook(root,'SessionStart',{source:'resume'}));
 assert.match(out.hookSpecificOutput.additionalContext,/Active scope: build/);
}));
test('PreCompact never prints context; PostCompact restores it',()=>fixture(async root=>{
 await run({command:'ensure',task:'t1',title:'Ship',root});
 assert.equal(hook(root,'PreCompact',{trigger:'auto'}),'');
 assert.match(JSON.parse(hook(root,'PostCompact',{trigger:'auto'})).hookSpecificOutput.additionalContext,/Goal: Ship/);
}));
test('disabled configuration is silent',()=>fixture(async root=>{
 await run({command:'ensure',task:'t1',title:'Ship',root});
 await writeFile(path.join(root,'.agent','config.yml'),'dev-spine:\n  enabled: false\n');
 assert.equal(hook(root,'SessionStart'),'');
}));
test('ambiguous state does not inject arbitrary task history',()=>fixture(async root=>{
 await run({command:'ensure',task:'a',title:'A',root});
 await run({command:'ensure',task:'b',title:'B',root});
 assert.equal(hook(root,'SessionStart'),'');
}));

test('linked worktree inherits main checkout config but isolates task state',()=>fixture(async root=>{
 const worktree=path.join(path.dirname(root),path.basename(root)+'-worktree');
 const git=(cwd,...args)=>execFileSync('git',args,{cwd,encoding:'utf8',stdio:['ignore','pipe','pipe']});
 try{
  git(root,'init','-q');
  git(root,'-c','user.name=Test','-c','user.email=test@example.org','commit','--allow-empty','-qm','init');
  git(root,'worktree','add','-qb','agent/spine-test',worktree);
  await run({command:'ensure',task:'linked',title:'Worktree task',root:worktree});
  await mkdir(path.join(worktree,'src'));
  const output=hook(path.join(worktree,'src'),'SessionStart');
  assert.match(JSON.parse(output).hookSpecificOutput.additionalContext,/Worktree task/);
  assert.equal(hook(root,'SessionStart'),'');
 }finally{
  try{git(root,'worktree','remove','--force',worktree)}catch{}
 }
}));
test('manual mode restores explicitly created state',()=>fixture(async root=>{
 await writeFile(path.join(root,'.agent','config.yml'),'dev-spine:\n  enabled: true\n  mode: manual\n');
 await run({command:'ensure',task:'manual',title:'Manual task',root});
 const output=hook(root,'SessionStart');
 assert.match(JSON.parse(output).hookSpecificOutput.additionalContext,/Manual task/);
}));
