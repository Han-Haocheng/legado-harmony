// cases/multitts-import/replay-import.ts
// actual 侧：产品的导入编排（help/tts/MultiTtsVoicePackImporter.ets + MultiTtsHttpSourceMapper.ets）
// 在 Node 重放里跑本 case 的 fixture 包。两个端口都换成替身：
//   - 读端口 MultiTtsSourceReader → Node 文件实现（读 fixtures/<pack>/<name>.fixture）
//   - 落库端口 HttpTtsRepository → 内存实现（行数 / 字段 / 音色目录可断言）
// 覆盖：导入 N 个源（主键互不相同）、未支持引擎显式报出、被包内引用的未实现引擎显式失败、
//       重复导入不产生第二份源、缺件显式失败、模板改名与未映射表达式报出。
// 不覆盖：@ohos.zlib 解包与真实 Room 落库（平台侧）—— 见 README「证据边界」。
// 替身注意：model/audio/ReadAloudTypes.ets 含 enum，strip-only 模式加载不了；本 case 只用它的两个数据类，
// 故按同名最小替身 ReadAloudTypesStub.ts 接线（可证/失效范围见 README 与 stub 文件头）。
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { MultiTtsHttpSourceMapper } from './MultiTtsHttpSourceMapper.ts';
import type { MultiTtsSourceReader } from './MultiTtsVoicePackImporter.ts';
import { MultiTtsImportInspection, MultiTtsVoicePackImporter } from './MultiTtsVoicePackImporter.ts';
import { MultiTtsImportReport, MultiTtsPackError, MultiTtsVoicePack } from './MultiTtsModels.ts';
import { HttpTTS } from './HttpTTS.ts';
import { HttpTtsSpeakerDraft } from './ReadAloudTypesStub.ts';
import type { HttpTtsRepository } from './HttpTtsRepository.ts';
import { HttpTtsBackupSnapshot, HttpTtsSourceCatalogEntry } from './HttpTtsRepository.ts';
import { ReadAloudVoiceEntity } from './ReadAloudVoiceEntity.ts';

const FILE_NAMES: string[] = ['engines.yaml', 'config.yaml', 'voice_pool.yaml', 'roles.yaml'];
const REPO: string = process.cwd();
const FIX: string = join(REPO, 'cases', 'multitts-import', 'fixtures');
const OUT: string = join(REPO, 'out', 'multitts-import', 'import-actual.json');

interface Item { case: string; value: string }
const items: Item[] = [];
function put(key: string, value: string): void { items.push({ case: key, value: value }); }
function str(value: unknown): string {
  if (value === null || value === undefined) return '<null>';
  if (typeof value === 'boolean') return value ? 'true' : 'false';
  const s = String(value);
  return s.length === 0 ? '<empty>' : s;
}
function joinList(values: string[]): string { return values.length === 0 ? '<empty>' : values.join('|'); }

/** 假读端口：fixture 目录里的 <name>.fixture 当作包内 <name>；缺件不列出，交给解析报 E_MISSING_FILE。 */
class FixtureReader implements MultiTtsSourceReader {
  async listEntries(root: string): Promise<string[]> {
    const out: string[] = [];
    for (const name of FILE_NAMES) {
      try {
        readFileSync(join(root, name + '.fixture'), 'utf8');
        out.push(name);
      } catch (error) {
      }
    }
    return out;
  }
  async readEntry(root: string, name: string): Promise<string> {
    return readFileSync(join(root, name + '.fixture'), 'utf8');
  }
  async release(root: string): Promise<void> {
  }
}

/** 假落库端口：内存行表；getAll 与 HttpTTSDaoImpl.all 同口径（ORDER BY name ASC）。 */
class MemoryRepository implements HttpTtsRepository {
  rows: HttpTTS[] = [];
  voices: HttpTtsSpeakerDraft[] = [];

  async findById(id: number): Promise<HttpTTS | null> {
    for (const row of this.rows) {
      if (row.id === id) return row;
    }
    return null;
  }
  async getAll(): Promise<HttpTTS[]> {
    return this.rows.slice().sort((a: HttpTTS, b: HttpTTS): number => a.name.localeCompare(b.name));
  }
  getAllSync(): HttpTTS[] { return this.rows; }
  getNameSync(id: number): string | null {
    for (const row of this.rows) {
      if (row.id === id) return row.name;
    }
    return null;
  }
  async getEmotionCatalog(engineId: string): Promise<string | null> { return null; }
  async insert(sources: HttpTTS[]): Promise<void> { for (const source of sources) this.rows.push(source); }
  async deleteById(id: number): Promise<void> {
    this.rows = this.rows.filter((row: HttpTTS): boolean => row.id !== id);
  }
  async pruneOrphanedVoices(): Promise<void> { }
  async importWithCatalogs(entries: HttpTtsSourceCatalogEntry[]): Promise<void> {
    for (const entry of entries) {
      this.rows.push(entry.source);
      for (const speaker of entry.draft.speakers) this.voices.push(speaker);
    }
  }
  async exportJson(): Promise<string> { return ''; }
  async backupSnapshot(): Promise<HttpTtsBackupSnapshot> { return new HttpTtsBackupSnapshot([], []); }
  async restore(entries: HttpTtsSourceCatalogEntry[], voices: ReadAloudVoiceEntity[] | null): Promise<void> { }
  async delete(sources: HttpTTS[]): Promise<void> {
    this.rows = this.rows.filter((row: HttpTTS): boolean => sources.indexOf(row) < 0);
  }
}

