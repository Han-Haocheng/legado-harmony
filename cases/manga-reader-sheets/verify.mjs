#!/usr/bin/env node
/**
 * cases/manga-reader-sheets/verify.mjs —— 漫画「换源 / 缓存」两个 sheet 的接线判据（控制层，无 golden）。
 *
 * 被测链路（issue #353 PR2）：
 *   ui/book/manga/MangaReaderView.ets 顶栏两个入口
 *     -> MangaReaderModel.openSourceActions / openCacheActions（上游 MangaReaderIntent.OpenSourceActions / OpenCacheActions）
 *       -> MangaSourceActionsView.ets（上游 MangaReaderSheets.kt:69 MangaReaderSourceActionsSheet）
 *            换源：ChangeSourceUseCase.findCandidate -> MangaReaderActionRepository.changeSource（删旧书 + 插新书 + 插目录 + 广播）
 *       -> MangaCacheActionsView.ets（上游 MangaReaderSheets.kt:315 MangaReaderCacheActionsSheet）
 *            缓存：MangaCacheRangePolicy.mangaCacheRangeOf -> CacheBookDownloadRepository.startByRange（CacheBook.startAll）
 *
 * 判据（控制层口径，AGENTS.md §2）：模型对齐 + 操作结果可断言。本 case 断言的是**接线事实与区间纯函数语义**，
 * 不是与上游 Android 实现逐字等价——那是 1:1 面的 golden 口径，本 case 不产 golden、不声明 fidelity。
 *
 * 用法（仓根）：node cases/manga-reader-sheets/verify.mjs [--stage all|s1|s2|s3|s4|s5] [--json]
 * 退出码：0 = PASS；1 = FAIL；2 = 用法 / 前置错误。
 */
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const CASE_DIR = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(CASE_DIR, '../..');
const ET = join(REPO, 'entry/src/main/ets');
const OUT = join(REPO, 'out', 'manga-reader-sheets');
const STAGES = ['s1', 's2', 's3', 's4', 's5'];
// 每阶段主断言条数（判据表即口径）：s1 契约 3 / s2 模型入口 3 / s3 视图接线 7 / s4 换源落库链 7 / s5 缓存链 5 + 区间重放 12
const ITEMS = { s1: 3, s2: 3, s3: 7, s4: 7, s5: 17 };
const EXPECT_ITEMS = ITEMS.s1 + ITEMS.s2 + ITEMS.s3 + ITEMS.s4 + ITEMS.s5;
const POLICY_SHA = '2239b9d226bfc3d42e2c635676d7689e92bf1787b66cad7109137a174f01fecf';
const FILES = {
  contract: 'entry/src/main/ets/ui/book/manga/MangaReaderContract.ets',
  model: 'entry/src/main/ets/ui/book/manga/MangaReaderModel.ets',
  view: 'entry/src/main/ets/ui/book/manga/MangaReaderView.ets',
  sourceView: 'entry/src/main/ets/ui/book/manga/MangaSourceActionsView.ets',
  cacheView: 'entry/src/main/ets/ui/book/manga/MangaCacheActionsView.ets',
  policy: 'entry/src/main/ets/ui/book/manga/MangaCacheRangePolicy.ets',
  actionRepo: 'entry/src/main/ets/data/repository/manga/MangaReaderActionRepository.ets',
  cacheRepo: 'entry/src/main/ets/data/repository/CacheBookDownloadRepository.ets'
};

const USAGE = '用法：node cases/manga-reader-sheets/verify.mjs [--stage all|' + STAGES.join('|') + '] [--json]';

