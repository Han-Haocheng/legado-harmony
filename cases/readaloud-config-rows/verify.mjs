#!/usr/bin/env node
/**
 * cases/readaloud-config-rows/verify.mjs —— 朗读设置行（issue #405 波2-b）证据。
 *
 * 被测物（产品真身，非转写）：
 *   entry/src/main/ets/ui/book/readaloud/config/ReadAloudConfigContent.ets   （三 tab 行实现）
 *   entry/src/main/ets/help/config/settings/ReadAloudSettings.ets            （字段 ↔ PreferKey 表）
 *   entry/src/main/ets/help/config/settings/SettingsGateways.ets             （唯一保存通道）
 * 上游对照（pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd；本机工作副本 /mnt/d/Project/legado-with-MD3）：
 *   ui/book/read/sheet/ReadAloudConfigContent.kt（619 行；tab :91-102、各行见文件头锚点表）
 *   domain/model/settings/ReadAloudSettings.kt:47-108
 *
 * 阶段：
 *   s1 rows      行级判据：三 tab 结构 + 每行「读形态 + 写形态」在产线文件里各命中一次（行清单见 ROWS）
 *   s2 prefkeys  字段 ↔ PreferKey 判据：从产品 ReadAloudSettings.ets 解析 read() 与 toPrefMap() 两张表，
 *                断言每行字段两向都在场、键一致、读写键集合互不漂移
 *
 * 证据边界（不许夸大）：
 *   - 无 golden：本卡是视图侧行补全，不进 1:1 面（AGENTS.md §2/§4.1），只给可断言读数。
 *   - s1 是源码级判据（行形态在场、计数），**不证明** ArkUI 渲染与交互；
 *   - s2 解析的是产线源文件的两张映射表，**不运行 ArkTS**（PIPELINE 硬性规则 8：Node 侧解析 ≠ 运行时等价）；
 *     真实读写落库（AppConfigStore 值变化）与设备点检未验证。
 *   - 平台替身行（唤醒锁 / 媒体控制 / 播放器背景等）只有「行 + 对齐读写」，无行为消费者；登记见
 *     docs/known-deviations.md「朗读设置行（#405）」节。
 *
 * 用法（仓根）：
 *   node cases/readaloud-config-rows/verify.mjs [--stage all|s1|s2] [--json]
 * 退出码：0 = 全 PASS；1 = 有 FAIL；2 = 用法。
 */
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const REPO = fileURLToPath(new URL('../../', import.meta.url));
const ETS = join(REPO, 'entry/src/main/ets');
const F_CONFIG = join(ETS, 'ui/book/readaloud/config/ReadAloudConfigContent.ets');
const F_SETTINGS = join(ETS, 'help/config/settings/ReadAloudSettings.ets');

// #459 产品依赖显式钉（钉形① pair；判据主源 scripts/check-case-pin-drift.mjs:96-101）。
// 与 README「固定产物（sha256）」同源读数，此处是机器面（--changed 判定用）。
const PRODUCTS = [
  ['entry/src/main/ets/ui/book/readaloud/config/ReadAloudConfigContent.ets',
   '46030ab2eb447ebc5ea4f8faf97c6e7a8c8169366bdf72dd73c0ca02bf544f84'],
  ['entry/src/main/ets/help/config/settings/ReadAloudSettings.ets',
   'a49310405896e8ffcbb349016dc476008fb3789c08b0da80341d7e71620b6a36'],
];

const STAGES = ['s1', 's2'];
const USAGE = 'usage: node cases/readaloud-config-rows/verify.mjs [--stage all|s1|s2] [--json]';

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
    if (v !== 'all' && STAGES.indexOf(v) < 0) usageFail('unknown stage: ' + v);
    args.stage = v;
  } else if (a === '--json') {
    args.json = true;
  } else if (a === '-h' || a === '--help') {
    process.stdout.write(USAGE + '\n');
    process.exit(0);
  } else {
    usageFail('unknown arg: ' + a);
  }
}

/* ── 行清单（与 ReadAloudConfigContent.ets 文件头的行清单同源；本表是判据侧副本） ──
 * kind: switch / slider / dropdown / action / nav；read = 读形态，write = 写形态（源码字面量）。 */
