// cases/help-h6-font-loader/src/scenarios.ts —— 重放（help 批 H6：FontLoader）
// 驱动逻辑与 harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts，
// 边界（CoreFileKit→node:fs、utils/AppLog→__logState、SAF 平台端口）为 __stubs/场景内替身。
import * as nodefs from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');

const FL = await import(join(ETS, 'help/FontLoader.ts'));
const AL = await import(join(ETS, '__stubs/AppLog.ts'));
const MD = await import(join(ETS, 'service/localBook/import/Models.ts'));
const FileDoc = MD.FileDoc;

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];
let current: { scenario: string; pages: { text: string }[] } | null = null;
function rec(scenario: string, row: string): void {
  if (current === null || current.scenario !== scenario) {
    current = { scenario, pages: [] };
    scenarios.push(current);
  }
  current.pages.push({ text: row });
}
function mkdirp(path: string): void { nodefs.mkdirSync(path, { recursive: true }); }
function writeText(path: string, text: string): void { mkdirp(dirname(path)); nodefs.writeFileSync(path, text, 'utf8'); }

// 场景侧 SAF 平台替身（与 golden 侧 FontStubState/Context/DocumentFile stub 同形）
const state: any = {
  singleNames: new Map<string, string | null>(),
  singleThrows: new Set<string>(),
  streams: new Map<string, Uint8Array | null>(),
  documentIds: new Map<string, string>(),
  treeIds: new Map<string, string>(),
  treeChildrenByDocId: new Map<string, any[] | null>(),
  documentFileChildren: new Map<string, any[] | null>(),
  treeQueriedDocIds: [] as string[],
  docFileQueriedUris: [] as string[],
  openedStreams: [] as string[],
};
function resetStub(): void {
  AL.__logState.length = 0;
  state.treeQueriedDocIds.length = 0;
  state.docFileQueriedUris.length = 0;
  state.openedStreams.length = 0;
  state.singleNames.clear();
  state.singleThrows.clear();
  state.streams.clear();
  state.documentIds.clear();
  state.treeIds.clear();
  state.treeChildrenByDocId.clear();
  state.documentFileChildren.clear();
}
function lastSeg(uri: string): string {
  const clean = uri.endsWith('/') ? uri.slice(0, -1) : uri;
  const i = clean.lastIndexOf('/');
  const seg = i >= 0 ? clean.substring(i + 1) : clean;
  return seg;
}
const platform = {
  getDocumentId(uri: string): string { return state.documentIds.has(uri) ? state.documentIds.get(uri) : lastSeg(uri); },
  getTreeDocumentId(uri: string): string { return state.treeIds.has(uri) ? state.treeIds.get(uri) : lastSeg(uri); },
  treeChildren(_folderUri: string, documentId: string): any[] {
    state.treeQueriedDocIds.push(documentId);
    if (!state.treeChildrenByDocId.has(documentId)) throw new Error('no tree script: ' + documentId);
    return state.treeChildrenByDocId.get(documentId) as any[];
  },
  documentFileChildren(uri: string): any[] {
    state.docFileQueriedUris.push(uri);
    if (!state.documentFileChildren.has(uri)) throw new Error('no docfile script: ' + uri);
    return state.documentFileChildren.get(uri) as any[];
  },
  displayName(uri: string): string {
    if (state.singleThrows.has(uri)) throw new Error('single uri failed: ' + uri);
    if (state.singleNames.has(uri)) {
      const v = state.singleNames.get(uri);
      if (v !== null && v !== undefined) return v;
    }
    return lastSeg(uri);
  },
  readBytes(uri: string): Uint8Array | null {
    state.openedStreams.push(uri);
    if (!state.streams.has(uri)) return null;
    const b = state.streams.get(uri);
    return b === undefined ? null : b;
  },
};
function doc(name: string, isDir: boolean = false): any {
  return new FileDoc(name, isDir, 1, 2, 'content://doc/' + name);
}
function names(fonts: any[]): string {
  return fonts.map((f: any): string => f.name + ':' + f.isDir).sort().join(',');
}
function normLogs(root: string): string {
  return AL.__logState.map((m: string): string => m.split(root).join('<ROOT>')).join('||');
}
function dirNames(dir: string): string {
  if (!nodefs.existsSync(dir)) return '';
  return nodefs.readdirSync(dir).sort().join(',');
}
function baseName(path: string): string {
  const i = path.lastIndexOf('/');
  return i >= 0 ? path.substring(i + 1) : path;
}