function usageFail(msg) {
  process.stderr.write('verify.mjs: ' + msg + '\n' + USAGE + '\n');
  process.exit(2);
}
const argv = process.argv.slice(2);
const args = { stage: 'all', json: false };
for (let i = 0; i < argv.length; i++) {
  const a = argv[i];
  if (a === '--stage') {
    const v = argv[++i];
    if (v === undefined || (v !== 'all' && !STAGES.includes(v))) usageFail('未知阶段：' + v);
    args.stage = v;
  } else if (a === '--json') args.json = true;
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
const sha256 = (text) => createHash('sha256').update(text, 'utf8').digest('hex');

/** 递归列出产品树里的 .ets（手写 walker，不用 Node 的 recursive 选项，避免 Dirent 版本差异）。 */
function walkEts(dir, acc) {
  let entries = [];
  try { entries = readdirSync(dir, { withFileTypes: true }); } catch (e) { return acc; }
  for (const e of entries) {
    const abs = join(dir, e.name);
    if (e.isDirectory()) walkEts(abs, acc);
    else if (e.name.endsWith('.ets')) acc.push(abs);
  }
  return acc;
}

/** 上游 MangaReaderViewModel.cacheChapters(selection) 的区间表（CURRENT / FOLLOWING / ALL 三档 + 三条守卫）。 */
function replayTable(mod) {
  const sel = mod.MangaCacheSelection;
  return [
    ['current_mid', sel.CURRENT, 3, 10, '3,3'],
    ['following_mid', sel.FOLLOWING, 3, 10, '4,9'],
    ['all_mid', sel.ALL, 3, 10, '0,9'],
    ['following_last', sel.FOLLOWING, 9, 10, 'null'],
    ['following_single_chapter', sel.FOLLOWING, 0, 1, 'null'],
    ['current_first', sel.CURRENT, 0, 1, '0,0'],
    ['all_single_chapter', sel.ALL, 0, 1, '0,0'],
    ['no_chapters', sel.CURRENT, 0, 0, 'null'],
    ['index_out_of_range', sel.ALL, 5, 5, 'null'],
    ['following_second_last', sel.FOLLOWING, 4, 5, 'null'],
    ['current_second_chapter', sel.CURRENT, 2, 5, '2,2'],
    ['unknown_selection', -1, 2, 5, 'null']
  ];
}

const model = read(FILES.model);
const view = read(FILES.view);
const sourceView = read(FILES.sourceView);
const contract = read(FILES.contract);
const actionRepo = read(FILES.actionRepo);
const cacheRepo = read(FILES.cacheRepo);
const policy = read(FILES.policy);
const missing = [model, view, sourceView, contract, actionRepo, cacheRepo, policy].filter((r) => !r.ok).map((r) => r.error);
if (missing.length > 0) {
  process.stderr.write('FAIL 前置：' + missing.join('；') + '\n');
  process.exit(1);
}

mkdirSync(OUT, { recursive: true });
const results = {};

// s1：契约枚举（MangaReaderSheet 两个新档位 + 全枚举值互不重号）
if (wanted.includes('s1')) {
  const block = (contract.text.match(/export class MangaReaderSheet \{[\s\S]*?\n\}/) || [''])[0];
  const pairs = Array.from(block.matchAll(/static readonly (\w+): number = (\d+);/g));
  const byName = {};
  for (const p of pairs) byName[p[1]] = Number(p[2]);
  const values = pairs.map((p) => Number(p[2]));
  const distinct = new Set(values).size;
  const items = [
    { case: 'sheet_SOURCE_ACTIONS', value: String(byName.SOURCE_ACTIONS), want: '4' },
    { case: 'sheet_CACHE_ACTIONS', value: String(byName.CACHE_ACTIONS), want: '5' },
    { case: 'sheet_distinct_values', value: String(distinct), want: '6' }
  ];
  const ok = items.every((it) => it.value === it.want);
  results.s1 = { pass: ok, items, members: pairs.map((p) => p[1] + '=' + p[2]), detail: ok ? 'MangaReaderSheet 六档位，SOURCE_ACTIONS=4 / CACHE_ACTIONS=5 且值互不重号' : '契约枚举形状或取值不符（重号 / 缺档）' };
}

// s2：模型入口（上游 Intent 的两个命名入口 + openSheet 写 activeSheet）
if (wanted.includes('s2')) {
  const openSource = count(model.text, /openSourceActions\(\): void \{\n    this\.openSheet\(MangaReaderSheet\.SOURCE_ACTIONS\);\n  \}/);
  const openCache = count(model.text, /openCacheActions\(\): void \{\n    this\.openSheet\(MangaReaderSheet\.CACHE_ACTIONS\);\n  \}/);
  const setActive = count(model.text, /this\.state\.activeSheet = sheet;/);
  const items = [
    { case: 'model_intent_openSourceActions', value: String(openSource), want: '1' },
    { case: 'model_intent_openCacheActions', value: String(openCache), want: '1' },
    { case: 'model_openSheet_sets_activeSheet', value: String(setActive), want: '1' }
  ];
  const ok = items.every((it) => it.value === it.want);
  results.s2 = { pass: ok, items, detail: ok ? '模型两个上游 Intent 入口各自打开对应 sheet 档位，openSheet 落 activeSheet' : '模型入口与 sheet 档位未对齐' };
}

// s3：视图接线（两个入口按钮走模型 Intent；两个面板渲染；面板把回调接进模型）
if (wanted.includes('s3')) {
  const items = [
    { case: 'view_entry_source_intent', value: String(count(view.text, /this\.openSourceActions\(\);/)), want: '1' },
    { case: 'view_entry_cache_intent', value: String(count(view.text, /this\.openCacheActions\(\);/)), want: '1' },
    { case: 'view_panel_source_rendered', value: String(count(view.text, /MangaSourceActionsView\(\{/)), want: '1' },
    { case: 'view_panel_cache_rendered', value: String(count(view.text, /MangaCacheActionsView\(\{/)), want: '1' },
    { case: 'source_list_uses_HdsListItemCard', value: String(count(sourceView.text, /HdsListItemCard\(this\.sourceRowOptions\(choice\)\)/)), want: '1' },
    { case: 'view_wires_changeSourceTo', value: String(count(view.text, /model\.changeSourceTo\(sourceUrl\);/)), want: '1' },
    { case: 'view_wires_cacheChapters', value: String(count(view.text, /model\.cacheChapters\(selection\);/)), want: '1' }
  ];
  const ok = items.every((it) => it.value === it.want);
  results.s3 = { pass: ok, items, detail: ok ? '顶栏两个入口走模型 Intent，两个面板已渲染，书源列表走官方列表行组件，回调接进模型（换源选源 / 缓存选档）' : '视图入口或面板接线缺失' };
}

// s4：换源落库链（模型 -> 找书 -> 动作仓储 -> 删旧书 / 插新书 / 插目录 / 广播），并确认全仓只有一份 changeSource 定义
if (wanted.includes('s4')) {
  const callChange = count(model.text, /await AppModule\.mangaReaderActionRepository\.changeSource\(book\.bookUrl, candidate\.book, candidate\.chapters\);/);
  const findCand = count(model.text, /ChangeSourceUseCase\.findCandidate\(source, book\.name, book\.author\)/);
  const delOld = count(actionRepo.text, /await this\.bookDao\.delete\(\[oldBook\]\);/);
  const insNew = count(actionRepo.text, /await this\.bookDao\.insert\(\[book\]\);/);
  const insToc = count(actionRepo.text, /await this\.bookChapterDao\.insert\(book\.bookUrl, toc\);/);
  const post = count(actionRepo.text, /AppEventBus\.post\(new SourceChangedEvent\(book\.bookUrl\)\);/);
  const defs = walkEts(ET, []).filter((abs) => /async changeSource\(/.test(readFileSync(abs, 'utf8')));
  const items = [
    { case: 'model_calls_actionRepo_changeSource', value: String(callChange), want: '1' },
    { case: 'model_uses_ChangeSourceUseCase', value: String(findCand), want: '1' },
    { case: 'repo_deletes_old_book', value: String(delOld), want: '1' },
    { case: 'repo_inserts_new_book', value: String(insNew), want: '1' },
    { case: 'repo_inserts_new_chapters', value: String(insToc), want: '1' },
    { case: 'repo_posts_SourceChangedEvent', value: String(post), want: '1' },
    { case: 'repo_single_changeSource_definition', value: String(defs.length), want: '1' }
  ];
  const ok = items.every((it) => it.value === it.want);
  results.s4 = { pass: ok, items, defs: defs.map((abs) => abs.slice(REPO.length + 1)), detail: ok ? '换源链完整：找书 -> changeSource 落库（删旧书 / 插新书 / 插目录 / 广播），且定义唯一' : '换源落库链断链或出现第二份 changeSource' };
}

// s5：缓存请求链（模型 -> 区间算法 -> 仓储 Range 请求 -> start -> CacheBook.startAll）+ 区间纯函数重放 + 政策文件 sha256
if (wanted.includes('s5')) {
  const callRange = count(model.text, /await AppModule\.cacheBookDownload\.startByRange\(book\.bookUrl, range\.start, range\.end\);/);
  const buildReq = count(cacheRepo.text, /selection: \{ startIndex: startIndex, endIndex: endIndex \},/);
  const callStart = count(cacheRepo.text, /await this\.start\(request\);/);
  const startAll = count(cacheRepo.text, /CacheBook\.startAll\(entries\);/);
  const policySha = sha256(policy.text);
  const items = [
    { case: 'model_calls_cacheBookDownload_startByRange', value: String(callRange), want: '1' },
    { case: 'cacheRepo_builds_range_request', value: String(buildReq), want: '1' },
    { case: 'cacheRepo_calls_start', value: String(callStart), want: '1' },
    { case: 'cacheRepo_start_calls_CacheBook_startAll', value: String(startAll), want: '1' },
    { case: 'policy_sha256_matches', value: policySha === POLICY_SHA ? '1' : '0', want: '1' }
  ];
  const tsPath = join(OUT, 'MangaCacheRangePolicy.ts');
  writeFileSync(tsPath, policy.text);
  let rows = [];
  let replayError = '';
  try {
    const mod = await import(pathToFileURL(tsPath).href);
    if (typeof mod.mangaCacheRangeOf !== 'function' || !mod.MangaCacheSelection) {
      throw new Error('policy 模块缺 mangaCacheRangeOf / MangaCacheSelection 导出');
    }
    for (const r of replayTable(mod)) {
      const label = r[0];
      let got = 'null';
      try {
        const value = mod.mangaCacheRangeOf(r[1], r[2], r[3]);
        got = value === null ? 'null' : String(value.start) + ',' + String(value.end);
      } catch (e) {
        got = 'throw:' + String(e && e.message ? e.message : e);
      }
      rows.push({ case: 'replay_' + label, value: got, want: r[4] });
    }
  } catch (e) {
    replayError = String(e && e.message ? e.message : e);
  }
  const all = items.concat(rows);
  const ok = replayError === '' && rows.length === 12 && all.every((it) => it.value === it.want);
  results.s5 = { pass: ok, items: all, replayError, policySha, detail: ok ? '缓存请求链完整（模型 -> Range 请求 -> start -> CacheBook.startAll），区间算法 12 行重放全等且文件 sha256 未漂移' : '缓存链断链 / 区间重放不一致 / 政策文件已漂移' };
}

const itemCountMismatch = wanted.filter((s) => results[s] !== undefined && (results[s].items || []).length !== ITEMS[s]);
const pass = wanted.every((s) => results[s] !== undefined && results[s].pass === true)
  && itemCountMismatch.length === 0
  && (wanted.length !== STAGES.length || wanted.reduce((n, s) => n + (results[s].items || []).length, 0) === EXPECT_ITEMS);
const totalItems = STAGES.reduce((n, s) => n + (results[s] === undefined ? 0 : (results[s].items || []).length), 0);
if (!pass && wanted.length === STAGES.length && totalItems === 0) {
  process.stderr.write('FAIL NO_ITEMS：未产出可比较项，接线未证明\n');
}
const report = { case: 'manga-reader-sheets', stage: args.stage, pass, totalItems, expectItems: EXPECT_ITEMS, itemCountMismatch, results };
writeFileSync(join(OUT, 'evidence.json'), JSON.stringify(report, null, 2) + '\n');

if (args.json) process.stdout.write(JSON.stringify(report, null, 2) + '\n');
else {
  for (const s of wanted) process.stdout.write(s + ': ' + (results[s].pass ? 'PASS' : 'FAIL') + ' — ' + results[s].detail + '\n');
  process.stdout.write('结果: ' + (pass ? 'PASS' : 'FAIL') + '（totalItems=' + totalItems + '/' + EXPECT_ITEMS + '）\n');
}
process.exit(pass ? 0 : 1);
