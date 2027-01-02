/**
 * 上游：app/src/main/java/io/legado/app/help/book/BookImageFileStore.kt（223 行）
 *
 * 书图文件的发布边界：pin 租约 / 在线标记（.online）/ 显式下载索引（.downloads）/ 在线缓存预算淘汰 /
 * 同目录临时文件原子替换。临时文件永远不作为可读图片暴露。
 *
 * 平台替换（平台替身，档 4；登记见 docs/known-deviations.md「help 批 H5」）：
 *  - `java.io.File` → 路径 string + @kit.CoreFileKit fileIo（同一路径语义；相对路径不解析为绝对，调用方传绝对路径）；
 *  - `java.util.Properties` → 本文件 parseProperties/storeProperties（load 兼容 =/:/空白 分隔、注释、反斜杠续行与
 *    \uXXXX 转义（非法转义抛错，对应 IllegalArgumentException）；store 只写 `k=v` 行、无日期注释行，
 *    不与 java.util.Properties.store 字节级一致）；
 *  - `Files.move(temp, target, ATOMIC_MOVE, REPLACE_EXISTING)` → fs.renameSync（POSIX rename 覆盖语义）；
 *  - `File.createTempFile(prefix, suffix, dir)` → 同目录唯一名临时文件（前缀 + 进程内计数 + 后缀）；
 *  - `kotlinx.coroutines.sync.Mutex` / `withLock` → 本文件 AsyncMutex（FIFO 串行队列）；
 *  - `synchronized(entries)` / `synchronized(evictionLock)` → 单线程事件循环下不再加锁（失效范围：多线程并发）；
 *  - `Closeable` → PinLease（同名 close，幂等）；
 *  - `InputStream` → Uint8Array（仍按 16KB 分块写入并在每块前调 ensureActive，与上游逐块检查同形）；
 *  - `File::lastModified` → statSync(path).mtime * 1000（fileIo 的 mtime 单位是秒）。
 *
 * 注：上游 `internal class` → 导出类（ArkTS 无模块内可见性）。
 */
import { fileIo as fs } from '@kit.CoreFileKit';

/** 上游 `Closeable`：pin 租约句柄，close 幂等。 */
export class PinLease {
  private readonly onClose: () => void;
  private closed: boolean = false;

  constructor(onClose: () => void) {
    this.onClose = onClose;
  }

  close(): void {
    if (this.closed) {
      return;
    }
    this.closed = true;
    this.onClose();
  }
}

/** 上游 `Mutex` + `withLock` 的最小串行队列：先到先得，异常也会释放所有权。 */
class AsyncMutex {
  private busy: boolean = false;
  private waiters: (() => void)[] = [];

  async runExclusive<T>(block: () => Promise<T>): Promise<T> {
    if (this.busy || this.waiters.length > 0) {
      await new Promise<void>((resolve: () => void) => {
        this.waiters.push(resolve);
      });
    } else {
      this.busy = true;
    }
    try {
      return await block();
    } finally {
      const next: (() => void) | undefined = this.waiters.shift();
      if (next !== undefined) {
        next();
      } else {
        this.busy = false;
      }
    }
  }
}

/** 上游 `Entry`：每个路径（或其目录前缀）一份登记：串行锁 + 引用计数（含等待者）。 */
class FileLockEntry {
  readonly mutex: AsyncMutex = new AsyncMutex();
  users: number = 0;
}

/** 上游 `OnlineCandidate`（private data class）。 */
class OnlineCandidate {
  readonly file: string;
  readonly marker: string;
  readonly accessTime: number;
  readonly size: number;

  constructor(file: string, marker: string, accessTime: number, size: number) {
    this.file = file;
    this.marker = marker;
    this.accessTime = accessTime;
    this.size = size;
  }
}

function isSpaceChar(ch: string): boolean {
  return ch === ' ' || ch === '\t' || ch === '\f';
}

function endsWithContinuation(line: string): boolean {
  let count: number = 0;
  for (let i: number = line.length - 1; i >= 0 && line.charAt(i) === '\\'; i--) {
    count++;
  }
  return count % 2 === 1;
}

