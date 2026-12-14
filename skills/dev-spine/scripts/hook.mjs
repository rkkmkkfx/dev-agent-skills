#!/usr/bin/env node
// Shared hook dispatcher for Codex and Claude Code; no transcript storage.
import {readFile,readdir} from 'node:fs/promises';
import path from 'node:path';
import {execFileSync} from 'node:child_process';
import {run} from './spine.mjs';
async function main(){
 let raw='';for await(const part of process.stdin)raw+=part;
 const event=JSON.parse(raw||'{}');
 const name=event.hook_event_name;
 if(!['SessionStart','UserPromptSubmit','PreCompact','PostCompact'].includes(name))return;
 const cwd=path.resolve(event.cwd||process.cwd());
 let worktree=cwd;
 try {worktree=execFileSync('git',['rev-parse','--show-toplevel'],{cwd,encoding:'utf8',stdio:['ignore','pipe','ignore']}).trim()}catch{}
 const candidates=[path.join(worktree,'.agent','config.yml')];
 try {
   const common=execFileSync('git',['rev-parse','--path-format=absolute','--git-common-dir'],{cwd,encoding:'utf8',stdio:['ignore','pipe','ignore']}).trim();
   candidates.push(path.join(path.dirname(common),'.agent','config.yml'));
 }catch{}
 let config;
 for(const candidate of [...new Set(candidates)]) {
   try {config=await readFile(candidate,'utf8');break}
   catch(e){if(e.code!=='ENOENT')throw e}
 }
 if(!config)return;
 const match=config.match(/^dev-spine:\s*\n((?:[ \t]+[^\n]*\n?)*)/m);
 if(!match || !/^\s*enabled:\s*true\s*$/m.test(match[1]))return;
 const mode=match[1].match(/^\s*mode:\s*(auto|always|manual)\s*$/m)?.[1]||'manual';
 // Never guess a task ID or create state from an untrusted prompt.
 const dir=path.join(worktree,'.agent','spine');
 let files;try{files=(await readdir(dir)).filter(f=>/^[\w.-]+\.json$/.test(f))}catch(e){if(e.code==='ENOENT')files=[];else throw e}
 if(files.length!==1){
  // dev-task owns task creation inside its isolated worktree.
  return;
 }
 const task=files[0].slice(0,-5);
 if(name==='PreCompact')return; // state persisted on every mutation; stdout ignored.
 // Manual mode restores only explicitly created task state.
 const projection=await run({command:'context',task,root:worktree});
 const context=projection.length>6000?projection.slice(0,6000)+'\n[truncated; read scoped context via CLI]':projection;
 if(name==='SessionStart'||name==='PostCompact'){
  process.stdout.write(JSON.stringify({hookSpecificOutput:{hookEventName:name,additionalContext:context}})+'\n');
 }else if(name==='UserPromptSubmit'){
  process.stdout.write(JSON.stringify({hookSpecificOutput:{hookEventName:name,additionalContext:context}})+'\n');
 }
}
main().catch(e=>{console.error('dev-spine hook: '+e.message);process.exitCode=0});
