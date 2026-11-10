// 文件边界：FileDoc 探测（statSync / listFileSync）、文件流、沙箱落盘拷贝。
//
// FileDoc.fromUri / fromFile 在翻译版 Models.ets 里是可注入的 companion 探测；这里给平台实现：
//   - fromUri：目录就地返回（漫画目录整目录成书），普通文件先复制进 filesDir/books 再返回副本的
//     FileDoc —— 上游 bookUrl 取 FileDoc.toString()，鸿蒙的 bookUrl 必须是稳定可读的沙箱路径，
//     不能是选择器给的临时 uri。文件名字段（FileDoc.name → originName）保持原始文件名。
//   - fromFile：upKind 用它取文件大小，按 bookUrl 原样回读。
//
// 说明：同一次导入里 fromUri 会被调用多次（上游 importFile 里本就调两次，TOCTOU 保留），
// 这里按 uri 缓存 FileDoc，保证多次调用拿到同一个落盘副本，不会重复复制。

import { fileIo } from '@kit.CoreFileKit';
import { FileDoc, FileNotFoundException } from './Models';
import type { CloseableLike } from '../../../model/localBook/LocalBook';

const FILE_PREFIX: string = 'file://';
/** 落盘文件名主干上限（保留扩展名），防止超长文件名建文件失败 */
const NAME_MAX_LEN: number = 80;

/** bookUrl / FileDoc.uri → 绝对路径 */
export function pathOf(uri: string): string {
  if (uri.indexOf(FILE_PREFIX) === 0) {
    return uri.substring(FILE_PREFIX.length);
  }
  return uri;
}

/** 绝对路径 → bookUrl */
export function uriOf(path: string): string {
  return FILE_PREFIX + path;
}

/** 取路径最后一段并解 URL 转义（选择器 uri 可能带 %XX） */
export function baseNameOfPath(path: string): string {
  let value: string = path;
  while (value.length > 1 && value.charAt(value.length - 1) === '/') {
    value = value.substring(0, value.length - 1);
  }
  const slash: number = value.lastIndexOf('/');
  const name: string = slash >= 0 ? value.substring(slash + 1) : value;
  try {
    return decodeURIComponent(name);
  } catch (err) {
    return name;
  }
}

/** 文件名安全化：只替换文件系统非法字符与路径分隔符，保留扩展名 */
export function safeFileName(name: string): string {
  let value: string = '';
  for (let i = 0; i < name.length; i++) {
    const ch: string = name.charAt(i);
    const code: number = ch.charCodeAt(0);
    if (code < 0x20 || ch === '/' || ch === '\\' || ch === ':' || ch === '*' || ch === '"' || ch === '<' ||
      ch === '>' || ch === '|') {
      value += '_';
    } else {
      value += ch;
    }
  }
  const dot: number = value.lastIndexOf('.');
  let base: string = dot > 0 ? value.substring(0, dot) : value;
  const ext: string = dot > 0 ? value.substring(dot) : '';
  if (base.length === 0) {
    base = '_';
  }
  if (base.length > NAME_MAX_LEN) {
    base = base.substring(0, NAME_MAX_LEN);
  }
  return base + ext;
}

/** stat.mtime 单位是秒，Java File.lastModified 是毫秒；已按毫秒给出时不再放大 */
function lastModifiedMs(stat: fileIo.Stat): number {
  const raw: number = stat.mtime;
  return raw < 100000000000 ? raw * 1000 : raw;
}

/** 边界：openStreamOrNull(bookUrl) → 文件输入流；打不开返回 null */
export class FileHandle implements CloseableLike {
  private file: fileIo.File;

  constructor(file: fileIo.File) {
    this.file = file;
  }

  close(): void {
    try {
      fileIo.closeSync(this.file);
    } catch (err) {
      // 上游 Closeable.close 抛错也会被 finally 吞掉，这里保持一致
    }
  }
}

export class FileProbes {
  private booksDir: string;
  private uriCache: Map<string, FileDoc> = new Map<string, FileDoc>();
  private uriFailure: Map<string, FileNotFoundException> = new Map<string, FileNotFoundException>();

  constructor(booksDir: string) {
    this.booksDir = booksDir;
  }