/** 还原 Java Properties 的转义序列；非法 \uXXXX 抛错（对应 IllegalArgumentException）。 */
function unescapeProperty(text: string): string {
  let out: string = '';
  let i: number = 0;
  while (i < text.length) {
    const c: string = text.charAt(i);
    if (c !== '\\') {
      out += c;
      i++;
      continue;
    }
    i++;
    if (i >= text.length) {
      break;
    }
    const e: string = text.charAt(i);
    if (e === 't') {
      out += '\t';
      i++;
    } else if (e === 'r') {
      out += '\r';
      i++;
    } else if (e === 'n') {
      out += '\n';
      i++;
    } else if (e === 'f') {
      out += '\f';
      i++;
    } else if (e === 'u') {
      const hex: string = text.substring(i + 1, i + 5);
      if (hex.length < 4 || !/^[0-9a-fA-F]{4}$/.test(hex)) {
        throw new Error('Malformed \\uxxxx encoding.');
      }
      out += String.fromCharCode(parseInt(hex, 16));
      i += 5;
    } else {
      out += e;
      i++;
    }
  }
  return out;
}

/** java.util.Properties.load 的够用子集：注释/空行跳过、反斜杠续行、=/:/空白分隔、转义还原。 */
function parseProperties(text: string): Map<string, string> {
  const map: Map<string, string> = new Map<string, string>();
  const lines: string[] = text.split(/\r\n|\r|\n/);
  let i: number = 0;
  while (i < lines.length) {
    const rawLine: string = lines[i];
    i++;
    let start: number = 0;
    while (start < rawLine.length && isSpaceChar(rawLine.charAt(start))) {
      start++;
    }
    if (start >= rawLine.length) {
      continue;
    }
    const first: string = rawLine.charAt(start);
    if (first === '#' || first === '!') {
      continue;
    }
    let logical: string = rawLine.substring(start);
    while (endsWithContinuation(logical) && i < lines.length) {
      logical = logical.substring(0, logical.length - 1);
      const nextLine: string = lines[i];
      i++;
      let ns: number = 0;
      while (ns < nextLine.length && isSpaceChar(nextLine.charAt(ns))) {
        ns++;
      }
      logical += nextLine.substring(ns);
    }
    let keyPart: string = '';
    let pos: number = 0;
    while (pos < logical.length) {
      const ch: string = logical.charAt(pos);
      if (ch === '\\') {
        keyPart += ch;
        pos++;
        if (pos < logical.length) {
          keyPart += logical.charAt(pos);
          pos++;
        }
        continue;
      }
      if (ch === '=' || ch === ':' || isSpaceChar(ch)) {
        break;
      }
      keyPart += ch;
      pos++;
    }
    while (pos < logical.length && isSpaceChar(logical.charAt(pos))) {
      pos++;
    }
    if (pos < logical.length) {
      const sep: string = logical.charAt(pos);
      if (sep === '=' || sep === ':') {
        pos++;
        while (pos < logical.length && isSpaceChar(logical.charAt(pos))) {
          pos++;
        }
      }
    }
    const valuePart: string = logical.substring(pos);
    map.set(unescapeProperty(keyPart), unescapeProperty(valuePart));
  }
  return map;
}

/** 写 Properties 行时转义键/值里的分隔符、反斜杠与控制字符（parseProperties 可还原）。 */
function escapeProperty(text: string): string {
  let out: string = '';
  for (let i: number = 0; i < text.length; i++) {
    const ch: string = text.charAt(i);
    if (ch === '\\') {
      out += '\\\\';
    } else if (ch === '=' || ch === ':' || ch === '#' || ch === '!' || ch === ' ') {
      out += '\\' + ch;
    } else if (ch === '\t') {
      out += '\\t';
    } else if (ch === '\n') {
      out += '\\n';
    } else if (ch === '\r') {
      out += '\\r';
    } else if (ch === '\f') {
      out += '\\f';
    } else {
      out += ch;
    }
  }
  return out;
}

/** 进程内唯一临时文件：同目录，前缀 + 自增计数 + 后缀（对应 File.createTempFile）。 */
let tempFileCounter: number = 0;

function existsPath(path: string): boolean {
  try {
    fs.accessSync(path);
    return true;
  } catch (err) {
    return false;
  }
}

function isFilePath(path: string): boolean {
  try {
    return fs.statSync(path).isFile();
  } catch (err) {
    return false;
  }
}

function isDirectoryPath(path: string): boolean {
  try {
    return fs.statSync(path).isDirectory();
  } catch (err) {
    return false;
  }
}

function pathLength(path: string): number {
  try {
    return fs.statSync(path).size;
  } catch (err) {
    return 0;
  }
}

function mkdirsIfNeeded(path: string): boolean {
  if (isDirectoryPath(path)) {
    return true;
  }
  try {
    fs.mkdirSync(path, true);
    return true;
  } catch (err) {
    return isDirectoryPath(path);
  }
}

