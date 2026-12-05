import { fileIo as fs } from '@kit.CoreFileKit';
import { inflateRaw } from '../http/Zlib';

/**
 * 上游：app/src/main/java/io/legado/app/help/config/BubblePackageArchive.kt（130 行）
 *
 * 1:1：ExtractedBubblePackage 的三字段、BubblePackageArchive 的常量名与取值、方法名/参数、六条安全闸与
 * 全部 require/throw 的消息文本逐字保留。
 *
 * C 类（内部实现差异，见 cases/help-bubble-package-archive/README.md）：
 *  - java.util.zip.ZipFile 逐条目读取 → 本文件内部的 ZIP 中央目录解析（EOCD → central directory → 条目）
 *    + Zlib.ets 的 inflateRaw 解压。@ohos.zlib 只提供整包解压，拿不到条目名/压缩比，会丢掉 5 个安全闸，故不用。
 *  - File/InputStream → 路径 string / Uint8Array。
 */
export class ExtractedBubblePackage {
  readonly manifestFile: string;
  readonly entryCount: number;
  readonly extractedBytes: number;

  constructor(manifestFile: string, entryCount: number, extractedBytes: number) {
    this.manifestFile = manifestFile;
    this.entryCount = entryCount;
    this.extractedBytes = extractedBytes;
  }
}

class ZipEntryInfo {
  name: string = '';
  method: number = 0;
  compressedSize: number = 0;
  uncompressedSize: number = 0;
  localHeaderOffset: number = 0;
}

export class BubblePackageArchive {
  private static readonly MANIFEST_NAME: string = 'bubble.json';
  private static readonly MAX_ARCHIVE_BYTES: number = 256 * 1024 * 1024;
  private static readonly MAX_ENTRIES: number = 2048;
  private static readonly MAX_SINGLE_FILE_BYTES: number = 128 * 1024 * 1024;
  private static readonly MAX_TOTAL_BYTES: number = 512 * 1024 * 1024;
  private static readonly MAX_MANIFEST_BYTES: number = 512 * 1024;
  private static readonly MAX_COMPRESSION_RATIO: number = 250;
  private static readonly DRIVE_PREFIX: RegExp = new RegExp('^[A-Za-z]:.*');

