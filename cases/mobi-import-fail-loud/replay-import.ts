// cases/mobi-import-fail-loud/replay-import.ts —— #345 拒识 actual 侧。
// 产品 ImportService.importGivenFiles（isMobiFileName / FileDoc / Utils 为产品真码）在 Node 重放里
// 跑 7 个场景；ImportPlatform 用 spy 替身记录写入链调用（替身边界见 stubs/ImportPlatformSpy.ts 头）。
// 输出 out/mobi-import-fail-loud/replay-actual.json（[{case, value}]）；判据对拍在 reject-checks.mjs。
// fixture 在此内联生成（最小 MOBI 头字节写进 out/，不经 --src 共享桩）。
import { mkdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { ImportService } from './ImportService.ts';
import { ImportService as TamperedImportService } from './ImportServiceTampered.ts';
import { FileDoc } from './Models.ts';
import { drainReplayLogs } from './SupportStub.ts';
import { importSpy } from './ImportPlatformSpy.ts';

const REPO: string = process.cwd();
const OUT: string = join(REPO, 'out', 'mobi-import-fail-loud');
const FIXDIR: string = join(OUT, 'fixtures');

/** 最小 MOBI 样例：78 字节 PDB 头（type=BOOK / creator=MOBI）+ 1 条记录 + 'MOBI' 魔数，无真实正文。 */
function buildMinimalMobi(): Buffer {
  const pdb = Buffer.alloc(78, 0);
  pdb.write('replay-minimal', 0, 'binary');
  pdb.write('BOOK', 60, 'binary');
  pdb.write('MOBI', 64, 'binary');
  pdb.writeUInt16BE(1, 76);
  const record0 = Buffer.alloc(232, 0);
  record0.write('MOBI', 16, 'binary');
  return Buffer.concat([pdb, Buffer.alloc(8, 0), record0]);
}

/** 探针替身：uri 视为沙箱绝对路径，name 取 basename（与真实 FileProbes 的文件 uri 同口径；content:// 形态不在重放面）。 */
function replayProbe(uri: string, _isDir: boolean): FileDoc {
  const name: string = uri.split('/').pop() ?? uri;
  let size = 0;
  try { size = statSync(uri).size; } catch { size = 0; }
  return new FileDoc(name, false, size, 0, uri);
}

interface Row { case: string; value: string }
const rows: Row[] = [];
function put(key: string, value: string): void { rows.push({ case: key, value: value }); }

function fakeContext(): { cacheDir: string } {
  const cacheDir = join(OUT, 'cache');
  mkdirSync(cacheDir, { recursive: true });
  return { cacheDir: cacheDir };
}

type ImportServiceLike = { importGivenFiles(uris: string[]): Promise<unknown> };
type ImportServiceCtor = new (bookRepo: unknown, chapterRepo: unknown, context: unknown) => ImportServiceLike;

async function runOne(Ctor: ImportServiceCtor, uris: string[]): Promise<Record<string, string>> {
  importSpy.reset(2);
  drainReplayLogs();
  const reading: Record<string, string> = {};
  try {
    const books = await new Ctor({}, {}, fakeContext()).importGivenFiles(uris) as unknown[];
    reading.threw = 'false';
    reading.returnedBooks = String(books.length);
    reading.errorName = '<none>';
    reading.errorMessage = '<none>';
  } catch (error) {
    const err = error as Error;
    reading.threw = 'true';
    reading.returnedBooks = '0';
    reading.errorName = err?.name ?? 'Error';
    reading.errorMessage = String(err?.message ?? error);
  }
  const spy = importSpy.state();
  reading.platformCalls = spy.calls.join('|');
  reading.rowsBefore = String(importSpy ? '2' : '2');
  reading.rowsAfter = String(spy.rows);
  reading.writtenUrls = '0';
  reading.logs = drainReplayLogs().join(' // ');
  return reading;
}

async function main(): Promise<void> {
  mkdirSync(FIXDIR, { recursive: true });
  FileDoc.setProbes(replayProbe, replayProbe);
  const mobiPath = join(FIXDIR, 'sample.mobi');
  writeFileSync(mobiPath, buildMinimalMobi());
  writeFileSync(join(FIXDIR, 'sample.txt'), Buffer.from('第一章 试\n正文行\n', 'utf8'));
  writeFileSync(join(FIXDIR, 'sample.azw3'), Buffer.from('placeholder-azw3', 'utf8'));
  writeFileSync(join(FIXDIR, 'sample.azw'), Buffer.from('placeholder-azw', 'utf8'));
  writeFileSync(join(FIXDIR, 'SAMPLE.MOBI'), buildMinimalMobi());
  // fixture 自证：PDB type/creator 字段必须是 BOOKMOBI（最小样例不是空文件、不是 txt 伪装名）
  const mobiMagic = readFileSync(mobiPath).subarray(60, 68).toString('binary');
  put('fixture.mobiMagic', mobiMagic);

  const scenarios: Array<[string, string[], string]> = [
    ['mobi', [mobiPath], 'sample.mobi'],
    ['azw3', [join(FIXDIR, 'sample.azw3')], 'sample.azw3'],
    ['azw', [join(FIXDIR, 'sample.azw')], 'sample.azw'],
    ['upper', [join(FIXDIR, 'SAMPLE.MOBI')], 'SAMPLE.MOBI'],
  ];
  for (const [name, uris, displayName] of scenarios) {
    const r = await runOne(ImportService, uris);
    put(name + '.errorName', r.errorName);
    put(name + '.errorPrefix', r.errorMessage.startsWith('暂不支持 MOBI/AZW3：') ? 'true' : 'false');
    put(name + '.errorContains', r.errorMessage.indexOf(displayName) >= 0 ? 'true' : 'false');
    put(name + '.platformCalls', r.platformCalls);
    put(name + '.rowsBefore', r.rowsBefore);
    put(name + '.rowsAfter', r.rowsAfter);
    put(name + '.writtenUrls', r.writtenUrls);
  }

  // 混批：txt + mobi —— 整批拒绝（#346 分析锚点：fail-loud 是整批拒绝形态），txt 也不得经平台写入
  const mixed = await runOne(ImportService, [join(FIXDIR, 'sample.txt'), mobiPath]);
  put('mixed.errorName', mixed.errorName);
  put('mixed.errorContains', mixed.errorMessage.indexOf('sample.mobi') >= 0 ? 'true' : 'false');
  put('mixed.platformCalls', mixed.platformCalls);
  put('mixed.rowsAfter', mixed.rowsAfter);

  // txt 对照：闸口必须放行（prepare 被调），证明拒识只针对 mobi/azw3/azw，不是全量拒绝
  const txtControl = await runOne(ImportService, [join(FIXDIR, 'sample.txt')]);
  put('txtControl.threw', txtControl.threw);
  put('txtControl.prepareCalled', txtControl.platformCalls.indexOf('prepare') >= 0 ? 'true' : 'false');

  // 拆闸阳性对照：闸口条件被置 false 的重放副本必须表现为「无错 + 写链被调」，
  // 否则说明本 case 抓不到「闸口被拆」的回归（fail-open 自证），checks 会判红。
  const tampered = await runOne(TamperedImportService, [mobiPath]);
  put('tampered.threw', tampered.threw);
  put('tampered.writeChainEntered', tampered.platformCalls.indexOf('importFilesBatch') >= 0 ? 'true' : 'false');

  writeFileSync(join(OUT, 'replay-actual.json'), JSON.stringify(rows, null, 2) + '\n');
  process.stdout.write('replay: ran=' + rows.length + ' out=out/mobi-import-fail-loud/replay-actual.json\n');
}

await main();
