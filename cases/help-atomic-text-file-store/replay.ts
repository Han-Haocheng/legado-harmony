// 产品侧 actual：AtomicTextFileStore.ets 在临时目录里跑 7 个场景，输出 [{scenario,pages}]
import { AtomicTextFileStore } from './AtomicTextFileStore.ts';
import { mkdtempSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

function dump(dir: string): string {
  const names = readdirSync(dir).sort();
  return names.map((name) => {
    const full = join(dir, name);
    return name + '=' + (statSync(full).isFile() ? readFileSync(full, 'utf8') : '<dir>');
  }).join('|');
}

function scenario(name: string, body: (dir: string) => string): string {
  const dir = mkdtempSync(join(tmpdir(), 'atfs-'));
  try {
    return name + ':' + body(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

const rows: string[] = [];
rows.push(scenario('s1-fresh', (dir) => {
  const store = new AtomicTextFileStore(join(dir, 'cfg.json'));
  store.writeVerified('{"a":1}', (value: string) => value.indexOf('"a"') >= 0);
  return 'target=' + readFileSync(join(dir, 'cfg.json'), 'utf8') + '|dir=' + dump(dir);
}));
rows.push(scenario('s2-overwrite', (dir) => {
  const target = join(dir, 'cfg.json');
  writeFileSync(target, 'old');
  const store = new AtomicTextFileStore(target);
  store.writeVerified('new', (value: string) => value === 'new');
  return 'target=' + readFileSync(target, 'utf8') + '|dir=' + dump(dir);
}));
rows.push(scenario('s3-verify-fail', (dir) => {
  const target = join(dir, 'cfg.json');
  writeFileSync(target, 'old');
  const store = new AtomicTextFileStore(target);
  let message = 'no-throw';
  try {
    store.writeVerified('new', () => false);
  } catch (error) {
    message = error instanceof Error ? error.message : String(error);
  }
  return 'error=' + message.split(dir).join('<dir>') + '|target=' + readFileSync(target, 'utf8') + '|dir=' + dump(dir);
}));
rows.push(scenario('s4-recover-restore', (dir) => {
  const target = join(dir, 'cfg.json');
  mkdirSync(join(dir), { recursive: true });
  writeFileSync(join(dir, '.cfg.json.backup'), 'backup');
  const store = new AtomicTextFileStore(target);
  store.recoverInterruptedCommit();
  return 'target=' + (statSyncSafe(target) ? readFileSync(target, 'utf8') : '<none>') + '|dir=' + dump(dir);
}));
rows.push(scenario('s5-recover-drop-backup', (dir) => {
  const target = join(dir, 'cfg.json');
  writeFileSync(target, 'current');
  writeFileSync(join(dir, '.cfg.json.backup'), 'backup');
  writeFileSync(join(dir, '.cfg.json.staging'), 'staging');
  const store = new AtomicTextFileStore(target);
  store.recoverInterruptedCommit();
  return 'target=' + readFileSync(target, 'utf8') + '|dir=' + dump(dir);
}));
rows.push(scenario('s6-delete', (dir) => {
  const target = join(dir, 'cfg.json');
  writeFileSync(target, '12345');
  writeFileSync(join(dir, '.cfg.json.backup'), 'x');
  const store = new AtomicTextFileStore(target);
  const removed = store.delete();
  return 'removed=' + removed + '|dir=' + dump(dir);
}));
rows.push(scenario('s7-delete-backup-only', (dir) => {
  writeFileSync(join(dir, '.cfg.json.backup'), 'abc');
  const store = new AtomicTextFileStore(join(dir, 'cfg.json'));
  return 'removed=' + store.delete() + '|dir=' + dump(dir);
}));
function statSyncSafe(path: string): boolean {
  try {
    return statSync(path).isFile();
  } catch (error) {
    return false;
  }
}
const out = [{ scenario: 'atomicTextFileStore', pages: rows.map((text) => ({ text })) }];
process.stdout.write(JSON.stringify(out) + '\n');
