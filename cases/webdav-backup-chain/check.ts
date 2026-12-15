/**
 * cases/webdav-backup-chain/check.ts —— WebDAV 备份/恢复链的 Node 重放与结构断言。
 *
 * 触发者：cases/_shared/runner.mjs（AGENTS §5.1 的 canonical case runner，读 replay-plan.json）——
 * 它把产品 .ets 原样复制成 .ts 再 spawn；本文件负责重放与逐项比对。
 *
 * 两类断言，证据强度不同，README 里分开写：
 *  A. 行为重放（真跑实现体）：BackupRestoreLock 的互斥 / 出错释放，BackupNaming 的
 *     文件名与模式判定，期望值由 golden.json 独立推导；
 *  B. 结构断言（读产品源码文本，断言调用序列与包装关系）：恢复链与备份链的调用顺序、
 *     锁的包裹、canonical 落库入口是否已替换 UI 手写块。B 类只证明「源码里是这条链」，
 *     不证明运行时行为——运行时需要设备（README「未验证」节）。
 *
 * 输出：stdout 一行 JSON（verdict / fidelityPct / missingScenarios / totalItems）。
 */
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';
import { BackupRestoreLock } from './BackupRestoreLock.ts';
import { backupZipFileName, backupModeTargets } from './BackupNaming.ts';

const here = fileURLToPath(new URL('.', import.meta.url));
const repo = process.cwd();
const fixtures = JSON.parse(readFileSync(here + 'fixtures.json', 'utf8'));
const golden = JSON.parse(readFileSync(here + 'golden.json', 'utf8'));
const rows = [];
function record(id, value) { rows.push({ id, value }); }
function sleep(ms) { return new Promise((r) => setTimeout(r, ms)); }

/** 给可能死锁的断言加截止时间：超时记 TIMEOUT，不让整个 case 挂住 */
async function withDeadline(promise, ms) {
  let timer = null;
  const timeout = new Promise((resolve) => { timer = setTimeout(() => resolve('TIMEOUT'), ms); });
  try {
    return await Promise.race([promise, timeout]);
  } finally {
    if (timer !== null) clearTimeout(timer);
  }
}

function source(rel) { return readFileSync(join(repo, rel), 'utf8'); }

/** 取某个方法体：从 marker 起，到第一个两空格缩进的收尾大括号 */
function bodyOf(text, marker) {
  const start = text.indexOf(marker);
  if (start < 0) return '';
  const end = text.indexOf('\n  }\n', start);
  return end < 0 ? text.slice(start) : text.slice(start, end);
}

function foundFlags(text, needles) {
  return needles.map((n) => text.indexOf(n) >= 0);
}

function strictlyIncreasing(idx) {
  for (let i = 1; i < idx.length; i++) {
    if (idx[i - 1] < 0 || idx[i] < 0 || idx[i] <= idx[i - 1]) return false;
  }
  return true;
}

