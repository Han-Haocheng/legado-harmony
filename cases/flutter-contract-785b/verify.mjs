#!/usr/bin/env node
'use strict';
// cases/flutter-contract-785b/verify.mjs -- #789（#785-b）Flutter 契约投影扩展：源级投影/派生口径/注册表与文档同步断言（无 golden）
// 只读源文件与生成物做结构比对，不执行产品 .ets，也不是 1:1 等价性证据（PIPELINE 硬性规则 8）；
// 等价性证据在数据/模型层自己的 golden case，本 case 只守住 #789 的投影字段与同步口径。
// 用法：node cases/flutter-contract-785b/verify.mjs [--json]  exit 0=全部通过；1=有断言失败。
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '..', '..');
const AS_JSON = process.argv.includes('--json');

function read(rel) { return fs.readFileSync(path.join(ROOT, rel), 'utf8'); }

function codeOnly(rel) {
  const out = [];
  let inBlock = false;
  for (const line of read(rel).split('\n')) {
    let s = line;
    if (!inBlock) {
      const open = s.indexOf('/*');
      if (open >= 0) {
        const close = s.indexOf('*/', open + 2);
        if (close >= 0) { out.push(s.slice(0, open) + s.slice(close + 2)); continue; }
        inBlock = true;
        s = s.slice(0, open);
      }
    }
    if (inBlock) {
      const close = s.indexOf('*/');
      if (close >= 0) { inBlock = false; s = s.slice(close + 2); } else { continue; }
    }
    const i = s.indexOf('//');
    if (i >= 0 && !s.includes('://')) s = s.slice(0, i);
    out.push(s);
  }
  return out.join('\n');
}

function functionBody(src, name) {
  const re = new RegExp('function\\s+' + name + '\\s*\\([^)]*\\)[^{]*\\{([\\s\\S]*?)\\n\\}', 'm');
  const m = re.exec(src);
  return m === null ? '' : m[1];
}

const SHELF = 'entry/src/main/ets/bridge/methods/ShelfMethods.ets';
const APP = 'entry/src/main/ets/bridge/methods/AppMethods.ets';
const CACHE = 'entry/src/main/ets/bridge/methods/CacheMethods.ets';
const MAINT = 'entry/src/main/ets/data/repository/BookCacheMaintenanceRepository.ets';
const MAINT_IMPL = 'entry/src/main/ets/data/repository/BookCacheMaintenanceRepositoryImpl.ets';
const DOC = 'docs/flutter-contract-requirements.md';
const REG_DART = 'flutter_module/lib/bus/bus_registry.g.dart';
const TYPED_DART = 'flutter_module/lib/bus/bus_typed.g.dart';

const checks = [];
function ck(scenario, name, pass, detail) { checks.push({ scenario, name, pass: !!pass, detail: String(detail) }); }