  /** FileDoc.fromUri(uri, isDir) */
  fromUri(uri: string, _isDir: boolean): FileDoc {
    const cachedFailure: FileNotFoundException | undefined = this.uriFailure.get(uri);
    if (cachedFailure !== undefined) {
      throw cachedFailure;
    }
    const cached: FileDoc | undefined = this.uriCache.get(uri);
    if (cached !== undefined) {
      return cached;
    }
    const located: LocatedPath | null = this.locate(uri);
    if (located === null) {
      const failure: FileNotFoundException = new FileNotFoundException(uri);
      this.uriFailure.set(uri, failure);
      throw failure;
    }
    const sourcePath: string = located.path;
    const stat: fileIo.Stat = located.stat;
    const name: string = baseNameOfPath(sourcePath);
    if (stat.isDirectory()) {
      const directory: FileDoc = new FileDoc(name, true, 0, lastModifiedMs(stat), sourcePath);
      this.uriCache.set(uri, directory);
      return directory;
    }
    const size: number = stat.size;
    const lastModified: number = lastModifiedMs(stat);
    const destPath: string = this.materialize(sourcePath, name);
    const doc: FileDoc = new FileDoc(name, false, size, lastModified, uriOf(destPath));
    this.uriCache.set(uri, doc);
    return doc;
  }

  /** FileDoc.fromFile(path) */
  fromFile(path: string): FileDoc {
    const target: string = pathOf(path);
    try {
      const stat: fileIo.Stat = fileIo.statSync(target);
      return new FileDoc(baseNameOfPath(target), stat.isDirectory(), stat.isDirectory() ? 0 : stat.size,
        lastModifiedMs(stat), path);
    } catch (err) {
      throw new FileNotFoundException(target);
    }
  }

  /** openStreamOrNull：打不开（文件被删/无权限）返回 null，由调用方判「记录失效」 */
  openStreamOrNull(path: string): CloseableLike | null {
    try {
      const file: fileIo.File = fileIo.openSync(pathOf(path), fileIo.OpenMode.READ_ONLY);
      return new FileHandle(file);
    } catch (err) {
      return null;
    }
  }

  /** 选择器 uri 可能带 %XX；原样打不开时再按解码后的路径试一次 */
  private locate(uri: string): LocatedPath | null {
    // 选择器返回的是 file://docs/... 这种 URI：fileIo 能直接打开它（带临时授权），
    // 但 statSync 只认沙箱/绝对路径，把 URI 当路径一定 stat 失败。
    if (uri.indexOf('://') > 0) {
      try {
        const opened: fileIo.File = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
        try {
          return new LocatedPath(uri, fileIo.statSync(opened.fd));
        } finally {
          fileIo.closeSync(opened);
        }
      } catch (uriError) {
        // 打不开就继续走下面的路径探测（兼容调用方直接传绝对路径的情况）
      }
    }
    const raw: string = pathOf(uri);
    try {
      return new LocatedPath(raw, fileIo.statSync(raw));
    } catch (err) {
      let decoded: string = raw;
      try {
        decoded = decodeURIComponent(raw);
      } catch (decodeError) {
        return null;
      }
      if (decoded === raw) {
        return null;
      }
      try {
        return new LocatedPath(decoded, fileIo.statSync(decoded));
      } catch (statError) {
        return null;
      }
    }
  }

  /** 复制一份到应用目录，返回目标绝对路径（同名覆盖） */
  private materialize(sourcePath: string, name: string): string {
    const destPath: string = this.booksDir + '/' + safeFileName(name);
    if (destPath === sourcePath) {
      // 压缩包条目/已落盘的副本本来就在应用目录里：不能再复制一次，否则会把自己的源文件删掉
      return destPath;
    }
    if (fileIo.accessSync(destPath)) {
      try {
        fileIo.unlinkSync(destPath);
      } catch (err) {
        // 删不掉就交给 copyFile 覆盖（失败会抛给导入错误计数）
      }
    }
    const source: fileIo.File = fileIo.openSync(sourcePath, fileIo.OpenMode.READ_ONLY);
    try {
      fileIo.copyFileSync(source.fd, destPath);
    } finally {
      fileIo.closeSync(source);
    }
    return destPath;
  }
}

class LocatedPath {
  path: string;
  stat: fileIo.Stat;

  constructor(path: string, stat: fileIo.Stat) {
    this.path = path;
    this.stat = stat;
  }
}
