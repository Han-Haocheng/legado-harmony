// 产品侧 actual：BubbleDirectoryTransaction.ets（含 AtomicTextFileStore.ets 的 FileExchange）跑 6 个场景
import { BubbleDirectoryTransaction } from './BubbleDirectoryTransaction.ts';
import { mkdtempSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync, mkdirSync, existsSync, renameSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

class FailingMovesExchange {
  private moves = 0;
  private readonly failures: Set<number>;

  constructor(failures: Set<number>) {
    this.failures = failures;
  }

  move(source: string, target: string): void {
    this.moves += 1;
    if (this.failures.has(this.moves)) {
      throw new Error('injected move failure #' + this.moves);
    }
    if (existsSync(target)) {
      throw new Error('target already exists: ' + target);
    }
    renameSync(source, target);
  }

  delete(file: string): void {
    if (existsSync(file)) {
      unlinkSync(file);
    }
  }
}

function dump(dir: string): string {
  const names = readdirSync(dir).sort();
  return names.map((name) => {
    const full = join(dir, name);
    const content = statSync(full).isDirectory() ? readdirSync(full).sort().join(',') : readFileSync(full, 'utf8');
    return name + '=' + content;
  }).join('|');
}

function scenario(name: string, body: (root: string) => string): string {
  const root = mkdtempSync(join(tmpdir(), 'bdt-'));
  try {
    return name + ':' + body(root);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

const rows: string[] = [];
rows.push(scenario('s1-install-fresh', (root) => {
  const target = join(root, 'pkg');
  const staging = join(root, 'pkg.staging');
  mkdirSync(staging, { recursive: true });
  writeFileSync(join(staging, 'a.txt'), 'new');
  const backup = join(root, 'pkg.backup');
  let seen = '';
  new BubbleDirectoryTransaction().install(target, staging, backup, (dir: string) => {
    seen = 'after=' + dir.split('/').pop() + ':' + readFileSync(join(dir, 'a.txt'), 'utf8');
  });
  return 'seen=' + seen + '|stage=' + existsSync(staging) + '|dir=' + dump(root);
}));
rows.push(scenario('s2-install-fail-no-backup', (root) => {
  const target = join(root, 'pkg');
  const staging = join(root, 'pkg.staging');
  mkdirSync(staging, { recursive: true });
  writeFileSync(join(staging, 'a.txt'), 'new');
  const backup = join(root, 'pkg.backup');
  let message = 'no-throw';
  try {
    new BubbleDirectoryTransaction(new FailingMovesExchange(new Set([1]))).install(target, staging, backup, () => undefined);
  } catch (error) {
    message = error instanceof Error ? error.message : String(error);
  }
  return 'error=' + message.split(root).join('<root>') + '|target=' + existsSync(target) + '|stage=' + existsSync(staging) + '|dir=' + dump(root);
}));
rows.push(scenario('s3-install-fail-with-backup', (root) => {
  const target = join(root, 'pkg');
  mkdirSync(target, { recursive: true });
  writeFileSync(join(target, 'old.txt'), 'old');
  const staging = join(root, 'pkg.staging');
  mkdirSync(staging, { recursive: true });
  writeFileSync(join(staging, 'a.txt'), 'new');
  const backup = join(root, 'pkg.backup');
  let message = 'no-throw';
  try {
    new BubbleDirectoryTransaction(new FailingMovesExchange(new Set([2]))).install(target, staging, backup, () => undefined);
  } catch (error) {
    message = error instanceof Error ? error.message : String(error);
  }
  const content = existsSync(target) && statSync(target).isDirectory() ? '[' + readdirSync(target).sort().join(', ') + ']' : '[]';
  return 'error=' + message.split(root).join('<root>') + '|targetContent=' + content + '|dir=' + dump(root);
}));
rows.push(scenario('s4-commit-fail-with-backup', (root) => {
  const target = join(root, 'pkg');
  mkdirSync(target, { recursive: true });
  writeFileSync(join(target, 'old.txt'), 'old');
  const staging = join(root, 'pkg.staging');
  mkdirSync(staging, { recursive: true });
  writeFileSync(join(staging, 'a.txt'), 'new');
  const backup = join(root, 'pkg.backup');
  let message = 'no-throw';
  try {
    new BubbleDirectoryTransaction().install(target, staging, backup, () => {
      throw new Error('commit boom');
    });
  } catch (error) {
    message = error instanceof Error ? error.message : String(error);
  }
  const content = existsSync(target) && statSync(target).isDirectory() ? '[' + readdirSync(target).sort().join(', ') + ']' : '[<none>]';
  return 'error=' + message + '|targetContent=' + content + '|dir=' + dump(root);
}));
rows.push(scenario('s5-commit-fail-no-backup', (root) => {
  const target = join(root, 'pkg');
  const staging = join(root, 'pkg.staging');
  mkdirSync(staging, { recursive: true });
  writeFileSync(join(staging, 'a.txt'), 'new');
  const backup = join(root, 'pkg.backup');
  let message = 'no-throw';
  try {
    new BubbleDirectoryTransaction().install(target, staging, backup, () => {
      throw new Error('commit boom');
    });
  } catch (error) {
    message = error instanceof Error ? error.message : String(error);
  }
  return 'error=' + message + '|target=' + existsSync(target) + '|dir=' + dump(root);
}));
rows.push(scenario('s6-install-success-removes-backup', (root) => {
  const target = join(root, 'pkg');
  mkdirSync(target, { recursive: true });
  writeFileSync(join(target, 'old.txt'), 'old');
  const staging = join(root, 'pkg.staging');
  mkdirSync(staging, { recursive: true });
  writeFileSync(join(staging, 'a.txt'), 'new');
  new BubbleDirectoryTransaction().install(target, staging, join(root, 'pkg.backup'), () => undefined);
  return 'dir=' + dump(root);
}));
process.stdout.write(JSON.stringify([{ scenario: 'bubbleDirectoryTransaction', pages: rows.map((text) => ({ text })) }]) + '\n');
