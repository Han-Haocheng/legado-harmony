#!/usr/bin/env node
/**
 * AppConfigStore 写读语义冒烟测试（上游 AppConfigStore + PendingOverlayCore 的行为基线）。
 *
 * 直接跑 help/config 的 .ets（纯数据层，无 @kit.* 平台 API）：
 * 把它们复制成 .ts 到临时目录、把 AppLog 换成空实现、相对 import 补 .ts 后缀，再动态 import。
 *
 * 断言的是上游注释里写明的不变式，也是 W2 依赖的行为：
 *   1. 未 init 时读写抛错（同上游 checkNotNull）；
 *   2. 空存储时 currentSettings == 上游默认值；
 *   3. 写入后"立即读"就能读到新值（pending overlay），不必等落盘；
 *   4. update { current -> copy } 只落盘真正变化的键（上游 atomicDiffLocked）；
 *   5. 值没变时 update 不产生任何写盘；
 *   6. remove 写 null，读侧回退到默认值；
 *   7. 落盘失败回滚 overlay，读侧回退到已落盘状态。
 *
 * 用法：node harmony/entry/src/main/ets/help/config/verify/check-store.mjs
 * 退出码：0 全绿；1 断言失败。
 */
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ETS = path.resolve(HERE, '../../..');
const CONF = path.join(ETS, 'help/config');

const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'w6-store-check-'));
const tmpEts = path.join(tmpRoot, 'ets');
fs.mkdirSync(path.join(tmpEts, 'help/config/settings'), { recursive: true });
fs.mkdirSync(path.join(tmpEts, 'constant'), { recursive: true });
fs.mkdirSync(path.join(tmpEts, 'utils'), { recursive: true });

const TYPE_ONLY_NAMES = new Set(['ConfigPrefs', 'ConfigValue', 'ConfigPrefStore', 'WriteTask']);

/** 去掉 import type 行；把值导入里的纯类型名剔除（ArkTS 编译期会消掉，Node 不会） */
function toRunnable(source) {
  let text = source.replace(/import\s+type\s*\{[\s\S]*?\}\s*from\s*'[^']*';\n?/g, '');
  text = text.replace(/import\s*\{([\s\S]*?)\}\s*from\s*'(\.[^']*)';/g, (_m, names, spec) => {
    const kept = names.split(',').map((n) => n.trim()).filter((n) => n.length > 0)
      .filter((n) => !TYPE_ONLY_NAMES.has(n));
    if (kept.length === 0) return '';
    return "import { " + kept.join(', ') + " } from '" + spec + ".ts';";
  });
  return text;
}

function copyEts(from, to) {
  fs.writeFileSync(to, toRunnable(fs.readFileSync(from, 'utf8')));
}

copyEts(path.join(CONF, 'ConfigPrefs.ets'), path.join(tmpEts, 'help/config/ConfigPrefs.ts'));
copyEts(path.join(CONF, 'AppConfigStore.ets'), path.join(tmpEts, 'help/config/AppConfigStore.ts'));
copyEts(path.join(CONF, 'SettingsWriter.ets'), path.join(tmpEts, 'help/config/SettingsWriter.ts'));
copyEts(path.join(ETS, 'constant/PreferKey.ets'), path.join(tmpEts, 'constant/PreferKey.ts'));
copyEts(path.join(ETS, 'constant/LocalPreferenceKeys.ets'), path.join(tmpEts, 'constant/LocalPreferenceKeys.ts'));
fs.writeFileSync(path.join(tmpEts, 'utils/AppLog.ts'),
  'export class Logger {\n'
  + '  static info(message: string): void {}\n'
  + '  static warn(message: string): void {}\n'
  + '  static error(message: string): void {}\n'
  + '}\n');
for (const file of fs.readdirSync(path.join(CONF, 'settings'))) {
  if (!file.endsWith('.ets')) continue;
  copyEts(path.join(CONF, 'settings', file), path.join(tmpEts, 'help/config/settings', file.replace(/\.ets$/, '.ts')));
}

const storeModule = await import(pathToFileURL(path.join(tmpEts, 'help/config/AppConfigStore.ts')).href);
const gatewaysModule = await import(pathToFileURL(path.join(tmpEts, 'help/config/settings/SettingsGateways.ts')).href);
const { AppConfigStore } = storeModule;
const { SettingsGateways } = gatewaysModule;