  static extract(zipFile: string, destination: string): ExtractedBubblePackage {
    if (!BubblePackageArchive.isFile(zipFile)) {
      throw new Error('bubble package ZIP does not exist');
    }
    if (fs.statSync(zipFile).size > BubblePackageArchive.MAX_ARCHIVE_BYTES) {
      throw new Error('bubble package exceeds the 256 MiB safety limit');
    }
    if (BubblePackageArchive.exists(destination)) {
      throw new Error('bubble extraction directory already exists');
    }
    BubblePackageArchive.mkdirs(destination);
    if (!BubblePackageArchive.isDirectory(destination)) {
      throw new Error('failed to create bubble extraction directory');
    }

    let entryCount: number = 0;
    let totalBytes: number = 0;
    let manifest: string | null = null;
    const paths: Set<string> = new Set<string>();
    const bytes: Uint8Array = BubblePackageArchive.readAll(zipFile);
    try {
      const entries: ZipEntryInfo[] = BubblePackageArchive.readZipEntries(bytes);
      for (const entry of entries) {
        entryCount++;
        if (entryCount > BubblePackageArchive.MAX_ENTRIES) {
          throw new Error('bubble package contains too many entries');
        }
        const relativePath: string = BubblePackageArchive.validateEntryName(entry.name);
        const pathKey: string = relativePath.toLowerCase();
        if (paths.has(pathKey)) {
          throw new Error('bubble package contains duplicate paths');
        }
        paths.add(pathKey);
        const target: string = BubblePackageArchive.canonicalize(destination + '/' + relativePath);
        const root: string = BubblePackageArchive.canonicalize(destination);
        if (target !== root && !target.startsWith(root + '/')) {
          throw new Error('bubble package entry escapes extraction directory');
        }
        if (entry.name.endsWith('/')) {
          if (!BubblePackageArchive.mkdirsOrDirectory(target)) {
            throw new Error('failed to create bubble package directory');
          }
          continue;
        }
        const parent: string = BubblePackageArchive.parentDir(target);
        if (!BubblePackageArchive.mkdirsOrDirectory(parent)) {
          throw new Error('failed to create bubble package directory');
        }
        const data: Uint8Array = BubblePackageArchive.entryData(bytes, entry);
        const handle: fs.File = fs.openSync(target, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
        try {
          fs.writeSync(handle.fd, data.buffer.slice(data.byteOffset, data.byteOffset + data.byteLength));
        } finally {
          fs.closeSync(handle);
        }
        const fileBytes: number = data.length;
        totalBytes += fileBytes;
        if (fileBytes > BubblePackageArchive.MAX_SINGLE_FILE_BYTES) {
          throw new Error('bubble package entry is too large');
        }
        if (totalBytes > BubblePackageArchive.MAX_TOTAL_BYTES) {
          throw new Error('bubble package expands beyond the allowed size');
        }
        const compressedSize: number = entry.compressedSize;
        if (fileBytes > 0 && compressedSize >= 0
          && Math.floor(fileBytes / Math.max(compressedSize, 1)) > BubblePackageArchive.MAX_COMPRESSION_RATIO) {
          throw new Error('bubble package entry has an unsafe compression ratio');
        }
        if (BubblePackageArchive.baseName(target) === BubblePackageArchive.MANIFEST_NAME) {
          if (manifest !== null) {
            throw new Error('bubble package contains multiple ' + BubblePackageArchive.MANIFEST_NAME + ' files');
          }
          if (fileBytes > BubblePackageArchive.MAX_MANIFEST_BYTES) {
            throw new Error('bubble package manifest is too large');
          }
          manifest = target;
        }
      }
      if (manifest === null) {
        throw new Error('bubble package is missing ' + BubblePackageArchive.MANIFEST_NAME);
      }
      return new ExtractedBubblePackage(manifest, entryCount, totalBytes);
    } catch (error) {
      BubblePackageArchive.deleteTree(destination);
      throw error as Error;
    }
  }

  /** 只看条目名、不落地任何数据：压缩包里有没有 bubble.json。 */
  static containsManifest(bytes: Uint8Array): boolean {
    try {
      const entries: ZipEntryInfo[] = BubblePackageArchive.readZipEntries(bytes);
      for (const entry of entries) {
        if (!entry.name.endsWith('/')
          && BubblePackageArchive.baseName(entry.name).toLowerCase() === BubblePackageArchive.MANIFEST_NAME) {
          return true;
        }
      }
      return false;
    } catch (error) {
      return false;
    }
  }

  private static entryData(bytes: Uint8Array, entry: ZipEntryInfo): Uint8Array {
    const offset: number = entry.localHeaderOffset;
    if (BubblePackageArchive.u32(bytes, offset) !== 0x04034b50) {
      throw new Error('bubble package has a corrupted local header');
    }
    const nameLength: number = BubblePackageArchive.u16(bytes, offset + 26);
    const extraLength: number = BubblePackageArchive.u16(bytes, offset + 28);
    const start: number = offset + 30 + nameLength + extraLength;
    const end: number = start + entry.compressedSize;
    if (end > bytes.length) {
      throw new Error('bubble package is truncated');
    }
    const raw: Uint8Array = bytes.slice(start, end);
    if (entry.method === 0) {
      return raw;
    }
    if (entry.method === 8) {
      return inflateRaw(raw, 0);
    }
    throw new Error('bubble package uses an unsupported compression method');
  }

  private static readZipEntries(bytes: Uint8Array): ZipEntryInfo[] {
    const eocd: number = BubblePackageArchive.findEndOfCentralDirectory(bytes);
    if (eocd < 0) {
      throw new Error('bubble package is not a ZIP archive');
    }
    const count: number = BubblePackageArchive.u16(bytes, eocd + 10);
    let offset: number = BubblePackageArchive.u32(bytes, eocd + 16);
    const entries: ZipEntryInfo[] = [];
    for (let i = 0; i < count; i++) {
      if (BubblePackageArchive.u32(bytes, offset) !== 0x02014b50) {
        throw new Error('bubble package has a corrupted central directory');
      }
      const entry: ZipEntryInfo = new ZipEntryInfo();
      entry.method = BubblePackageArchive.u16(bytes, offset + 10);
      entry.compressedSize = BubblePackageArchive.u32(bytes, offset + 20);
      entry.uncompressedSize = BubblePackageArchive.u32(bytes, offset + 24);
      const nameLength: number = BubblePackageArchive.u16(bytes, offset + 28);
      const extraLength: number = BubblePackageArchive.u16(bytes, offset + 30);
      const commentLength: number = BubblePackageArchive.u16(bytes, offset + 32);
      entry.localHeaderOffset = BubblePackageArchive.u32(bytes, offset + 42);
      entry.name = BubblePackageArchive.decodeUtf8(bytes.slice(offset + 46, offset + 46 + nameLength));
      entries.push(entry);
      offset = offset + 46 + nameLength + extraLength + commentLength;
    }
    return entries;
  }

  private static findEndOfCentralDirectory(bytes: Uint8Array): number {
    const limit: number = Math.max(0, bytes.length - 22 - 65535);
    for (let i = bytes.length - 22; i >= limit; i--) {
      if (BubblePackageArchive.u32(bytes, i) === 0x06054b50) {
        return i;
      }
    }
    return -1;
  }

  private static validateEntryName(rawName: string): string {
    if (rawName.trim().length === 0 || rawName.indexOf('\u0000') >= 0 || rawName.indexOf('\\') >= 0) {
      throw new Error('bubble package contains an invalid path');
    }
    if (rawName.startsWith('/') || BubblePackageArchive.DRIVE_PREFIX.test(rawName)) {
      throw new Error('bubble package contains an absolute path');
    }
    const isDirectory: boolean = rawName.endsWith('/');
    const normalized: string = BubblePackageArchive.trimEndSlash(rawName);
    const segments: string[] = normalized.split('/');
    for (const segment of segments) {
      if (segment.length === 0 || segment === '.' || segment === '..') {
        throw new Error('bubble package contains an unsafe path');
      }
    }
    return isDirectory ? normalized + '/' : normalized;
  }

  private static readAll(path: string): Uint8Array {
    const size: number = fs.statSync(path).size;
    const handle: fs.File = fs.openSync(path, fs.OpenMode.READ_ONLY);
    try {
      const target: Uint8Array = new Uint8Array(size);
      let read: number = 0;
      while (read < size) {
        const chunk: ArrayBuffer = new ArrayBuffer(size - read);
        const count: number = fs.readSync(handle.fd, chunk, { offset: read, length: size - read });
        if (count <= 0) break;
        target.set(new Uint8Array(chunk, 0, count), read);
        read += count;
      }
      return target.subarray(0, read);
    } finally {
      fs.closeSync(handle);
    }
  }

  private static decodeUtf8(data: Uint8Array): string {
    let out: string = '';
    let i: number = 0;
    while (i < data.length) {
      const b: number = data[i];
      if (b < 0x80) {
        out += String.fromCharCode(b);
        i += 1;
      } else if (b >= 0xc0 && b < 0xe0 && i + 1 < data.length) {
        out += String.fromCharCode(((b & 0x1f) << 6) | (data[i + 1] & 0x3f));
        i += 2;
      } else if (b >= 0xe0 && b < 0xf0 && i + 2 < data.length) {
        out += String.fromCharCode(((b & 0x0f) << 12) | ((data[i + 1] & 0x3f) << 6) | (data[i + 2] & 0x3f));
        i += 3;
      } else {
        i += 1;
      }
    }
    return out;
  }

  private static u16(bytes: Uint8Array, offset: number): number {
    if (offset + 2 > bytes.length) return -1;
    return bytes[offset] | (bytes[offset + 1] << 8);
  }

  private static u32(bytes: Uint8Array, offset: number): number {
    if (offset + 4 > bytes.length) return -1;
    return (bytes[offset] | (bytes[offset + 1] << 8) | (bytes[offset + 2] << 16) | (bytes[offset + 3] << 24)) >>> 0;
  }

  private static trimEndSlash(value: string): string {
    let end: number = value.length;
    while (end > 0 && value.charAt(end - 1) === '/') end--;
    return value.substring(0, end);
  }

  private static parentDir(path: string): string {
    const index: number = path.lastIndexOf('/');
    return index <= 0 ? '/' : path.substring(0, index);
  }

  private static baseName(path: string): string {
    const index: number = path.lastIndexOf('/');
    return index < 0 ? path : path.substring(index + 1);
  }

  private static canonicalize(path: string): string {
    const parts: string[] = path.split('/');
    const stack: string[] = [];
    for (const part of parts) {
      if (part.length === 0 || part === '.') continue;
      if (part === '..') {
        if (stack.length > 0) stack.pop();
        continue;
      }
      stack.push(part);
    }
    return '/' + stack.join('/');
  }

  private static exists(path: string): boolean {
    return fs.accessSync(path);
  }

  private static isFile(path: string): boolean {
    try {
      return BubblePackageArchive.exists(path) && fs.statSync(path).isFile();
    } catch (error) {
      return false;
    }
  }

  private static mkdirsOrDirectory(path: string): boolean {
    if (BubblePackageArchive.exists(path)) {
      return BubblePackageArchive.isDirectory(path);
    }
    BubblePackageArchive.mkdirs(path);
    return BubblePackageArchive.isDirectory(path);
  }

  private static mkdirs(path: string): void {
    if (BubblePackageArchive.exists(path)) return;
    const parent: string = BubblePackageArchive.parentDir(path);
    if (parent !== path && parent.length > 1) {
      BubblePackageArchive.mkdirs(parent);
    }
    try {
      fs.mkdirSync(path);
    } catch (error) {
      // 已存在（并发创建）时由调用方用 isDirectory 复核，这里不吞其它错误
    }
  }

  private static isDirectory(path: string): boolean {
    try {
      return fs.statSync(path).isDirectory();
    } catch (error) {
      return false;
    }
  }

  private static deleteTree(dir: string): void {
    if (!BubblePackageArchive.exists(dir)) return;
    const names: string[] = fs.listFileSync(dir);
    for (const name of names) {
      const child: string = dir + '/' + name;
      if (BubblePackageArchive.isDirectory(child)) {
        BubblePackageArchive.deleteTree(child);
      } else {
        fs.unlinkSync(child);
      }
    }
    fs.rmdirSync(dir);
  }
}