function createNewFile(path: string): boolean {
  if (existsPath(path)) {
    return false;
  }
  try {
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY);
    fs.closeSync(file);
    return true;
  } catch (err) {
    return false;
  }
}

function deletePathQuietly(path: string): boolean {
  try {
    fs.unlinkSync(path);
    return true;
  } catch (err) {
    return false;
  }
}

function createTempFile(prefix: string, suffix: string, dir: string): string {
  while (true) {
    tempFileCounter++;
    const candidate: string = dir + '/' + prefix + tempFileCounter.toString() + suffix;
    if (!existsPath(candidate)) {
      try {
        const file = fs.openSync(candidate, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY);
        fs.closeSync(file);
      } catch (err) {
        throw new Error('无法创建临时文件');
      }
      return candidate;
    }
  }
}

function readTextFile(path: string): string {
  // Properties 文本为 ASCII（\uXXXX 转义在解析层还原）；读失败直接上抛，由调用方按 IOException 口径吞掉。
  return fs.readTextSync(path, { encoding: 'utf-8' });
}

function parentDir(path: string): string {
  const idx: number = path.lastIndexOf('/');
  if (idx < 0) {
    return '';
  }
  if (idx === 0) {
    return '/';
  }
  return path.substring(0, idx);
}

function baseName(path: string): string {
  const idx: number = path.lastIndexOf('/');
  return idx < 0 ? path : path.substring(idx + 1);
}

function defaultReadAccessTime(path: string): number {
  try {
    return fs.statSync(path).mtime * 1000;
  } catch (err) {
    return 0;
  }
}

/** 上游 `default = File::delete`：删除成功 true，不存在/失败 false。 */
function defaultDelete(path: string): boolean {
  return deletePathQuietly(path);
}

export class BookImageFileStore {
  static readonly ONLINE_MARKER_DIRECTORY: string = '.online';
  static readonly DOWNLOAD_INDEX_DIRECTORY: string = '.downloads';

  private readonly readAccessTime: (file: string) => number;
  private readonly validate: (file: string) => boolean;
  private readonly entries: Map<string, FileLockEntry> = new Map<string, FileLockEntry>();

  /**
   * 上游 BookImageFileStore(readAccessTime: (File) -> Long = File::lastModified, validate: (File) -> Boolean)。
   * ArkTS 必填参数不能跟在默认参数后 → 参数顺序调整为 (validate, readAccessTime?)（见文件头登记）。
   */
  constructor(validate: (file: string) => boolean, readAccessTime?: (file: string) => number) {
    this.validate = validate;
    this.readAccessTime = readAccessTime !== undefined ? readAccessTime : defaultReadAccessTime;
  }

  private entryOf(key: string): FileLockEntry {
    let entry: FileLockEntry | undefined = this.entries.get(key);
    if (entry === undefined) {
      entry = new FileLockEntry();
      this.entries.set(key, entry);
    }
    return entry;
  }

  private releaseEntry(key: string, entry: FileLockEntry): void {
    entry.users--;
    if (entry.users === 0) {
      this.entries.delete(key);
    }
  }

  /** 读取租约与写入共用保护登记，close 可在任意线程重复调用（本端单线程，close 幂等）。 */
  pin(file: string): PinLease {
    const key: string = file;
    const entry: FileLockEntry = this.entryOf(key);
    entry.users++;
    let closed: boolean = false;
    return new PinLease(() => {
      if (!closed) {
        closed = true;
        this.releaseEntry(key, entry);
      }
    });
  }

  private onlineMarker(file: string): string {
    return parentDir(file) + '/' + BookImageFileStore.ONLINE_MARKER_DIRECTORY + '/' + baseName(file);
  }

  isOnline(file: string): boolean {
    return isFilePath(this.onlineMarker(file));
  }

  private downloadIndex(file: string): string {
    return parentDir(file) + '/' + BookImageFileStore.DOWNLOAD_INDEX_DIRECTORY + '/' + baseName(file);
  }

  isExplicitDownload(file: string): boolean {
    return isFilePath(this.downloadIndex(file));
  }

  hasDownloadChapter(file: string, chapterKey: string): boolean {
    try {
      const properties: Map<string, string> = parseProperties(readTextFile(this.downloadIndex(file)));
      const version: string | undefined = properties.get('version');
      const chapter: string | undefined = properties.get('chapter.' + chapterKey);
      return version === '1' && chapter === 'explicit';
    } catch (err) {
      return false;
    }
  }

