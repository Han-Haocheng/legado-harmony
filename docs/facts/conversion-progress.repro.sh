#!/usr/bin/env bash
# 结构覆盖率复现脚本（同名配对口径）。在 legado 仓库根执行。
# 期望：android=2064f/400266l matched=350f/81928l => 20.5% lines, 17.0% files
set -euo pipefail
node -e '
const fs=require("fs");
const skipDirs=["build","node_modules","oh_modules",".git",".hvigor","generated"];
const skipSeg=/(^|\/)(test|androidTest|androidTestComic|testComic)(\/|$)/;
function walk(d,ext,out){for(const e of fs.readdirSync(d,{withFileTypes:true})){const p=(d+"/"+e.name).replace(/\\/g,"/");if(e.isDirectory()){if(skipDirs.includes(e.name))continue;walk(p,ext,out)}else if(p.endsWith(ext)&&!skipSeg.test(p))out.push(p)}}
const src=[];for(const m of ["app/src","modules/book/src","baselineProfile/src"]){try{walk(m,".kt",src)}catch(e){};try{walk(m,".java",src)}catch(e){}}
const ets=[];walk("harmony/entry/src/main/ets",".ets",ets);
const base=p=>p.slice(p.lastIndexOf("/")+1).replace(/\.(kt|java|ets)$/,"");
const names=new Map();for(const f of ets)names.set(base(f),(names.get(base(f))||0)+1);
let files=0,lines=0,mf=0,ml=0;const pkg={};
for(const f of src){const t=fs.readFileSync(f,"utf8");const n=t.split("\n").length;files++;lines+=n;
  let key="(other)";const m=f.match(/^app\/src\/main\/java\/io\/legado\/app\/([^/]+)\//);if(m)key="app/"+m[1];
  else if(f.startsWith("modules/book/"))key="modules/book";else if(f.startsWith("baselineProfile/"))key="baselineProfile";
  const o=pkg[key]||(pkg[key]={f:0,l:0,mf:0,ml:0});o.f++;o.l+=n;
  if(names.has(base(f))){mf++;ml+=n;o.mf++;o.ml+=n}}
console.log("android="+files+"f/"+lines+"l matched="+mf+"f/"+ml+"l => "+(ml/lines*100).toFixed(1)+"% lines, "+(mf/files*100).toFixed(1)+"% files");
console.log("ets="+ets.length);
for(const [k,v] of Object.entries(pkg).sort((a,b)=>b[1].l-a[1].l).slice(0,16))console.log(k+"\t"+v.l+"\t"+v.ml+"\t"+(v.ml/v.l*100).toFixed(0)+"%");
'
