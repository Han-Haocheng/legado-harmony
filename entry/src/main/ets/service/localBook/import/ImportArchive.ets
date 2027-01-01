// 边界：ArchiveService → fileIo（ZIP 中央目录解析）+ zlib（异步解压）。
//
// 为什么分成「同步清单 + 预解压」两步：
//   1. 翻译版 ArchiveService 是同步接口（上游 LibArchiveUtils 是同步调用），鸿蒙 @ohos.zlib 只有
//      Promise 版解压接口，且要求入参是**沙箱路径**并以 .zip 命名，选择器 uri 直接喂不进去；
//   2. 于是 ImportService 在开始规划前先调用 prepare()：把压缩包复制成 <cache>/<hash>.zip 再解压到
//      <cache>/<hash>.d/；规划阶段 getArchiveFilesName / deCompress 只做同步的清单与路径解析。
//   3. 清单本身不依赖 zlib：直接读 ZIP 末尾的 EOCD + 中央目录（同步 fileIo），这样漫画压缩包
//      （整包成书，不解压）只需要读一次中央目录，不必把几百 MB 图片解出来。
//
// 失败语义：prepare 的失败被记下，等 deCompress 时再抛出，导入分块事务按「单本失败」计数，
// 与上游「解压失败 → AppLog + errorCount」一致。

import { fileIo, ReadOptions } from '@kit.CoreFileKit';
import { zlib } from '@kit.BasicServicesKit';
import { AppPattern, FileDoc } from './Models';
import { NoStackTraceException } from '../../../exception/NoStackTraceException';
import type { ExtractedFile } from './Models';
import type { ArchiveService } from '../../../model/localBook/LocalBook';
import { baseNameOfPath, pathOf } from './ImportFiles';
import { matchesRegex, substringAfterLast } from './Utils';
import { ZipUtils } from '../../../utils/ZipUtils';

const COMIC_EXTENSIONS: string[] = ['jpg', 'jpeg', 'png', 'webp', 'gif', 'avif', 'bmp'];

const EOCD_SIGNATURE: number = 0x06054b50;
const CENTRAL_SIGNATURE: number = 0x02014b50;
/** EOCD 最长 = 22 + 65535 注释 */
const TAIL_MAX: number = 66560;

/** 解压出来的单个条目（ExtractedFile 只有 name，平台侧额外带上临时路径） */
export class ExtractedEntry implements ExtractedFile {
  name: string;
  path: string;

  constructor(name: string, path: string) {
    this.name = name;
    this.path = path;
  }
}

function u16(bytes: Uint8Array, at: number): number {
  return bytes[at] | (bytes[at + 1] << 8);
}

function u32(bytes: Uint8Array, at: number): number {
  return ((bytes[at] | (bytes[at + 1] << 8) | (bytes[at + 2] << 16) | (bytes[at + 3] << 24)) >>> 0);
}

function readRange(fd: number, offset: number, length: number): Uint8Array {
  const out: Uint8Array = new Uint8Array(length);
  let done: number = 0;
  while (done < length) {
    const scratch: Uint8Array = new Uint8Array(length - done);
    const options: ReadOptions = { offset: offset + done, length: length - done };
    const read: number = fileIo.readSync(fd, scratch.buffer, options);
    if (read <= 0) {
      break;
    }
    out.set(scratch.subarray(0, read), done);
    done += read;
  }
  return out;
}

function decodeLatin1(bytes: Uint8Array): string {
  let text: string = '';
  for (let i = 0; i < bytes.length; i++) {
    text += String.fromCharCode(bytes[i]);
  }
  return text;
}

/** 严格 UTF-8 解码；非法序列返回 null（回退 Latin-1，与 Java 的 CP437 兜底同理） */
function decodeUtf8(bytes: Uint8Array): string | null {
  let text: string = '';
  let i: number = 0;
  while (i < bytes.length) {
    const first: number = bytes[i];
    if (first < 0x80) {
      text += String.fromCharCode(first);
      i += 1;
      continue;
    }
    let need: number = 0;
    let code: number = 0;
    if (first >= 0xc2 && first <= 0xdf) {
      need = 1;
      code = first & 0x1f;
    } else if (first >= 0xe0 && first <= 0xef) {
      need = 2;
      code = first & 0x0f;
    } else if (first >= 0xf0 && first <= 0xf4) {
      need = 3;
      code = first & 0x07;
    } else {
      return null;
    }
    if (i + need >= bytes.length) {
      return null;
    }
    for (let k = 1; k <= need; k++) {
      const next: number = bytes[i + k];
      if ((next & 0xc0) !== 0x80) {
        return null;
      }
      code = (code << 6) | (next & 0x3f);
    }
    if (code > 0x10ffff) {
      return null;
    }
    text += String.fromCodePoint(code);
    i += need + 1;
  }
  return text;
}

