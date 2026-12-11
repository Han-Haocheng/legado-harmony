#!/usr/bin/env bash
# 结构覆盖率复现脚本（同名配对口径）。在 legado-harmony 仓根执行。
# 上游 Android 源码不在本仓（独立仓改造，见 UPSTREAM.lock）：从 UPSTREAM.lock 读 localPath 与 pin commit，
# 用 git 对象读内容——不依赖上游工作副本是否干净、当前 checkout 在哪次提交。
# 期望（2026-12-11 @ d7da6e7，工作树 1060 个 .ets）：android=2064f/400266l matched=694f/136762l => 34.2% lines, 33.6% files
# 读数变了就同步改本行与 facts/conversion-progress.md（AGENTS §4.3）；**不要为了变绿去改期望行**——
# 先判断是「有对应物变多了」（正常，重算该页）还是「脚本/上游 pin 坏了」（异常）。
set -euo pipefail
node -e '
const {execFileSync}=require("child_process");
const fs=require("fs");
function lockVal(key){
  const txt=fs.readFileSync("UPSTREAM.lock","utf8");
  const m=txt.match(new RegExp("^"+key+":\\s*(\\S+)","m"));
  if(!m) throw new Error("UPSTREAM.lock 缺少 "+key);
  return m[1].trim();
}
const UP=process.env.APK2HAP_UPSTREAM_ROOT||lockVal("localPath");
const PIN=lockVal("commit");
if(!fs.existsSync(UP)) throw new Error("上游工作副本不存在："+UP);
const skipDirs=["build","node_modules","oh_modules",".git",".hvigor","generated"];
const skipSeg=/(^|\/)(test|androidTest|androidTestComic|testComic)(\/|$)/;
const names=execFileSync("git",["-C",UP,"ls-tree","-r","--name-only",PIN],{maxBuffer:1<<28}).toString().split("\n").filter(Boolean);
const src=names.filter(p=>(p.startsWith("app/src/")||p.startsWith("modules/book/src/")||p.startsWith("baselineProfile/src/"))&&/\.(kt|java)$/.test(p)&&!skipSeg.test(p)&&!p.split("/").some(s=>skipDirs.includes(s)));
const out=execFileSync("git",["-C",UP,"cat-file","--batch"],{input:src.map(p=>PIN+":"+p).join("\n")+"\n",maxBuffer:1<<30});
let pos=0,files=0,lines=0,missing=0;const per=[];
while(pos<out.length){
  const nl=out.indexOf(10,pos); if(nl<0) break;
  const h=out.toString("utf8",pos,nl).split(" ");
  if(h.length<3){missing++;pos=nl+1;continue;}
  const size=parseInt(h[2],10); if(!Number.isFinite(size)){missing++;pos=nl+1;continue;}
  const n=out.subarray(nl+1,nl+1+size).toString("utf8").split("\n").length;
  per.push([src[files],n]);files++;lines+=n;pos=nl+1+size+1;
}
function walk(d,o){for(const e of fs.readdirSync(d,{withFileTypes:true})){const p=d+"/"+e.name;if(e.isDirectory()){if(skipDirs.includes(e.name))continue;walk(p,o)}else if(p.endsWith(".ets"))o.push(p)}}
const ets=[];walk("entry/src/main/ets",ets);
const base=p=>p.slice(p.lastIndexOf("/")+1).replace(/\.(kt|java|ets)$/,"");
const kt=new Set(ets.map(base));
let mf=0,ml=0;const pkg={};
for(const [p,n] of per){
  let key="other";const m=p.match(/^app\/src\/main\/java\/io\/legado\/app\/([^/]+)\//);
  if(m)key="app/"+m[1];else if(p.startsWith("modules/book/"))key="modules/book";else if(p.startsWith("baselineProfile/"))key="baselineProfile";
  const o=pkg[key]||(pkg[key]={l:0,ml:0});
  o.l+=n; if(kt.has(base(p))){mf++;ml+=n;o.ml+=n;}
}
if(missing) console.error("missing objects: "+missing);
console.log("android="+files+"f/"+lines+"l matched="+mf+"f/"+ml+"l => "+(ml/lines*100).toFixed(1)+"% lines, "+(mf/files*100).toFixed(1)+"% files");
console.log("ets="+ets.length);
for(const [k,v] of Object.entries(pkg).sort((a,b)=>b[1].l-a[1].l).slice(0,16)) console.log(k+"\t"+v.l+"\t"+v.ml+"\t"+(v.ml/v.l*100).toFixed(0)+"%");
'