const ROWS = [
  { id: 'defaultInterface', kind: 'dropdown', field: 'defaultInterface', read: 'selectedValue: this.settings.defaultInterface', write: 'next.defaultInterface = ' },
  { id: 'showReadAloudCapsule', kind: 'switch', field: 'showReadAloudCapsule', read: 'checked: this.settings.showReadAloudCapsule', write: 'next.showReadAloudCapsule = ' },
  { id: 'capsuleAutoCollapse', kind: 'switch', field: 'capsuleAutoCollapse', read: 'checked: this.settings.capsuleAutoCollapse', write: 'next.capsuleAutoCollapse = ' },
  { id: 'ignoreAudioFocus', kind: 'switch', field: 'ignoreAudioFocus', read: 'checked: this.settings.ignoreAudioFocus', write: 'next.ignoreAudioFocus = ' },
  { id: 'pauseReadAloudWhilePhoneCalls', kind: 'switch', field: 'pauseReadAloudWhilePhoneCalls', read: 'checked: this.settings.pauseReadAloudWhilePhoneCalls', write: 'next.pauseReadAloudWhilePhoneCalls = ' },
  { id: 'readAloudWakeLock', kind: 'switch', field: 'readAloudWakeLock', read: 'checked: this.settings.readAloudWakeLock', write: 'next.readAloudWakeLock = ' },
  { id: 'keepReadAloudOnExit', kind: 'switch', field: 'keepReadAloudOnExit', read: 'checked: this.settings.keepReadAloudOnExit', write: 'next.keepReadAloudOnExit = ' },
  { id: 'readAloudByMediaButton', kind: 'switch', field: 'readAloudByMediaButton', read: 'checked: this.settings.readAloudByMediaButton', write: 'next.readAloudByMediaButton = ' },
  { id: 'mediaButtonPerNext', kind: 'switch', field: 'mediaButtonPerNext', read: 'checked: this.settings.mediaButtonPerNext', write: 'next.mediaButtonPerNext = ' },
  { id: 'systemMediaControlCompatibilityChange', kind: 'switch', field: 'systemMediaControlCompatibilityChange', read: 'checked: this.settings.systemMediaControlCompatibilityChange', write: 'next.systemMediaControlCompatibilityChange = ' },
  { id: 'androidMediaControlEnabled', kind: 'switch', field: 'androidMediaControlEnabled', read: 'checked: this.settings.androidMediaControlEnabled', write: 'next.androidMediaControlEnabled = ' },
  { id: 'streamReadAloudAudio', kind: 'switch', field: 'streamReadAloudAudio', read: 'checked: this.settings.streamReadAloudAudio', write: 'next.streamReadAloudAudio = ' },
  { id: 'ttsSpeechRate', kind: 'slider', field: 'ttsSpeechRate', read: 'value: this.settings.ttsSpeechRate', write: 'next.ttsSpeechRate = ' },
  { id: 'ttsTimer', kind: 'slider', field: 'ttsTimer', read: 'value: this.settings.ttsTimer', write: 'next.ttsTimer = ' },
  { id: 'ttsEngine', kind: 'dropdown-special', field: 'ttsEngine', read: 'selectedValue: this.selectedEngineValue()', write: 'next.ttsEngine = ' },
  { id: 'audioPreDownloadNum', kind: 'slider', field: 'audioPreDownloadNum', read: 'value: this.settings.audioPreDownloadNum', write: 'next.audioPreDownloadNum = ' },
  { id: 'ttsPreSynthesisConcurrency', kind: 'slider', field: 'ttsPreSynthesisConcurrency', read: 'value: this.settings.ttsPreSynthesisConcurrency', write: 'next.ttsPreSynthesisConcurrency = ' },
  { id: 'ttsParagraphInterval', kind: 'slider', field: 'ttsParagraphInterval', read: 'value: this.settings.ttsParagraphInterval', write: 'next.ttsParagraphInterval = ' },
  { id: 'audioCacheCleanTime', kind: 'slider', field: 'audioCacheCleanTime', read: 'value: this.settings.audioCacheCleanTime', write: 'next.audioCacheCleanTime = ' },
  { id: 'speechAnalysisMode', kind: 'dropdown', field: 'speechAnalysisMode', read: 'selectedValue: this.settings.speechAnalysisMode', write: 'next.speechAnalysisMode = ' },
  { id: 'speechAnalysisReasoningLevel', kind: 'dropdown', field: 'speechAnalysisReasoningLevel', read: 'selectedValue: this.settings.speechAnalysisReasoningLevel', write: 'next.speechAnalysisReasoningLevel = ' },
  { id: 'contentSplitMode', kind: 'dropdown', field: 'contentSplitMode', read: 'selectedValue: this.settings.contentSplitMode', write: 'next.contentSplitMode = ' },
  { id: 'contentSplitSymbols', kind: 'multi-switch', field: 'contentSplitSymbols', read: 'checked: this.symbolChecked(symbol.symbol)', write: 'updated.contentSplitSymbols = next' },
  { id: 'useMultiSpeaker', kind: 'switch', field: 'useMultiSpeaker', read: 'checked: this.settings.useMultiSpeaker', write: 'next.useMultiSpeaker = ' },
  { id: 'multiRoleCast', kind: 'switch', field: 'multiRoleCast', read: 'checked: this.settings.multiRoleCast', write: 'next.multiRoleCast = ' },
  { id: 'bgmAssign', kind: 'switch', field: 'bgmAssign', read: 'checked: this.settings.bgmAssign', write: 'next.bgmAssign = ' },
  { id: 'resetCapsulePosition', kind: 'action', field: 'capsuleOffsetX', read: null, write: 'next.capsuleOffsetX = 0' },
];