  /** 每张原图记录引用它的显式下载章节；失败的部分下载同样保留，完成状态仍验证原图。 */
  retainDownload(file: string, chapterKey: string): void {
    const index: string = this.downloadIndex(file);
    const properties: Map<string, string> = new Map<string, string>();
    if (isFilePath(index)) {
      try {
        const loaded: Map<string, string> = parseProperties(readTextFile(index));
        loaded.forEach((value: string, key: string) => {
          properties.set(key, value);
        });
      } catch (err) {
        // 损坏索引仍保护原图，本次显式下载恢复可验证的引用。
      }
    }
    properties.set('version', '1');
    properties.set('chapter.' + chapterKey, 'explicit');
    const parent: string = parentDir(index);
    if (!isDirectoryPath(parent) && !mkdirsIfNeeded(parent)) {
      throw new Error('无法创建下载用途索引');
    }
    const temp: string = createTempFile(baseName(file) + '.', '.tmp', parent);
    try {
      const text: string = storeProperties(properties);
      const out = fs.openSync(temp, fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(out.fd, text);
        fs.fsyncSync(out.fd);
      } finally {
        fs.closeSync(out);
      }
      fs.renameSync(temp, index);
      this.setOnline(file, false);
    } finally {
      deletePathQuietly(temp);
    }
  }

  /** 未分类的历史文件不自动纳入预算；现有章节下载可将在线文件升级为保留文件。 */
  setOnline(file: string, online: boolean): void {
    if (online && this.isExplicitDownload(file)) {
      return;
    }
    const marker: string = this.onlineMarker(file);
    if (online) {
      mkdirsIfNeeded(parentDir(marker));
      if (!existsPath(marker) && !createNewFile(marker)) {
        throw new Error('无法登记在线图片');
      }
      setLastModified(marker, Date.now());
    } else if (existsPath(marker) && !deletePathQuietly(marker)) {
      throw new Error('无法保留图片缓存');
    }
  }

  touch(file: string): void {
    const marker: string = this.onlineMarker(file);
    if (isFilePath(marker)) {
      setLastModified(marker, Date.now());
    }
  }

  /** 只淘汰明确登记的在线文件；活动读取/写入可暂时超过预算，释放后再次整理。 */
  trimOnlineCache(root: string, maxBytes: number): void {
    if (!(maxBytes >= 0)) {
      throw new Error('Failed requirement.');
    }
    const markers: string[] = [];
    walkFiles(root, markers);
    const candidates: OnlineCandidate[] = [];
    for (let i: number = 0; i < markers.length; i++) {
      const marker: string = markers[i];
      if (baseName(parentDir(marker)) !== BookImageFileStore.ONLINE_MARKER_DIRECTORY) {
        continue;
      }
      const file: string = parentDir(parentDir(marker)) + '/' + baseName(marker);
      // touch/下载可以并发修改文件；比较器只能读取本次枚举的固定值。
      const candidate: OnlineCandidate = new OnlineCandidate(file, marker,
        this.readAccessTime(marker), pathLength(file));
      if (!this.isExplicitDownload(candidate.file)) {
        candidates.push(candidate);
      }
    }
    candidates.sort((a: OnlineCandidate, b: OnlineCandidate): number => a.accessTime - b.accessTime);
    let total: number = 0;
    for (let i: number = 0; i < candidates.length; i++) {
      total += candidates[i].size;
    }
    for (let i: number = 0; i < candidates.length; i++) {
      const file: string = candidates[i].file;
      const marker: string = candidates[i].marker;
      const size: number = candidates[i].size;
      if (!isFilePath(marker) || this.isExplicitDownload(file)) {
        total -= size;
        continue;
      }
      if (total <= maxBytes && existsPath(file)) {
        continue;
      }
      const removed: boolean = this.deleteIfIdle(file, (): boolean => {
        // 下载可能已在枚举之后升级保留用途，必须在删除前复核。
        if (!isFilePath(marker) || this.isExplicitDownload(file)) {
          return false;
        }
        if (!existsPath(file) || deletePathQuietly(file)) {
          deletePathQuietly(marker);
          return true;
        }
        return false;
      });
      if (removed) {
        total -= size;
      }
    }
  }