async function main(): Promise<void> {
  const root = nodefs.mkdtempSync(join(tmpdir(), 'help-h6-fl-'));
  try {
    // s01 isFontFileName 正则矩阵
    {
      const probe = ['.ttf', '.otf', 'a.ttf', 'a.OTF', 'a.Ttf', 'a.woff', 'a.ttf.txt', 'ttf',
        'a.otf1', 'a.ttf/', 'a\n.ttf', '  .ttf', 'a.', 'x.oTf'];
      rec('s01_is_font_name', 'count=' + probe.length);
      probe.forEach((n: string): void => { rec('s01_is_font_name', 'is(' + n + ')=' + FL.isFontFileName(n)); });
    }

    // s02 listFontFilesInDir：目录/缺失/文件/空目录
    {
      const dir = join(root, 'fonts');
      mkdirp(dir);
      writeText(join(dir, 'b.ttf'), 'bb');
      writeText(join(dir, 'a.otf'), 'aa');
      writeText(join(dir, 'c.woff'), 'cc');
      writeText(join(dir, 'd.TTF'), 'dd');
      mkdirp(join(dir, 'dir.ttf'));
      writeText(join(dir, 'e.txt'), 'ee');
      const listed = FL.listFontFilesInDir(dir);
      rec('s02_list_dir', 'dir=' + (listed === null ? 'null' : listed.map((p: string): string => baseName(p)).sort().join(',')));
      rec('s02_list_dir', 'missing=' + (FL.listFontFilesInDir(join(root, 'missing')) === null ? 'null' : 'not-null'));
      rec('s02_list_dir', 'file=' + (FL.listFontFilesInDir(join(dir, 'c.woff')) === null ? 'null' : 'not-null'));
      const empty = join(root, 'empty');
      mkdirp(empty);
      const listedEmpty = FL.listFontFilesInDir(empty);
      rec('s02_list_dir', 'empty=' + (listedEmpty === null ? 'null' : 'size=' + listedEmpty.length));
    }

    // s03 scanFontFiles(folderUri=null)
    {
      resetStub();
      const ext = join(root, 'ext');
      mkdirp(join(ext, 'font'));
      writeText(join(ext, 'font/priv1.ttf'), 'p1');
      writeText(join(ext, 'font/priv2.otf'), 'p22');
      writeText(join(ext, 'font/note.txt'), 'n');
      mkdirp(join(ext, 'font/sub.ttf'));
      const fd = FL.fontDir(ext);
      rec('s03_scan_null_folder', 'fontDir=' + (fd === null ? 'null' : baseName(fd)));
      rec('s03_scan_null_folder', 'fontDir.null=' + FL.fontDir(null));
      const result = FL.scanFontFiles(ext, null);
      rec('s03_scan_null_folder', 'folder=' + result.folder.name);
      rec('s03_scan_null_folder', 'fonts=' + names(result.fontFiles));
      rec('s03_scan_null_folder', 'logs=' + normLogs(root));
    }

    // s04 scanFontFiles(file:// 目录)：配置文件夹优先 + 同名合并
    {
      resetStub();
      const ext = join(root, 'ext2');
      mkdirp(join(ext, 'font'));
      writeText(join(ext, 'font/priv1.ttf'), '12');
      writeText(join(ext, 'font/priv2.otf'), 'p2');
      writeText(join(ext, 'font/note.txt'), 'n');
      const folder = join(root, 'folder');
      mkdirp(folder);
      writeText(join(folder, 'priv1.ttf'), '12345');
      writeText(join(folder, 'extra.otf'), 'ex');
      writeText(join(folder, 'readme.txt'), 'r');
      writeText(join(folder, 'X.TTF'), 'x');
      mkdirp(join(folder, 'sub.ttf'));
      const result = FL.scanFontFiles(ext, 'file://' + folder);
      rec('s04_scan_file_folder', 'folder=' + result.folder.name);
      rec('s04_scan_file_folder', 'fonts=' + names(result.fontFiles));
      const priv1 = result.fontFiles.filter((f: any): boolean => f.name === 'priv1.ttf')[0];
      rec('s04_scan_file_folder', 'priv1Size=' + priv1.size);
      rec('s04_scan_file_folder', 'logs=' + normLogs(root));
    }

    // s05 不可读目录：不存在路径 / 指向文件
    {
      resetStub();
      const ext = join(root, 'ext3');
      mkdirp(join(ext, 'font'));
      writeText(join(ext, 'font/priv.ttf'), 'p');
      const missing = FL.scanFontFiles(ext, 'file:///no/such/dir');
      rec('s05_unreadable', 'missing.folder=' + missing.folder.name);
      rec('s05_unreadable', 'missing.fonts=' + names(missing.fontFiles));
      rec('s05_unreadable', 'missing.logs=' + normLogs(root));
      resetStub();
      const fileDir = join(root, 'not-a-dir.txt');
      writeText(fileDir, 'x');
      const notDir = FL.scanFontFiles(ext, 'file://' + fileDir);
      rec('s05_unreadable', 'notDir.folder=' + notDir.folder.name);
      rec('s05_unreadable', 'notDir.fonts=' + names(notDir.fontFiles));
      rec('s05_unreadable', 'notDir.logs=' + normLogs(root));
    }

    // s06 空目录（file://）
    {
      resetStub();
      const ext = join(root, 'ext4');
      mkdirp(join(ext, 'font'));
      writeText(join(ext, 'font/priv.otf'), 'p');
      const emptyDir = join(root, 'empty2');
      mkdirp(emptyDir);
      const result = FL.scanFontFiles(ext, 'file://' + emptyDir);
      rec('s06_empty_folder', 'folder=' + result.folder.name);
      rec('s06_empty_folder', 'fonts=' + names(result.fontFiles));
      rec('s06_empty_folder', 'logs=' + normLogs(root));
    }

    // s07 content:// tree 三取法
    {
      const ext = join(root, 'ext5');
      mkdirp(join(ext, 'font'));
      writeText(join(ext, 'font/priv.ttf'), 'p');
      const uri = 'content://provider/tree/root';
      // A: documentId 命中
      resetStub();
      state.documentIds.set(uri, 'doc-1');
      state.treeIds.set(uri, 'tree-1');
      state.treeChildrenByDocId.set('doc-1', [doc('张.ttf'), doc('dir.ttf', true), doc('x.txt'), doc('b.OTF')]);
      state.treeChildrenByDocId.set('tree-1', [doc('tree.ttf')]);
      const ra = FL.scanFontFiles(ext, uri, platform);
      rec('s07_content_tree', 'A.folder=' + ra.folder.name);
      rec('s07_content_tree', 'A.fonts=' + names(ra.fontFiles));
      rec('s07_content_tree', 'A.docIds=' + state.treeQueriedDocIds.join(','));
      rec('s07_content_tree', 'A.docFileUris=' + state.docFileQueriedUris.join(','));
      rec('s07_content_tree', 'A.logs=' + normLogs(root));
      // B: documentId 抛错 → treeDocumentId 命中
      resetStub();
      state.documentIds.set(uri, 'doc-1');
      state.treeIds.set(uri, 'tree-1');
      state.treeChildrenByDocId.set('tree-1', [doc('doc.ttf')]);
      const rb = FL.scanFontFiles(ext, uri, platform);
      rec('s07_content_tree', 'B.folder=' + rb.folder.name);
      rec('s07_content_tree', 'B.fonts=' + names(rb.fontFiles));
      rec('s07_content_tree', 'B.docIds=' + state.treeQueriedDocIds.join(','));
      rec('s07_content_tree', 'B.logs=' + normLogs(root));
      // C: 前两取法抛错 → DocumentFile 空表 → Empty
      resetStub();
      state.documentIds.set(uri, 'doc-1');
      state.treeIds.set(uri, 'tree-1');
      state.documentFileChildren.set(uri, []);
      const rc = FL.scanFontFiles(ext, uri, platform);
      rec('s07_content_tree', 'C.folder=' + rc.folder.name);
      rec('s07_content_tree', 'C.fonts=' + names(rc.fontFiles));
      rec('s07_content_tree', 'C.docFileUris=' + state.docFileQueriedUris.join(','));
      rec('s07_content_tree', 'C.logs=' + normLogs(root));
      // D: 三取法全抛错 → Unreadable
      resetStub();
      state.documentIds.set(uri, 'doc-1');
      state.treeIds.set(uri, 'tree-1');
      const rd = FL.scanFontFiles(ext, uri, platform);
      rec('s07_content_tree', 'D.folder=' + rd.folder.name);
      rec('s07_content_tree', 'D.fonts=' + names(rd.fontFiles));
      rec('s07_content_tree', 'D.docFileUris=' + state.docFileQueriedUris.join(','));
      rec('s07_content_tree', 'D.logs=' + normLogs(root));
      // E: documentId 空表 → 继续 treeDocumentId
      resetStub();
      state.documentIds.set(uri, 'doc-1');
      state.treeIds.set(uri, 'tree-1');
      state.treeChildrenByDocId.set('doc-1', []);
      state.treeChildrenByDocId.set('tree-1', [doc('e.otf')]);
      const re = FL.scanFontFiles(ext, uri, platform);
      rec('s07_content_tree', 'E.folder=' + re.folder.name);
      rec('s07_content_tree', 'E.fonts=' + names(re.fontFiles));
      rec('s07_content_tree', 'E.docIds=' + state.treeQueriedDocIds.join(','));
      rec('s07_content_tree', 'E.logs=' + normLogs(root));
    }

    // s08 importFontFiles
    {
      resetStub();
      const ext = join(root, 'ext6');
      mkdirp(ext);
      const u1 = 'content://p/a.ttf';
      const u2 = 'content://p/b.otf';
      const u3 = 'content://p/c.txt';
      const u4 = 'content://p/d.ttf';
      const u5 = 'content://p/sub/e.ttf';
      const u6 = 'content://p/f.TTF';
      const u7 = 'content://p/z.ttf';
      state.singleNames.set(u1, 'a.ttf');
      state.streams.set(u1, new TextEncoder().encode('AAAA'));
      state.singleNames.set(u2, 'b.otf');
      state.streams.set(u2, null);
      state.singleNames.set(u3, 'c.txt');
      state.streams.set(u3, new TextEncoder().encode('C'));
      state.singleThrows.add(u4);
      state.singleNames.set(u5, 'nested/e.ttf');
      state.streams.set(u5, new TextEncoder().encode('EEEE'));
      state.singleNames.set(u6, 'f.TTF');
      state.streams.set(u6, new TextEncoder().encode('FFFF'));
      state.streams.set(u7, new TextEncoder().encode('ZZZZ'));
      const imported: number = FL.importFontFiles(ext, [u1, u2, u3, u4, u5, u6, u7], platform);
      const fontDir = join(ext, 'font');
      rec('s08_import_fonts', 'imported=' + imported);
      rec('s08_import_fonts', 'dirExists=' + (nodefs.existsSync(fontDir) && nodefs.statSync(fontDir).isDirectory()));
      rec('s08_import_fonts', 'files=' + dirNames(fontDir));
      for (const n of ['a.ttf', 'e.ttf', 'f.TTF', 'z.ttf']) rec('s08_import_fonts', 'content.' + n + '=' + nodefs.readFileSync(join(fontDir, n), 'utf8'));
      rec('s08_import_fonts', 'logs=' + normLogs(root));
      rec('s08_import_fonts', 'opened=' + state.openedStreams.join(','));
      // mkdir 失败（filesDir 指向一个文件）
      resetStub();
      const notDir = join(root, 'notadir');
      writeText(notDir, 'x');
      const failed: number = FL.importFontFiles(notDir, [u1], platform);
      rec('s08_import_fonts', 'mkdirFail=' + failed);
      rec('s08_import_fonts', 'mkdirFail.logs=' + normLogs(root));
      // filesDir=null → 0（无日志）
      resetStub();
      const noDir: number = FL.importFontFiles(null, [u1], platform);
      rec('s08_import_fonts', 'noDir=' + noDir);
      rec('s08_import_fonts', 'noDir.logs=' + normLogs(root));
    }
  } finally {
    nodefs.rmSync(root, { recursive: true, force: true });
  }

  const target = join(REPO, 'out/case/help-h6-font-loader/actual.json');
  mkdirp(dirname(target));
  nodefs.writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: scenarios.length, pages: scenarios.reduce((n: number, s: { pages: unknown[] }): number => n + s.pages.length, 0), target }) + '\n');
}
main().catch((error) => { console.error(error); process.exit(1); });
