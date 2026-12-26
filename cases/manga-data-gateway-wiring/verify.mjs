#!/usr/bin/env node
/**
 * cases/manga-data-gateway-wiring/run.mjs —— 漫画数据链接线断言（控制层，无 golden）。
 *
 * 被测链路（#353 PR1）：
 *   ui/book/manga/MangaReaderModel.ets
 *     -> domain/gateway/MangaReaderDataGateway.ets#loadChapter
 *       -> data/repository/manga/MangaReaderDataRepository.ets#loadChapter
 *         -> LocalMangaLoader（本地 CBZ/zip） | 仓储内部 MangaChapterPageLoader（其余）
 *
 * 上游锚点：ui/book/manga/MangaReaderViewModel.kt（走 gateway）；data/repository/manga/ 三件实现。
 *
 * 判据（控制层口径，AGENTS.md §2）：模型对齐 + 操作结果可断言；本 case 断言的是**接线事实**，
 * 不是上游逐字等价（那是 1:1 面的 golden 口径）。三条静态断言各自独立实现，
 * 再加 w4 的「主断言被锚点复算」棘轮，避免与产品表现同步空转。
 *
 * 用法（仓根）： node cases/manga-data-gateway-wiring/run.mjs [--stage all|w1|w2|w3|w4] [--json]
 * 退出码：0 = PASS；1 = FAIL；2 = 用法/前置错误。
 */
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const CASE_DIR = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(CASE_DIR, '../..');
const OUT = join(REPO, 'out', 'manga-data-gateway-wiring');
const STAGES = ['w1', 'w2', 'w3', 'w4'];
const EXPECT_ITEMS = 10;
const FILES = {
  model: 'entry/src/main/ets/ui/book/manga/MangaReaderModel.ets',
  view: 'entry/src/main/ets/ui/book/manga/MangaReaderView.ets',
  gateway: 'entry/src/main/ets/domain/gateway/MangaReaderDataGateway.ets',
  repo: 'entry/src/main/ets/data/repository/manga/MangaReaderDataRepository.ets',
  loader: 'entry/src/main/ets/data/repository/manga/MangaChapterPageLoader.ets',
};
const LOADER_SHA = 'f868bb79b0b9b9d74edefe87916406496b7be15634a0d8d08c50492c683edf7f';

const USAGE = '用法：node cases/manga-data-gateway-wiring/run.mjs [--stage all|' + STAGES.join('|') + '] [--json]';

function usageFail(msg) {
  process.stderr.write('run.mjs: ' + msg + '\n' + USAGE + '\n');
  process.exit(2);
}
const argv = process.argv.slice(2);
const args = { stage: 'all', json: false };
for (let i = 0; i < argv.length; i++) {
  const a = argv[i];
  if (a === '--stage') { const v = argv[++i]; if (v === undefined || (v !== 'all' && !STAGES.includes(v))) usageFail('未知阶段：' + v); args.stage = v; }
  else if (a === '--json') args.json = true;
  else if (a === '-h' || a === '--help') { process.stdout.write(USAGE + '\n'); process.exit(0); }
  else usageFail('未知参数：' + a);
}
const wanted = args.stage === 'all' ? STAGES : [args.stage];

function read(rel) {
  const abs = join(REPO, rel);
  if (!existsSync(abs)) return { ok: false, error: '缺文件：' + rel };
  return { ok: true, text: readFileSync(abs, 'utf8') };
}
const count = (text, re) => (text.match(re) || []).length;
const sha256 = (text) => createHash('sha256').update(text).digest('hex');

/**
 * 主断言：模型 → 网关 loadChapter 的完整接线证据（各元素独立判定，逐条给读数）。
 * 与 w1 的不同：w1 只查 import 声明；本断言要求「声明 + 调用点 + 参数形状」同时成立，
 * 且调用点行号与参数文本随 evidence 落盘，可被 w4 复算。
 */
