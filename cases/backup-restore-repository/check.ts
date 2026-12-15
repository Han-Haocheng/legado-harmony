/**
 * cases/backup-restore-repository/check.ts —— #385「BackupRestoreRepository 接线到执行面」的证据载体。
 *
 * 触发者：cases/_shared/runner.mjs（AGENTS §5.1 的 canonical case runner，读 replay-plan.json）——
 * 它把产品 data/repository/BackupRestoreRepository.ets 原样复制成 .ts（只改 4 条 import 说明符，
 * 指向本 case 的替身模块），再 spawn 本文件；产品实现体一行未改。
 *
 * A 类（行为重放，真跑产品实现体）：仓储两方法的转发语义——转发目标、参数顺序与取值、是否 await、
 *   失败是否透出、有没有顺手写第二份落库。
 * B 类（结构断言，只读产品源文本）：Restore.restore 的锁/顺序/finally 清理、仓储里没有第二份
 *   解压或 DAO 写入、gateway 两方法、di/AppModule 注册、与上游 .kt 的可 diff 面。
 *
 * B 类不证明运行时行为，只证明源码里是这条链；真实往返见 README「未验证」节。
 * 输出：stdout 一行 JSON（verdict / fidelityPct / missingScenarios / totalItems）。
 */
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';
import { BackupRestoreRepository } from './BackupRestoreRepository.ts';
import { APP_CTX, calls } from './stub-recorder.ts';
import { setBackupGate } from './stub-backup.ts';

const here = fileURLToPath(new URL('.', import.meta.url));
const repo = process.cwd();
const golden = JSON.parse(readFileSync(here + 'golden.json', 'utf8'));
const URI = 'file://docs/storage/Users/currentUser/Download/backup.zip';

const rows: { id: string; value: unknown }[] = [];
function record(id: string, value: unknown): void {
  rows.push({ id, value });
}
function sleep(ms: number): Promise<void> {
  return new Promise((r) => setTimeout(r, ms));
}
function source(rel: string): string {
  return readFileSync(rel.startsWith('/') ? rel : join(repo, rel), 'utf8');
}
/** 取某个方法体：从 marker 起，到第一个两空格缩进的收尾大括号 */
function bodyOf(text: string, marker: string): string {
  const start = text.indexOf(marker);
  if (start < 0) return '';
  const end = text.indexOf('\n  }\n', start);
  return end < 0 ? text.slice(start) : text.slice(start, end);
}
function strictlyIncreasing(idx: number[]): boolean {
  for (let i = 1; i < idx.length; i++) {
    if (idx[i - 1] < 0 || idx[i] < 0 || idx[i] <= idx[i - 1]) return false;
  }
  return true;
}

const REPO_ETS = 'entry/src/main/ets/data/repository/BackupRestoreRepository.ets';

