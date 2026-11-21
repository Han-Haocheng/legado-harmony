#!/usr/bin/env node
/**
 * 上游配置体系 -> 鸿蒙 ArkTS 生成器（W6 配置体系）。
 *
 * 只读上游，产出全部落在本文件域内：
 *   app/.../constant/PreferKey.kt                          -> harmony/.../constant/PreferKey.ets
 *   app/.../domain/model/settings/*.kt                      -> harmony/.../help/config/settings/*.ets
 *   app/.../data/repository/*.kt                            -> 同一批 .ets 里的 read()/toPrefMap()
 *   app/.../data/local/preferences/LocalPreferences.kt       -> LocalPreferencesKeys 键名
 *
 * 同时产出：
 *   verify/upstream-defaults.json   默认值真值表（check-defaults.mjs 的对照基准）
 *   verify/coverage.json            三向覆盖矩阵（字段 / read / toPrefMap）
 *   help/config/README.md           分组清单 + 默认值对照表 + 覆盖缺口
 *
 * 上游少数非 compatDsX(key) ?: default 形态的读取表达式不猜，统一列在下方 OVERRIDES。
 *
 * 用法：node harmony/entry/src/main/ets/help/config/verify/gen-settings.mjs
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const HARMONY_ETS = path.resolve(HERE, '../../..');
const REPO = path.resolve(HARMONY_ETS, '../../../../..');
const UP = path.join(REPO, 'app/src/main/java/io/legado/app');
const OUT_SETTINGS = path.join(HARMONY_ETS, 'help/config/settings');
const OUT_CONST = path.join(HARMONY_ETS, 'constant');

const L = (...parts) => parts.join('\n');
const norm = (s) => s.replace(/\s+/g, ' ').trim();
const read = (p) => fs.readFileSync(p, 'utf8');

/* ------------------------------------------------------------------ */
/* Kotlin 轻量解析                                                     */
/* ------------------------------------------------------------------ */

function splitArgs(text) {
  const parts = [];
  let depth = 0, start = 0, i = 0;
  const s = text;
  while (i < s.length) {
    const c = s[i];
    if (c === '"') { i++; while (i < s.length && s[i] !== '"') { if (s[i] === '\\') i++; i++; } i++; continue; }
    if (c === "'") { i++; while (i < s.length && s[i] !== "'") { if (s[i] === '\\') i++; i++; } i++; continue; }
    if (c === '(' || c === '{' || c === '[') depth++;
    else if (c === ')' || c === '}' || c === ']') depth--;
    else if (c === ',' && depth === 0) { parts.push(s.slice(start, i)); start = i + 1; }
    i++;
  }
  const last = s.slice(start);
  if (last.trim().length) parts.push(last);
  return parts;
}

function matchClose(s, openIdx) {
  const open = s[openIdx];
  const close = open === '(' ? ')' : open === '{' ? '}' : ']';
  let depth = 0, i = openIdx;
  while (i < s.length) {
    const c = s[i];
    if (c === '"') { i++; while (i < s.length && s[i] !== '"') { if (s[i] === '\\') i++; i++; } i++; continue; }
    if (c === "'") { i++; while (i < s.length && s[i] !== "'") { if (s[i] === '\\') i++; i++; } i++; continue; }
    if (c === open) depth++;
    else if (c === close) { depth--; if (depth === 0) return i; }
    i++;
  }
  return -1;
}

/* ------------------------------------------------------------------ */
/* 1. 键表                                                             */
/* ------------------------------------------------------------------ */

const preferKeySrc = read(path.join(UP, 'constant/PreferKey.kt'));
const preferKeys = [];
for (const m of preferKeySrc.matchAll(/const val\s+(\w+)\s*=\s*"([^"]*)"/g)) {
  preferKeys.push({ name: m[1], value: m[2] });
}

const localPrefSrc = read(path.join(UP, 'data/local/preferences/LocalPreferences.kt'));
const localPrefKeys = {};
const lpkBlock = localPrefSrc.match(/object LocalPreferencesKeys \{([\s\S]*?)\n\}/);
if (lpkBlock) {
  for (const m of lpkBlock[1].matchAll(/val\s+(\w+)\s*=\s*\w+PreferencesKey\("([^"]*)"\)/g)) {
    localPrefKeys[m[1]] = m[2];
  }
}
const localPrefKeysArr = Object.keys(localPrefKeys).map((k) => ({ name: k, value: localPrefKeys[k] }));

/* 枚举 / object 常量：用于把 Kotlin 默认值表达式折成字面量 */
const enumStored = {};
const objectConsts = {};
const ktFiles = [];
(function walk(dir) {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) walk(p);
    else if (e.name.endsWith('.kt')) ktFiles.push(p);
  }
})(UP);

for (const f of ktFiles) {
  const src = read(f);
  for (const m of src.matchAll(/enum class\s+(\w+)\s*\(val\s+\w+\s*:\s*String\)\s*\{/g)) {
    const open = src.indexOf('{', m.index + m[0].length - 1);
    const close = matchClose(src, open);
    const body = src.slice(open + 1, close);
    for (const e of body.matchAll(/^[ \t]*(\w+)\("([^"]*)"\)/gm)) {
      if (!(m[1] + '.' + e[1] in enumStored)) enumStored[m[1] + '.' + e[1]] = e[2];
    }
  }
  for (const m of src.matchAll(/object\s+(\w+)\s*\{([\s\S]*?)\n\}/g)) {
    for (const c of m[2].matchAll(/const val\s+(\w+)\s*=\s*([^\n]+)/g)) {
      const key = m[1] + '.' + c[1];
      if (!(key in objectConsts)) objectConsts[key] = norm(c[2]).replace(/,$/, '');
    }
  }
}

const constStr = {};
for (const f of ktFiles) {
  const src = read(f);
  for (const m of src.matchAll(/const val\s+(\w+)\s*=\s*"([^"]*)"/g)) {
    if (!(m[1] in constStr)) constStr[m[1]] = m[2];
  }
}

/* ------------------------------------------------------------------ */
/* 2. 设置实体（字段 + 上游构造默认值）                                 */
/* ------------------------------------------------------------------ */