function assertPrimitive(model, gateway, view) {
  const items = [];
  const add = (name, value, want) => items.push({ case: name, value: String(value), want: String(want) });
  const importCall = "import { MangaReaderDataGateway } from '../../../domain/gateway/MangaReaderDataGateway';";
  const fieldDecl = 'private readonly dataGateway: MangaReaderDataGateway;';
  const ctorAssign = 'this.dataGateway = dataGateway;';
  const callRe = /await this\.dataGateway\.loadChapter\(book\.bookUrl, chapterIndex\)/g;
  const callLine = (model.match(/^[ \t]*const content: MangaChapterContent = await this\.dataGateway\.loadChapter\(book\.bookUrl, chapterIndex\);$/m) || [''])[0].trim();
  const releaseLine = (model.match(/^[ \t]*this\.dataGateway\.releaseAllChapterResources\(\);$/m) || [''])[0].trim();
  const gwDecl = 'loadChapter(bookUrl: string, chapterIndex: number): Promise<MangaChapterContent>;';
  const viewInjection = 'AppModule.mangaReaderDataRepository';
  add('model_imports_gateway', model.includes(importCall) ? 1 : 0, 1);
  add('model_declares_gateway_field', model.includes(fieldDecl) ? 1 : 0, 1);
  add('model_assigns_gateway_field', model.includes(ctorAssign) ? 1 : 0, 1);
  add('model_calls_gateway_loadChapter', count(model, callRe), 1);
  add('model_call_is_projection_site', callLine === 'const content: MangaChapterContent = await this.dataGateway.loadChapter(book.bookUrl, chapterIndex);' ? 1 : 0, 1);
  add('model_releases_via_gateway', releaseLine === 'this.dataGateway.releaseAllChapterResources();' ? 1 : 0, 1);
  add('model_keeps_old_loader_calls', count(model, /this\.loader/), 0);
  add('gateway_declares_loadChapter', gateway.includes(gwDecl) ? 1 : 0, 1);
  add('gateway_declares_releaseAll', gateway.includes('releaseAllChapterResources(): Promise<void>;') ? 1 : 0, 1);
  add('view_injects_repository', count(view, new RegExp(viewInjection.replace('.', '\\.'), 'g')), 1);
  return { items, callLine, releaseLine };
}

/**
 * 锚点复算（w4）：不复用上面的正则，按「行级声明 + 逐行扫描」重算一遍。
 * 与 assertPrimitive 若不一致 → 主断言不可信，判红。
 */
function anchorRecount(model, view) {
  const lines = model.split('\n');
  let importLine = -1; let fieldLine = -1; let ctorLine = -1; let callLine = -1; let releaseLine = -1;
  for (let i = 0; i < lines.length; i++) {
    const t = lines[i].trim();
    if (t.startsWith("import { MangaReaderDataGateway }")) importLine = i + 1;
    if (t === 'private readonly dataGateway: MangaReaderDataGateway;') fieldLine = i + 1;
    if (t === 'this.dataGateway = dataGateway;') ctorLine = i + 1;
    if (t === 'const content: MangaChapterContent = await this.dataGateway.loadChapter(book.bookUrl, chapterIndex);') callLine = i + 1;
    if (t === 'this.dataGateway.releaseAllChapterResources();') releaseLine = i + 1;
  }
  const loaderRefs = lines.filter((l) => l.includes('this.loader')).length;
  const viewInject = view.split('\n').filter((l) => l.includes('AppModule.mangaReaderDataRepository')).length;
  return { importLine, fieldLine, ctorLine, callLine, releaseLine, loaderRefs, viewInject };
}

mkdirSync(OUT, { recursive: true });
const results = {};
const evidence = { schemaVersion: 1, case: 'manga-data-gateway-wiring' };

const model = read(FILES.model);
const gateway = read(FILES.gateway);
const view = read(FILES.view);
const repo = read(FILES.repo);

if (!model.ok || !gateway.ok || !view.ok || !repo.ok) {
  const missing = [model, gateway, view, repo].filter((r) => !r.ok).map((r) => r.error);
  process.stderr.write('FAIL 前置：' + missing.join('；') + '\n');
  process.exit(1);
}