  /** 与获取写入锁原子协调；目录包含正在写入或等待写入的文件时整次清理跳过。 */
  deleteIfIdle(file: string, deleteFn?: (file: string) => boolean): boolean {
    const path: string = file;
    const prefix: string = path + '/';
    let busy: boolean = false;
    this.entries.forEach((_entry: FileLockEntry, key: string) => {
      if (key === path || key.startsWith(prefix)) {
        busy = true;
      }
    });
    if (busy) {
      return false;
    }
    return deleteFn !== undefined ? deleteFn(file) : defaultDelete(file);
  }

  /** 同时保护迁移的源和目标，不能移动瓦片仍通过路径打开的目录。 */
  moveIfIdle(source: string, target: string, move: (from: string, to: string) => boolean): boolean {
    return this.deleteIfIdle(source, (): boolean => this.deleteIfIdle(target, (): boolean => move(source, target)));
  }

  /** users 包括等待者，最后一位退出后才回收，避免同一文件同时出现两把锁。 */
  async withFileLock<T>(file: string, block: () => Promise<T>): Promise<T> {
    const key: string = file;
    const entry: FileLockEntry = this.entryOf(key);
    entry.users++;
    try {
      return await entry.mutex.runExclusive<T>(block);
    } finally {
      this.releaseEntry(key, entry);
    }
  }

  isValid(file: string): boolean {
    try {
      return isFilePath(file) && pathLength(file) > 0 && this.validate(file);
    } catch (err) {
      // 外部存储不可读或检查期间被清理，不能当作有效缓存。
      return false;
    }
  }

  /** 输入流由调用方关闭；失败保留原来的有效文件，不降级为直接复制到目标。 */
  write(file: string, input: Uint8Array, ensureActive?: () => void): void {
    // 同步 writeImage 也经过此入口，不能只保护 suspend saveImage 的写入。
    const key: string = file;
    const entry: FileLockEntry = this.entryOf(key);
    entry.users++;
    try {
      this.writeToTemporaryFile(file, input, ensureActive !== undefined ? ensureActive : (): void => {});
    } finally {
      this.releaseEntry(key, entry);
    }
  }

  private writeToTemporaryFile(file: string, input: Uint8Array, ensureActive: () => void): void {
    const parent: string = parentDir(file);
    if (parent.length === 0) {
      throw new Error('图片目录不存在');
    }
    if (!isDirectoryPath(parent) && !mkdirsIfNeeded(parent)) {
      throw new Error('无法创建图片目录: ' + parent);
    }
    const temp: string = createTempFile(baseName(file) + '.', '.tmp', parent);
    try {
      const out = fs.openSync(temp, fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        const buffer: Uint8Array = new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
        const chunkSize: number = 16 * 1024;
        let offset: number = 0;
        while (true) {
          ensureActive();
          if (offset >= buffer.length) {
            break;
          }
          const end: number = Math.min(offset + chunkSize, buffer.length);
          const chunk: Uint8Array = buffer.slice(offset, end);
          const chunkBuffer: ArrayBuffer = chunk.buffer.slice(chunk.byteOffset, chunk.byteOffset + chunk.byteLength);
          fs.writeSync(out.fd, chunkBuffer);
          offset = end;
        }
        fs.fsyncSync(out.fd);
      } finally {
        fs.closeSync(out);
      }
      ensureActive();
      if (!this.isValid(temp)) {
        throw new Error('图片数据无效');
      }
      ensureActive();
      // 同目录原子替换：外部存储若不支持则报错，不暴露复制中的半文件。
      fs.renameSync(temp, file);
    } finally {
      deletePathQuietly(temp);
    }
  }
}

/** 递归枚举普通文件（对应 File.walkTopDown().filter { isFile }）；目录读失败按空处理。 */
function walkFiles(path: string, out: string[]): void {
  if (isDirectoryPath(path)) {
    let names: string[] = [];
    try {
      names = fs.listFileSync(path);
    } catch (err) {
      names = [];
    }
    for (let i: number = 0; i < names.length; i++) {
      walkFiles(path === '/' ? '/' + names[i] : path + '/' + names[i], out);
    }
  } else if (isFilePath(path)) {
    out.push(path);
  }
}

function storeProperties(properties: Map<string, string>): string {
  let out: string = '';
  properties.forEach((value: string, key: string) => {
    out += escapeProperty(key) + '=' + escapeProperty(value) + '\n';
  });
  return out;
}

function setLastModified(path: string, millis: number): void {
  try {
    fs.utimes(path, millis);
  } catch (err) {
    // 与 File.setLastModified 一致：失败不抛（返回 false 被上游忽略）
  }
}