const problems = [];
function check(name, condition, detail) {
  if (!condition) problems.push(name + (detail ? '：' + detail : ''));
}

/* 1. 未 init 抛错 */
try {
  SettingsGateways.read.currentSettings;
  problems.push('未 init 时读取没有抛错（上游是 checkNotNull）');
} catch (err) {
  // 预期
}

/* 内存版 ConfigPrefStore，记录每次 persist */
const persisted = [];
let failNext = false;
const memoryStore = {
  async loadAll() {
    return new Map();
  },
  async persist(values) {
    if (failNext) {
      failNext = false;
      throw new Error('模拟落盘失败');
    }
    persisted.push(new Map(values));
  },
};

await AppConfigStore.init(memoryStore);

/* 2. 空存储 == 上游默认值 */
check('默认 menuAlpha', SettingsGateways.read.currentSettings.menuAlpha === 100);
check('默认 textSize', SettingsGateways.read.currentSettings.systemTypefaces === 0);
check('默认 themeMode', SettingsGateways.appShell.currentSettings.themeMode === '0');

/* 3. 写后立即读（pending overlay） */
AppConfigStore.putInt('menuAlpha', 150);
check('写后立即读', SettingsGateways.read.currentSettings.menuAlpha === 150);
await SettingsWriterAwait();
check('落盘次数', persisted.length === 1, '实际 ' + persisted.length);
check('落盘内容', persisted[0] && persisted[0].get('menuAlpha') === 150);

/* 4/5. update 只落盘变化的键；值没变不写 */
SettingsGateways.read.update((current) => {
  const next = current.clone();
  next.menuAlpha = 150; // 与当前值相同
  return next;
});
await SettingsWriterAwait();
check('值未变化时不写盘', persisted.length === 1, '实际 ' + persisted.length);

SettingsGateways.read.update((current) => {
  const next = current.clone();
  next.menuAlpha = 160;
  next.autoReadSpeed = 20;
  return next;
});
await SettingsWriterAwait();
check('变化后落盘一次', persisted.length === 2, '实际 ' + persisted.length);
const lastWrite = persisted[persisted.length - 1];
check('只写变化的两个键', lastWrite.size === 2,
  '实际键 ' + Array.from(lastWrite.keys()).join(','));
check('变化键值正确', lastWrite.get('menuAlpha') === 160 && lastWrite.get('autoReadSpeed') === 20);

/* 6. remove 回退默认值 */
AppConfigStore.remove('menuAlpha');
await SettingsWriterAwait();
check('remove 后回退默认值', SettingsGateways.read.currentSettings.menuAlpha === 100);

/* 7. 落盘失败回滚 overlay */
failNext = true;
AppConfigStore.putInt('autoReadSpeed', 99);
check('失败前读到 overlay 值', SettingsGateways.read.currentSettings.autoReadSpeed === 99);
await SettingsWriterAwait();
check('失败后回滚到已落盘值', SettingsGateways.read.currentSettings.autoReadSpeed === 20,
  '实际 ' + SettingsGateways.read.currentSettings.autoReadSpeed);

/* 8. 订阅回调 */
let notified = 0;
const unsubscribe = AppConfigStore.subscribe(() => {
  notified++;
});
AppConfigStore.putBoolean('hideStatusBar', true);
check('订阅收到通知', notified > 0);
unsubscribe();
const before = notified;
AppConfigStore.putBoolean('hideStatusBar', false);
check('取消订阅后不再通知', notified === before);

async function SettingsWriterAwait() {
  await AppConfigStore.awaitPendingWrites(1000);
  await new Promise((resolve) => setTimeout(resolve, 20));
}

fs.rmSync(tmpRoot, { recursive: true, force: true });

if (problems.length === 0) {
  console.log('AppConfigStore 语义冒烟：通过（写后立即读 / update 差量落盘 / 值不变不写 / remove 回退 / 失败回滚 / 订阅）');
  process.exit(0);
}
console.log('AppConfigStore 语义冒烟：' + problems.length + ' 项失败');
for (const problem of problems) console.log('  - ' + problem);
process.exit(1);