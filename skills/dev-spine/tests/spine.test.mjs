import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtemp,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import path from 'node:path';
import {run} from '../scripts/spine.mjs';

test('nested scopes and context projection',async()=>{
 const root=await mkdtemp(path.join(tmpdir(),'dev-spine-'));
 try{
  await run({command:'init',task:'t1',title:'Ship',root});
  await run({command:'open',task:'t1',id:'build',title:'Build',root});
  await run({command:'open',task:'t1',id:'api',title:'API',root});
  await assert.rejects(run({command:'close',task:'t1',id:'build',summary:'Done',root}),/Only active/);
  await run({command:'close',task:'t1',id:'api',summary:'Tests exit 0',root});
  assert.match(await run({command:'context',task:'t1',root}),/Result: Tests exit 0/);
  await run({command:'close',task:'t1',id:'build',summary:'Done',root});
  assert.match(await run({command:'context',task:'t1',root}),/Active scope: \(none\)/);
 }finally{await rm(root,{recursive:true,force:true})}
});
test('reject traversal and duplicate scopes',async()=>{
 const root=await mkdtemp(path.join(tmpdir(),'dev-spine-'));
 try{
  await assert.rejects(run({command:'init',task:'../bad',title:'Bad',root}),/Invalid ID/);
  await run({command:'init',task:'ok',title:'Good',root});
  await run({command:'open',task:'ok',id:'one',title:'One',root});
  await assert.rejects(run({command:'open',task:'ok',id:'one',title:'One',root}),/Duplicate/);
 }finally{await rm(root,{recursive:true,force:true})}
});

async function fixture(fn) {
 const root=await mkdtemp(path.join(tmpdir(),'dev-spine-'));
 try { return await fn(root); } finally { await rm(root,{recursive:true,force:true}); }
}
test('missing task, invalid commands, missing required fields',()=>fixture(async root=>{
 await assert.rejects(run({command:'status',task:'missing',root}),/missing or invalid/);
 await assert.rejects(run({command:'init',task:'x',title:' ',root}),/Title required/);
 await run({command:'init',task:'x',title:'Goal',root});
 await assert.rejects(run({command:'init',task:'x',title:'Again',root}),/Task exists/);
 await assert.rejects(run({command:'bogus',task:'x',root}),/Unknown command/);
 await assert.rejects(run({command:'open',task:'x',id:'s',title:' ',root}),/Title required/);
 await assert.rejects(run({command:'open',task:'x',id:'../x',title:'bad',root}),/Invalid ID/);
 await assert.rejects(run({command:'close',task:'x',root}),/Invalid ID/);
 await run({command:'open',task:'x',id:'s',title:'Scope',root});
 await assert.rejects(run({command:'close',task:'x',id:'s',summary:'  ',root}),/Summary required/);
 await assert.rejects(run({command:'block',task:'x',id:'s',reason:' ',root}),/Reason required/);
 assert.equal(JSON.parse(await run({command:'status',task:'x',root})).active,'s');
}));
test('blocked child resumes under parent and clears blocker',()=>fixture(async root=>{
 const o={task:'blocked',root};
 await run({command:'init',...o,title:'Ship'});
 await run({command:'open',...o,id:'parent',title:'Parent'});
 await run({command:'open',...o,id:'child',title:'Child'});
 await run({command:'block',...o,id:'child',reason:'Need dependency'});
 assert.match(await run({command:'context',...o}),/Blocker: Need dependency/);
 assert.equal(JSON.parse(await run({command:'status',...o})).active,'parent');
 await run({command:'resume',...o,id:'child'});
 assert.doesNotMatch(await run({command:'context',...o}),/Blocker:/);
 await run({command:'close',...o,id:'child',summary:'Resolved'});
 assert.match(await run({command:'context',...o}),/Result: Resolved/);
}));
test('root blocker resumes, but closed or active scopes cannot resume',()=>fixture(async root=>{
 const o={task:'root-block',root};
 await run({command:'init',...o,title:'Goal'});
 await run({command:'open',...o,id:'root',title:'Root'});
 await assert.rejects(run({command:'resume',...o,id:'root'}),/Only blocked/);
 await run({command:'block',...o,reason:'External issue'});
 await run({command:'resume',...o,id:'root'});
 await run({command:'close',...o,summary:'Fixed'});
 await assert.rejects(run({command:'resume',...o,id:'root'}),/Only blocked/);
}));
test('cannot resume blocked sibling while another scope active',()=>fixture(async root=>{
 const o={task:'siblings',root};
 await run({command:'init',...o,title:'Goal'});
 await run({command:'open',...o,id:'one',title:'One'});
 await run({command:'block',...o,reason:'Blocked'});
 await run({command:'open',...o,id:'two',title:'Two'});
 await assert.rejects(run({command:'resume',...o,id:'one'}),/parent to be the active scope/);
}));
test('explicit invalid parent and active-parent restrictions',()=>fixture(async root=>{
 const o={task:'parents',root};
 await run({command:'init',...o,title:'Goal'});
 await assert.rejects(run({command:'open',...o,id:'child',parent:'unknown',title:'Child'}),/Unknown scope/);
 await run({command:'open',...o,id:'root',title:'Root'});
 await run({command:'open',...o,id:'child',title:'Child'});
 await assert.rejects(run({command:'open',...o,id:'sibling',parent:'root',title:'Sibling'}),/Parent must be current/);
 await run({command:'close',...o,summary:'Done'});
 await run({command:'close',...o,summary:'Done'});
 await assert.rejects(run({command:'open',...o,id:'other',parent:'root',title:'Other'}),/Parent not active/);
}));
test('isolates task state and persists across calls',()=>fixture(async root=>{
 await run({command:'init',task:'a',title:'A',root});
 await run({command:'init',task:'b',title:'B',root});
 await run({command:'open',task:'a',id:'x',title:'X',root});
 assert.match(await run({command:'context',task:'a',root}),/x: X/);
 assert.doesNotMatch(await run({command:'context',task:'b',root}),/x: X/);
 assert.equal(JSON.parse(await run({command:'status',task:'a',root})).scopes,1);
 assert.equal(JSON.parse(await run({command:'status',task:'b',root})).scopes,0);
}));
test('malformed and incompatible persisted state is rejected',()=>fixture(async root=>{
 const {mkdir,writeFile}=await import('node:fs/promises');
 const dir=path.join(root,'.agent','spine');
 await mkdir(dir,{recursive:true});
 await writeFile(path.join(dir,'bad.json'),'{invalid json');
 await assert.rejects(run({command:'context',task:'bad',root}),SyntaxError);
 await writeFile(path.join(dir,'bad.json'),JSON.stringify({schema:2,task:'bad',nodes:[]}));
 await assert.rejects(run({command:'context',task:'bad',root}),/missing or invalid/);
}));
test('CLI runs and supports read-only context output',()=>fixture(async root=>{
 const {execFileSync}=await import('node:child_process');
 const {fileURLToPath}=await import('node:url');
 const bin=fileURLToPath(new URL('../scripts/spine.mjs',import.meta.url));
 const invoke=(...a)=>execFileSync(process.execPath,[bin,...a,'--root',root],{encoding:'utf8'});
 assert.match(invoke('init','--task','cli','--title','CLI task'),/Goal: CLI task/);
 assert.match(invoke('open','--task','cli','--id','unit','--title','Build'),/unit: Build/);
 assert.equal(JSON.parse(invoke('status','--task','cli')).active,'unit');
 assert.match(invoke('close','--task','cli','--summary','Done'),/Result: Done/);
}));