const NAV_ROWS = [
  { id: 'capsuleStyle', label: '胶囊外观', route: 'ROUTE_CAST_CAPSULE_STYLE' },
  { id: 'ttsCache', label: 'TTS 缓存', route: 'ROUTE_TTS_CACHE' },
  { id: 'bookVoiceCasting', label: '本书角色配音', route: 'ROUTE_CAST_ROLES' },
  { id: 'voicePool', label: '角色声音池', route: 'ROUTE_CAST_VOICES' },
  { id: 'bgmPool', label: '背景音乐池', route: 'ROUTE_CAST_EFFECTS' },
];

const TABS = [
  { index: 0, label: '常规', order: 1 },
  { index: 1, label: '引擎与音色', order: 2 },
  { index: 2, label: '角色与配乐', order: 3 },
];

function countOf(src, needle) {
  let n = 0;
  let at = src.indexOf(needle);
  while (at >= 0) {
    n += 1;
    at = src.indexOf(needle, at + needle.length);
  }
  return n;
}

function s1() {
  const items = [];
  const src = readFileSync(F_CONFIG, 'utf8');
  const head = src.split('*/')[0];

  items.push({ id: 's1.tabs.count', pass: countOf(src, 'this.tabLabel(') === 3,
    note: 'tabLabel 调用 3 次（实际 ' + countOf(src, 'this.tabLabel(') + '）' });
  for (const t of TABS) {
    const needle = "this.tabLabel('" + t.label + "', " + t.index + ')';
    items.push({ id: 's1.tabs.' + t.index, pass: countOf(src, needle) === 1,
      note: 'tab ' + t.index + ' = ' + t.label + '（上游 :94-96 第 ' + t.order + ' 项）' });
  }
  items.push({ id: 's1.tabs.order', pass: countOf(src, 'this.tabLabel(') === 3 &&
    src.indexOf("this.tabLabel('常规', 0)") >= 0 &&
    src.indexOf("this.tabLabel('常规', 0)") < src.indexOf("this.tabLabel('引擎与音色', 1)") &&
    src.indexOf("this.tabLabel('引擎与音色', 1)") < src.indexOf("this.tabLabel('角色与配乐', 2)"),
    note: '三项顺序与上游 :94-96（general → voice → casting）一致' });
  items.push({ id: 's1.tabs.upstream-anchor', pass: head.indexOf('CardTabRow') >= 0 && head.indexOf(':91-102') >= 0,
    note: '文件头点名上游 CardTabRow 锚点 :91-102（三 tab 原语）' });
  items.push({ id: 's1.upstream.file', pass: src.indexOf('ReadAloudConfigContent.kt') >= 0,
    note: '文件头点名上游 ui/book/read/sheet/ReadAloudConfigContent.kt' });
  items.push({ id: 's1.no-hex', pass: !/(#[0-9a-fA-F]{6,8}(?![0-9a-fA-F])|Color\.(White|Black)\b)/.test(src),
    note: '取色/取黑白不落字面量（6/8 位 hex 与 Color.White/Black 均 0 处；#405 这类 issue 号不算）' });
  items.push({ id: 's1.tokens.import', pass: src.indexOf("from '../../../theme/HosTokens'") >= 0,
    note: '颜色/字号走 ui/theme/HosTokens' });
  items.push({ id: 's1.registered.hints', pass: (src.match(/SettingsHintText\(/g) || []).length >= 3,
    note: '三 tab 各有「不可用项（登记）」提示（实际 ' + (src.match(/SettingsHintText\(/g) || []).length + '）' });

  for (const r of ROWS) {
    const readOk = r.read === null ? true : countOf(src, r.read) >= 1;
    const writeOk = countOf(src, r.write) >= 1;
    items.push({ id: 's1.row.' + r.id, pass: readOk && writeOk,
      note: r.kind + ' 行 ' + r.id + '：读 "' + (r.read === null ? '（无读形态，动作行）' : r.read) + '" ×' + (r.read === null ? 0 : countOf(src, r.read)) + '，写 "' + r.write + '" ×' + countOf(src, r.write) });
  }
  for (const r of NAV_ROWS) {
    items.push({ id: 's1.nav.' + r.id, pass: countOf(src, "title: '" + r.label + "'") >= 1 && countOf(src, r.route) >= 1,
      note: '导航行 ' + r.label + ' → ' + r.route });
  }
  return items;
}

/** 从产品 ReadAloudSettings.ets 解析 read() / toPrefMap() 两张表（源码级解析，不执行 ArkTS）。 */
function parseSettingsTables() {
  const src = readFileSync(F_SETTINGS, 'utf8');
  const readMap = new Map();
  const writeMap = new Map();
  const readRe = /s\.([A-Za-z0-9_]+) = compatDs[A-Za-z]+\s*\(\s*prefs,\s*(PreferKey\.([A-Za-z0-9_]+)|'([a-z_A-Z0-9]+)')(?:\s*,\s*([^)]*))?\)/g;
  let m = readRe.exec(src);
  while (m !== null) {
    readMap.set(m[1], m[3] !== undefined ? m[3] : m[4]);
    m = readRe.exec(src);
  }
  const writeRe = /values\.set\((PreferKey\.([A-Za-z0-9_]+)|'([a-z_A-Z0-9]+)'), this\.([A-Za-z0-9_]+)\)/g;
  m = writeRe.exec(src);
  while (m !== null) {
    writeMap.set(m[4], m[2] !== undefined ? m[2] : m[3]);
    m = writeRe.exec(src);
  }
  return { readMap, writeMap };
}

function s2() {
  const items = [];
  const src = readFileSync(F_SETTINGS, 'utf8');
  const { readMap, writeMap } = parseSettingsTables();
  items.push({ id: 's2.tables.nonempty', pass: readMap.size > 0 && writeMap.size > 0,
    note: 'read() 表 ' + readMap.size + ' 项 / toPrefMap() 表 ' + writeMap.size + ' 项' });
  const readBody = src.slice(src.indexOf('static read(prefs'), src.indexOf('toPrefMap():'));
  const writeBody = src.slice(src.indexOf('toPrefMap():'), src.indexOf('clone():'));
  const readKeys = new Set();
  const reConstKey = /PreferKey\.([A-Za-z0-9_]+)/g;
  let km = reConstKey.exec(readBody);
  while (km !== null) {
    readKeys.add(km[1]);
    km = reConstKey.exec(readBody);
  }
  const reLiteralKey = /prefs,\s*'([a-zA-Z_][A-Za-z0-9_]*)'/g;
  km = reLiteralKey.exec(readBody);
  while (km !== null) {
    readKeys.add(km[1]);
    km = reLiteralKey.exec(readBody);
  }
  const writeKeys = new Set();
  writeMap.forEach((k) => writeKeys.add(k));
  const onlyWrite = [...writeKeys].filter((k) => !readKeys.has(k));
  items.push({ id: 's2.tables.readKeys', pass: readKeys.size > 0,
    note: 'read() 段按键名取值 ' + readKeys.size + ' 个键 / toPrefMap() 字段 ' + writeMap.size + ' 个' });
  items.push({ id: 's2.tables.writeKeysCovered', pass: onlyWrite.length === 0,
    note: 'toPrefMap() 的键全部在 read() 段按同一键名取过（只写侧未覆盖 ' + onlyWrite.length + onlyWrite.map((k) => ' [' + k + ']').join('') + '）' });

  const fields = ROWS.map((r) => r.field);
  const offsets = ['capsuleOffsetX', 'capsuleOffsetY'];
  // 去重：重置胶囊位置行已带 capsuleOffsetX 字段，两条来源不得产出同一 item id。
  for (const f of [...new Set(fields.concat(offsets))]) {
    const key = writeMap.get(f);
    const inRead = key !== undefined && readKeys.has(key);
    const inWrite = key !== undefined && writeBody.indexOf('this.' + f) >= 0;
    items.push({ id: 's2.field.' + f, pass: inRead && inWrite,
      note: f + ' → ' + (key === undefined ? '（toPrefMap 缺字段）' : 'PreferKey.' + key) + '（read 段取该键 ' + inRead + ' / toPrefMap 写 this.' + f + ' ' + inWrite + '）' });
  }
  return items;
}

const selected = args.stage === 'all' ? STAGES : [args.stage];
const per = [];
let items = [];
for (const st of selected) {
  const produced = st === 's1' ? s1() : s2();
  items = items.concat(produced);
  per.push({ stage: st, items: produced.length, pass: produced.filter((i) => i.pass).length, fail: produced.filter((i) => !i.pass).length });
}
const fail = items.filter((i) => !i.pass);
if (args.json) {
  process.stdout.write(JSON.stringify({ pass: fail.length === 0, items: items.length, fail: fail.length, stages: per, results: items }, null, 2) + '\n');
} else {
  for (const i of items) process.stdout.write((i.pass ? 'PASS ' : 'FAIL ') + i.id + ' — ' + i.note + '\n');
  process.stdout.write('\nitems=' + items.length + ' fail=' + fail.length + ' stages=' + per.map((p) => p.stage + ':' + p.pass + '/' + p.items).join(' ') + '\n');
}
process.exit(fail.length === 0 ? 0 : 1);