function decodeEntryName(bytes: Uint8Array): string {
  const utf8: string | null = decodeUtf8(bytes);
  if (utf8 !== null) {
    return utf8;
  }
  return decodeLatin1(bytes);
}

/** 同步读取 ZIP 中央目录，返回条目名（跳过目录项） */
export function listZipEntries(archivePath: string): string[] {
  const stat: fileIo.Stat = fileIo.statSync(archivePath);
  if (stat.size < 22) {
    throw new NoStackTraceException('压缩包为空');
  }
  const file: fileIo.File = fileIo.openSync(archivePath, fileIo.OpenMode.READ_ONLY);
  try {
    const tailLength: number = Math.min(stat.size, TAIL_MAX);
    const tail: Uint8Array = readRange(file.fd, stat.size - tailLength, tailLength);
    let eocd: number = -1;
    for (let i = tailLength - 22; i >= 0; i--) {
      if (u32(tail, i) === EOCD_SIGNATURE) {
        eocd = i;
        break;
      }
    }
    if (eocd < 0) {
      throw new NoStackTraceException('不是 ZIP 格式（支持 zip / cbz）');
    }
    const count: number = u16(tail, eocd + 10);
    const directorySize: number = u32(tail, eocd + 12);
    const directoryOffset: number = u32(tail, eocd + 16);
    if (directorySize === 0xffffffff || directoryOffset === 0xffffffff) {
      throw new NoStackTraceException('暂不支持 ZIP64 压缩包');
    }
    if (count === 0 || directorySize === 0 || directoryOffset <= 0) {
      return [];
    }
    const directory: Uint8Array = readRange(file.fd, directoryOffset, directorySize);
    const names: string[] = [];
    let pointer: number = 0;
    for (let index = 0; index < count; index++) {
      if (pointer + 46 > directory.length) {
        break;
      }
      if (u32(directory, pointer) !== CENTRAL_SIGNATURE) {
        break;
      }
      const nameLength: number = u16(directory, pointer + 28);
      const extraLength: number = u16(directory, pointer + 30);
      const commentLength: number = u16(directory, pointer + 32);
      const nameBytes: Uint8Array = directory.subarray(pointer + 46, pointer + 46 + nameLength);
      const name: string = decodeEntryName(nameBytes);
      if (name.length > 0 && name.charAt(name.length - 1) !== '/') {
        names.push(name);
      }
      pointer += 46 + nameLength + extraLength + commentLength;
    }
    return names;
  } finally {
    fileIo.closeSync(file);
  }
}

export class ImportArchiveService implements ArchiveService {
  private cacheRoot: string;
  private entries: Map<string, string[]> = new Map<string, string[]>();
  private extractedDirs: Map<string, string> = new Map<string, string>();
  private failures: Map<string, NoStackTraceException> = new Map<string, NoStackTraceException>();
  private treeCache: Map<string, string[]> = new Map<string, string[]>();

  constructor(cacheRoot: string) {
    this.cacheRoot = cacheRoot;
  }

  /** 上游 ArchiveUtils.isArchive：按后缀判定（zip / cbz / rar / 7z） */
  isArchive(fileName: string): boolean {
    return matchesRegex(AppPattern.archiveFileRegex, fileName);
  }

  /** 上游 ArchiveUtils.getArchiveFilesName：异常吞掉返回空列表 */
  getArchiveFilesName(fileDoc: FileDoc, filter: ((name: string) => boolean) | null): string[] {
    const key: string = pathOf(fileDoc.toString());
    let names: string[] | undefined = this.entries.get(key);
    if (names === undefined) {
      try {
        names = listZipEntries(key);
      } catch (err) {
        names = [];
      }
      this.entries.set(key, names);
    }
    if (filter === null) {
      return names;
    }
    const filtered: string[] = [];
    for (let i = 0; i < names.length; i++) {
      if (filter(names[i])) {
        filtered.push(names[i]);
      }
    }
    return filtered;
  }

  /** 上游 ArchiveUtils.deCompress：返回解压后的条目（name 取 basename，等价 java.io.File.getName） */
  deCompress(archiveFileDoc: FileDoc, filter: ((name: string) => boolean) | null): ExtractedFile[] {
    const key: string = pathOf(archiveFileDoc.toString());
    const failure: NoStackTraceException | undefined = this.failures.get(key);
    if (failure !== undefined) {
      throw failure;
    }
    const directory: string | undefined = this.extractedDirs.get(key);
    if (directory === undefined) {
      throw new NoStackTraceException('解压失败: ' + archiveFileDoc.name);
    }
    const names: string[] = this.getArchiveFilesName(archiveFileDoc, filter);
    const files: ExtractedFile[] = [];
    for (let i = 0; i < names.length; i++) {
      const resolved: string | null = this.resolve(directory, names[i]);
      if (resolved !== null) {
        files.push(new ExtractedEntry(baseNameOfPath(names[i]), resolved));
      }
    }
    return files;
  }

