#!/usr/bin/env bash
# 五段缺口复算脚本（数据 / 逻辑 / 模型 / 控制 / 视图）。在 legado-harmony 仓根执行。
# 上游 Android 源码不在本仓：从 UPSTREAM.lock 读 localPath 与 pin commit，用 git 对象读内容
# （与 conversion-progress.repro.sh 同一取数方式，不依赖上游工作副本是否干净）。
# 取数范围：app/src、modules/book/src、modules/rhino/src；排除 build/generated/test/androidTest/node_modules/oh_modules。
# 分段口径（写死在这里，spec/docs 只引用、不复述判定）——2026-12-03 用户裁定：
#   数据层（1:1）  = app/src/main/java/io/legado/app/data/** 与 api/**
#   逻辑层（1:1）  = app 下除 data/api/model/ui/feature 之外的目录（domain/help/utils/lib/service/web/base/
#                   core/constant/di/receiver/exception）+ app 目录根文件 + modules/book + modules/rhino
#   模型（1:1）    = app/src/main/java/io/legado/app/model/**
#   控制（逻辑一致）= app/ui/** 与 app/feature/** 里的 *ViewModel/*Controller/*Contract
#   视图（位置一致）= app/ui/** 与 app/feature/** 的其余文件（渲染核心整体归此段）
# 「已同名对应」= entry/src/main/ets 下存在同名 .ets（与 conversion-progress.repro.sh 同一个配对口径），按该上游文件行数计入。
# 期望首行（2027-01-02 @ 7853698）：1of1=1151f/164224l m=801f/110095l remain=350f/54129l => 67.0% lines, 69.6% files
# 读数变了就同步改本行与 facts/conversion-progress.md 的「分层缺口」段；不要为了变绿改期望行。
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
const walk=d=>{const o=[];const rec=x=>{for(const e of fs.readdirSync(x,{withFileTypes:true})){const p=x+"/"+e.name;if(e.isDirectory()){if(skipDirs.includes(e.name))continue;rec(p)}else if(p.endsWith(".ets"))o.push(p)}};rec(d);return o};
const ets=new Set(walk("entry/src/main/ets").map(base));
const APP="app/src/main/java/io/legado/app/";
const ctlRe=/[*_]?(Contract|ViewModel|Controller)\.(kt|java)$/;
function klass(p){
  if (p.startsWith("modules/book/")||p.startsWith("modules/rhino/")) return "logic";
  if (!p.startsWith(APP)) return "logic";
  const rest=p.slice(APP.length);
  if (rest.startsWith("data/")||rest.startsWith("api/")) return "data";
  if (rest.startsWith("model/")) return "model";
  if (rest.startsWith("ui/")||rest.startsWith("feature/")) return ctlRe.test(p)?"ctl":"view";
  return "logic";
}
const blank=()=>({f:0,l:0,mf:0,ml:0});
const agg={data:blank(),logic:blank(),model:blank(),ctl:blank(),view:blank()};
let files=0,lines=0;
for(const [p,n] of per){
  files++; lines+=n;
  const m=ets.has(base(p));
  const o=agg[klass(p)]; o.f++; o.l+=n; if(m){o.mf++; o.ml+=n}
}
const s=o=>o.f+"f/"+o.l+"l m="+o.mf+"f/"+o.ml+"l remain="+(o.f-o.mf)+"f/"+(o.l-o.ml)+"l";
const tot={f:0,l:0,mf:0,ml:0};
for(const k of ["data","logic","model"]){for(const q of ["f","l","mf","ml"]) tot[q]+=agg[k][q]}
const pct=(a,b)=>(a/b*100).toFixed(1);
console.log("1of1="+tot.f+"f/"+tot.l+"l m="+tot.mf+"f/"+tot.ml+"l remain="+(tot.f-tot.mf)+"f/"+(tot.l-tot.ml)+"l => "+pct(tot.ml,tot.l)+"% lines, "+pct(tot.mf,tot.f)+"% files");
console.log("android="+files+"f/"+lines+"l");
for(const k of ["data","logic","model"]) console.log(k+"="+s(agg[k]));
for(const k of ["ctl","view"]) console.log(k+"="+s(agg[k]));
const sum=Object.keys(agg).reduce((a,k)=>({f:a.f+agg[k].f,l:a.l+agg[k].l}),{f:0,l:0});
console.log("sum="+sum.f+"f/"+sum.l+"l (must equal android; ctl/view 不计入 1of1)");
'
