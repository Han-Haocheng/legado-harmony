#!/usr/bin/env node
// cases/bridge-source-rss-projection/src/prepare.mjs —— 产品 sha 钉 + .ets→.ts 重放树 + 边界替身。
// 真身：SourceMethods / RssMethods（bridge 行投影）+ BookSource / RssSource / RssArticle / BaseRssArticle
//   + 规则实体 7 文件（BookListRule/SearchRule/ExploreRule/BookInfoRule/TocRule/ContentRule/ReviewRule/RuleJson）
//   + BusSpec / BusPage。
// 替身：di/AppModule、ui/rss/RssModule（内存表）、BookSourceImport、RssSourceEditRepository、RssSourceJson、
//   RuleSub/Cache/ExploreKind/RssReadRecord/RssStar/RuleData/RuleBigDataHelp/BookSourceExtensions/StringExtensions、
//   @kit.BasicServicesKit（BusinessError）。
// fail-closed：任一产品钉漂移或被测文件缺失 exit 2。
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(realpathSync(HERE), '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

const PRODUCT_PIN_SHA = [
  ['entry/src/main/ets/bridge/methods/SourceMethods.ets', '1b5352b00b4e850486c1f37e751417e40bc5303d0e2f9715ef855e48093cbaa6'],
  ['entry/src/main/ets/bridge/methods/RssMethods.ets', '389b34bfe7735c2352d0fa2c513dcb79010fbd1eadca369f6357f0134b8c0944'],
  ['entry/src/main/ets/bridge/BusSpec.ets', 'd831467490e791ca9bd3763fcb17cc0a2f89c3009e95ba0a81725e67953385ef'],
  ['entry/src/main/ets/bridge/BusPage.ets', '22aa5f951734fcbd7db60c70eec29f8f7aaf4da201adda75ae0cb7d8b3ac7afc'],
  ['entry/src/main/ets/data/entities/BookSource.ets', 'f9de13613d6bbd6a622e86dec52aad8040d65471a4b20a179216f826b4180c6a'],
  ['entry/src/main/ets/data/entities/RssSource.ets', 'adee434d929d696b3fdcf03167b5ba42daad877869e3bd85e81794872f1ac110'],
  ['entry/src/main/ets/data/entities/RssArticle.ets', 'c3289dcc623097221743a3b7e9bb14846953a2a37c058f046814377e86790f4d'],
  ['entry/src/main/ets/data/entities/BaseRssArticle.ets', '6c908cb2f64bb83a2bcb01657bcd874eef5c75b914cfff320cd6df0a42f3e4f3'],
  ['entry/src/main/ets/data/entities/rule/BookListRule.ets', 'e99b62d2128d829a0221cf1c4d60e3049b8cbdb872475860a2d6aff5135970b5'],
  ['entry/src/main/ets/data/entities/rule/SearchRule.ets', '3a0b655aa28eed68cccb6e81b63d64d8dbcc471102b396b9a4233f0810a2d274'],
  ['entry/src/main/ets/data/entities/rule/ExploreRule.ets', '5caec0f7ac1e92941d2304551596267a28f6fc0e3587b9b85104708705032afe'],
  ['entry/src/main/ets/data/entities/rule/BookInfoRule.ets', '62f365e39dfe8fe576b17bbc49934f44de43b21e26a69607993ef3292e1493d3'],
  ['entry/src/main/ets/data/entities/rule/TocRule.ets', 'cb68bf443cea9cb552353bf9bcf7d3ae69dfd176f92a4d7bc1bc4966390dcae2'],
  ['entry/src/main/ets/data/entities/rule/ContentRule.ets', '5256749bcb45d3af837d9a78ddd3c35c4a87a9de25b6845cbea3fc30a4aea535'],
  ['entry/src/main/ets/data/entities/rule/ReviewRule.ets', 'f45fa5148d53691cd2db642900821f4b361b6a61ef99d887bfb63e5b6abf4766'],
  ['entry/src/main/ets/data/entities/rule/RuleJson.ets', '69a65a224b6eee5eb68a805dd589abb4dadbbd9302f365510f0bc12b22259b73'],
];

const COPY_SET = [
  ['entry/src/main/ets/bridge/methods/SourceMethods.ets', 'entry/src/main/ets/bridge/methods/SourceMethods.ts'],
  ['entry/src/main/ets/bridge/methods/RssMethods.ets', 'entry/src/main/ets/bridge/methods/RssMethods.ts'],
  ['entry/src/main/ets/bridge/BusSpec.ets', 'entry/src/main/ets/bridge/BusSpec.ts'],
  ['entry/src/main/ets/bridge/BusPage.ets', 'entry/src/main/ets/bridge/BusPage.ts'],
  ['entry/src/main/ets/data/entities/BookSource.ets', 'entry/src/main/ets/data/entities/BookSource.ts'],
  ['entry/src/main/ets/data/entities/RssSource.ets', 'entry/src/main/ets/data/entities/RssSource.ts'],
  ['entry/src/main/ets/data/entities/RssArticle.ets', 'entry/src/main/ets/data/entities/RssArticle.ts'],
  ['entry/src/main/ets/data/entities/BaseRssArticle.ets', 'entry/src/main/ets/data/entities/BaseRssArticle.ts'],
  ['entry/src/main/ets/data/entities/rule/BookListRule.ets', 'entry/src/main/ets/data/entities/rule/BookListRule.ts'],
  ['entry/src/main/ets/data/entities/rule/SearchRule.ets', 'entry/src/main/ets/data/entities/rule/SearchRule.ts'],
  ['entry/src/main/ets/data/entities/rule/ExploreRule.ets', 'entry/src/main/ets/data/entities/rule/ExploreRule.ts'],
  ['entry/src/main/ets/data/entities/rule/BookInfoRule.ets', 'entry/src/main/ets/data/entities/rule/BookInfoRule.ts'],
  ['entry/src/main/ets/data/entities/rule/TocRule.ets', 'entry/src/main/ets/data/entities/rule/TocRule.ts'],
  ['entry/src/main/ets/data/entities/rule/ContentRule.ets', 'entry/src/main/ets/data/entities/rule/ContentRule.ts'],
  ['entry/src/main/ets/data/entities/rule/ReviewRule.ets', 'entry/src/main/ets/data/entities/rule/ReviewRule.ts'],
  ['entry/src/main/ets/data/entities/rule/RuleJson.ets', 'entry/src/main/ets/data/entities/rule/RuleJson.ts'],
];

function sha256(text) {
  return createHash('sha256').update(text, 'utf8').digest('hex');
}

function fail(message) {
  process.stderr.write('prepare(bridge-source-rss-projection): ' + message + '\n');
  process.exit(2);
}

for (const [pinPath, want] of PRODUCT_PIN_SHA) {
  const from = join(REPO, pinPath);
  if (!existsSync(from)) fail('钉值文件缺失: ' + pinPath);
  const got = sha256(readFileSync(from, 'utf8'));
  if (got !== want) fail('产品钉漂移: ' + pinPath);
}

function stubRel(dst, stubName) {
  const dir = dst.slice(0, dst.lastIndexOf('/'));
  const rel = dir.replace(/^entry\/src\/main\/ets\/?/, '');
  const depth = rel === '' ? 0 : rel.split('/').length;
  const up = [];
  for (let i = 0; i < depth; i++) up.push('..');
  return up.join('/') + (up.length > 0 ? '/' : '') + 'stubs/' + stubName;
}

function toRunnable(text, dst) {
  const kitStub = stubRel(dst, 'KitBasicServices.ts');
  const swapped = text
    .replace(/(from\s+)(['"])@kit\.BasicServicesKit\2/g, '$1$2' + kitStub + '$2')
    .replace(/(from\s+)(['"])([^'"]+)\.ets\2/g, (m, pre, q, p) => pre + q + p + '.ts' + q)
    .replace(/(from\s+)(['"])(\.\.?\/[^'"]+?)(?<!\.ts)\2/g, (m, pre, q, p) => pre + q + p + '.ts' + q);
  return swapped;
}

const rendered = new Map();
const typeNames = new Set();
for (const [src, dst] of COPY_SET) {
  const from = join(REPO, src);
  if (!existsSync(from)) fail('被测文件缺失: ' + src);
  const body = toRunnable(readFileSync(from, 'utf8'), dst);
  rendered.set(dst, body);
  for (const m of body.matchAll(/export\s+(?:type|interface)\s+(\w+)/g)) typeNames.add(m[1]);
}

function splitImports(text) {
  return text.replace(/import\s*(?:type\s*)?\{([^}]+)\}\s*from\s*(['"][^'"]+['"])/g, (m, bindings, fromPart) => {
    const names = bindings.split(',').map((s) => s.trim()).filter(Boolean);
    const types = names.filter((n) => typeNames.has(n));
    const values = names.filter((n) => !typeNames.has(n));
    const parts = [];
    if (types.length > 0) parts.push('import type { ' + types.join(', ') + ' } from ' + fromPart + ';');
    if (values.length > 0) parts.push('import { ' + values.join(', ') + ' } from ' + fromPart + ';');
    return parts.join('\n');
  });
}

rmSync(join(HERE, '..', '.tmp'), { recursive: true, force: true });
for (const [src, dst] of COPY_SET) {
  const to = join(TREE, dst);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, splitImports(rendered.get(dst)));
}

function writeStub(rel, lines) {
  const to = join(TREE, 'entry/src/main/ets', rel);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, lines.join('\n') + '\n');
}

writeStub('stubs/CaseState.ts', [
  '// case 替身：内存数据表（stubs 与 scenarios 共用）',
  'export const caseState = { bookSources: [], rssSources: [], rssArticles: [], calls: [] };',
]);
writeStub('stubs/KitBasicServices.ts', [
  '// case 替身：@kit.BasicServicesKit BusinessError',
  'export class BusinessError extends Error { constructor() { super("BusinessError"); this.code = 0; } }',
]);
writeStub('di/AppModule.ts', [
  '// case 替身：di/AppModule（只给投影路径所需的 DAO / 仓储内存面）',
  "import { caseState } from '../stubs/CaseState.ts';",
  'function includesGroup(group, want) {',
  '  if (group === null || group === undefined) return false;',
  '  return String(group).split(/[\\s,;，；]+/).filter((x) => x.length > 0).indexOf(want) >= 0;',
  '}',
  'export const AppModule = {',
  '  bookSourceDao: {',
  '    async all() { caseState.calls.push("bookSourceDao.all"); return caseState.bookSources; },',
  '    async allEnabled() { caseState.calls.push("bookSourceDao.allEnabled"); return caseState.bookSources.filter((s) => s.enabled === true); },',
  '    async allDisabled() { caseState.calls.push("bookSourceDao.allDisabled"); return caseState.bookSources.filter((s) => s.enabled === false); },',
  '    async groupSearch(group) { caseState.calls.push("bookSourceDao.groupSearch:" + group); return caseState.bookSources.filter((s) => includesGroup(s.bookSourceGroup, group)); },',
  '    async getBookSource(url) { caseState.calls.push("bookSourceDao.getBookSource:" + url); const hit = caseState.bookSources.find((s) => s.bookSourceUrl === url); return hit === undefined ? null : hit; },',
  '  },',
  '  rssSources: {',
  '    async getByKey(url) { caseState.calls.push("rssSources.getByKey:" + url); const hit = caseState.rssSources.find((s) => s.sourceUrl === url); return hit === undefined ? null : hit; },',
  '    async deleteSources(_sources) { return 0; },',
  '  },',
  '  ruleSubscriptionRepository: { async all() { return []; } },',
  '  rssStar: {},',
  '  rssArticle: {},',
  '  cache: {},',
  '  bookSources: {},',
  '};',
]);
writeStub('ui/rss/RssModule.ts', [
  '// case 替身：ui/rss/RssModule（sources / articles 内存面）',
  "import { caseState } from '../../stubs/CaseState.ts';",
  'function includesGroup(group, want) {',
  '  if (group === null || group === undefined) return false;',
  '  return String(group).split(/[\\s,;，；]+/).filter((x) => x.length > 0).indexOf(want) >= 0;',
  '}',
  'function recordAndFilter(fn, pred) { caseState.calls.push(fn); return caseState.rssSources.filter(pred); }',
  'export const RssModule = {',
  '  sources: {',
  '    async flowAll() { return recordAndFilter("rssSources.flowAll", () => true); },',
  '    async flowDisabled() { return recordAndFilter("rssSources.flowDisabled", (s) => s.enabled === false); },',
  '    async flowEnabled() { return recordAndFilter("rssSources.flowEnabled", (s) => s.enabled === true); },',
  '    async flowSearch(key) { return recordAndFilter("rssSources.flowSearch:" + key, (s) => String(s.sourceName).indexOf(key) >= 0 || String(s.sourceUrl).indexOf(key) >= 0); },',
  '    async flowGroupSearch(group) { return recordAndFilter("rssSources.flowGroupSearch:" + group, (s) => includesGroup(s.sourceGroup, group)); },',
  '    async flowEnabledSearch(key) { return recordAndFilter("rssSources.flowEnabledSearch:" + key, (s) => s.enabled === true && (String(s.sourceName).indexOf(key) >= 0 || String(s.sourceUrl).indexOf(key) >= 0)); },',
  '    async flowEnabledByGroup(group) { return recordAndFilter("rssSources.flowEnabledByGroup:" + group, (s) => s.enabled === true && includesGroup(s.sourceGroup, group)); },',
  '  },',
  '  articles: {',
  '    async flowByOriginSort(origin, sort) { caseState.calls.push("articles.flowByOriginSort:" + origin + ":" + sort); return caseState.rssArticles.filter((a) => a.origin === origin); },',
  '  },',
  '};',
]);
writeStub('service/BookSourceImport.ts', [
  '// case 替身：service/BookSourceImport（source.import 未在场景内调用）',
  'export class BookSourceImportResult { constructor() { this.inserted = 0; this.updated = 0; this.skipped = 0; this.failed = 0; this.errors = []; } }',
  'export class BookSourceImport { static async importText(_text, _repo) { return new BookSourceImportResult(); } }',
]);
writeStub('data/repository/RssSourceEditRepository.ts', [
  '// case 替身：RssSourceEditRepository（rssSource.save 未在场景内调用）',
  'export class RssSourceEditRepository { constructor(..._args) {} async findByUrl(_url) { return null; } async save(_old, _source) { return false; } }',
]);
writeStub('data/repository/RssSourceJson.ts', [
  '// case 替身：RssSourceJson（rssSource.save/import 未在场景内调用）',
  'export function parseImportSources(_text) { return []; }',
  'export function rssSourceFromJson(_raw) { return {}; }',
  'export function rssSourcesToJson(_list) { return "[]"; }',
]);
writeStub('data/entities/RuleSub.ts', [
  '// case 替身：RuleSub 实体（rssRuleSub.* 未在场景内调用）',
  'export class RuleSub { constructor() { this.id = 0; this.name = ""; this.url = ""; this.type = 0; this.customOrder = 0; this.autoUpdate = false; this.update = 0; } }',
]);
writeStub('data/entities/Cache.ts', [
  '// case 替身：Cache 实体（BookSource 变量方法未在场景内调用）',
  'export class Cache { constructor() { this.key = ""; this.value = ""; this.deadline = 0; } }',
]);
writeStub('data/entities/rule/ExploreKind.ts', [
  '// case 替身：ExploreKind（BookSource.exploreKinds 未在场景内调用）',
  'export class ExploreKind { constructor() { this.title = ""; this.url = ""; this.type = ""; } }',
]);
writeStub('help/source/BookSourceExtensions.ts', [
  '// case 替身：BookSourceExtensions（exploreKinds 未在场景内调用）',
  'export async function exploreKindsOf(_source) { return []; }',
  'export function clearExploreKindsCacheOf(_source) {}',
]);
writeStub('data/entities/RssReadRecord.ts', [
  '// case 替身：RssReadRecord（RssArticle.toRecord 未在场景内调用）',
  'export class RssReadRecord {}',
]);
writeStub('data/entities/RssStar.ts', [
  '// case 替身：RssStar（RssArticle.toStar 未在场景内调用）',
  'export class RssStar {}',
]);
writeStub('model/analyzeRule/RuleData.ts', [
  '// case 替身：RuleData（BaseRssArticle 基类父类；变量方法未在场景内调用）',
  'export class RuleData { constructor() { this.variableMap = new Map(); } putVariable(_key, _value) { return true; } }',
]);
writeStub('help/RuleBigDataHelp.ts', [
  '// case 替身：RuleBigDataHelp（大变量未在场景内调用）',
  'export class RuleBigDataHelp { static putRssVariable(_origin, _link, _key, _value) {} static getRssVariable(_origin, _link, _key) { return null; } }',
]);
writeStub('data/dao/CacheDao.ts', [
  '// case 替身：CacheDao（type-only import；不用于场景）',
  'export class CacheDao {}',
]);
writeStub('utils/StringExtensions.ts', [
  '// case 替身：StringExtensions.splitNotBlankRegex（RssSource.addGroup 未在场景内调用）',
  'export function splitNotBlankRegex(text, regex) { return String(text).split(regex).filter((x) => x.trim().length > 0); }',
]);

process.stdout.write(JSON.stringify({ ok: true, copied: COPY_SET.length, tree: TREE }) + '\n');