test('ensure creates once without resetting state',()=>fixture(async root=>{
 const o={task:'ensure-task',root,title:'Original'};
 await run({command:'ensure',...o});
 await run({command:'open',task:o.task,root,id:'build',title:'Build'});
 assert.match(await run({command:'ensure',...o,title:'Replaced'}),/Goal: Original/);
 assert.equal(JSON.parse(await run({command:'status',task:o.task,root})).active,'build');
}));
test('persisted cycle and broken active pointer are rejected',()=>fixture(async root=>{
 const {mkdir,writeFile}=await import('node:fs/promises');
 const dir=path.join(root,'.agent','spine');await mkdir(dir,{recursive:true});
 const file=path.join(dir,'bad-tree.json');
 const base={schema:1,task:'bad-tree',goal:'Goal',active:'a',nodes:[{id:'a',parent:'b',title:'A',status:'active'},{id:'b',parent:'a',title:'B',status:'active'}]};
 await writeFile(file,JSON.stringify(base));
 await assert.rejects(run({command:'context',task:'bad-tree',root}),/cycle/);
 base.nodes[0].parent=null;base.nodes[1].parent=null;
 await writeFile(file,JSON.stringify(base));
 await assert.rejects(run({command:'context',task:'bad-tree',root}),/multiple active paths/);
}));
test('existing lock prevents writes without modifying state',()=>fixture(async root=>{
 const {writeFile,readFile}=await import('node:fs/promises');
 await run({command:'init',task:'locked',title:'Goal',root});
 const file=path.join(root,'.agent','spine','locked.json');
 const before=await readFile(file,'utf8');
 await writeFile(file+'.lock','owned by another writer');
 await assert.rejects(run({command:'open',task:'locked',id:'x',title:'X',root}),/Concurrent writer/);
 assert.equal(await readFile(file,'utf8'),before);
}));