async function main(): Promise<void> {
  const repository = new BackupRestoreRepository();

  // ---- A1. backup(path=null, mode='webdav') 的转发面（上游 BackupRestoreRepository.kt:13-17） ----
  calls.length = 0;
  await repository.backup(null, 'webdav');
  const backupCall = calls[0];
  record('repo.backup.callCount', calls.length);
  record('repo.backup.delegate', backupCall === undefined ? null : backupCall.mod + '.' + backupCall.name);
  record('repo.backup.args', backupCall === undefined ? null : backupCall.args);
  record('repo.backup.noDaoWrites', calls.every((c) => c.mod !== 'AppModule'));

  // ---- A2. 仓储是否真的 await 执行面（不许 fire-and-forget） ----
  let openGate: () => void = (): void => {};
  const gate = new Promise<void>((resolve) => {
    openGate = resolve;
  });
  setBackupGate(gate);
  let settled = false;
  const pending = repository.backup('/tmp/x.zip', 'local').then((): void => {
    settled = true;
  });
  await sleep(5);
  record('repo.backup.awaitBeforeSettle', settled);
  openGate();
  await pending;
  record('repo.backup.awaitAfterSettle', settled);
  setBackupGate(null);

  // ---- A3. 执行面抛错时仓储不吞（上游同样不 catch） ----
  let backupError = '';
  try {
    await repository.backup(null, 'boom');
  } catch (err) {
    backupError = (err as Error).message;
  }
  record('repo.backup.errorPropagates', backupError);

  // ---- A4. restoreLocal(uri) 的转发面（上游 BackupRestoreRepository.kt:19-23） ----
  calls.length = 0;
  await repository.restoreLocal(URI);
  const restoreCall = calls[0];
  record('repo.restore.callCount', calls.length);
  record('repo.restore.delegate', restoreCall === undefined ? null : restoreCall.mod + '.' + restoreCall.name);
  record('repo.restore.args', restoreCall === undefined ? null : restoreCall.args);
  record('repo.restore.noDaoWrites', calls.every((c) => c.mod !== 'AppModule'));
  let restoreError = '';
  try {
    await repository.restoreLocal('throw://x');
  } catch (err) {
    restoreError = (err as Error).message;
  }
  record('repo.restore.errorPropagates', restoreError);

  // ---- B1. Restore.restore(context, uri) 的锁与顺序（上游 Restore.kt:94-119） ----
  const restoreSrc = source('entry/src/main/ets/help/storage/Restore.ets');
  const body = bodyOf(restoreSrc, 'static async restore(');
  record('chain.restore.locked', body.indexOf('BackupRestoreLock.withLock') >= 0);
  const order = [
    body.indexOf('BackupExporter.removeDir(backupPath)'),
    body.indexOf('stageZipFromUri'),
    body.indexOf('restoreUnzipped(backupPath)'),
    body.indexOf('writeLastBackup(Date.now())')
  ];
  record('chain.restore.orderFound', order.map((i) => i >= 0));
  record('chain.restore.orderIncreasing', strictlyIncreasing(order));
  record('chain.restore.lastBackupAfterRestore', order[3] >= 0 && order[3] > order[2]);
  record('chain.restore.cleanupInFinally',
    body.indexOf('finally') >= 0 && body.indexOf('BackupExporter.removeFile(zipFilePath)') >= 0);

  // ---- B2. 仓储里没有第二份写包/解压/落库（§5.1 替换即删除） ----
  const repoSrc = source(REPO_ETS);
  record('repo.backupCallExact', repoSrc.indexOf('Backup.backupLocked(AppModule.context, path, mode)') >= 0);
  record('repo.restoreCallExact', repoSrc.indexOf('Restore.restore(AppModule.context, uri)') >= 0);
  const forbidden = ['unZipToPath', 'AppModule.books', 'AppModule.bookmarks', 'deleteAll', 'fileIo.', 'ziplib'];
  record('repo.noSecondWriteSurface', forbidden.every((f) => repoSrc.indexOf(f) < 0));

  // ---- B3. 端口与装配 ----
  const gatewaySrc = source('entry/src/main/ets/domain/gateway/BackupRestoreGateway.ets');
  const methods: string[] = [];
  for (const m of ['backup(', 'restoreLocal(']) {
    if (gatewaySrc.indexOf(m) >= 0) methods.push(m.slice(0, -1));
  }
  record('gateway.methods', methods);
  const appModuleSrc = source('entry/src/main/ets/di/AppModule.ets');
  record('appmodule.registered', appModuleSrc.indexOf('new BackupRestoreRepository()') >= 0);
  record('appmodule.getter', appModuleSrc.indexOf('static get backupRestoreRepository') >= 0);

  // ---- B4. 与上游 .kt 的可 diff 面（同名委托 + 同参数顺序，appCtx 替身为 AppModule.context） ----
  const upstream = source('/mnt/d/Project/legado-with-MD3/app/src/main/java/io/legado/app/data/repository/BackupRestoreRepository.kt');
  record('upstream.diff.backup',
    upstream.indexOf('Backup.backupLocked(appCtx, path, mode)') >= 0 &&
    repoSrc.indexOf('Backup.backupLocked(AppModule.context, path, mode)') >= 0);
  record('upstream.diff.restore',
    upstream.indexOf('Restore.restore(appCtx, uri.toUri())') >= 0 &&
    repoSrc.indexOf('Restore.restore(AppModule.context, uri)') >= 0);
  record('repo.context.diSentinel', calls.length > 0 && calls[0].args[0] === APP_CTX);

  // ---- 比对 ----
  const failed: { id: string; expected: unknown; actual: unknown }[] = [];
  for (const row of rows) {
    const expected = golden.items[row.id];
    if (JSON.stringify(expected) !== JSON.stringify(row.value)) {
      failed.push({ id: row.id, expected, actual: row.value });
    }
  }
  for (const id of Object.keys(golden.items)) {
    if (!rows.some((r) => r.id === id)) failed.push({ id, expected: golden.items[id], actual: undefined });
  }
  const scenarios = new Set(failed.map((f) => f.id.split('.')[0]));
  const totalItems = rows.length;
  const pass = failed.length === 0 && totalItems > 0;
  process.stdout.write(JSON.stringify({
    case: 'backup-restore-repository',
    pass,
    verdict: pass ? 'PASS' : 'FAIL',
    fidelityPct: totalItems === 0 ? 0 : Math.round(((totalItems - failed.length) / totalItems) * 1000) / 10,
    missingScenarios: scenarios.size,
    totalItems,
    failed: failed.slice(0, 12)
  }) + '\n');
  process.exit(pass ? 0 : 1);
}

main().catch((e) => {
  process.stderr.write(String(e && e.stack ? e.stack : e) + '\n');
  process.exit(1);
});