// ---- s1 书架行投影（bookRow 12 字段，listBooks/getBook/updateBook 共用） ----
const shelf = codeOnly(SHELF);
const bookRowBody = functionBody(shelf, 'bookRow');
const bookRowSets = bookRowBody.match(/row\.set\(/g) ?? [];
ck('s1-shelf-bookrow', 'bookRow 恰好写 12 个字段', bookRowSets.length === 12, 'count=' + bookRowSets.length);
const newShelfFields = ['customCoverUrl', 'totalChapterNum', 'lastCheckCount'];
ck('s1-shelf-bookrow', '新增 3 字段直取 Book 同名字段',
  newShelfFields.every((f) => new RegExp("row\\.set\\('" + f + "',\\s*book\\." + f + "\\)").test(bookRowBody)),
  newShelfFields.join(','));
const oldShelfFields = ['bookUrl', 'name', 'author', 'coverUrl', 'latestChapterTitle', 'durChapterIndex', 'durChapterPos', 'group', 'type'];
ck('s1-shelf-bookrow', '保留原有 9 字段',
  oldShelfFields.every((f) => new RegExp("row\\.set\\('" + f + "',").test(bookRowBody)),
  oldShelfFields.length + ' fields');
const listBooksBody = functionBody(shelf, 'listBooks');
const getBookBody = functionBody(shelf, 'getBook');
const updateBookBody = functionBody(shelf, 'updateBook');
ck('s1-shelf-bookrow', 'listBooks/getBook/updateBook 共用 bookRow',
  /bookRow\(ordered\[i\]\)/.test(listBooksBody) && /bookRow\(book\)/.test(getBookBody) && /return bookRow\(book\)/.test(updateBookBody),
  '3 call sites');
ck('s1-shelf-bookrow', '全文件仅一份 bookRow 定义（单源）', (shelf.match(/function\s+bookRow\s*\(/g) ?? []).length === 1, 'defs=1');

// ---- s2 updateBook 补丁：补 customCoverUrl 写入 ----
const applyPatchBody = functionBody(shelf, 'applyBookPatch');
ck('s2-shelf-update-patch', 'applyBookPatch 含 customCoverUrl 分支', /patch\.has\('customCoverUrl'\)/.test(applyPatchBody), 'branch');
ck('s2-shelf-update-patch', 'customCoverUrl 写入走 paramString', /book\.customCoverUrl\s*=\s*paramString\(patch,\s*'customCoverUrl'\)/.test(applyPatchBody), 'assign');
ck('s2-shelf-update-patch', '既有 customTag/customIntro 写路径保留', /patch\.has\('customTag'\)/.test(applyPatchBody) && /patch\.has\('customIntro'\)/.test(applyPatchBody), 'kept');

// ---- s3 app.info bundleName ----
const app = codeOnly(APP);
const doc = read(DOC);
ck('s3-app-info', 'payload 写入 bundleName 且取自 bundleInfo.name', /payload\.set\('bundleName',\s*bundleInfo\.name\)/.test(app), 'bundleInfo.name');
ck('s3-app-info', 'bundleName 不硬编码字面量', !/payload\.set\('bundleName',\s*'/.test(app), 'no literal');
ck('s3-app-info', 'app.info 注册表 returns 含 bundleName', /name:\s*'app\.info'[^\n]*returns:\s*'object\(versionName,versionCode,bundleName\)'/.test(read(APP)), 'spec');
ck('s3-app-info', '契约文档 app.info 行含 bundleName', /\| `app\.info` \|[^\n]*object\(versionName,versionCode,bundleName\)/.test(doc), 'doc');

// ---- s4 cache.chapters 派生 cached/bytes ----
const cache = codeOnly(CACHE);
const chapterRowBody = functionBody(cache, 'chapterCacheInfoRow');
const chapterRowFields = ['url', 'title', 'isVolume', 'index', 'cached', 'bytes'];
ck('s4-cache-chapters', 'chapterCacheInfoRow 输出 6 字段',
  chapterRowFields.every((f) => new RegExp("row\\.set\\('" + f + "',").test(chapterRowBody)) && (chapterRowBody.match(/row\.set\(/g) ?? []).length === 6,
  chapterRowFields.join(','));
const runChaptersBody = functionBody(cache, 'runCacheChapters');
ck('s4-cache-chapters', 'cached 判定：卷恒 true，非卷走 isChapterContentCached',
  /let cached: boolean = info\.isVolume/.test(runChaptersBody) && /maintenance\.isChapterContentCached\(book, chapter\)/.test(runChaptersBody),
  'isVolume || isChapterContentCached');
ck('s4-cache-chapters', 'bytes 取自 chapterCacheBytes(book, chapter)', /bytes = maintenance\.chapterCacheBytes\(book, chapter\)/.test(runChaptersBody), 'chapterCacheBytes');
ck('s4-cache-chapters', '书不存在返回空列表（同上游 buildChapterItems）', /book === null\s*\?\s*\[\]/.test(runChaptersBody), 'getBook null -> []');
ck('s4-cache-chapters', 'cache.chapters 注册表 returns 含 cached,bytes', /name:\s*'cache\.chapters'[^\n]*returns:\s*'object\(items:object\(url,title,isVolume,index,cached,bytes\)\[\],total,nextCursor\)'/.test(read(CACHE)), 'spec');
const maint = codeOnly(MAINT);
const maintImpl = codeOnly(MAINT_IMPL);
ck('s4-cache-chapters', '维护仓储接口/实现提供 chapterCacheBytes（取正文文件 size）',
  /chapterCacheBytes\(book: Book, chapter: BookChapter\): number;/.test(maint)
  && /chapterCacheBytes\(book: Book, chapter: BookChapter\): number\s*\{/.test(maintImpl)
  && /entry === null \|\| entry\.isDirectory \? 0 : entry\.size/.test(maintImpl), 'iface+impl');

// ---- s5 cache.overview 补 author/cachedCount/cachedFileCount ----
const overviewRowBody = functionBody(cache, 'runCacheOverview');
const overviewFields = ['bookUrl', 'name', 'author', 'chapterCount', 'cachedCount', 'cachedFileCount', 'cacheBytes'];
ck('s5-cache-overview', 'overview 行输出 7 字段',
  overviewFields.every((f) => new RegExp("row\\.set\\('" + f + "',").test(overviewRowBody)) && (overviewRowBody.match(/row\.set\(/g) ?? []).length === 7,
  overviewFields.join(','));
ck('s5-cache-overview', '实参取 book.author / cachedCount / nbCount',
  /new CacheOverviewRow\(book\.bookUrl,\s*book\.name,\s*book\.author,\s*chapterCount,\s*maintenance\.bookCacheBytes\(book\),\s*cachedCount,\s*nbCount\)/.test(overviewRowBody), 'args');
ck('s5-cache-overview', '排序口径保持 cachedCount 降序、name 升序',
  /right\.cachedCount - left\.cachedCount/.test(overviewRowBody) && /left\.name < right\.name \? -1 : \(left\.name > right\.name \? 1 : 0\)/.test(overviewRowBody), 'sort');
ck('s5-cache-overview', 'cache.overview 注册表 returns 含 3 新字段',
  /name:\s*'cache\.overview'[^\n]*returns:\s*'object\(items:object\(bookUrl,name,author,chapterCount,cachedCount,cachedFileCount,cacheBytes\)\[\],total,nextCursor\)'/.test(read(CACHE)), 'spec');
ck('s5-cache-overview', '契约文档 cache.overview / cache.chapters 行已同步新字段',
  /\| `cache\.overview` \|[^\n]*author,chapterCount,cachedCount,cachedFileCount,cacheBytes/.test(doc)
  && /\| `cache\.chapters` \|[^\n]*url,title,isVolume,index,cached,bytes/.test(doc), 'doc rows');

// ---- s6 注册表动态一致（不写死数字）+ 生成物/文档同步 ----
const methodDir = path.join(ROOT, 'entry/src/main/ets/bridge/methods');
const specNames = [];
for (const file of fs.readdirSync(methodDir).filter((f) => f.endsWith('.ets'))) {
  for (const m of read('entry/src/main/ets/bridge/methods/' + file).matchAll(/\{\s*name:\s*'([^']+)'/g)) specNames.push(m[1]);
}
// registry 数不写死：从生成器 --check 的输出动态取当前值（同时校验 Dart 产物与 ArkTS 注册表一致）。
// 下限 142 是 registry 增长基线（#790 139→142；#793 起继续增长，断言随实取走，不绑定具体数字）。
const REGISTRY_MIN = 142;
const gen = spawnSync(process.execPath, [path.join(ROOT, 'scripts/gen-flutter-bus.mjs'), '--check'], { cwd: ROOT, encoding: 'utf8' });
const genOut = String(gen.stdout ?? '') + String(gen.stderr ?? '');
const regMatch = /registry=(\d+)\s+methods/.exec(genOut);
const registryCount = regMatch ? Number(regMatch[1]) : -1;
const keyMethods = ['app.info', 'cache.chapters', 'cache.overview', 'shelf.listBooks', 'shelf.getBook', 'shelf.updateBook'];
const missingKey = keyMethods.filter((n) => !specNames.includes(n));
ck('s6-registry-doc-sync',
  '注册表方法数与 gen-flutter-bus --check 实取一致（>=142）且关键方法在册',
  gen.status === 0 && registryCount >= REGISTRY_MIN && specNames.length === registryCount
  && new Set(specNames).size === registryCount && missingKey.length === 0,
  'genRc=' + gen.status + ' registry=' + registryCount + ' specs=' + specNames.length
  + ' missingKey=' + (missingKey.join(',') || 'none'));
const regDart = read(REG_DART);
ck('s6-registry-doc-sync', 'bus_registry.g.dart 三方法新 returns 已同步',
  regDart.includes("BusMethodSpec('app.info', '', 'object(versionName,versionCode,bundleName)')")
  && regDart.includes("BusMethodSpec('cache.chapters', 'bookUrl:string, limit:int?, cursor:string?', 'object(items:object(url,title,isVolume,index,cached,bytes)[],total,nextCursor)')")
  && regDart.includes("BusMethodSpec('cache.overview', 'filter:object?, limit:int?, cursor:string?', 'object(items:object(bookUrl,name,author,chapterCount,cachedCount,cachedFileCount,cacheBytes)[],total,nextCursor)')"), 'registry.g.dart');
const typedDart = read(TYPED_DART);
ck('s6-registry-doc-sync', 'bus_typed.g.dart 三方法注释同步',
  typedDart.includes('returns=object(versionName,versionCode,bundleName)')
  && typedDart.includes('returns=object(items:object(url,title,isVolume,index,cached,bytes)[],total,nextCursor)')
  && typedDart.includes('returns=object(items:object(bookUrl,name,author,chapterCount,cachedCount,cachedFileCount,cacheBytes)[],total,nextCursor)'), 'typed.g.dart');
ck('s6-registry-doc-sync', '契约文档登记 #785-b 投影扩展且旧口径已删',
  doc.includes('投影扩展（#785-b / issue #789') && !doc.includes('cachedCount` 不进出参字段') && !doc.includes('[{bookUrl,name,chapterCount,cacheBytes}]'), 'doc stats');

const failed = checks.filter((c) => !c.pass);
const passed = checks.length - failed.length;
const scenarios = Array.from(new Set(checks.map((c) => c.scenario)));
const report = { case: 'flutter-contract-785b', total: checks.length, passed, failed: failed.length, scenarios: scenarios.length, checks: AS_JSON ? checks : undefined };
if (AS_JSON) {
  process.stdout.write(JSON.stringify(report, null, 2) + '\n');
} else {
  for (const c of checks) console.log((c.pass ? 'PASS' : 'FAIL') + ' [' + c.scenario + '] ' + c.name + ' -- ' + c.detail);
  console.log('total=' + checks.length + ' passed=' + passed + ' failed=' + failed.length + ' scenarios=' + scenarios.length);
}
process.exit(failed.length === 0 ? 0 : 1);