async function errorTextOf(action: () => Promise<void>): Promise<string> {
  try {
    await action();
    return '<none>';
  } catch (error) {
    if (error instanceof MultiTtsPackError) return error.code + ': ' + error.message;
    return 'NOT_PACK_ERROR: ' + String(error);
  }
}

async function main(): Promise<void> {
  const reader = new FixtureReader();
  const repo = new MemoryRepository();
  const importer = new MultiTtsVoicePackImporter(reader, repo);
  const two = join(FIX, 'two-http');
  const overlap = join(FIX, 'overlap');
  const fatal = join(FIX, 'fatal-ref');
  const missing = join(FIX, 'missing-roles');

  // 1) 预检 two-http（只读，不落库）
  const pack: MultiTtsVoicePack = await importer.readPack(two);
  put('two-http.readPack.engines', str(pack.engines.length));
  const insp: MultiTtsImportInspection = await importer.inspectFrom(two);
  put('two-http.inspect.sources', str(insp.sources.length));
  put('two-http.inspect.unsupported', str(insp.unsupported.length));
  put('two-http.inspect.unsupported[0].code', str(insp.unsupported.length > 0 ? insp.unsupported[0].engineCode : '<no-item>'));
  put('two-http.inspect.unsupported[0].reason', str(insp.unsupported.length > 0 ? insp.unsupported[0].reason : '<no-item>'));
  put('two-http.inspect.fatalCodes', joinList(insp.fatalCodes));
  put('two-http.inspect.speakerCount', str(insp.speakerCount));
  put('two-http.inspect.skippedExisting', str(insp.skippedExisting));
  put('two-http.inspect.unmappedVars', joinList(insp.unmappedVars));
  put('two-http.mapper.xorhttp.url', MultiTtsHttpSourceMapper.translateTemplate(pack.engines[0].url as string));

  // 2) 导入 two-http（源 + 音色目录同一事务）
  const report: MultiTtsImportReport = await importer.importFrom(two);
  put('two-http.import.inserted', str(report.inserted));
  put('two-http.import.skippedExisting', str(report.skippedExisting));
  put('two-http.import.speakerCount', str(report.speakerCount));
  put('two-http.import.unsupported', str(report.unsupported.length));
  put('two-http.import.unmappedVars', joinList(report.unmappedVars));
  const rows: HttpTTS[] = await repo.getAll();
  put('two-http.rows.count', str(rows.length));
  const ids: number[] = rows.map((row: HttpTTS): number => row.id);
  put('two-http.rows.idDistinct', str(new Set<number>(ids).size === ids.length));
  put('two-http.rows.idSequential', str(ids.length > 0 && Math.max(...ids) - Math.min(...ids) === ids.length - 1));
  const byUrl: HttpTTS[] = rows.slice().sort((a: HttpTTS, b: HttpTTS): number => a.url.localeCompare(b.url));
  put('two-http.rows[0].name', str(byUrl[0].name));
  put('two-http.rows[0].url', str(byUrl[0].url));
  put('two-http.rows[0].toneRewritten', str(byUrl[0].url.indexOf('{{currentToneID}}') >= 0 && byUrl[0].url.indexOf('{{voiceCode}}') < 0));
  put('two-http.voices.count', str(repo.voices.length));
  put('two-http.voices.toneIDs', joinList(repo.voices.map((voice: HttpTtsSpeakerDraft): string => voice.toneID).sort()));

  // 3) 重复导入同一个包：不产生第二份源
  const again: MultiTtsImportReport = await importer.importFrom(two);
  put('two-http.reimport.inserted', str(again.inserted));
  put('two-http.reimport.skippedExisting', str(again.skippedExisting));
  const rows2: HttpTTS[] = await repo.getAll();
  put('two-http.reimport.rows.count', str(rows2.length));
  put('two-http.reimport.voices.count', str(repo.voices.length));

  // 4) 部分重叠的第二个包：同名同 url 跳过、新引擎落库
  const third: MultiTtsImportReport = await importer.importFrom(overlap);
  put('overlap.import.inserted', str(third.inserted));
  put('overlap.import.skippedExisting', str(third.skippedExisting));
  const rows3: HttpTTS[] = await repo.getAll();
  put('overlap.rows.count', str(rows3.length));
  put('overlap.voices.count', str(repo.voices.length));

  // 5) 包内引用了本端无实现的引擎：预检列得出、导入显式失败
  const fatalInsp: MultiTtsImportInspection = await importer.inspectFrom(fatal);
  put('fatal-ref.inspect.sources', str(fatalInsp.sources.length));
  put('fatal-ref.inspect.fatalCodes', joinList(fatalInsp.fatalCodes));
  put('fatal-ref.import.error', await errorTextOf(async (): Promise<void> => { await importer.importFrom(fatal); }));

  // 6) 缺 roles.yaml：读包即显式失败
  put('missing-roles.readPack.error', await errorTextOf(async (): Promise<void> => { await importer.readPack(missing); }));
}

await main();
mkdirSync(dirname(OUT), { recursive: true });
writeFileSync(OUT, JSON.stringify(items, null, 2));
process.stdout.write(JSON.stringify({ ran: items.length, out: OUT }) + '\n');
