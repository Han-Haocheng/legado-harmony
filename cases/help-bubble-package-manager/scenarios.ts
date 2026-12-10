// help-bubble-package-manager 的可断言场景（不产 golden，判据是状态转移 / 文件树 / 失败回滚）
import { BubblePackageManager, BubblePackageSource, BubblePackageConfig, BubblePackageEntry } from './BubblePackageManager.ts';
import { AppModule } from './app-shim.ts';
import { BubbleSettings } from './settings-stub.ts';
import { mkdtempSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';

const FIXTURES = 'cases/help-bubble-package-archive/fixtures';
const rows: string[] = [];
const filesRoot = mkdtempSync(join(tmpdir(), 'bpm-'));
AppModule.context.filesDir = filesRoot;
BubblePackageManager.configure(filesRoot);

function tree(dir: string): string {
  const out: string[] = [];
  const walk = (current: string, prefix: string): void => {
    let names: string[] = [];
    try { names = readdirSync(current); } catch { return; }
    for (const name of names.sort()) {
      const child = join(current, name);
      const rel = prefix.length > 0 ? prefix + '/' + name : name;
      if (statSync(child).isDirectory()) walk(child, rel);
      else out.push(rel);
    }
  };
  walk(dir, '');
  return out.join(',');
}

async function main(): Promise<void> {
  // s1 导入 zip → 目录布局
  const entry: BubblePackageEntry = await BubblePackageManager.importZip(join(FIXTURES, 'ok.zip'));
  rows.push('s1-install=' + entry.dirName + '|files=' + tree(join(filesRoot, 'bubblePackages', entry.dirName))
    + '|source=' + (entry.source === BubblePackageSource.LOCAL ? 'LOCAL' : 'BUILTIN'));
  rows.push('s1b-no-staging=' + readdirSync(join(filesRoot, 'bubblePackages'))
    .filter((n) => n.startsWith('.')).length);

  // s2 状态转移：apply 后 activeDirName 跟着变
  await BubblePackageManager.apply(entry);
  rows.push('s2-active=' + BubbleSettings.activeDirName
    + '|current=' + BubblePackageManager.currentEntry().dirName);

  // s3 列表：内置 + 本地
  const entries = await BubblePackageManager.loadEntries();
  rows.push('s3-entries=' + entries.map((e) => e.dirName).join(',') + '|count=' + entries.length);

  // s4 手动新建：addOrUpdate 落目录与清单
  const config: BubblePackageConfig = BubblePackageManager.builtinConfig();
  config.name = '手动包';
  config.dirName = '';
  const created: BubblePackageEntry = BubblePackageManager.addOrUpdate(config);
  rows.push('s4-created=' + created.dirName + '|files=' + tree(join(filesRoot, 'bubblePackages', created.dirName))
    + '|count=' + (await BubblePackageManager.loadEntries()).length);

  // s5 失败回滚：清单引用不存在的资源 → 抛错且不留暂存目录
  const badZip = join(filesRoot, 'bad.zip');
  const badDir = join(filesRoot, 'bad-src');
  mkdirSync(badDir, { recursive: true });
  writeFileSync(join(badDir, 'bubble.json'), JSON.stringify({ name: '坏包', resources: [{ alias: 'x', path: 'assets/none.png', type: 'image' }] }));
  mkdirSync(join(badDir, 'assets'), { recursive: true });
  writeFileSync(join(badDir, 'assets', 'other.png'), Buffer.from([0x89, 0x50, 0x4e, 0x47]));
  const zipOk = await import('node:child_process');
  zipOk.spawnSync('zip', ['-X', '-q', '-r', badZip, 'bubble.json', 'assets'], { cwd: badDir });
  let failed = 'none';
  try {
    await BubblePackageManager.importZip(badZip);
  } catch (error) {
    failed = (error as Error).message;
  }
  const leftovers = readdirSync(join(filesRoot, 'bubblePackages')).filter((n) => n.startsWith('.'));
  rows.push('s5-failed=' + failed + '|leftovers=' + leftovers.length
    + '|temp=' + readdirSync(join(filesRoot, 'bubblePackages', 'temp')).length);

  // s6 导出：STORE-only zip 可被自己的 containsManifest 认出
  const zipPath = await BubblePackageManager.exportZip(entry);
  const bytes = new Uint8Array(readFileSync(zipPath));
  rows.push('s6-export=' + (statSync(zipPath).size > 0) + '|manifest=' + BubblePackageManager.isBubblePackageZip(bytes));

  // s7 删除：目录消失 + 活跃包回退内置
  await BubblePackageManager.deleteLocal(created);
  rows.push('s7-deleted=' + !readdirSync(join(filesRoot, 'bubblePackages')).includes(created.dirName)
    + '|active=' + BubbleSettings.activeDirName);

  // s8 整树替换
  const staging = join(filesRoot, 'staging-tree', 'pkg-a');
  mkdirSync(staging, { recursive: true });
  writeFileSync(join(staging, 'bubble.json'), JSON.stringify({ name: '备份包' }));
  const count = await BubblePackageManager.replacePackageTree(join(filesRoot, 'staging-tree'));
  rows.push('s8-replaced=' + count + '|tree=' + tree(join(filesRoot, 'bubblePackages')));

  rmSync(filesRoot, { recursive: true, force: true });
  process.stdout.write(rows.join('\n') + '\n');
}

main().catch((error) => {
  process.stderr.write('scenario failed: ' + (error instanceof Error ? error.message : String(error)) + '\n');
  process.exit(1);
});
