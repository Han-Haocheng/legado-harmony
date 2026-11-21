#!/usr/bin/env node
/**
 * 默认值一致性检查：把 help/config/settings/*.ets 真的跑起来，与上游真值表逐字段比对。
 *
 * 基准是 verify/upstream-defaults.json（gen-settings.mjs 从上游 Kotlin 抽出的真值表）：
 *   ctorValue    上游 data class 构造默认值
 *   readerDefault 上游 Preferences.toXxxSettings() 的读取回退值
 *
 * 检查三件事：
 *   1. new XxxSettings() 的每个字段 == 上游构造默认值；
 *   2. XxxSettings.read(空快照) 的每个字段 == 上游读取回退值（用户实际看到的默认值）；
 *   3. 对上游 toPrefMap 覆盖到的字段，toPrefMap() 的键与值都正确（缺一个就是静默丢写）。
 *
 * 为什么能直接跑 .ets：settings 层只依赖 ConfigPrefs / PreferKey 这类纯数据模块，
 * 没有 @kit.* 平台 API。脚本把它们复制成 .ts 到临时目录（Node >= 22.18 直接跑类型剥离的 TS），
 * 把相对 import 补上 .ts 后缀，再动态 import。复制是只读原文件的派生，不改仓库。
 *
 * 用法：node harmony/entry/src/main/ets/help/config/verify/check-defaults.mjs
 * 退出码：0 全绿；1 有差异；2 环境/生成物缺失。
 */
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ETS = path.resolve(HERE, '../../..');
const CONF = path.join(ETS, 'help/config');
const CONST = path.join(ETS, 'constant');

const goldenPath = path.join(HERE, 'upstream-defaults.json');
const coveragePath = path.join(HERE, 'coverage.json');
if (!fs.existsSync(goldenPath)) {
  console.error('缺少 upstream-defaults.json，先跑 gen-settings.mjs');
  process.exit(2);
}
const golden = JSON.parse(fs.readFileSync(goldenPath, 'utf8'));
const coverage = fs.existsSync(coveragePath) ? JSON.parse(fs.readFileSync(coveragePath, 'utf8')) : { classes: {} };

const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'w6-settings-check-'));
const tmpEts = path.join(tmpRoot, 'ets');
fs.mkdirSync(path.join(tmpEts, 'help/config/settings'), { recursive: true });
fs.mkdirSync(path.join(tmpEts, 'constant'), { recursive: true });

/** 相对 import 补 .ts；去掉 import type（类型在运行时不存在，Node 会拒绝命名导入） */
function toRunnable(source) {
  return source
    .split('\n')
    .filter((line) => !line.trim().startsWith('import type '))
    .map((line) => line.replace(/from '(\.[^']*)'/g, "from '$1.ts'"))
    .join('\n');
}

function copyEts(from, to) {
  fs.writeFileSync(to, toRunnable(fs.readFileSync(from, 'utf8')));
}

copyEts(path.join(CONF, 'ConfigPrefs.ets'), path.join(tmpEts, 'help/config/ConfigPrefs.ts'));
copyEts(path.join(CONST, 'PreferKey.ets'), path.join(tmpEts, 'constant/PreferKey.ts'));
copyEts(path.join(CONST, 'LocalPreferenceKeys.ets'), path.join(tmpEts, 'constant/LocalPreferenceKeys.ts'));
for (const extra of ['SettingsEnums', 'PlaybackTimer', 'TranslationConstants']) {
  copyEts(path.join(CONF, 'settings', extra + '.ets'), path.join(tmpEts, 'help/config/settings', extra + '.ts'));
}
for (const cls of Object.keys(golden.classes)) {
  copyEts(path.join(CONF, 'settings', cls + '.ets'), path.join(tmpEts, 'help/config/settings', cls + '.ts'));
}

const { ConfigSnapshot } = await import(pathToFileURL(path.join(tmpEts, 'help/config/ConfigPrefs.ts')).href);
const emptyPrefs = new ConfigSnapshot(new Map());

function equal(a, b) {
  if (Array.isArray(a) && Array.isArray(b)) {
    if (a.length !== b.length) return false;
    for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) return false;
    return true;
  }
  if (a === null || a === undefined) return b === null || b === undefined;
  return a === b;
}

const problems = [];
let fieldCount = 0;

for (const [cls, info] of Object.entries(golden.classes)) {
  const modulePath = path.join(tmpEts, 'help/config/settings', cls + '.ts');
  let clsModule;
  try {
    clsModule = await import(pathToFileURL(modulePath).href);
  } catch (err) {
    problems.push(cls + ': 无法载入生成物（' + err.message + '）');
    continue;
  }
  const Ctor = clsModule[cls];
  if (typeof Ctor !== 'function') {
    problems.push(cls + ': 导出里没有 class ' + cls);
    continue;
  }
  const instance = new Ctor();
  const fromRead = Ctor.read(emptyPrefs);
  const prefMap = instance.toPrefMap();
  const missingPrefMap = new Set((coverage.classes[cls] || {}).missingPrefMap || []);

  for (const field of info.fields) {
    fieldCount++;
    const ctorActual = instance[field.name];
    if (!equal(ctorActual, field.ctorValue)) {
      problems.push(cls + '.' + field.name + ': 构造默认值 上游=' + JSON.stringify(field.ctorValue)
        + ' 我们=' + JSON.stringify(ctorActual));
    }
    const readActual = fromRead[field.name];
    if (!equal(readActual, field.readerDefault)) {
      problems.push(cls + '.' + field.name + ': 读取默认值 上游=' + JSON.stringify(field.readerDefault)
        + ' 我们=' + JSON.stringify(readActual));
    }
    if (field.prefMapKey !== null && field.prefMapKey !== undefined && !missingPrefMap.has(field.name)) {
      if (!prefMap.has(field.prefMapKey)) {
        problems.push(cls + '.' + field.name + ': toPrefMap 缺键 ' + field.prefMapKey + '（上游有，会静默丢写）');
      } else if (!equal(prefMap.get(field.prefMapKey), ctorActual)) {
        problems.push(cls + '.' + field.name + ': toPrefMap 值不等于当前字段值');
      }
    }
  }
}

fs.rmSync(tmpRoot, { recursive: true, force: true });

const classCount = Object.keys(golden.classes).length;
if (problems.length === 0) {
  console.log('默认值一致性：通过（' + classCount + ' 个设置类 / ' + fieldCount + ' 个字段，'
    + '构造默认值 + 读取回退值 + toPrefMap 三向对齐上游）');
  process.exit(0);
}
console.log('默认值一致性：发现 ' + problems.length + ' 处差异（' + classCount + ' 个类 / '
  + fieldCount + ' 个字段）');
for (const problem of problems) {
  console.log('  - ' + problem);
}
process.exit(1);
