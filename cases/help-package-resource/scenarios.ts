// 产品侧 actual：PackageResource.ets 在临时目录里跑 20 个场景
import { PackageResource, PackageResourcePolicy } from './PackageResource.ts';
import { mkdtempSync, mkdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { dirname, join, relative } from 'node:path';
import { tmpdir } from 'node:os';

function mk(root: string, rel: string, content: number[]): void {
  const file = join(root, rel);
  mkdirSync(dirname(file), { recursive: true });
  writeFileSync(file, Buffer.from(content));
}

function mkText(root: string, rel: string, text: string): void {
  const file = join(root, rel);
  mkdirSync(dirname(file), { recursive: true });
  writeFileSync(file, text, 'utf8');
}

function show(list: PackageResource[]): string {
  return list.map((r) => r.alias + '@' + r.path + ':' + r.type).join(';');
}

function run(name: string, body: (root: string) => string): string {
  const root = mkdtempSync(join(tmpdir(), 'pkgres-'));
  try {
    return name + '=' + body(root);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    return name + '=ERR:' + message;
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

const rows: string[] = [];
rows.push(run('n1-happy', () => show(PackageResourcePolicy.normalize([
  new PackageResource(' Cover ', ' images/a.png ', ' IMAGE '),
  new PackageResource('font.1', 'assets/f.ttf', 'font'),
]))));
rows.push(run('n2-dup-alias', () => show(PackageResourcePolicy.normalize([
  new PackageResource('a', 'assets/a.png', 'image'),
  new PackageResource('A', 'assets/b.png', 'image'),
]))));
rows.push(run('n3-bad-alias', () => show(PackageResourcePolicy.normalize([new PackageResource('1bad', 'assets/a.png', 'image')]))));
rows.push(run('n4-dup-path', () => show(PackageResourcePolicy.normalize([
  new PackageResource('a', 'assets/a.png', 'image'),
  new PackageResource('b', 'Assets/A.PNG', 'image'),
]))));
rows.push(run('n5-bad-type', () => show(PackageResourcePolicy.normalize([new PackageResource('a', 'assets/a.png', 'audio')]))));
rows.push(run('n6-bad-ext', () => show(PackageResourcePolicy.normalize([new PackageResource('a', 'assets/a.ttf', 'image')]))));
rows.push(run('n7-escape', () => show(PackageResourcePolicy.normalize([new PackageResource('a', '../a.png', 'image')]))));
rows.push(run('n8-query', () => show(PackageResourcePolicy.normalize([new PackageResource('a', 'assets/a.png?x=1', 'image')]))));
rows.push(run('n9-bad-root', () => show(PackageResourcePolicy.normalize([new PackageResource('a', 'other/a.png', 'image')]))));
rows.push(run('p1-normalize-path', () => PackageResourcePolicy.normalizePath(' assets//x.png ')));
rows.push(run('p2-normalize-path-abs', () => PackageResourcePolicy.normalizePath('/assets/x.png')));
rows.push(run('p3-drive', () => PackageResourcePolicy.normalizePath('C:/x.png')));
rows.push(run('s1-safe-alias', () => String(PackageResourcePolicy.isSafeReference('asset://Cover'))));
rows.push(run('s2-safe-bad-alias', () => String(PackageResourcePolicy.isSafeReference('asset://1bad'))));
rows.push(run('s3-safe-path', () => String(PackageResourcePolicy.isSafeReference('assets/a.png'))));
rows.push(run('s4-safe-escape', () => String(PackageResourcePolicy.isSafeReference('../a.png'))));
rows.push(run('v1-validate-ok', (root) => {
  mk(root, 'assets/a.png', [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a]);
  mk(root, 'assets/f.ttf', [0x00, 0x01, 0x00, 0x00, 0x10]);
  mkText(root, 'assets/i.svg', '<svg xmlns="http://www.w3.org/2000/svg"></svg>');
  mk(root, 'assets/w.webp', [0x52, 0x49, 0x46, 0x46, 0x00, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50]);
  return show(PackageResourcePolicy.validateFiles(root, [
    new PackageResource('a', 'assets/a.png', 'image'),
    new PackageResource('f', 'assets/f.ttf', 'font'),
    new PackageResource('i', 'assets/i.svg', 'image'),
    new PackageResource('w', 'assets/w.webp', 'image'),
  ]));
}));
rows.push(run('v2-missing', (root) => {
  PackageResourcePolicy.validateFiles(root, [new PackageResource('a', 'assets/none.png', 'image')]);
  return 'no-throw';
}));
rows.push(run('v3-content-mismatch', (root) => {
  mk(root, 'assets/a.jpg', [0x89, 0x50, 0x4e, 0x47, 0x0d]);
  PackageResourcePolicy.validateFiles(root, [new PackageResource('a', 'assets/a.jpg', 'image')]);
  return 'no-throw';
}));
rows.push(run('v4-empty', (root) => {
  mk(root, 'assets/a.png', []);
  PackageResourcePolicy.validateFiles(root, [new PackageResource('a', 'assets/a.png', 'image')]);
  return 'no-throw';
}));
rows.push(run('r1-resolve-alias', (root) => {
  mk(root, 'assets/a.png', [0x89, 0x50, 0x4e, 0x47]);
  const file = PackageResourcePolicy.resolve(root, [new PackageResource('Cover', 'assets/a.png', 'image')], 'asset://cover', 'image');
  return file === null ? 'null' : relative(root, file);
}));
rows.push(run('r2-resolve-wrong-type', (root) => {
  mk(root, 'assets/a.png', [0x89, 0x50, 0x4e, 0x47]);
  const file = PackageResourcePolicy.resolve(root, [new PackageResource('Cover', 'assets/a.png', 'image')], 'asset://Cover', 'font');
  return file === null ? 'null' : file.split('/').pop() ?? 'null';
}));
rows.push(run('r3-resolve-blank', (root) => {
  const file = PackageResourcePolicy.resolve(root, [], '   ', 'image');
  return file === null ? 'null' : 'not-null';
}));
rows.push(run('r4-resolve-bad-ref', (root) => {
  const file = PackageResourcePolicy.resolve(root, [], '../x.png', 'image');
  return file === null ? 'null' : 'not-null';
}));
process.stdout.write(JSON.stringify([{ scenario: 'packageResource', pages: rows.map((text) => ({ text })) }]) + '\n');