  /**
   * 预处理：解析清单，非漫画压缩包用 zlib 解压到缓存目录。
   * 漫画压缩包（条目里有图片后缀）整包成书，不解压；失败记录到 failures，等 deCompress 抛出。
   */
  async prepare(archiveFileDoc: FileDoc): Promise<void> {
    const key: string = pathOf(archiveFileDoc.toString());
    if (this.extractedDirs.has(key) || this.failures.has(key)) {
      return;
    }
    const names: string[] = this.getArchiveFilesName(archiveFileDoc, null);
    if (names.length === 0) {
      this.failures.set(key, new NoStackTraceException('压缩包为空或无法解析: ' + archiveFileDoc.name));
      return;
    }
    if (ImportArchiveService.isComicArchive(names)) {
      return;
    }
    const hash: string = ImportArchiveService.hashOf(key);
    const zipPath: string = this.cacheRoot + '/' + hash + '.zip';
    const directory: string = this.cacheRoot + '/' + hash + '.d';
    try {
      ImportArchiveService.ensureDir(this.cacheRoot);
      ImportArchiveService.copyFile(key, zipPath);
      ImportArchiveService.ensureDir(directory);
      const options: zlib.Options = { level: zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION };
      await ZipUtils.unzipToDir(zipPath, directory, options);
      this.extractedDirs.set(key, directory);
    } catch (error) {
      this.failures.set(key, new NoStackTraceException(
        '解压失败: ' + archiveFileDoc.name + ' ' + (error as Error).message));
    }
  }

  /** 与 LocalBook.importFiles 的漫画压缩包判定同一口径 */
  static isComicArchive(names: string[]): boolean {
    for (let i = 0; i < names.length; i++) {
      const ext: string = substringAfterLast(names[i], '.', '').toLowerCase();
      if (COMIC_EXTENSIONS.indexOf(ext) >= 0) {
        return true;
      }
    }
    return false;
  }

  private static ensureDir(path: string): void {
    if (!fileIo.accessSync(path)) {
      fileIo.mkdirSync(path, true);
    }
  }

  private static copyFile(source: string, dest: string): void {
    if (fileIo.accessSync(dest)) {
      try {
        fileIo.unlinkSync(dest);
      } catch (err) {
        // 交给 copyFile 覆盖
      }
    }
    fileIo.copyFileSync(source, dest);
  }

  /** 缓存目录名：路径 + 长度做 djb2，避免不同压缩包撞名 */
  private static hashOf(value: string): string {
    let hash: number = 5381;
    for (let i = 0; i < value.length; i++) {
      hash = ((hash * 33) ^ value.charCodeAt(i)) >>> 0;
    }
    return hash.toString(16) + '_' + value.length.toString();
  }

  /**
   * 条目 → 解压后的绝对路径。
   * zlib 的解压目录布局（是否保留顶层目录、分隔符）不在本端承诺范围内，所以先按相对路径直查，
   * 再按「完整相对路径 → basename」在解压树里兜底查找。
   */
  private resolve(directory: string, entryName: string): string | null {
    const direct: string = directory + '/' + entryName;
    if (fileIo.accessSync(direct)) {
      return direct;
    }
    const relative: string = entryName.split('\\').join('/');
    const tree: string[] = this.walk(directory);
    for (let i = 0; i < tree.length; i++) {
      if (tree[i] === relative) {
        return directory + '/' + tree[i];
      }
    }
    const base: string = baseNameOfPath(relative);
    for (let i = 0; i < tree.length; i++) {
      if (baseNameOfPath(tree[i]) === base) {
        return directory + '/' + tree[i];
      }
    }
    return null;
  }

  private walk(directory: string): string[] {
    const cached: string[] | undefined = this.treeCache.get(directory);
    if (cached !== undefined) {
      return cached;
    }
    const out: string[] = [];
    ImportArchiveService.walkInto(directory, '', out);
    this.treeCache.set(directory, out);
    return out;
  }

  private static walkInto(directory: string, prefix: string, out: string[]): void {
    let names: string[] = [];
    try {
      names = fileIo.listFileSync(directory);
    } catch (err) {
      return;
    }
    for (let i = 0; i < names.length; i++) {
      const childPath: string = directory + '/' + names[i];
      const relative: string = prefix.length === 0 ? names[i] : prefix + '/' + names[i];
      let stat: fileIo.Stat | null = null;
      try {
        stat = fileIo.statSync(childPath);
      } catch (err) {
        stat = null;
      }
      if (stat === null) {
        continue;
      }
      if (stat.isDirectory()) {
        ImportArchiveService.walkInto(childPath, relative, out);
      } else {
        out.push(relative);
      }
    }
  }
}

