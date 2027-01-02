// cases/help-h5-book-image/src/scenarios.ts —— 重放（help 批 H5：BookImageFileStore）
// 驱动逻辑与 harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts。
import * as nodefs from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');

const MOD = await import(join(ETS, 'help/book/BookImageFileStore.ts'));
const BookImageFileStore = MOD.BookImageFileStore;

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
function writeText(path: string, text: string): void {
  mkdirp(dirname(path));
  nodefs.writeFileSync(path, text, 'utf8');
}
function readText(path: string): string { return nodefs.readFileSync(path, 'utf8'); }
function exists(path: string): boolean { return nodefs.existsSync(path); }
function tmpFiles(dir: string): number {
  if (!exists(dir)) return 0;
  return nodefs.readdirSync(dir).filter((n: string): boolean => n.endsWith('.tmp')).length;
}
function sleep(ms: number): Promise<void> {
  return new Promise<void>((ok: () => void): void => { setTimeout(ok, ms); });
}

async function main(): Promise<void> {
  const root = nodefs.mkdtempSync(join(tmpdir(), 'help-h5-bi-'));
  try {
    const okStore = new BookImageFileStore((file: string): boolean => nodefs.statSync(file).size > 0);

    // s1 pin 租约：活动期间文件/目录不可清理，close 幂等，最后一位退出后回收
    {
      const f = join(root, 'pin/a.png');
      writeText(f, 'x');
      const store = okStore;
      const pin = store.pin(f);
      rec('s1_pin_release', 'idleWhilePinned=' + store.deleteIfIdle(f, (): boolean => true));
      rec('s1_pin_release', 'dirIdleWhilePinned=' + store.deleteIfIdle(dirname(f), (): boolean => true));
      pin.close();
      rec('s1_pin_release', 'idleAfterClose=' + store.deleteIfIdle(f, (): boolean => true));
      pin.close();
      rec('s1_pin_release', 'idleAfterDoubleClose=' + store.deleteIfIdle(f, (): boolean => true));
      const pin2 = store.pin(f);
      pin2.close();
      rec('s1_pin_release', 'afterReuse=' + store.deleteIfIdle(f, (): boolean => true));
    }

    // s2 在线标记 setOnline/touch/isOnline
    {
      const f = join(root, 'online/img.png');
      writeText(f, 'data');
      const store = okStore;
      const marker = join(dirname(f), '.online', 'img.png');
      rec('s2_online', 'initial=' + store.isOnline(f));
      store.setOnline(f, true);
      rec('s2_online', 'afterSet=' + store.isOnline(f));
      rec('s2_online', 'markerExists=' + exists(marker));
      store.touch(f);
      rec('s2_online', 'afterTouch=' + store.isOnline(f));
      store.setOnline(f, false);
      rec('s2_online', 'afterClear=' + store.isOnline(f));
      rec('s2_online', 'markerAfterClear=' + exists(marker));
      store.setOnline(f, false);
      rec('s2_online', 'clearAgain=' + store.isOnline(f));
    }

    // s3 显式下载索引 retainDownload/hasDownloadChapter/isExplicitDownload
    {
      const f = join(root, 'explicit/d.png');
      writeText(f, 'img');
      const store = okStore;
      const index = join(dirname(f), '.downloads', 'd.png');
      rec('s3_explicit', 'beforeExplicit=' + store.isExplicitDownload(f));
      store.retainDownload(f, 'ch1');
      rec('s3_explicit', 'explicit=' + store.isExplicitDownload(f));
      rec('s3_explicit', 'hasCh1=' + store.hasDownloadChapter(f, 'ch1'));
      rec('s3_explicit', 'hasCh2=' + store.hasDownloadChapter(f, 'ch2'));
      rec('s3_explicit', 'online=' + store.isOnline(f));
      rec('s3_explicit', 'indexExists=' + exists(index));
      store.setOnline(f, true);
      rec('s3_explicit', 'setOnlineIgnored=' + store.isOnline(f));
      store.retainDownload(f, 'ch2');
      rec('s3_explicit', 'hasCh1After=' + store.hasDownloadChapter(f, 'ch1'));
      rec('s3_explicit', 'hasCh2After=' + store.hasDownloadChapter(f, 'ch2'));
    }

    // s4 在线文件升级为显式下载（setOnline(false) 清在线标记）
    {
      const f = join(root, 'upgrade/u.png');
      writeText(f, 'img');
      const store = okStore;
      store.setOnline(f, true);
      rec('s4_upgrade', 'onlineBefore=' + store.isOnline(f));
      store.retainDownload(f, 'c1');
      rec('s4_upgrade', 'onlineAfter=' + store.isOnline(f));
      rec('s4_upgrade', 'explicitAfter=' + store.isExplicitDownload(f));
      rec('s4_upgrade', 'hasAfter=' + store.hasDownloadChapter(f, 'c1'));
    }

    // s5 损坏 / 非 Properties 索引：读取为 false；retainDownload 可恢复
    {
      const f = join(root, 'corrupt/c.png');
      writeText(f, 'img');
      const idx = join(dirname(f), '.downloads', 'c.png');
      writeText(idx, 'version=1\nchapter.bad=\\uZZZZ\n');
      const store = okStore;
      rec('s5_corrupt', 'badEscapeHas=' + store.hasDownloadChapter(f, 'bad'));
      rec('s5_corrupt', 'explicit=' + store.isExplicitDownload(f));
      store.retainDownload(f, 'c1');
      rec('s5_corrupt', 'recoveredHas=' + store.hasDownloadChapter(f, 'c1'));
      rec('s5_corrupt', 'recoveredExplicit=' + store.isExplicitDownload(f));
      writeText(idx, 'garbage\nversion=1\nchapter.c1=explicit\n');
      rec('s5_corrupt', 'garbageHas=' + store.hasDownloadChapter(f, 'c1'));
      writeText(idx, 'version=2\nchapter.c1=explicit\n');
      rec('s5_corrupt', 'version2Has=' + store.hasDownloadChapter(f, 'c1'));
    }

    // s6 在线缓存预算淘汰 trimOnlineCache（readAccessTime 注入固定时间）
    {
      const trimRoot = join(root, 'trim');
      mkdirp(trimRoot);
      const a = join(trimRoot, 'a.png'); writeText(a, 'aaaaa'); // 5
      const b = join(trimRoot, 'b.png'); writeText(b, 'bbbbbbbbbb'); // 10
      const c = join(trimRoot, 'c.png'); writeText(c, 'ccccccccccccccc'); // 15
      const d = join(trimRoot, 'd.png'); writeText(d, 'dd'); // 2 explicit
      const times = new Map<string, number>([['a.png', 3], ['b.png', 1], ['c.png', 2], ['d.png', 0]]);
      const store = new BookImageFileStore(
        (_file: string): boolean => true,
        (file: string): number => { const t = times.get(file.substring(file.lastIndexOf('/') + 1)); return t === undefined ? 0 : t; }
      );
      for (const f of [a, b, c, d]) store.setOnline(f, true);
      store.retainDownload(d, 'ch');
      rec('s6_trim', 'explicitOnline=' + store.isOnline(d));
      store.trimOnlineCache(trimRoot, 10);
      rec('s6_trim', 'aExists=' + exists(a) + '|aMarker=' + store.isOnline(a));
      rec('s6_trim', 'bExists=' + exists(b) + '|bMarker=' + store.isOnline(b));
      rec('s6_trim', 'cExists=' + exists(c) + '|cMarker=' + store.isOnline(c));
      rec('s6_trim', 'dExists=' + exists(d) + '|dIndex=' + store.isExplicitDownload(d));
      store.trimOnlineCache(trimRoot, 100);
      rec('s6_trim', 'withinBudgetKeeps=' + exists(a));
      const e = join(trimRoot, 'e.png');
      store.setOnline(e, true);
      store.trimOnlineCache(trimRoot, 100);
      rec('s6_trim', 'missingFileMarkerRemoved=' + !store.isOnline(e));
      const f = join(trimRoot, 'f.png'); writeText(f, 'FFFFFFFFFFFFFFFFFFFF'); // 20
      store.setOnline(f, true);
      const pin = store.pin(f);
      store.trimOnlineCache(trimRoot, 0);
      rec('s6_trim', 'pinnedKeeps=' + exists(f) + '|pinnedMarker=' + store.isOnline(f));
      pin.close();
      store.trimOnlineCache(trimRoot, 0);
      rec('s6_trim', 'afterReleaseTrims=' + exists(f));
      let negativeThrew = false;
      try { store.trimOnlineCache(trimRoot, -1); } catch (e2) { negativeThrew = true; }
      rec('s6_trim', 'negativeThrows=' + negativeThrew);
    }

    // s7 write：合法数据落盘（16KB 分块 + ensureActive 次数 + 无临时残留）
    {
      let calls = 0;
      const store = new BookImageFileStore((f: string): boolean => {
        return nodefs.statSync(f).size > 0 && !readText(f).startsWith('BAD');
      });
      const target = join(root, 'w/ok.png');
      const data = new Uint8Array(40000);
      data.fill('A'.charCodeAt(0));
      store.write(target, data, (): void => { calls++; });
      rec('s7_write_valid', 'exists=' + exists(target));
      rec('s7_write_valid', 'size=' + nodefs.statSync(target).size);
      rec('s7_write_valid', 'contentFirst=' + readText(target).slice(0, 1));
      rec('s7_write_valid', 'ensureCalls=' + calls);
      rec('s7_write_valid', 'leftoverTmp=' + tmpFiles(dirname(target)));
    }

    // s8 write：校验失败保留旧文件、抛「图片数据无效」、无临时残留
    {
      const store = new BookImageFileStore((f: string): boolean => {
        return nodefs.statSync(f).size > 0 && !readText(f).startsWith('BAD');
      });
      const target = join(root, 'w/inv.png');
      writeText(target, 'OLD');
      let msg = '';
      try {
        store.write(target, new Uint8Array(Buffer.from('BADdata', 'utf8')));
      } catch (e) {
        msg = (e as Error).message;
      }
      rec('s8_write_invalid', 'kept=' + exists(target) + '|content=' + readText(target));
      rec('s8_write_invalid', 'message=' + msg);
      rec('s8_write_invalid', 'leftoverTmp=' + tmpFiles(dirname(target)));
    }

    // s9 write：ensureActive 抛错中止并保留旧文件
    {
      const store = new BookImageFileStore((): boolean => true);
      const target = join(root, 'w/cancel.png');
      writeText(target, 'OLD');
      let n = 0;
      let msg = '';
      try {
        store.write(target, new Uint8Array(Buffer.from('newdata', 'utf8')), (): void => {
          n++;
          if (n === 2) throw new Error('cancel');
        });
      } catch (e) {
        msg = (e as Error).message;
      }
      rec('s9_write_cancel', 'calls=' + n + '|message=' + msg);
      rec('s9_write_cancel', 'kept=' + exists(target) + '|content=' + readText(target));
      rec('s9_write_cancel', 'leftoverTmp=' + tmpFiles(dirname(target)));
    }

    // s10 isValid：缺失 / 空 / 非空 / validate 抛错
    {
      const missing = join(root, 'valid/missing.png');
      const empty = join(root, 'valid/empty.png');
      writeText(empty, '');
      const good = join(root, 'valid/good.png');
      writeText(good, 'x');
      const throwing = join(root, 'valid/throwing.png');
      writeText(throwing, 'x');
      const ok = new BookImageFileStore((): boolean => true);
      const boom = new BookImageFileStore((): boolean => { throw new Error('unreadable'); });
      rec('s10_is_valid', 'missing=' + ok.isValid(missing));
      rec('s10_is_valid', 'empty=' + ok.isValid(empty));
      rec('s10_is_valid', 'good=' + ok.isValid(good));
      rec('s10_is_valid', 'validateThrows=' + boom.isValid(throwing));
    }

    // s11 deleteIfIdle / moveIfIdle（默认 File::delete 与注入 delete/move）
    {
      const dir = join(root, 'idle');
      mkdirp(dir);
      const store = new BookImageFileStore((): boolean => true);
      const s = join(dir, 'src.png');
      writeText(s, 's');
      rec('s11_delete_move', 'deleteIdle=' + store.deleteIfIdle(s));
      rec('s11_delete_move', 'deleted=' + !exists(s));
      rec('s11_delete_move', 'deleteAgain=' + store.deleteIfIdle(s));
      writeText(s, 's');
      const t = join(dir, 'dst.png');
      const move = (from: string, to: string): boolean => {
        try { nodefs.renameSync(from, to); return true; } catch (e) { return false; }
      };
      rec('s11_delete_move', 'moveIdle=' + store.moveIfIdle(s, t, move));
      rec('s11_delete_move', 'moved=' + (!exists(s) && exists(t)));
      const s2 = join(dir, 'src2.png'); writeText(s2, 's');
      const t2 = join(dir, 'dst2.png');
      const pin = store.pin(s2);
      rec('s11_delete_move', 'movePinnedSource=' + store.moveIfIdle(s2, t2, move));
      rec('s11_delete_move', 'pinnedSourceKept=' + (exists(s2) && !exists(t2)));
      pin.close();
      const s3 = join(dir, 'src3.png'); writeText(s3, 's');
      const t3 = join(dir, 'dst3.png'); writeText(t3, 't');
      const pin3 = store.pin(t3);
      rec('s11_delete_move', 'movePinnedTarget=' + store.moveIfIdle(s3, t3, move));
      rec('s11_delete_move', 'pinnedTargetKept=' + (exists(s3) && exists(t3)));
      pin3.close();
    }

    // s12 withFileLock：锁期登记 / 串行次序 / 异常释放
    {
      const dir = join(root, 'lock');
      mkdirp(dir);
      const file = join(dir, 'lock.png');
      writeText(file, 'x');
      const store = new BookImageFileStore((): boolean => true);
      let innerIdle = true;
      const ret = await store.withFileLock(file, async (): Promise<string> => {
        innerIdle = store.deleteIfIdle(file, (): boolean => true);
        return 'ret';
      });
      rec('s12_file_lock', 'innerIdle=' + innerIdle + '|ret=' + ret);
      rec('s12_file_lock', 'afterIdle=' + store.deleteIfIdle(file, (): boolean => true));
      const log: string[] = [];
      const p1 = store.withFileLock(file, async (): Promise<void> => {
        log.push('start1'); await sleep(60); log.push('end1');
      });
      const p2 = store.withFileLock(file, async (): Promise<void> => {
        log.push('start2'); await sleep(10); log.push('end2');
      });
      await Promise.all([p1, p2]);
      rec('s12_file_lock', 'order=' + log.join(','));
      let msg = '';
      try {
        await store.withFileLock(file, async (): Promise<void> => { throw new Error('boom'); });
      } catch (e) {
        msg = (e as Error).message;
      }
      rec('s12_file_lock', 'exception=' + msg);
      rec('s12_file_lock', 'afterExceptionIdle=' + store.deleteIfIdle(file, (): boolean => true));
    }
  } finally {
    nodefs.rmSync(root, { recursive: true, force: true });
  }

  const target = join(REPO, 'out', 'case', 'help-h5-book-image', 'actual.json');
  mkdirp(dirname(target));
  nodefs.writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: scenarios.length, pages: scenarios.reduce((n: number, s: { pages: unknown[] }): number => n + s.pages.length, 0), target }) + '\n');
}
main().catch((error) => { console.error(error); process.exit(1); });
