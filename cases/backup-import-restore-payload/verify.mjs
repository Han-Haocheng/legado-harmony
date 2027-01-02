#!/usr/bin/env node
'use strict';
// cases/backup-import-restore-payload/verify.mjs -- #804 backup.import 回传 RestorePayload（backup.import -> backup.restore 落库链契约）
// 源级投影/形状/失败兜底/注册表与文档同步断言（无 golden）：只读源文件与生成物做结构比对，不执行产品 .ets，也不是 1:1 等价性证据（PIPELINE 硬性规则 8）。
// 用法：node cases/backup-import-restore-payload/verify.mjs [--json]  exit 0=全部通过；1=有断言失败。
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '..', '..');
const AS_JSON = process.argv.includes('--json');

const BM = 'entry/src/main/ets/bridge/methods/BackupMethods.ets';
const DOC = 'docs/flutter-contract-requirements.md';
const REG_DART = 'flutter_module/lib/bus/bus_registry.g.dart';
const TYPED_DART = 'flutter_module/lib/bus/bus_typed.g.dart';

function read(rel) { return fs.readFileSync(path.join(ROOT, rel), 'utf8'); }

function stripComments(src) {
  const out = [];
  let inBlock = false;
  for (const line of src.split('\n')) {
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

const checks = [];
function ck(scenario, name, pass, detail) { checks.push({ scenario, name, pass: !!pass, detail: String(detail) }); }
const ALL_KEYS = ['books', 'bookmarks', 'markings', 'groups', 'bookSources', 'rssSources', 'replaceRules', 'txtTocRules', 'readConfig', 'presentFiles'];
function sorted(list) { return list.slice().sort(); }
function sameSet(a, b) { return JSON.stringify(sorted(a)) === JSON.stringify(sorted(b)); }
function payloadSetKeys(body) {
  const keys = [];
  for (const m of body.matchAll(/payload\.set\('([^']+)'/g)) {
    if (!keys.includes(m[1])) keys.push(m[1]);
  }
  return keys;
}

const bmRaw = read(BM);
const bm = stripComments(bmRaw);

// ---- s1 backup.import 回传 restorePayload（加法字段，旧投影保留） ----
const cancelledImport = functionBody(bm, 'cancelledBackupImportPayload');
const zipPayload = functionBody(bm, 'backupImportZipPayload');
const jsonPayload = functionBody(bm, 'backupImportJsonPayload');
const zipBuilder = functionBody(bm, 'backupImportZipRestorePayload');
const jsonBuilder = functionBody(bm, 'backupImportJsonRestorePayload');

ck('s1-import-wiring', '取消态携带 restorePayload=null（不伪造空 payload）',
  /payload\.set\('restorePayload', null\);/.test(cancelledImport), 'cancelled');
ck('s1-import-wiring', 'zip 统一投影追加 restorePayload = backupImportZipRestorePayload(data)',
  /payload\.set\('restorePayload', backupImportZipRestorePayload\(data\)\);/.test(zipPayload), 'zip');
ck('s1-import-wiring', 'json 统一投影追加 restorePayload = backupImportJsonRestorePayload(data)',
  /payload\.set\('restorePayload', backupImportJsonRestorePayload\(data\)\);/.test(jsonPayload), 'json');
ck('s1-import-wiring', 'zip restorePayload 恰好写 RestorePayload 十键',
  sameSet(payloadSetKeys(zipBuilder), ALL_KEYS) && payloadSetKeys(zipBuilder).length === ALL_KEYS.length,
  'keys=' + payloadSetKeys(zipBuilder).length);
ck('s1-import-wiring', 'json restorePayload 恰好写 RestorePayload 十键',
  sameSet(payloadSetKeys(jsonBuilder), ALL_KEYS) && payloadSetKeys(jsonBuilder).length === ALL_KEYS.length,
  'keys=' + payloadSetKeys(jsonBuilder).length);
const oldTopKeys = ['cancelled', 'format', 'files', 'skipped', 'unsupportedFiles', 'counts', 'version', 'exportedAt'];
ck('s1-import-wiring', '既有投影字段全部保留（zip/json/cancelled 三路）',
  oldTopKeys.every((k) => new RegExp("payload\\.set\\('" + k + "',").test(zipPayload))
  && oldTopKeys.every((k) => new RegExp("payload\\.set\\('" + k + "',").test(jsonPayload))
  && oldTopKeys.every((k) => new RegExp("payload\\.set\\('" + k + "',").test(cancelledImport)),
  '8 keys x 3');

// ---- s2 zip presentFiles + 实体转换 ----
ck('s2-zip-presentFiles', 'zip presentFiles 取实际解析成功的包内条目 data.files（与 BackupRouteScreen.doImportAndroid 同口径）',
  /payload\.set\('presentFiles', data\.files\.slice\(\)\);/.test(zipBuilder), 'data.files.slice()');
const zipEntityFields = ['books', 'bookmarks', 'markings', 'groups', 'bookSources', 'rssSources', 'replaceRules', 'txtTocRules'];
ck('s2-zip-presentFiles', 'zip 九类实体（含 readConfig）各经 entityBusValue 转 BusMap/数组',
  zipEntityFields.every((f) => new RegExp("payload\\.set\\('" + f + "', entityBusValue\\(data\\." + f + "\\)\\);").test(zipBuilder))
  && /payload\.set\('readConfig', entityBusValue\(data\.readConfig\)\);/.test(zipBuilder),
  '9 entity fields');

// ---- s3 json presentFiles + 仅三类有值 ----
ck('s3-json-presentFiles', 'json presentFiles 为旧单文件备份三类 [bookmark.json, replaceRule.json, readConfig.json]',
  /payload\.set\('presentFiles', \['bookmark\.json', 'replaceRule\.json', 'readConfig\.json'\]\);/.test(jsonBuilder),
  'three file names');
const jsonEmptyFields = ['books', 'markings', 'groups', 'bookSources', 'rssSources', 'txtTocRules'];
ck('s3-json-presentFiles', 'json 书签/净化规则/排版经 entityBusValue，其余六类空数组',
  jsonEmptyFields.every((f) => new RegExp("payload\\.set\\('" + f + "', \\[\\]\\);").test(jsonBuilder))
  && /payload\.set\('bookmarks', entityBusValue\(data\.bookmarks\)\);/.test(jsonBuilder)
  && /payload\.set\('replaceRules', entityBusValue\(data\.replaceRules\)\);/.test(jsonBuilder)
  && /payload\.set\('readConfig', entityBusValue\(data\.readConfig\)\);/.test(jsonBuilder),
  '3 values + 6 empty');

// ---- s4 JSON -> BusMap 转换单源 ----
const plainBody = functionBody(bm, 'plainJsonToBusValue');
const entityBody = functionBody(bm, 'entityBusValue');
ck('s4-conversion-single-source', 'plainJsonToBusValue 递归把 Array/对象转成 BusMap（桥通道只收 Map/Array/标量）',
  /value instanceof Array/.test(plainBody)
  && /Object\.keys\(record\)/.test(plainBody)
  && /map\.set\(key, plainJsonToBusValue\(record\[key\]\)\)/.test(plainBody)
  && /out\.push\(plainJsonToBusValue\(items\[i\]\)\)/.test(plainBody),
  'array + record');
ck('s4-conversion-single-source', 'entityBusValue 走 JSON 往返（不手写第二份实体字段表）',
  /JSON\.parse\(JSON\.stringify\(value\)\)/.test(entityBody),
  'JSON round-trip');
const helperNames = ['plainJsonToBusValue', 'entityBusValue', 'backupImportZipRestorePayload', 'backupImportJsonRestorePayload'];
ck('s4-conversion-single-source', '四个新增 helper 各只定义一次（无第二份实现）',
  helperNames.every((n) => (bm.match(new RegExp('function\\s+' + n + '\\s*\\(', 'g')) ?? []).length === 1),
  helperNames.join(','));

// ---- s5 backup.restore fail-closed 语义不变 ----
const presentBody = functionBody(bm, 'restorePresentFilesOf');
ck('s5-restore-fail-closed', 'presentFiles 缺键 / 非数组 / 非字符串元素均抛错',
  /value === undefined \|\| value === null/.test(presentBody)
  && /需要 presentFiles（字符串数组）/.test(presentBody)
  && /!\(value instanceof Array\)/.test(presentBody)
  && /需要字符串数组/.test(presentBody)
  && /typeof item !== 'string'/.test(presentBody),
  'presentFiles');
const arrayBody = functionBody(bm, 'restoreArrayText');
ck('s5-restore-fail-closed', '数组字段给了非数组仍抛错',
  /!\(value instanceof Array\)/.test(arrayBody) && /需要数组/.test(arrayBody), 'array field');
const rcBody = functionBody(bm, 'restoreReadConfigOf');
ck('s5-restore-fail-closed', 'readConfig 给了非对象/非对象数组仍抛错',
  /需要对象或对象数组/.test(rcBody), 'readConfig');
const restoreRun = functionBody(bm, 'runBackupRestore');
ck('s5-restore-fail-closed', 'backup.restore payload 非 Map 仍拒绝',
  /asBusMap\(params\.get\('payload'\)\)/.test(restoreRun) && /backup\.restore 需要 payload 为 Map/.test(restoreRun),
  'runBackupRestore');
const handlerStart = bm.indexOf('class BackupRestoreHandler');
const handlerBody = handlerStart < 0 ? '' : bm.slice(handlerStart);
ck('s5-restore-fail-closed', 'BackupRestoreHandler 非 Map 走 BUS_BAD_REQUEST（不回退空 payload）',
  /asBusMap\(params\.get\('payload'\)\) === null/.test(handlerBody) && /err\('BUS_BAD_REQUEST'/.test(handlerBody),
  'handler');

// ---- s6 回传形状与 restore 读入形状逐键对账 ----
const restorePayloadBody = functionBody(bm, 'restorePayloadOf');
const consumed = [];
for (const m of restorePayloadBody.matchAll(/restoreArrayText\(raw, '([^']+)'/g)) consumed.push(m[1]);
if (/restorePresentFilesOf\(raw\)/.test(restorePayloadBody)) consumed.push('presentFiles');
if (/restoreReadConfigOf\(raw\)/.test(restorePayloadBody)) consumed.push('readConfig');
ck('s6-roundtrip-shape', 'restorePayloadOf 读入键 = zip/json 产出键（十键集合一致）',
  sameSet(consumed, ALL_KEYS) && sameSet(payloadSetKeys(zipBuilder), ALL_KEYS) && sameSet(payloadSetKeys(jsonBuilder), ALL_KEYS),
  'consumed=' + consumed.length);
ck('s6-roundtrip-shape', '读入顺序保留：books 先于 markings（划线按本次书架反查）',
  /RestoreDataParser\.books\(booksText\)/.test(restorePayloadBody)
  && /RestoreDataParser\.bookMarkings\(markingsText, payload\.books\)/.test(restorePayloadBody),
  'books -> markings');

// ---- s7 注册表 / 生成物 / 文档同步 ----
const methodDir = path.join(ROOT, 'entry/src/main/ets/bridge/methods');
let specCount = 0;
for (const file of fs.readdirSync(methodDir).filter((f) => f.endsWith('.ets'))) {
  specCount += (read('entry/src/main/ets/bridge/methods/' + file).match(/\{\s*name:\s*'/g) ?? []).length;
}
const regDart = read(REG_DART);
const regCount = (regDart.match(/BusMethodSpec\(/g) ?? []).length;
ck('s7-registry-doc-sync', '注册表方法数与 bus_registry.g.dart 一致（本卡不新增/改名方法）',
  specCount === regCount && specCount > 0, 'spec=' + specCount + ' generated=' + regCount);
function specLine(method) {
  const re = new RegExp("name:\\s*'" + method.replace('.', '\\.') + "',\\s*params:\\s*'([^']*)',\\s*returns:\\s*'([^']*)'");
  const m = re.exec(bmRaw);
  if (m === null) return null;
  return "BusMethodSpec('" + method + "', '" + m[1] + "', '" + m[2] + "')";
}
const importSpecLine = specLine('backup.import');
ck('s7-registry-doc-sync', 'backup.import 的 params/returns 与 bus_registry.g.dart 同步（生成器口径）',
  importSpecLine !== null && regDart.includes(importSpecLine), importSpecLine === null ? 'spec missing' : 'synced');
const restoreSpecLine = specLine('backup.restore');
ck('s7-registry-doc-sync', 'backup.restore 的 params/returns 与 bus_registry.g.dart 同步',
  restoreSpecLine !== null && regDart.includes(restoreSpecLine), restoreSpecLine === null ? 'spec missing' : 'synced');
const typedDart = read(TYPED_DART);
ck('s7-registry-doc-sync', 'typed 生成物：backup.import 返回 Map（加法字段可读）且 backup.restore 接 payload Map',
  typedDart.includes('Future<Map<String, Object?>> backupImport()')
  && typedDart.includes('Future<Map<String, Object?>> backupRestore({Map<String, Object?>? payload})'),
  'typed.g.dart');
const doc = read(DOC);
const importDocLine = doc.split('\n').find((l) => l.startsWith('| ' + String.fromCharCode(96) + 'backup.import' + String.fromCharCode(96) + ' |')) ?? '';
ck('s7-registry-doc-sync', '契约文档 backup.import 行登记 restorePayload（十键 + presentFiles 口径 + 取消 null + registry 不变）',
  importDocLine.includes('restorePayload')
  && importDocLine.includes('books/bookmarks/markings/groups/bookSources/rssSources/replaceRules/txtTocRules/readConfig')
  && importDocLine.includes('presentFiles')
  && importDocLine.includes('取消时 null')
  && importDocLine.includes('registry 142 不变'),
  'doc import row');
const restoreDocLine = doc.split('\n').find((l) => l.startsWith('| ' + String.fromCharCode(96) + 'backup.restore' + String.fromCharCode(96) + ' |')) ?? '';
ck('s7-registry-doc-sync', '契约文档 backup.restore 行标注可用 restorePayload 且校验/落库语义不变',
  restoreDocLine.includes('backup.import 回传的 restorePayload')
  && restoreDocLine.includes('语义不变'),
  'doc restore row');

const failed = checks.filter((c) => !c.pass);
const passed = checks.length - failed.length;
const scenarios = Array.from(new Set(checks.map((c) => c.scenario)));
const report = { case: 'backup-import-restore-payload', total: checks.length, passed, failed: failed.length, scenarios: scenarios.length, checks: AS_JSON ? checks : undefined };
if (AS_JSON) {
  process.stdout.write(JSON.stringify(report, null, 2) + '\n');
} else {
  for (const c of checks) console.log((c.pass ? 'PASS' : 'FAIL') + ' [' + c.scenario + '] ' + c.name + ' -- ' + c.detail);
  console.log('total=' + checks.length + ' passed=' + passed + ' failed=' + failed.length + ' scenarios=' + scenarios.length);
}
process.exit(failed.length === 0 ? 0 : 1);
