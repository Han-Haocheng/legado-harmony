// 产品侧 actual：BubblePackageArchive.ets 在入库 fixtures 上跑，与 golden 同一批字节
import { BubblePackageArchive } from './BubblePackageArchive.ts';
import { mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, statSync } from 'node:fs';
import { basename, join } from 'node:path';
import { tmpdir } from 'node:os';

const FIXTURES = 'cases/help-bubble-package-archive/fixtures';

function treeOf(dir: string): string {
  const out: string[] = [];
  const walk = (current: string, prefix: string): void => {
    for (const name of readdirSync(current)) {
      const child = join(current, name);
      const rel = prefix.length > 0 ? prefix + '/' + name : name;
      if (statSync(child).isDirectory()) {
        walk(child, rel);
      } else {
        out.push(rel);
      }
    }
  };
  walk(dir, '');
  return out.sort().join(',');
}

function run(name: string, body: () => string): string {
  try {
    return name + '=' + body();
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    return name + '=ERR:' + message;
  }
}

function extractCase(name: string, zipName: string, preCreate: boolean = false): string {
  return run(name, () => {
    const destination = mkdtempSync(join(tmpdir(), 'bubble-extract-'));
    rmSync(destination, { recursive: true, force: true });
    if (preCreate) mkdirSync(destination);
    try {
      const result = BubblePackageArchive.extract(join(FIXTURES, zipName), destination);
      return 'OK:' + treeOf(destination) + '|manifest=' + basename(result.manifestFile) +
        '|count=' + result.entryCount + '|bytes=' + result.extractedBytes;
    } finally {
      rmSync(destination, { recursive: true, force: true });
    }
  });
}

const rows: string[] = [];
rows.push(extractCase('a1-ok', 'ok.zip'));
rows.push(extractCase('a2-nested', 'nested.zip'));
rows.push(extractCase('a3-missing-manifest', 'no-manifest.zip'));
rows.push(extractCase('a4-traversal', 'traversal.zip'));
rows.push(extractCase('a5-absolute', 'absolute.zip'));
rows.push(extractCase('a6-duplicate', 'dup.zip'));
rows.push(extractCase('a7-too-many', 'many.zip'));
rows.push(extractCase('a8-multi-manifest', 'multi-manifest.zip'));
rows.push(extractCase('a9-ratio', 'ratio.zip'));
rows.push(extractCase('a10-dest-exists', 'ok.zip', true));
rows.push(run('c1-contains-ok', () => String(BubblePackageArchive.containsManifest(new Uint8Array(readFileSync(join(FIXTURES, 'ok.zip')))))));
rows.push(run('c2-contains-none', () => String(BubblePackageArchive.containsManifest(new Uint8Array(readFileSync(join(FIXTURES, 'no-manifest.zip')))))));
rows.push(run('c3-contains-nested', () => String(BubblePackageArchive.containsManifest(new Uint8Array(readFileSync(join(FIXTURES, 'traversal.zip')))))));

process.stdout.write(JSON.stringify([{ scenario: 'bubblePackageArchive', pages: rows.map((text) => ({ text })) }]) + '\n');
