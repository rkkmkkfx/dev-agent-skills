#!/usr/bin/env node
import {readFile,writeFile,mkdir,rename,open,unlink} from 'node:fs/promises';
import {randomUUID} from 'node:crypto';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
const safe=s=>{if(!s||!/^[a-zA-Z0-9][\w.-]{0,100}$/.test(s)||s==='.'||s==='..')throw Error('Invalid ID');return s};
const get=(d,id)=>{const n=d.nodes.find(x=>x.id===id);if(!n)throw Error('Unknown scope: '+id);return n};
function validate(d,task){
 if(!d||d.schema!==1||d.task!==task||typeof d.goal!=='string'||!Array.isArray(d.nodes))throw Error('Task missing or invalid');
 const ids=new Set(), active=[];
 for(const n of d.nodes){
  if(typeof n.id!=='string'||!n.id.match(/^[a-zA-Z0-9][\w.-]{0,100}$/)||ids.has(n.id))throw Error('Invalid tree: duplicate or invalid scope');
  ids.add(n.id);
  if(!['active','closed','blocked'].includes(n.status)||typeof n.title!=='string')throw Error('Invalid tree: scope fields');
  if(n.status==='active')active.push(n.id);
 }
 for(const n of d.nodes){
  const visited=new Set([n.id]);let p=n.parent;
  while(p!==null){if(visited.has(p))throw Error('Invalid tree: cycle');visited.add(p);
   const parent=d.nodes.find(x=>x.id===p);if(!parent)throw Error('Invalid tree: missing parent');p=parent.parent;
  }
 }
 if(d.active!==null&&!ids.has(d.active))throw Error('Invalid tree: active pointer');
 if(d.active!==null&&!active.includes(d.active))throw Error('Invalid tree: active pointer status');
 if(d.active===null&&active.length)throw Error('Invalid tree: orphan active scope');
 if(d.active!==null){
  const chain=new Set();let n=get(d,d.active);
  while(n){chain.add(n.id);n=n.parent?get(d,n.parent):null}
  if(active.some(id=>!chain.has(id)))throw Error('Invalid tree: multiple active paths');
 }
}
async function locked(file,fn){
 await mkdir(path.dirname(file),{recursive:true});
 const lock=file+'.lock';let h;
 try{h=await open(lock,'wx',0o600)}catch(e){if(e.code==='EEXIST')throw Error('Concurrent writer: task is locked');throw e}
 try{return await fn()}finally{await h.close();await unlink(lock)}
}
export async function run(o){
 const task=safe(o.task), file=path.join(path.resolve(o.root||'.'),'.agent','spine',task+'.json');
 const mutate=!['context','status'].includes(o.command);
 return mutate?locked(file,()=>execute(o,task,file)):execute(o,task,file);
}
async function execute(o,task,file){
 let d;try{d=JSON.parse(await readFile(file,'utf8'))}catch(e){if(e.code!=='ENOENT')throw e}
 if(d)validate(d,task);
 if(o.command==='init'||o.command==='ensure'){if(d&&o.command==='ensure')return compile(d);if(d)throw Error('Task exists');if(!o.title?.trim())throw Error('Title required');d={schema:1,task,goal:o.title.trim(),active:null,nodes:[]}}
 else if(!d||d.schema!==1||d.task!==task||!Array.isArray(d.nodes))throw Error('Task missing or invalid');
 else if(o.command==='open'){
  const id=safe(o.id);if(!o.title?.trim())throw Error('Title required');if(d.nodes.some(n=>n.id===id))throw Error('Duplicate scope');
  const parent=o.parent||d.active;if(parent&&get(d,parent).status!=='active')throw Error('Parent not active');
  if(d.active&&parent!==d.active)throw Error('Parent must be current active scope');
  d.nodes.push({id,parent:parent||null,title:o.title.trim(),status:'active',summary:null,reason:null});d.active=id
 }else if(o.command==='close'||o.command==='block'){
  const id=safe(o.id||d.active),n=get(d,id);if(id!==d.active||n.status!=='active')throw Error('Only active scope can finish');
  if(o.command==='close'){if(!o.summary?.trim())throw Error('Summary required');n.status='closed';n.summary=o.summary.trim()}
  else{if(!o.reason?.trim())throw Error('Reason required');n.status='blocked';n.reason=o.reason.trim()}
  d.active=n.parent
 }else if(o.command==='resume'){
  const n=get(d,safe(o.id));if(n.status!=='blocked')throw Error('Only blocked scopes can resume');
  if(d.active!==n.parent)throw Error('Resume requires its parent to be the active scope');
  if(n.parent&&get(d,n.parent).status!=='active')throw Error('Parent not active');
  n.status='active';n.reason=null;d.active=n.id
 }else if(!['context','status'].includes(o.command))throw Error('Unknown command');
 if(!['context','status'].includes(o.command)){
  await mkdir(path.dirname(file),{recursive:true});
  const tmp=file+'.'+randomUUID()+'.tmp';await writeFile(tmp,JSON.stringify(d,null,2)+'\n',{flag:'wx',mode:0o600});await rename(tmp,file)
 }
 if(o.command==='status')return JSON.stringify({task:d.task,active:d.active,scopes:d.nodes.length},null,2)+'\n';
 return compile(d);
}
function compile(d){
 const lines=['# Task: '+d.task,'Goal: '+d.goal,''];
 function walk(parent,depth){for(const n of d.nodes.filter(x=>x.parent===parent)){
  lines.push('  '.repeat(depth)+'- ['+n.status+'] '+n.id+': '+n.title);
  if(n.status==='closed')lines.push('  '.repeat(depth+1)+'Result: '+n.summary);
  if(n.status==='blocked')lines.push('  '.repeat(depth+1)+'Blocker: '+n.reason);
  walk(n.id,depth+1)
 }}
 walk(null,0);lines.push('','Active scope: '+(d.active||'(none)'),'Summaries do not substitute for verification evidence.');
 return lines.join('\n')+'\n'
}
if(process.argv[1]&&path.resolve(process.argv[1])===fileURLToPath(import.meta.url)){
 const argv=process.argv.slice(2),o={command:argv[0]};for(let i=1;i<argv.length;i+=2){if(!argv[i]?.startsWith('--')||argv[i+1]===undefined)throw Error('Expected --option value');o[argv[i].slice(2)]=argv[i+1]}
 run(o).then(x=>process.stdout.write(x),e=>{console.error(e.message);process.exitCode=1})
}