const settingsDir = path.join(UP, 'domain/model/settings');
const models = [];
for (const f of fs.readdirSync(settingsDir).filter((x) => x.endsWith('.kt'))) {
  const src = read(path.join(settingsDir, f));
  const srcLines = src.split('\n');
  for (let i = 0; i < srcLines.length; i++) {
    const m = srcLines[i].match(/^data class\s+(\w+)\s*\(/);
    if (!m) continue;
    let depth = 0, body = '';
    for (let j = i; j < srcLines.length; j++) {
      const ln = srcLines[j];
      depth += (ln.match(/\(/g) || []).length - (ln.match(/\)/g) || []).length;
      body += ln + '\n';
      if (depth === 0) break;
    }
    const params = [];
    let doc = [];
    for (const rawLine of body.split('\n').slice(1)) {
      const t = rawLine.trim();
      if (t.startsWith('/**')) { doc.push(t.replace(/^\/\*\*/, '').replace(/\*\/$/, '').trim()); continue; }
      if (t.startsWith('*')) { doc.push(t.replace(/^\*\s?/, '').trim()); continue; }
      if (t.startsWith('*/')) continue;
      const pm = t.match(/^val\s+(\w+)\s*:\s*([^=]+?)\s*=\s*([\s\S]+?)\s*,?$/);
      if (pm) {
        params.push({ name: pm[1], type: norm(pm[2]), default: norm(pm[3]).replace(/,$/, ''), doc: doc.join(' ').trim() });
        doc = [];
      }
    }
    models.push({ file: f, name: m[1], params });
  }
}
const modelMap = {};
for (const m of models) modelMap[m.name] = m;

/* ------------------------------------------------------------------ */
/* 3. 仓库读取表达式 / 写回映射                                          */
/* ------------------------------------------------------------------ */

const repoDir = path.join(UP, 'data/repository');
const repoFiles = fs.readdirSync(repoDir).filter((x) => x.endsWith('.kt'));

const keyAliasByFile = {};
const constByFile = {};
const readers = {};
const prefMaps = {};

for (const f of repoFiles) {
  const src = read(path.join(repoDir, f));
  for (const m of src.matchAll(/(?:private |internal )?object\s+(\w+)\s*\{([\s\S]*?)\n {4}\}/g)) {
    const aliases = {};
    for (const a of m[2].matchAll(/val\s+(\w+)\s*=\s*(\w+)PreferencesKey\((PreferKey\.\w+|"[^"]*")\)/g)) {
      aliases[a[1]] = { type: a[2], ref: a[3] };
    }
    if (Object.keys(aliases).length) keyAliasByFile[f] = Object.assign(keyAliasByFile[f] || {}, aliases);
  }
  const consts = {};
  for (const m of src.matchAll(/private const val\s+(\w+)\s*=\s*"([^"]*)"/g)) consts[m[1]] = m[2];
  if (Object.keys(consts).length) constByFile[f] = consts;

  const re = /(?:internal |private |public )?fun Preferences\.(\w+)\(\)(?::\s*(\w+))?\s*(=|{)/g;
  for (const m of src.matchAll(re)) {
    const after = m.index + m[0].length;
    let bodyText;
    if (m[3] === '{') { const close = matchClose(src, after - 1); bodyText = src.slice(after, close); }
    else bodyText = src.slice(after);
    let cls = m[2];
    if (!cls) { const cm = bodyText.slice(0, 200).match(/(\w+Settings)\s*\(/); cls = cm ? cm[1] : null; }
    if (!cls || !cls.endsWith('Settings')) continue;
    const idx = bodyText.indexOf(cls + '(');
    if (idx < 0) continue;
    const open = idx + cls.length;
    const close = matchClose(bodyText, open);
    if (close < 0) continue;
    const args = splitArgs(bodyText.slice(open + 1, close)).map((a) => {
      const eq = a.indexOf('=');
      return { name: a.slice(0, eq).trim(), expr: norm(a.slice(eq + 1)) };
    }).filter((x) => x.name);
    readers[cls] = { file: f, fn: m[1], args, localVals: parseLocalVals(bodyText) };
  }
}

function parseLocalVals(bodyText) {
  const vals = {};
  for (const m of bodyText.matchAll(/val\s+(\w+)\s*=\s*([^\n]+)/g)) {
    const expr = norm(m[2]);
    if (!expr.includes('(')) continue;
    vals[m[1]] = expr;
  }
  return vals;
}

for (const f of repoFiles) {
  const src = read(path.join(repoDir, f));
  const re = /fun\s+(\w+Settings)\.(to\w*PrefMap)\(\)\s*:\s*Map<String,\s*Any\?>\s*=\s*mapOf\(/g;
  for (const m of src.matchAll(re)) {
    const open = src.indexOf('mapOf(', m.index) + 'mapOf'.length;
    const close = matchClose(src, open);
    const entries = splitArgs(src.slice(open + 1, close)).map((e) => {
      const m2 = norm(e).match(/^([\s\S]*?)\s+to\s+([\s\S]*)$/);
      return m2 ? { key: norm(m2[1]), value: norm(m2[2]) } : null;
    }).filter((x) => x && x.key && x.value);
    prefMaps[m[1]] = { file: f, fn: m[2], entries };
  }
}

/* ------------------------------------------------------------------ */
/* 4. 键名 / 默认值 解析                                                */
/* ------------------------------------------------------------------ */

function resolveKey(expr, file) {
  const e0 = norm(expr);
  const e = e0.endsWith('.name') ? e0.slice(0, -'.name'.length) : e0;
  const aliases = keyAliasByFile[file] || {};
  let m = e.match(/^(\w+)\.(\w+)$/);
  if (m) {
    const obj = m[1], field = m[2];
    if (obj === 'PreferKey') return { key: field, source: 'PreferKey' };
    if (aliases[field]) {
      const ref = aliases[field].ref;
      if (ref.startsWith('PreferKey.')) return { key: ref.slice('PreferKey.'.length), source: obj };
      if (ref.startsWith('"')) return { key: ref.replace(/^"|"$/g, ''), source: obj };
      const last = ref.split('.').pop();
      if (last in constStr) return { key: constStr[last], source: obj };
      return { key: last, source: obj };
    }
    if (obj === 'LocalPreferencesKeys' && localPrefKeys[field]) return { key: localPrefKeys[field], source: obj };
  }
  m = e0.match(/^(?:\w+\.)*LocalPreferencesKeys\.(\w+)\.name$/);
  if (m && localPrefKeys[m[1]]) return { key: localPrefKeys[m[1]], source: 'LocalPreferencesKeys' };
  m = e.match(/^"([^"]*)"$/);
  if (m) return { key: m[1], source: 'literal' };
  const fileConsts = constByFile[file] || {};
  if (fileConsts[e]) return { key: fileConsts[e], source: 'fileConst' };
  return null;
}

/** Kotlin 字面量/常量 -> JS 值（同时给出 ArkTS 字面量源码） */
function kotlinConst(expr) {
  let e = norm(expr).replace(/,$/, '');
  let m;
  if ((m = e.match(/^"([^"]*)"$/))) return { value: m[1], src: "'" + m[1].replace(/'/g, "\\'") + "'" };
  if (e === 'true' || e === 'false') return { value: e === 'true', src: e };
  if (e === 'null') return { value: null, src: 'null' };
  if (e === 'Int.MAX_VALUE') return { value: 2147483647, src: '2147483647' };
  if (e === 'Long.MAX_VALUE') return { value: 9223372036854775807, src: 'Number.MAX_SAFE_INTEGER' };
  if ((m = e.match(/^(0x[0-9A-Fa-f]+)\.toInt\(\)$/))) {
    const v = BigInt(m[1]) > 0x7FFFFFFFn ? Number(BigInt(m[1]) - 0x100000000n) : Number(BigInt(m[1]));
    return { value: v, src: String(v) };
  }
  if ((m = e.match(/^(-?\d[\d_]*)f$/))) return { value: Number(m[1].replace(/_/g, '')), src: String(Number(m[1].replace(/_/g, ''))) };
  if ((m = e.match(/^(-?\d[\d_]*)L?$/))) return { value: Number(m[1].replace(/_/g, '')), src: String(Number(m[1].replace(/_/g, ''))) };
  if (e === 'emptySet()' || e === 'emptyList()') return { value: [], src: '[]' };
  if (e in enumStored) return { value: enumStored[e], src: "'" + enumStored[e] + "'" };
  if (e in objectConsts) {
    const inner = objectConsts[e];
    const c = kotlinConst(inner);
    if (c) return c;
  }
  if (e.endsWith('.storageValue')) {
    const ref = e.slice(0, -'.storageValue'.length);
    if (ref in enumStored) return { value: enumStored[ref], src: "'" + enumStored[ref] + "'" };
    if (ref === 'AiReasoningLevel.OFF') return { value: 'off', src: "'off'" };
  }
  if (e === 'BookGroup.IdAll') return { value: -1, src: '-1' };
  if (e === 'TranslationConstants.PROVIDER_GOOGLE') return { value: 'google', src: "'google'" };
  if (e === 'TranslationConstants.PROVIDER_APP_AI') return { value: 'app_ai', src: "'app_ai'" };
  if (e === 'TranslationConstants.PROVIDER_OPENAI') return { value: 'openai', src: "'openai'" };
  return null;
}

/** 字段的 ArkTS 类型 */
function tsType(kotlinType) {
  const t = norm(kotlinType);
  if (t === 'String') return 'string';
  if (t === 'String?') return 'string | null';
  if (t === 'Int' || t === 'Long' || t === 'Float' || t === 'Double') return 'number';
  if (t === 'Boolean') return 'boolean';
  if (t === 'Set<String>') return 'string[]';
  if (t === 'List<ReadStyleItem>') return 'ReadStyleItem[]';
  if (/^[A-Z]\w*$/.test(t)) return 'string';
  throw new Error('tsType: 未映射的 Kotlin 类型 ' + kotlinType);
}

/** 字段默认值的 ArkTS 源码 */
function tsFieldDefault(kotlinType, defaultExpr) {
  const c = kotlinConst(defaultExpr);
  if (!c) throw new Error('tsFieldDefault: 无法解析默认值 ' + defaultExpr);
  const t = norm(kotlinType);
  if (t === 'Float') return String(Number(c.value));
  return c.src;
}

/* ------------------------------------------------------------------ */
/* 5. 手写覆盖：上游不是 compatDsX(key) ?: default 形态的读取            */
/* ------------------------------------------------------------------ */
/*
 * 每项返回 code（往 s.<field> 赋值的一段语句）与 default（真值表里的运行时默认值）。
 * kf(expr, file) 把 Kotlin 键表达式翻成 ArkTS 键表达式；file 是该 settings 的读取文件。
 */
const OVERRIDES = {
  'BookExportSettings.mangaExportFormat': {
    default: 'cbz',
    reads: ['compatDsString(PreferKey.mangaExportFormat)'],
    code: (kf, file) => L(
      "    s.mangaExportFormat = MangaExportFormat.fromValue(compatDsStringOrNull(prefs, " + kf('PreferKey.mangaExportFormat', file) + '));'),
    imports: ['compatDsStringOrNull'],
    extraImports: ['./SettingsEnums', 'MangaExportFormat'],
  },
  'AppShellSettings.navigationAnimationStyle': {
    default: 'default',
    reads: ['compatDsString(PreferKey.navigationAnimationStyle)'],
    code: (kf, file) => L(
      "    s.navigationAnimationStyle = NavigationAnimationStyle.fromStoredValue(compatDsStringOrNull(prefs, " + kf('PreferKey.navigationAnimationStyle', file) + '));'),
    imports: ['compatDsStringOrNull'],
    extraImports: ['./SettingsEnums', 'NavigationAnimationStyle'],
  },
  'AppShellSettings.textAnimationLevel': {
    default: 'slide',
    reads: ['compatDsString(PreferKey.textAnimationLevel)'],
    code: (kf, file) => L(
      "    s.textAnimationLevel = TextAnimationLevel.fromStoredValue(compatDsStringOrNull(prefs, " + kf('PreferKey.textAnimationLevel', file) + '));'),
    imports: ['compatDsStringOrNull'],
    extraImports: ['./SettingsEnums', 'TextAnimationLevel'],
  },
  'TranslationSettings.provider': {
    default: 'google',
    reads: ['compatDsString(PreferKey.llmProvider)'],
    code: (kf, file) => L(
      "    const storedProvider: string = compatDsString(prefs, " + kf('PreferKey.llmProvider', file) + ", TranslationConstants.PROVIDER_GOOGLE);",
      '    s.provider = storedProvider === TranslationConstants.PROVIDER_OPENAI',
      '      ? TranslationConstants.PROVIDER_APP_AI',
      '      : storedProvider;'),
    imports: ['compatDsString'],
    extraImports: ['./TranslationConstants', 'TranslationConstants'],
  },
  'OtherSettings.sourceEditMaxLine': {
    default: 2147483647,
    reads: ['compatDsInt(PreferKey.sourceEditMaxLine)'],
    code: (kf, file) => L(
      "    const rawSourceEditMaxLine: number = compatDsInt(prefs, " + kf('PreferKey.sourceEditMaxLine', file) + ', 2147483647);',
      '    s.sourceEditMaxLine = rawSourceEditMaxLine >= 10 ? rawSourceEditMaxLine : 2147483647;'),
    imports: ['compatDsInt'],
  },
  'DownloadCacheSettings.userAgent': {
    default: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.6613.40 Safari/537.36',
    reads: ['compatDsString(PreferKey.userAgent)'],
    code: (kf, file) => L(
      "    const storedUserAgent: string = compatDsString(prefs, " + kf('PreferKey.userAgent', file) + ", '');",
      '    s.userAgent = storedUserAgent.trim().length === 0 ? DEFAULT_USER_AGENT : storedUserAgent;'),
    imports: ['compatDsString'],
    prelude: L(
      '/** 上游 BuildConfig.Cronet_Main_Version = 128.0.6613.40（gradle.properties CronetVersion）拼出的默认 UA */',
      "export const DEFAULT_USER_AGENT: string = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
        + "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.6613.40 Safari/537.36';"),
  },
  'ReadSettings.showBrightnessView': {
    default: '0',
    reads: ['compatDsString(PreferKey.readBrightnessMode)', 'rawPrefValue(PreferKey.showBrightnessView)'],
    code: (kf, file) => L(
      '    const legacyShowBrightnessView: ConfigValue | undefined = rawPrefValue(prefs, '
        + kf('PreferKey.showBrightnessView', file) + ');',
      "    const legacyShowBrightnessViewStr: string = typeof legacyShowBrightnessView === 'string' ? legacyShowBrightnessView : '0';",
      '    s.showBrightnessView = compatDsString(prefs, ' + kf('PreferKey.readBrightnessMode', file)
        + ', legacyShowBrightnessViewStr);'),
    imports: ['compatDsString', 'rawPrefValue'],
  },
  'ReadSettings.brightnessVwPos': {
    default: '1',
    reads: ['compatDsString(PreferKey.readBrightnessControlPosition)', 'rawPrefValue(PreferKey.brightnessVwPos)'],
    code: (kf, file) => L(
      '    const legacyBrightnessPos: ConfigValue | undefined = rawPrefValue(prefs, '
        + kf('PreferKey.brightnessVwPos', file) + ');',
      '    let legacyBrightnessPosStr: string | null = null;',
      "    if (typeof legacyBrightnessPos === 'string') {",
      '      legacyBrightnessPosStr = legacyBrightnessPos;',
      "    } else if (typeof legacyBrightnessPos === 'boolean') {",
      "      legacyBrightnessPosStr = legacyBrightnessPos ? '1' : '0';",
      '    }',
      "    s.brightnessVwPos = compatDsString(prefs, " + kf('PreferKey.readBrightnessControlPosition', file)
        + ", legacyBrightnessPosStr !== null ? legacyBrightnessPosStr : '1');"),
    imports: ['compatDsString', 'rawPrefValue'],
  },
  'ReadSettings.paragraphCommentHeightPercent': {
    default: 0,
    reads: ['compatDsValue(Keys.ParagraphCommentHeightPercent)'],
    code: (kf, file) => L(
      '    const rawHeightPercent: number = compatDsInt(prefs, '
        + kf('Keys.ParagraphCommentHeightPercent', file) + ', 0);',
      '    s.paragraphCommentHeightPercent = PARAGRAPH_COMMENT_HEIGHT_OPTIONS.indexOf(rawHeightPercent) >= 0',
      '      ? rawHeightPercent',
      '      : 0;'),
    imports: ['compatDsInt'],
    prelude: L(
      '/** 上游 ReadSettings.paragraphCommentHeightOptions（0 表示使用书源提供的弹窗高度） */',
      'export const PARAGRAPH_COMMENT_HEIGHT_OPTIONS: number[] = [0, 30, 50, 70, 90, 100];'),
  },
  'ReadAloudSettings.contentSplitMode': {
    default: 'default',
    reads: ['compatDsString(PreferKey.readAloudContentSplitMode)', 'compatDsValue(ReadAloudKeys.ReadAloudContentSplitMigrated)', 'compatDsValue(ReadAloudKeys.ReadAloudByPage)'],
    code: (kf, file) => L(
      '    const storedSplitMode: string | null = compatDsStringOrNull(prefs, '
        + kf('PreferKey.readAloudContentSplitMode', file) + ');',
      "    if (storedSplitMode !== null) {",
      '      s.contentSplitMode = storedSplitMode;',
      '    } else if (compatDsBoolean(prefs, ' + kf('ReadAloudKeys.ReadAloudContentSplitMigrated', file) + ', false)) {',
      '      s.contentSplitMode = ReadAloudContentSplitMode.Default;',
      '    } else {',
      '      s.contentSplitMode = compatDsBoolean(prefs, ' + kf('ReadAloudKeys.ReadAloudByPage', file) + ', false)',
      '        ? ReadAloudContentSplitMode.Page',
      '        : ReadAloudContentSplitMode.Default;',
      '    }'),
    imports: ['compatDsStringOrNull', 'compatDsBoolean'],
    extraImports: ['./SettingsEnums', 'ReadAloudContentSplitMode'],
  },
  'ReadAloudSettings.contentSplitSymbols': {
    default: [],
    reads: ['compatDsValue(ReadAloudKeys.ReadAloudContentSplitSymbols)'],
    code: (kf, file) => L(
      '    s.contentSplitSymbols = compatDsStringSet(prefs, '
        + kf('ReadAloudKeys.ReadAloudContentSplitSymbols', file) + ', []);'),
    imports: ['compatDsStringSet'],
  },
  'ReadAloudSettings.ttsTimer': {
    default: 0,
    reads: ['compatDsValue(ReadAloudKeys.TtsTimer)'],
    code: (kf, file) => L(
      '    s.ttsTimer = PlaybackTimer.normalize(compatDsInt(prefs, ' + kf('ReadAloudKeys.TtsTimer', file) + ', 0));'),
    imports: ['compatDsInt'],
    extraImports: ['./PlaybackTimer', 'PlaybackTimer'],
  },
  'ReadAloudSettings.timerChapters': {
    default: 0,
    reads: ['compatDsValue(ReadAloudKeys.TimerChapters)'],
    code: (kf, file) => L(
      '    s.timerChapters = PlaybackTimer.normalizeChapters(compatDsInt(prefs, '
        + kf('ReadAloudKeys.TimerChapters', file) + ', 0));'),
    imports: ['compatDsInt'],
    extraImports: ['./PlaybackTimer', 'PlaybackTimer'],
  },
  'ReadAloudSettings.speechAnalysisReasoningLevel': {
    default: 'off',
    reads: ['compatDsValue(ReadAloudKeys.SpeechAnalysisReasoningLevel, AiReasoningLevel.OFF.storageValue)'],
    code: (kf, file) => L(
      "    s.speechAnalysisReasoningLevel = compatDsString(prefs, "
        + kf('ReadAloudKeys.SpeechAnalysisReasoningLevel', file) + ", 'off');"),
    imports: ['compatDsString'],
  },
  'ReadAloudSettings.defaultInterface': {
    default: 'classic',
    reads: ['compatDsValue(ReadAloudKeys.DefaultInterface, ReadAloudSettingsRepository.DEFAULT_INTERFACE_CLASSIC)'],
    code: (kf, file) => L(
      "    s.defaultInterface = compatDsString(prefs, "
        + kf('ReadAloudKeys.DefaultInterface', file) + ", DEFAULT_INTERFACE_CLASSIC);"),
    imports: ['compatDsString'],
    prelude: L(
      '/** 上游 ReadAloudSettingsRepository.Companion.DEFAULT_INTERFACE_CLASSIC */',
      "export const DEFAULT_INTERFACE_CLASSIC: string = 'classic';"),
  },
  'BookshelfSettings.saveTabPosition': {
    default: -1,
    reads: ['compatDsLong(PreferKey.bookshelfSelectedGroupId)', 'rawPrefValue(PreferKey.saveTabPosition)'],
    code: (kf, file) => L(
      '    const legacyTabPosition: ConfigValue | undefined = rawPrefValue(prefs, '
        + kf('PreferKey.saveTabPosition', file) + ');',
      '    s.saveTabPosition = compatDsLong(prefs, ' + kf('PreferKey.bookshelfSelectedGroupId', file) + ',',
      "      typeof legacyTabPosition === 'number' ? legacyTabPosition : -1);"),
    imports: ['compatDsLong', 'rawPrefValue'],
  },
  'MangaSettings.chapterPrefetchCount': {
    default: 0,
    reads: [],
    code: () => '    // 照抄上游缺陷：toMangaSettings() 不读 mangaChapterPrefetchCount，重启后恒为构造默认值 0',
    imports: [],
  },
  'ReadSettings.readStyleSelect': {
    default: 0,
    reads: ['compatDsValue(Keys.ReadStyleSelect)'],
    code: (kf, file) => L(
      '    const readStyleSelectValue: number = compatDsInt(prefs, '
        + kf('Keys.ReadStyleSelect', file) + ', 0);',
      '    s.readStyleSelect = readStyleSelectValue;'),
    imports: ['compatDsInt'],
    comment: '    /** 上游 toReadSettings() 先读 readStyleSelect，再把它当作 comicStyleSelect 的回退值 */',
  },
  'ReadSettings.comicStyleSelect': {
    default: 0,
    reads: ['compatDsValue(Keys.ComicStyleSelect, readStyleSelect)'],
    code: (kf, file) => L(
      '    const comicStyleSelectValue: number = compatDsInt(prefs, '
        + kf('Keys.ComicStyleSelect', file) + ', readStyleSelectValue);',
      '    s.comicStyleSelect = comicStyleSelectValue;'),
    imports: ['compatDsInt'],
  },
  'ThemeSettings.showRefactorTip': {
    default: true,
    reads: ['compatDsBoolean(LocalPreferencesKeys.SHOW_THEME_REFACTOR_TIP.name)'],
    code: (kf, file) => L(
      '    s.showRefactorTip = compatDsBoolean(prefs, '
        + kf('LocalPreferencesKeys.SHOW_THEME_REFACTOR_TIP', file) + ', true);'),
    imports: ['compatDsBoolean'],
  },
};

/**
 * 上游没有 toPrefMap、但用专用 setter 逐键写入的实体：这里补出等价映射，
 * 让 read()/toPrefMap() 对称（上游写路径见注释里的 setter 名）。
 */
const PREF_MAP_EXTRAS = {
  'HomepageSettings': {
    file: 'HomepageSettingsRepository.kt',
    entries: [{ keyExpr: 'HOMEPAGE_SOURCE_HIDDEN', value: 'hiddenSourceUrlsJson' }],
  },
};

/* ------------------------------------------------------------------ */
/* 6. 键别名补扫（ReadAloudKeys 等顶层 object 的右括号在 0 缩进）        */
/* ------------------------------------------------------------------ */

for (const f of repoFiles) {
  const src = read(path.join(repoDir, f));
  const seen = /\bobject\s+(\w+)\s*\{/g;
  for (const m of src.matchAll(seen)) {
    const open = src.indexOf('{', m.index + m[0].length - 1);
    const close = matchClose(src, open);
    if (close < 0) continue;
    const body = src.slice(open + 1, close);
    const aliases = {};
    for (const a of body.matchAll(/val\s+(\w+)\s*=\s*\n?\s*(\w+)PreferencesKey\(([\s\S]*?)\)\n/g)) {
      aliases[a[1]] = { type: a[2], ref: norm(a[3]) };
    }
    if (Object.keys(aliases).length) {
      keyAliasByFile[f] = Object.assign(keyAliasByFile[f] || {}, aliases);
    }
  }
}

/* ------------------------------------------------------------------ */
/* 7. 表达式翻译                                                        */
/* ------------------------------------------------------------------ */

const FN_BY_TS_TYPE = {
  string: 'compatDsString',
  int: 'compatDsInt',
  long: 'compatDsLong',
  float: 'compatDsFloat',
  boolean: 'compatDsBoolean',
  stringSet: 'compatDsStringSet',
};

function keyRef(keyExpr, file) {
  const r = resolveKey(keyExpr, file);
  if (!r) throw new Error('未解析的键表达式 ' + keyExpr + ' @ ' + file);
  if (r.source === 'LocalPreferencesKeys') {
    const entry = localPrefKeysArr.find((k) => k.value === r.key);
    return {
      ref: 'LocalPreferenceKeys.' + (entry ? entry.name : r.key),
      key: r.key,
      source: 'LocalPreferencesKeys',
    };
  }
  const preferEntry = preferKeys.find((k) => k.name === r.key);
  if (preferEntry) {
    return { ref: 'PreferKey.' + preferEntry.name, key: preferEntry.value, source: 'PreferKey' };
  }
  return { ref: "'" + r.key + "'", key: r.key, source: r.source };
}

function kotlinTypeToFn(kotlinType) {
  const t = norm(kotlinType);
  if (t === 'String' || t === 'String?') return FN_BY_TS_TYPE.string;
  if (t === 'Int') return FN_BY_TS_TYPE.int;
  if (t === 'Long') return FN_BY_TS_TYPE.long;
  if (t === 'Float' || t === 'Double') return FN_BY_TS_TYPE.float;
  if (t === 'Boolean') return FN_BY_TS_TYPE.boolean;
  if (t === 'Set<String>') return FN_BY_TS_TYPE.stringSet;
  if (/^[A-Z]\w*$/.test(t)) return FN_BY_TS_TYPE.string;
  throw new Error('kotlinTypeToFn: 未映射类型 ' + kotlinType);
}

function fnForDefaultValue(value, kotlinType) {
  if (typeof value === 'string') return FN_BY_TS_TYPE.string;
  if (typeof value === 'boolean') return FN_BY_TS_TYPE.boolean;
  if (Array.isArray(value)) return FN_BY_TS_TYPE.stringSet;
  return kotlinTypeToFn(kotlinType);
}

/** 把一个字段的读取表达式翻成 ArkTS 语句；返回 null 表示需要 OVERRIDES */
function translateReader(argExpr, field) {
  try {
    return translateReaderInner(argExpr, field);
  } catch (err) {
    return null;
  }
}

function translateReaderInner(argExpr, field) {
  const e = norm(argExpr).replace(/,\s*\)/g, ')');
  const file = readers[clsOfField].file;
  let m;

  if ((m = e.match(/^compatDsValue\(([\s\S]+), ([^,()]+(?:\([^()]*\))?|"[^"]*"|[\w.]+)\)$/))) {
    const keyInfo = keyRef(m[1].trim(), file);
    const c = kotlinConst(m[2].trim());
    if (!c) return null;
    const fn = fnForDefaultValue(c.value, field.type);
    return {
      code: '    s.' + field.name + ' = ' + fn + '(prefs, ' + keyInfo.ref + ', ' + c.src + ');',
      defValue: c.value,
      key: keyInfo.key,
      fns: [fn],
      keys: [keyInfo.source === 'PreferKey' ? 'PreferKey' : keyInfo.source === 'LocalPreferencesKeys' ? 'LocalPreferenceKeys' : ''],
    };
  }
  if ((m = e.match(/^compatDsString\(([\s\S]+)\)\.orEmpty\(\)$/))) {
    const keyInfo = keyRef(m[1].trim(), file);
    return {
      code: "    s." + field.name + " = compatDsString(prefs, " + keyInfo.ref + ", '');",
      defValue: '',
      key: keyInfo.key,
      fns: ['compatDsString'],
      keys: [keyInfo.source === 'PreferKey' ? 'PreferKey' : keyInfo.source === 'LocalPreferencesKeys' ? 'LocalPreferenceKeys' : ''],
    };
  }
  if ((m = e.match(/^compatDs(String|Int|Boolean|Long|Float|StringSet)\(([\s\S]+)\) \?: ([\s\S]+)$/))) {
    const keyInfo = keyRef(m[2].trim(), file);
    const c = kotlinConst(m[3].trim());
    if (!c) return null;
    const fn = 'compatDs' + m[1];
    return {
      code: '    s.' + field.name + ' = ' + fn + '(prefs, ' + keyInfo.ref + ', ' + c.src + ');',
      defValue: c.value,
      key: keyInfo.key,
      fns: [fn],
      keys: [keyInfo.source === 'PreferKey' ? 'PreferKey' : keyInfo.source === 'LocalPreferencesKeys' ? 'LocalPreferenceKeys' : ''],
    };
  }
  if ((m = e.match(/^compatDsString\(([\s\S]+)\)$/))) {
    const keyInfo = keyRef(m[1].trim(), file);
    return {
      code: '    s.' + field.name + ' = compatDsStringOrNull(prefs, ' + keyInfo.ref + ');',
      defValue: null,
      key: keyInfo.key,
      fns: ['compatDsStringOrNull'],
      keys: [keyInfo.source === 'PreferKey' ? 'PreferKey' : keyInfo.source === 'LocalPreferencesKeys' ? 'LocalPreferenceKeys' : ''],
    };
  }
  return null;
}

/* ------------------------------------------------------------------ */
/* 8. 生成设置类                                                        */
/* ------------------------------------------------------------------ */

let clsOfField = '';
const unresolved = [];

function translatePrefMapValue(expr, field) {
  const e = norm(expr);
  if (e === field.name) return 'this.' + field.name;
  if (e === field.name + '.storedValue' || e === field.name + '.value') return 'this.' + field.name;
  return null;
}

function emitClass(cls) {
  clsOfField = cls;
  const model = modelMap[cls];
  const reader = readers[cls];
  const prefMap = prefMaps[cls];
  const upstreamLines = read(path.join(settingsDir, model.file)).split('\n').length;
  const readerFile = reader.file;
  const readerLines = read(path.join(repoDir, readerFile));

  const fns = new Set();
  const keyTables = new Set();
  const extraImports = [];
  const preludes = [];
  const bodyLines = [];
  const fieldsJson = [];

  for (const p of model.params) {
    const arg = reader.args.find((a) => a.name === p.name);
    const ov = OVERRIDES[cls + '.' + p.name];
    let readCode;
    let defValue;
    let keyText = null;
    if (ov) {
      readCode = ov.code((expr, file) => keyRef(expr, file).ref, readerFile);
      defValue = ov.default;
      (ov.imports || []).forEach((x) => fns.add(x));
      if (ov.extraImports) {
        const already = extraImports.some((x) => x[0] === ov.extraImports[0] && x[1] === ov.extraImports[1]);
        if (!already) extraImports.push(ov.extraImports);
      }
      if (ov.prelude) preludes.push(ov.prelude);
      (ov.reads || []).forEach((r) => {
        const kk = keyRef(r.match(/\((.*?)[,)]/)[1], readerFile);
        keyText = kk.key;
        if (kk.source === 'PreferKey') keyTables.add('PreferKey');
        if (kk.source === 'LocalPreferencesKeys') keyTables.add('LocalPreferenceKeys');
      });
    } else if (!arg) {
      unresolved.push(cls + '.' + p.name + '（上游读取函数没有该字段）');
      continue;
    } else {
      const t = translateReader(arg.expr, p);
      if (!t) { unresolved.push(cls + '.' + p.name + ' <= ' + arg.expr); continue; }
      readCode = t.code;
      defValue = t.defValue;
      keyText = t.key;
      t.fns.forEach((x) => fns.add(x));
      t.keys.filter(Boolean).forEach((x) => keyTables.add(x));
    }
    bodyLines.push(readCode);
    const ctorConst = kotlinConst(p.default);
    fieldsJson.push({
      name: p.name,
      kotlinType: p.type,
      ctorDefault: tsFieldDefault(p.type, p.default),
      ctorValue: ctorConst ? ctorConst.value : null,
      readerDefault: defValue,
      key: keyText,
    });
  }

  const mapLines = [];
  const mappedFields = new Set();
  const prefMapKeyByField = new Map();
  for (const entry of (prefMap ? prefMap.entries : [])) {
    const field = model.params.find((p) => {
      let v = norm(entry.value);
      if (v.startsWith('(') && v.endsWith(')')) v = v.slice(1, -1).trim();
      return v === p.name || v === p.name + '.storedValue' || v === p.name + '.value';
    });
    if (!field) {
      if (process.env.W6_DEBUG) console.error('unmatched prefmap entry: ' + JSON.stringify(entry));
      continue;
    }
    const kInfo = keyRef(entry.key, prefMap.file);
    mapLines.push('    values.set(' + kInfo.ref + ', this.' + field.name + ');');
    if (kInfo.source === 'PreferKey') keyTables.add('PreferKey');
    if (kInfo.source === 'LocalPreferencesKeys') keyTables.add('LocalPreferenceKeys');
    mappedFields.add(field.name);
    prefMapKeyByField.set(field.name, kInfo.key);
  }
  const extras = PREF_MAP_EXTRAS[cls];
  if (extras) {
    for (const extra of extras.entries) {
      const kInfo = keyRef(extra.keyExpr, extras.file);
      mapLines.push('    values.set(' + kInfo.ref + ', this.' + extra.value + ');');
      if (kInfo.source === 'PreferKey') keyTables.add('PreferKey');
      if (kInfo.source === 'LocalPreferencesKeys') keyTables.add('LocalPreferenceKeys');
      mappedFields.add(extra.value);
      prefMapKeyByField.set(extra.value, kInfo.key);
    }
  }

  for (const fieldJson of fieldsJson) {
    const prefMapKey = prefMapKeyByField.get(fieldJson.name);
    fieldJson.prefMapKey = prefMapKey === undefined ? null : prefMapKey;
  }

  const imports = [];
  imports.push("import {");
  const fnList = [...fns].filter((x) => x !== 'compatDsStringOrNull').sort();
  const typeList = [];
  if (fns.has('compatDsStringOrNull')) fnList.push('compatDsStringOrNull');
  imports.push('  ' + (typeList.length ? typeList.join(', ') + ', ' : '') + fnList.join(', '));
  imports.push("} from '../ConfigPrefs';");
  imports.push("import type { ConfigPrefs, ConfigValue } from '../ConfigPrefs';");
  if (keyTables.has('PreferKey')) imports.push("import { PreferKey } from '../../../constant/PreferKey';");
  if (keyTables.has('LocalPreferenceKeys')) imports.push("import { LocalPreferenceKeys } from '../../../constant/LocalPreferenceKeys';");
  for (const [mod, name] of extraImports) imports.push("import { " + name + " } from '" + mod + "';");

  const fieldDecls = [];
  for (const p of model.params) {
    const docLines = [];
    if (p.doc) docLines.push('  /** ' + p.doc + ' */');
    else docLines.push('  /** ' + p.name + ' */');
    fieldDecls.push(docLines.join('\n'));
    fieldDecls.push('  ' + p.name + ': ' + tsType(p.type) + ' = ' + tsFieldDefault(p.type, p.default) + ';');
  }

  const cloneLines = model.params.map((p) => '    copy.' + p.name + ' = this.' + p.name + ';');

  const header = L(
    '/**',
    ' * 上游 domain/model/settings/' + model.file + '（' + upstreamLines + ' 行）的 Config 数据类。',
    ' *',
    ' * 字段名、类型、构造默认值逐项照抄上游；read() 对齐 ' + readerFile + ' 的',
    ' * Preferences.' + reader.fn + '()（键缺失时的回退值 = 见各字段注释）；toPrefMap() 对齐',
    ' * ' + (prefMap ? prefMap.fn + '()' : '上游缺失的映射（本类上游没有 toPrefMap）') + '。',
    ' *',
    ' * 生成器：help/config/verify/gen-settings.mjs（重新生成会覆盖本文件，手改请改 OVERRIDES）。',
    ' */');

  const out = L(
    header,
    '',
    imports.join('\n'),
    '',
    preludes.length ? preludes.join('\n\n') + '\n' : '',
    'export class ' + cls + ' {',
    fieldDecls.join('\n'),
    '',
    '  /**',
    '   * 上游 Preferences.' + reader.fn + '()：键不存在 / 存储类型漂移时回落到与构造默认值相同的值。',
    '   * 键名与回退值逐项对齐上游，不做二次归一化。',
    '   */',
    '  static read(prefs: ConfigPrefs): ' + cls + ' {',
    '    const s: ' + cls + ' = new ' + cls + '();',
    bodyLines.join('\n'),
    '    return s;',
    '  }',
    '',
    '  /**',
    '   * 上游 ' + (prefMap ? prefMap.fn + '()' : '（无）') + '：字段 -> 持久化键。',
    '   * 上游表里没有的字段这里同样没有（update 时不会被写入），缺口见 README。',
    '   */',
    '  toPrefMap(): Map<string, ConfigValue> {',
    '    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();',
    mapLines.length ? mapLines.join('\n') : '    // 上游本类没有 toPrefMap',
    '    return values;',
    '  }',
    '',
    '  /** 上游 data class copy()：逐字段赋值（集合 / 对象引用共享，与上游浅拷贝一致）。 */',
    '  clone(): ' + cls + ' {',
    '    const copy: ' + cls + ' = new ' + cls + '();',
    cloneLines.join('\n'),
    '    return copy;',
    '  }',
    '}',
    '');

  return { text: out, fieldsJson, mappedFields, model };
}

/* ------------------------------------------------------------------ */
/* 9. 产出                                                              */
/* ------------------------------------------------------------------ */

fs.mkdirSync(OUT_SETTINGS, { recursive: true });

const golden = { generatedFrom: 'app/src/main/java/io/legado/app', classes: {} };
const coverage = { classes: {} };
const generatedTexts = {};

const GENERATED = Array.from(new Set([...Object.keys(prefMaps), ...Object.keys(readers)]))
  .filter((cls) => modelMap[cls] && readers[cls])
  .sort();

for (const cls of GENERATED) {
  const r = emitClass(cls);
  generatedTexts[cls] = r.text;
  golden.classes[cls] = {
    upstreamModel: r.model.file,
    upstreamReader: readers[cls].file,
    upstreamPrefMap: prefMaps[cls] ? prefMaps[cls].file : null,
    fields: r.fieldsJson,
  };
  const missingPrefMap = r.model.params.filter((p) => !r.mappedFields.has(p.name)).map((p) => p.name);
  const readerNames = new Set(readers[cls].args.map((a) => a.name));
  const missingReader = r.model.params.filter((p) => !readerNames.has(p.name)).map((p) => p.name);
  coverage.classes[cls] = {
    fieldCount: r.model.params.length,
    readerCount: readers[cls].args.length,
    prefMapCount: (prefMaps[cls] ? prefMaps[cls].entries.length : 0)
      + (PREF_MAP_EXTRAS[cls] ? PREF_MAP_EXTRAS[cls].entries.length : 0),
    missingPrefMap,
    missingReader,
    defaultMismatch: r.fieldsJson
      .filter((f) => JSON.stringify(f.ctorValue) !== JSON.stringify(f.readerDefault))
      .map((f) => ({ field: f.name, ctor: f.ctorValue, reader: f.readerDefault })),
  };
  fs.writeFileSync(path.join(OUT_SETTINGS, cls + '.ets'), r.text);
}

fs.writeFileSync(path.join(HERE, 'upstream-defaults.json'), JSON.stringify(golden, null, 2) + '\n');
fs.writeFileSync(path.join(HERE, 'coverage.json'), JSON.stringify(coverage, null, 2) + '\n');

/* PreferKey.ets */
const preferKeyText = L(
  '/**',
  ' * 上游 constant/PreferKey.kt（' + preferKeySrc.split('\n').length + ' 行）里的全部 ' + preferKeys.length + ' 个设置键。',
  ' *',
  ' * 常量名 = 上游 const val 名，字符串值 = 上游字符串字面量（有 follow 上游拼写，如 web_dav_password）。',
  ' * 与 constant/PreferKeys.ets（复数，12 个键，供 help/storage 备份忽略名单用）并存：',
  ' * 那份是上游 backup 相关的旧子集，本类是 PreferKey.kt 全量，两者键名一致、值一致。',
  ' * 生成器：help/config/verify/gen-settings.mjs。分组归属见 help/config/README.md。',
  ' */',
  'export class PreferKey {',
  preferKeys.map((k) => "  static readonly " + k.name + ": string = '" + k.value.replace(/'/g, "\\'") + "';").join('\n'),
  '}',
  '');
fs.writeFileSync(path.join(OUT_CONST, 'PreferKey.ets'), preferKeyText);

/* LocalPreferenceKeys.ets */
const localKeysText = L(
  '/**',
  ' * 上游 data/local/preferences/LocalPreferences.kt 的 object LocalPreferencesKeys（' + localPrefKeysArr.length + ' 个键）。',
  ' *',
  ' * 这些键存的是"本地 UI 状态 / 私密内容凭据"一类的一次性状态，上游从独立 DataStore 迁进 settings 后',
  ' * 仍留在同一个键空间里；这里照抄键名，不合并进 PreferKey（上游就是两个对象）。',
  ' * 生成器：help/config/verify/gen-settings.mjs。',
  ' */',
  'export class LocalPreferenceKeys {',
  localPrefKeysArr.map((k) => "  static readonly " + k.name + ": string = '" + k.value.replace(/'/g, "\\'") + "';").join('\n'),
  '}',
  '');
fs.writeFileSync(path.join(OUT_CONST, 'LocalPreferenceKeys.ets'), localKeysText);

if (unresolved.length) {
  console.error('!! 未翻译字段 ' + unresolved.length + ' 个（补 OVERRIDES 后重跑）：');
  for (const u of unresolved) console.error('   ' + u);
  process.exitCode = 2;
}

fs.writeFileSync(path.join(HERE, 'gen-report.json'), JSON.stringify({
  classes: GENERATED.length,
  fields: Object.values(coverage.classes).reduce((n, c) => n + c.fieldCount, 0),
  readerKeys: Object.values(coverage.classes).reduce((n, c) => n + c.readerCount, 0),
  prefMapKeys: Object.values(coverage.classes).reduce((n, c) => n + c.prefMapCount, 0),
  preferKeys: preferKeys.length,
  localPreferenceKeys: localPrefKeysArr.length,
  unresolved,
}, null, 2) + '\n');

console.log('生成设置类 ' + GENERATED.length + ' 个：' + GENERATED.join(', '));
console.log('PreferKey ' + preferKeys.length + ' 个；LocalPreferenceKeys ' + localPrefKeysArr.length + ' 个');