async function main() {
  // ---- A1. BackupRestoreLock（上游 BackupRestoreLock.kt:10-14 的 Mutex.withLock 语义） ----
  const serialEvents = [];
  let active = 0;
  let maxActive = 0;
  const job = (id) => BackupRestoreLock.withLock(async () => {
    serialEvents.push('enter' + id);
    active++;
    if (active > maxActive) maxActive = active;
    await sleep(id === 1 ? 12 : 1);
    active--;
    serialEvents.push('exit' + id);
    return id;
  });
  const serial = await withDeadline(Promise.all([job(1), job(2), job(3)]), 4000);
  record('lock.serial.events', Array.isArray(serial) ? serialEvents.join(',') : 'TIMEOUT');
  record('lock.serial.results', Array.isArray(serial) ? serial.join(',') : 'TIMEOUT');
  record('lock.serial.maxConcurrent', maxActive);

  const errEvents = [];
  let errRejected = false;
  try {
    await BackupRestoreLock.withLock(async () => {
      errEvents.push('a');
      throw new Error('boom');
    });
  } catch (e) {
    errRejected = true;
    errEvents.push('a-err');
  }
  const second = await withDeadline(BackupRestoreLock.withLock(async () => {
    errEvents.push('b');
    return 'ok';
  }), 3000);
  record('lock.releaseOnError.events', errEvents.join(','));
  record('lock.releaseOnError.secondResult', String(second));
  record('lock.releaseOnError.notTimeout', second !== 'TIMEOUT' && errRejected);

  // ---- A2. 文件名与模式（上游 getNowZipFileName / backup() 的两处 mode 判定） ----
  for (const probe of fixtures.zipNameProbes) {
    record('zipName.' + probe.id, backupZipFileName(probe.deviceName, Date.parse(probe.at)));
  }
  for (const probe of fixtures.modeProbes) {
    const t = backupModeTargets(probe.mode);
    record('mode.' + probe.id, { local: t.local, webdav: t.webdav });
  }

  // ---- B1. 恢复链（上游 AppWebDav.kt:216-223） ----
  const appWebDav = source('entry/src/main/ets/help/AppWebDav.ets');
  const restoreBody = bodyOf(appWebDav, 'async restoreWebDav(');
  const chain = [
    restoreBody.indexOf('downloadTo'),
    restoreBody.indexOf('FileUtils.delete(backupPath)'),
    restoreBody.indexOf('unZipToPath'),
    restoreBody.indexOf('Restore.restoreUnzipped'),
    restoreBody.indexOf('Backup.writeLastBackup')
  ];
  record('chain.restoreWebDav.locked', restoreBody.indexOf('BackupRestoreLock.withLock') >= 0);
  record('chain.restoreWebDav.orderIncreasing', strictlyIncreasing(chain));
  record('chain.restoreWebDav.orderFound', chain.map((i) => i >= 0));
  record('chain.restoreWebDav.unconfiguredThrows',
    restoreBody.indexOf('webDav没有配置') >= 0 && restoreBody.indexOf('throw new WebDavException') >= 0);

  // ---- B2. 备份链（上游 Backup.kt:144-150 / :152-367） ----
  const backupSrc = source('entry/src/main/ets/help/storage/Backup.ets');
  const lockedBody = bodyOf(backupSrc, 'static async backupLocked(');
  record('chain.backupLocked.locked', lockedBody.indexOf('BackupRestoreLock.withLock') >= 0);
  const backupBody = bodyOf(backupSrc, 'private static async backup(');
  const bOrder = [
    backupBody.indexOf('writeLastBackup'),
    backupBody.indexOf('buildStagedZip'),
    backupBody.indexOf('backUpWebDav')
  ];
  record('chain.backupLocked.orderIncreasing', strictlyIncreasing(bOrder));
  record('chain.backupLocked.lastBackupBeforeZip', bOrder[0] >= 0 && bOrder[1] >= 0 && bOrder[0] < bOrder[1]);
  record('chain.backupLocked.webdavUpload', backupBody.indexOf("backUpWebDav(zipFileName, zipPath)") >= 0);
  record('chain.backupLocked.localGated',
    backupBody.indexOf('targets.local') >= 0 && backupBody.indexOf('onlyLatestBackup') >= 0);

  // ---- B3. 仓储接线 ----
  const repository = source('entry/src/main/ets/data/repository/WebDavBackupRepository.ets');
  record('chain.repo.backupCall',
    repository.indexOf("Backup.backupLocked(AppModule.context, null, 'webdav')") >= 0);
  record('chain.repo.restoreCall', repository.indexOf('restoreWebDav(name, AppModule.context)') >= 0);

  // ---- B4. UI 侧旧手写落库块已被 canonical 取代（§5.1 替换即删除） ----
  const ui = source('entry/src/main/ets/ui/main/routes/BackupRouteScreen.ets');
  const uiBody = bodyOf(ui, 'private async doImportAndroid(');
  record('uiRestoreBlock.canonical', uiBody.indexOf('Restore.apply(payload)') >= 0);
  record('uiRestoreBlock.noDaoWrites',
    uiBody.indexOf('AppModule.books.insert') < 0 && uiBody.indexOf('AppModule.replaceRules.deleteAll') < 0);

  // ---- B5. 路径可见入口 ----
  record('paths.backupPath',
    backupSrc.indexOf('static backupPath(context: common.UIAbilityContext): string') >= 0);
  record('paths.zipFilePath',
    backupSrc.indexOf('static zipFilePath(context: common.UIAbilityContext): string') >= 0);

  // ---- 比对 ----
  const failed = [];
  for (const row of rows) {
    const expected = golden.items[row.id];
    if (JSON.stringify(expected) !== JSON.stringify(row.value)) {
      failed.push({ id: row.id, expected, actual: row.value });
    }
  }
  for (const id of Object.keys(golden.items)) {
    if (!rows.some((r) => r.id === id)) failed.push({ id, expected: golden.items[id], actual: undefined });
  }
  const scenarios = new Set(failed.map((f) => f.id.split('.')[0].split('[')[0]));
  const totalItems = rows.length;
  const pass = failed.length === 0 && totalItems > 0;
  const evidence = {
    case: 'webdav-backup-chain',
    pass,
    verdict: pass ? 'PASS' : 'FAIL',
    fidelityPct: totalItems === 0 ? 0 : Math.round(((totalItems - failed.length) / totalItems) * 1000) / 10,
    missingScenarios: scenarios.size,
    totalItems,
    failed: failed.slice(0, 12)
  };
  process.stdout.write(JSON.stringify(evidence) + '\n');
  process.exit(pass ? 0 : 1);
}

main().catch((e) => {
  process.stderr.write(String(e && e.stack ? e.stack : e) + '\n');
  process.exit(1);
});