// w1：模型不直连 loader（import/调用点/字段三处归零）
if (wanted.includes('w1')) {
  const loaderImport = count(model.text, /from '\.\/MangaChapterPageLoader'/);
  const oldField = count(model.text, /private readonly loader: MangaChapterPageLoader/);
  const newInstance = count(model.text, /new MangaChapterPageLoader\(/);
  const hasGatewayImport = count(model.text, /import { MangaReaderDataGateway } from '.+domain\/gateway\/MangaReaderDataGateway';/);
  const ok = loaderImport === 0 && oldField === 0 && newInstance === 0 && hasGatewayImport === 1;
  results.w1 = { pass: ok, loaderImport, oldField, newInstance, hasGatewayImport,
    detail: ok ? '模型不再持有 loader（import/字段/new 三处为 0），且已声明 gateway import' : '仍存在 loader 直连（三处应为 0）' };
}

// w2：仓储按上游分派（本地 → LocalMangaLoader；下载/归档书的目录与页都走它）
if (wanted.includes('w2')) {
  const supportsChapterGate = count(repo.text, /isLocal\(book\) && this\.localMangaLoader\.supports\(book\)/);
  const localLoad = count(repo.text, /return await this\.localMangaLoader\.load\(book, chapter\)/);
  const localChapters = count(repo.text, /chapters = await this\.localMangaLoader\.chapters\(book\)/);
  const gatewayPost = count(repo.text, /new MangaChapterContent\(loaded\.chapterIndex/);
  const ok = supportsChapterGate === 1 && localLoad === 1 && localChapters === 1 && gatewayPost === 1;
  results.w2 = { pass: ok, supportsChapterGate, localLoad, localChapters, gatewayPost,
    detail: ok ? 'loadChapter 对本地书短路到 LocalMangaLoader，其余走内部 loader 并投影成 domain 模型' : '仓储分派形状与上游锚点不符' };
}

// w3：canonical 唯一（extractImageUrls 无第二份实现）
if (wanted.includes('w3')) {
  const allFiles = [];
  const walk = (dir) => {
    const entries = [];
    try { entries.push(...readdirSync(dir, { withFileTypes: true })); } catch { return; }
    for (const e of entries) {
      const abs = join(dir, e.name);
      if (e.isDirectory()) walk(abs);
      else if (e.name.endsWith('.ets') || e.name.endsWith('.ts') || e.name.endsWith('.mjs')) allFiles.push(abs);
    }
  };
  walk(join(REPO, 'entry/src/main/ets'));
  const defSites = [];
  const useSites = [];
  for (const abs of allFiles) {
    const text = readFileSync(abs, 'utf8');
    if (/static\s+extractImageUrls\(/.test(text)) defSites.push(abs.slice(REPO.length + 1));
    if (/extractImageUrls\(/.test(text) && !/static\s+extractImageUrls\(/.test(text) && !abs.endsWith('MangaChapterPageLoader.ets')) {
      useSites.push(abs.slice(REPO.length + 1));
    }
  }
  const loaderText = readFileSync(join(REPO, FILES.loader), 'utf8');
  const loaderSha = sha256(loaderText);
  const items = [{ case: 'loader_sha256_matches', value: loaderSha === LOADER_SHA ? '1' : '0', want: '1' }];
  const ok = defSites.length === 1 && defSites[0] === FILES.loader && items.every((it) => it.value === it.want);
  results.w3 = { pass: ok, defSites, useSites, loaderSha, items,
    detail: ok ? 'extractImageUrls 定义唯一且在钉住的文件内，' + FILES.loader + ' 的 sha256 与 LOADER_SHA 一致（useSites 只统计调用方，不计重复实现）' : '存在第二份定义，或 ' + FILES.loader + ' 的 sha256 与 LOADER_SHA 不符（钉子过期/文件已漂移）' };
}

// w4：主断言 + 锚点复算棘轮（totalItems 必须为 6）
if (wanted.includes('w4')) {
  const prim = assertPrimitive(model.text, gateway.text, view.text);
  const anchor = anchorRecount(model.text, view.text);
  const mismatch = [];
  if (anchor.importLine <= 0) mismatch.push('importLine');
  if (anchor.fieldLine <= 0) mismatch.push('fieldLine');
  if (anchor.ctorLine <= 0) mismatch.push('ctorLine');
  if (anchor.callLine <= 0) mismatch.push('callLine');
  if (anchor.releaseLine <= 0) mismatch.push('releaseLine');
  if (anchor.loaderRefs !== 0) mismatch.push('loaderRefs');
  if (anchor.viewInject !== 1) mismatch.push('viewInject');
  const itemTotal = prim.items.length;
  const ok = itemTotal === EXPECT_ITEMS && mismatch.length === 0
    && prim.items.every((it) => it.value === it.want)
    && prim.callLine !== '' && prim.releaseLine !== '';
  results.w4 = { pass: ok, totalItems: itemTotal, mismatch, anchor, items: prim.items,
    detail: ok ? '主断言 ' + itemTotal + ' 项全等，锚点复算一致（' + anchor.callLine + '/' + anchor.releaseLine + ' 行）' : '主断言或锚点复算不一致' };
}

const pass = wanted.every((s) => results[s] !== undefined && results[s].pass === true);
// totalItems 汇总按 w4 报（NO_ITEMS 不算通过）
const totalItems = results.w4 === undefined ? 0 : (results.w4.totalItems || 0);
if (!pass && wanted.includes('w4') && totalItems === 0) {
  process.stderr.write('FAIL NO_ITEMS：w4 未产出可比较项，等价/接线未证明\n');
}
const report = { case: 'manga-data-gateway-wiring', stage: args.stage, pass, totalItems, results };
writeFileSync(join(OUT, 'evidence.json'), JSON.stringify(report, null, 2) + '\n');

if (args.json) process.stdout.write(JSON.stringify(report, null, 2) + '\n');
else {
  for (const s of wanted) process.stdout.write(s + ': ' + (results[s].pass ? 'PASS' : 'FAIL') + ' — ' + results[s].detail + '\n');
  process.stdout.write('结果: ' + (pass ? 'PASS' : 'FAIL') + '（totalItems=' + totalItems + '）\n');
}
process.exit(pass ? 0 : 1);
