#!/usr/bin/env bash
# 三层缺口复算脚本（逻辑 / 数据 / 视图+渲染）。在 legado-harmony 仓根执行。
# 上游 Android 源码不在本仓：从 UPSTREAM.lock 读 localPath 与 pin commit，用 git 对象读内容
# （与 conversion-progress.repro.sh 同一取数方式，不依赖上游工作副本是否干净）。
# 取数范围：app/src、modules/book/src、modules/rhino/src；排除 build/generated/test/androidTest/node_modules/oh_modules。
# 分三层（口径写死在这里，页里只引用，不复述判定）：
#   数据层     = app/src/main/java/io/legado/app/data/**
#   视图+渲染  = app/src/main/java/io/legado/app/ui/** 里除 *ViewModel/*Controller/*Contract 之外的文件
#   逻辑层     = 其余（app 非 data 非 ui + ui 里的 *ViewModel/*Controller/*Contract + modules/book + modules/rhino）
# 「已同名对应」= entry/src/main/ets 下存在同名 .ets（与 conversion-progress.repro.sh 同一个配对口径），按该上游文件行数计入。
# 期望（2026-12-03 @ 5e2ba1b）：android=2093f/402755l data=281f/35455l m=264f/34089l remain=17f/1366l logic=1173f/203836l m=346f/58102l remain=827f/145734l view=639f/163464l m=105f/45707l remain=534f/117757l
# 读数变了就同步改本行与 facts/conversion-progress.md 的「三层缺口」段；不要为了变绿改期望行。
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
const roots=["app/src/","modules/book/src/","modules/rhino/src/"];
const names=execFileSync("git",["-C",UP,"ls-tree","-r","--name-only",PIN],{maxBuffer:1<<28}).toString().split("\n").filter(Boolean);
const src=names.filter(p=>roots.some(r=>p.startsWith(r))&&/\.(kt|java)$/.test(p)&&!skipSeg.test(p)&&!p.split("/").some(s=>skipDirs.includes(s)));
const out=execFileSync("git",["-C",UP,"cat-file","--batch"],{input:src.map(p=>PIN+":"+p).join("\n")+"\n",maxBuffer:1<<30});
let pos=0,i=0;const per=[];
while(pos<out.length){
  const nl=out.indexOf(10,pos); if(nl<0) break;
  const h=out.toString("utf8",pos,nl).split(" ");
  if(h.length<3){pos=nl+1;continue}
  const size=parseInt(h[2],10); if(!Number.isFinite(size)){pos=nl+1;continue}
  per.push([src[i],out.subarray(nl+1,nl+1+size).toString("utf8").split("\n").length]);
  i++; pos=nl+1+size+1;
}
const base=p=>p.slice(p.lastIndexOf("/")+1).replace(/\.(kt|java|ets)$/,"");
const skipWalk=skipDirs;
const walk=d=>{const o=[];const rec=x=>{for(const e of fs.readdirSync(x,{withFileTypes:true})){const p=x+"/"+e.name;if(e.isDirectory()){if(skipWalk.includes(e.name))continue;rec(p)}else if(p.endsWith(".ets"))o.push(p)}};rec(d);return o};
const ets=new Set(walk("entry/src/main/ets").map(base));
const dataRe=/^app\/src\/main\/java\/io\/legado\/app\/data\//;
const uiRe=/^app\/src\/main\/java\/io\/legado\/app\/ui\//;
const ctlRe=/[*_]?(Contract|ViewModel|Controller)\.(kt|java)$/;
const agg={data:{f:0,l:0,mf:0,ml:0},logic:{f:0,l:0,mf:0,ml:0},view:{f:0,l:0,mf:0,ml:0}};
let files=0,lines=0;
for(const [p,n] of per){
  files++; lines+=n;
  const m=ets.has(base(p));
  const L=dataRe.test(p)?"data":(uiRe.test(p)&&!ctlRe.test(p)?"view":"logic");
  const o=agg[L]; o.f++; o.l+=n; if(m){o.mf++; o.ml+=n}
}
const s=o=>o.f+"f/"+o.l+"l m="+o.mf+"f/"+o.ml+"l remain="+(o.f-o.mf)+"f/"+(o.l-o.ml)+"l";
console.log("android="+files+"f/"+lines+"l data="+s(agg.data)+" logic="+s(agg.logic)+" view="+s(agg.view));
console.log("todo(data+logic)="+(agg.data.f-agg.data.mf+agg.logic.f-agg.logic.mf)+"f/"+(agg.data.l-agg.data.ml+agg.logic.l-agg.logic.ml)+"l");
console.log("view(only reference, never denominator)="+(agg.view.f-agg.view.mf)+"f/"+(agg.view.l-agg.view.ml)+"l left");
'
