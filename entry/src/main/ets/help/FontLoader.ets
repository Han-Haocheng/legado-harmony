/**
 * 上游：app/src/main/java/io/legado/app/help/FontLoader.kt（196 行）
 *
 * 字体扫描/加载：isFontFileName / listFontFilesInDir / fontDir / FontFolderRead（NotConfigured/Loaded/Empty/Unreadable）/
 * FontScanResult / scanFontFiles / importFontFiles / readFontFolder / readTreeFontFolder（documentId → treeDocumentId →
 * DocumentFile 三条取法依次尝试）。常量/分支顺序/日志文案逐字对齐。
 *
 * 平台替换（平台替身，档 4；登记见 docs/known-deviations.md「help 批 H6」）：
 *  - `java.io.File` → 路径 string + @kit.CoreFileKit fileIo；`FileDoc` 复用产品
 *    service/localBook/import/Models.ets#FileDoc（唯一真源，不另定义）；
 *  - `Context.getExternalFilesDir(null)` → 调用方传 filesDir（context.filesDir；与 AppModule 既有 C 类口径
 *    「externalFiles 无对应物以 filesDir 顶替」一致），fontDir(filesDir) = filesDir/font；filesDir 传 null → null；
 *  - SAF（android.net.Uri / DocumentsContract / DocumentFile / contentResolver）→ 可注入端口 FontPlatform：
 *    getDocumentId/getTreeDocumentId/treeChildren/documentFileChildren/displayName/readBytes。
 *    默认实现 DefaultFontPlatform：file:// 与纯路径目录扫描、file:// 读流可用；**content:// tree 三取法在鸿蒙无对应 API**
 *    （默认实现直接抛错 → 走完三取法后 Unreadable），须由宿主注入 FontPlatform 才能读选择器内容；
 *  - `AppLog.put(msg[, e])` → Logger.warn(msg)（只保留消息文本，异常对象不入日志）；
 *  - `Uri.lastPathSegment` → lastPathSegment（去尾斜杠后最后一段并 decodeURIComponent，失败保留原文）；
 *  - `DocumentFile.fromSingleUri(context, uri)?.name ?: uri.lastPathSegment.orEmpty()` → platform.displayName(uri)
 *    （抛错/返回值非字体名按上游 runCatching 语义：空串 → 忽略非字体文件）。
 */
import { fileIo as fs } from '@kit.CoreFileKit';
import { FileDoc } from '../service/localBook/import/Models';
import { Logger } from '../utils/AppLog';

/** 上游 private val fontFileRegex = Regex("(?i).*\\.[ot]tf")（Java 的 . 不匹配 \n \r \u0085 \u2028 \u2029） */
const FONT_FILE_REGEX: RegExp = /^[^\n\r\u0085\u2028\u2029]*\.[ot]tf$/i;

/** 上游 fun isFontFileName(name: String): Boolean = name.matches(fontFileRegex) */
export function isFontFileName(name: string): boolean {
  return FONT_FILE_REGEX.test(name);
}

/** 字体文件夹读取结果（上游 sealed interface FontFolderRead 的四个分支） */
export class FontFolderRead {
  static readonly NotConfigured: FontFolderRead = new FontFolderRead('NotConfigured', null);
  static readonly Empty: FontFolderRead = new FontFolderRead('Empty', null);
  static readonly Unreadable: FontFolderRead = new FontFolderRead('Unreadable', null);

  readonly kind: string;
  readonly fonts: FileDoc[] | null;

  private constructor(kind: string, fonts: FileDoc[] | null) {
    this.kind = kind;
    this.fonts = fonts;
  }

  /** 上游 data class Loaded(val fonts: List<FileDoc>) */
  static Loaded(fonts: FileDoc[]): FontFolderRead {
    return new FontFolderRead('Loaded', fonts);
  }

  /** Kotlin simpleName（NotConfigured / Loaded / Empty / Unreadable） */
  get name(): string {
    return this.kind;
  }
}

/** 上游 data class FontScanResult(val fontFiles: List<FileDoc>, val folder: FontFolderRead) */
export class FontScanResult {
  readonly fontFiles: FileDoc[];
  readonly folder: FontFolderRead;

  constructor(fontFiles: FileDoc[], folder: FontFolderRead) {
    this.fontFiles = fontFiles;
    this.folder = folder;
  }
}

/**
 * SAF（content:// Uri / DocumentsContract / DocumentFile / contentResolver）平台端口。
 * 上游 readFontFolder 的 content 分支与 importFontFiles 的 Uri 读取全部经这里。
 */
export interface FontPlatform {
  /** 上游 DocumentsContract.getDocumentId(folderUri) */
  getDocumentId(uri: string): string;
  /** 上游 DocumentsContract.getTreeDocumentId(folderUri) */
  getTreeDocumentId(uri: string): string;
  /** 上游 treeChildren(context, folderUri, documentId) */
  treeChildren(folderUri: string, documentId: string): FileDoc[];
  /** 上游 DocumentFile.fromTreeUri(context, folderUri)?.listFiles()?.map(FileDoc::fromDocumentFile).orEmpty() */
  documentFileChildren(folderUri: string): FileDoc[];
  /** 上游 DocumentFile.fromSingleUri(context, uri)?.name ?: uri.lastPathSegment.orEmpty() */
  displayName(uri: string): string;
  /** 上游 context.contentResolver.openInputStream(uri) 的字节面；打不开返回 null（对应 ?: error 分支） */
  readBytes(uri: string): Uint8Array | null;
}

function joinPath(dir: string, name: string): string {
  return dir.endsWith('/') ? dir + name : dir + '/' + name;
}

function fileNameOf(path: string): string {
  const index: number = path.lastIndexOf('/');
  return index >= 0 ? path.substring(index + 1) : path;
}

function isDirectory(path: string): boolean {
  try {
    return fs.statSync(path).isDirectory();
  } catch (e) {
    return false;
  }
}

/** 上游 FileDoc.fromFile(file)：file.length()/lastModified()/isDirectory/name；uri 用路径字符串 */
function fileDocFromFile(path: string): FileDoc {
  let size: number = 0;
  let lastModified: number = 0;
  let isDir: boolean = false;
  try {
    const stat = fs.statSync(path);
    isDir = stat.isDirectory();
    size = stat.size;
    lastModified = Math.floor(stat.mtime * 1000);
  } catch (e) {
    size = 0;
    lastModified = 0;
  }
  return new FileDoc(fileNameOf(path), isDir, size, lastModified, path);
}

function readBytesOfFile(path: string): Uint8Array | null {
  try {
    const stat = fs.statSync(path);
    const size: number = stat.size;
    if (size <= 0) {
      return new Uint8Array(0);
    }
    const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    try {
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      const readLen: number = fs.readSync(file.fd, buffer);
      return new Uint8Array(buffer, 0, readLen);
    } finally {
      fs.closeSync(file);
    }
  } catch (e) {
    return null;
  }
}

function writeBytesToFile(target: string, data: Uint8Array): void {
  const file = fs.openSync(target, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
  try {
    fs.writeSync(file.fd, data.buffer.slice(data.byteOffset, data.byteOffset + data.byteLength));
  } finally {
    fs.closeSync(file);
  }
}

function lastPathSegment(uri: string): string {
  const clean: string = uri.endsWith('/') ? uri.substring(0, uri.length - 1) : uri;
  const index: number = clean.lastIndexOf('/');
  const seg: string = index >= 0 ? clean.substring(index + 1) : clean;
  try {
    return decodeURIComponent(seg);
  } catch (e) {
    return seg;
  }
}

function uriToLocalPath(uri: string): string | null {
  if (uri.startsWith('file://')) {
    return uri.substring(7);
  }
  if (uri.indexOf('://') >= 0) {
    return null;
  }
  return uri;
}

/**
 * 默认平台实现：file:// 与纯路径目录扫描 / 读流可用；content:// 的 tree 三取法在鸿蒙无对应 API（显式抛错，
 * 由 readTreeFontFolder 捕获并记日志，三取法全失败后返回 Unreadable）；测试/宿主可注入 FontPlatform。
 */
class DefaultFontPlatform implements FontPlatform {
  getDocumentId(uri: string): string {
    return lastPathSegment(uri);
  }

  getTreeDocumentId(uri: string): string {
    return lastPathSegment(uri);
  }

  treeChildren(_folderUri: string, _documentId: string): FileDoc[] {
    throw new Error('FontLoader: content:// tree 查询在鸿蒙无对应 API（SAF DocumentFile 平台替身）');
  }

  documentFileChildren(_folderUri: string): FileDoc[] {
    throw new Error('FontLoader: DocumentFile 目录枚举在鸿蒙无对应 API（SAF DocumentFile 平台替身）');
  }

  displayName(uri: string): string {
    return lastPathSegment(uri);
  }

  readBytes(uri: string): Uint8Array | null {
    const path: string | null = uriToLocalPath(uri);
    if (path === null) {
      return null;
    }
    return readBytesOfFile(path);
  }
}

const DEFAULT_PLATFORM: FontPlatform = new DefaultFontPlatform();

/**
 * 纯文件目录扫描：按 FONT_FILE_REGEX 过滤目录下的字体文件（上游 internal fun listFontFilesInDir(dir: File): List<File>?）。
 * 路径不存在、不是目录或读不了时返回 null。返回完整路径列表。
 */
export function listFontFilesInDir(dirPath: string): string[] | null {
  if (!isDirectory(dirPath)) {
    return null;
  }
  let names: string[];
  try {
    names = fs.listFileSync(dirPath);
  } catch (e) {
    return null;
  }
  const out: string[] = [];
  for (const name of names) {
    const full: string = joinPath(dirPath, name);
    let isFile: boolean = false;
    try {
      isFile = fs.statSync(full).isFile();
    } catch (e) {
      isFile = false;
    }
    if (isFile && isFontFileName(name)) {
      out.push(full);
    }
  }
  return out;
}

/**
 * 应用私有字体目录（上游 fontDir(context) = context.getExternalFilesDir(null)/font）：
 * 本端传 filesDir（externalFiles 无对应物，按既有 C 类口径以 filesDir 顶替）；null → null。
 */
export function fontDir(filesDir: string | null): string | null {
  if (filesDir === null) {
    return null;
  }
  return joinPath(filesDir, 'font');
}

/** 上游 File.listFileDocs { isFontFileName(it.name) }：目录读不了返回空表（上游 orEmpty）。 */
function listFileDocsInDir(dirPath: string): FileDoc[] {
  let names: string[];
  try {
    names = fs.listFileSync(dirPath);
  } catch (e) {
    return [];
  }
  const out: FileDoc[] = [];
  for (const name of names) {
    const doc: FileDoc = fileDocFromFile(joinPath(dirPath, name));
    if (isFontFileName(doc.name)) {
      out.push(doc);
    }
  }
  return out;
}

/** 上游 File.listFiles()?.filter { it.isFile && isFontFileName(it.name) } / isDirectory 判定 */
function folderUriPath(uri: string): string {
  if (uri.startsWith('file://')) {
    const raw: string = uri.substring(7);
    try {
      return decodeURIComponent(raw);
    } catch (e) {
      return raw;
    }
  }
  return uri;
}

/** 上游 private fun readFontFolder(context, folderUri): FontFolderRead */
function readFontFolder(platform: FontPlatform, folderUri: string): FontFolderRead {
  if (!folderUri.startsWith('content://')) {
    const dir: string = folderUriPath(folderUri);
    const fonts: string[] | null = listFontFilesInDir(dir);
    if (fonts === null) {
      Logger.warn('字体文件夹不可访问: ' + folderUri);
      return FontFolderRead.Unreadable;
    }
    const docs: FileDoc[] = [];
    for (const font of fonts) {
      docs.push(fileDocFromFile(font));
    }
    return FontFolderRead.Loaded(docs);
  }
  return readTreeFontFolder(platform, folderUri);
}

/**
 * 上游 private fun readTreeFontFolder(context, folderUri): FontFolderRead
 * 依次尝试三种取法（documentId → treeDocumentId → DocumentFile.listFiles），任意一种拿到条目就用它；
 * 全部抛错 → Unreadable，有响应但都为空 → Empty。
 */
function readTreeFontFolder(platform: FontPlatform, folderUri: string): FontFolderRead {
  let queried: boolean = false;
  const labels: string[] = ['documentId', 'treeDocumentId', 'documentFile'];
  const readers: (() => FileDoc[])[] = [
    (): FileDoc[] => platform.treeChildren(folderUri, platform.getDocumentId(folderUri)),
    (): FileDoc[] => platform.treeChildren(folderUri, platform.getTreeDocumentId(folderUri)),
    (): FileDoc[] => platform.documentFileChildren(folderUri)
  ];
  for (let i: number = 0; i < readers.length; i++) {
    let entries: FileDoc[] = [];
    try {
      entries = readers[i]();
    } catch (e) {
      Logger.warn('读取字体文件夹失败[' + labels[i] + ']: ' + folderUri);
      continue;
    }
    queried = true;
    if (entries.length === 0) {
      continue;
    }
    const fonts: FileDoc[] = entries.filter((it: FileDoc): boolean => !it.isDir && isFontFileName(it.name));
    return FontFolderRead.Loaded(fonts);
  }
  if (queried) {
    Logger.warn('字体文件夹查不到任何条目, 可能是系统文件选择器不支持: ' + folderUri);
    return FontFolderRead.Empty;
  }
  Logger.warn('字体文件夹不可访问: ' + folderUri);
  return FontFolderRead.Unreadable;
}

/**
 * 上游 fun scanFontFiles(context, folderUri): FontScanResult
 * 应用私有字体目录始终参与；配置的字体文件夹同名时优先（LinkedHashMap 合并顺序：folderFonts 先、privateFonts 补缺）。
 */
export function scanFontFiles(filesDir: string | null, folderUri: string | null,
  platform: FontPlatform | null = null): FontScanResult {
  const dir: string | null = fontDir(filesDir);
  const privateFonts: FileDoc[] = dir === null ? [] : listFileDocsInDir(dir);
  if (folderUri === null) {
    return new FontScanResult(privateFonts, FontFolderRead.NotConfigured);
  }
  const activePlatform: FontPlatform = platform === null ? DEFAULT_PLATFORM : platform;
  const folder: FontFolderRead = readFontFolder(activePlatform, folderUri);
  const folderFonts: FileDoc[] = folder.kind === 'Loaded' && folder.fonts !== null ? folder.fonts : [];
  if (folderFonts.length === 0) {
    return new FontScanResult(privateFonts, folder);
  }
  // 同名时以配置的字体文件夹优先：用户显式选过的那一份应该生效
  const merged: Map<string, FileDoc> = new Map<string, FileDoc>();
  for (const f of folderFonts) {
    merged.set(f.name, f);
  }
  for (const f of privateFonts) {
    if (!merged.has(f.name)) {
      merged.set(f.name, f);
    }
  }
  const values: FileDoc[] = [];
  merged.forEach((value: FileDoc): void => {
    values.push(value);
  });
  return new FontScanResult(values, folder);
}

function ensureFontDirectory(dir: string): boolean {
  if (isDirectory(dir)) {
    return true;
  }
  try {
    fs.mkdirSync(dir, true);
  } catch (e) {
    return false;
  }
  return isDirectory(dir);
}

/**
 * 上游 fun importFontFiles(context, uris): Int
 * 把用户选中的字体文件复制进应用私有字体目录；返回实际导入数量。
 */
export function importFontFiles(filesDir: string | null, uris: string[],
  platform: FontPlatform | null = null): number {
  const dir: string | null = fontDir(filesDir);
  if (dir === null) {
    return 0;
  }
  if (!ensureFontDirectory(dir)) {
    Logger.warn('创建字体目录失败: ' + dir);
    return 0;
  }
  const activePlatform: FontPlatform = platform === null ? DEFAULT_PLATFORM : platform;
  let imported: number = 0;
  for (const uri of uris) {
    let name: string = '';
    try {
      name = activePlatform.displayName(uri);
    } catch (e) {
      name = '';
    }
    if (!isFontFileName(name)) {
      Logger.warn('忽略非字体文件: ' + uri);
      continue;
    }
    try {
      const bytes: Uint8Array | null = activePlatform.readBytes(uri);
      if (bytes === null) {
        throw new Error('打开输入流失败');
      }
      // 只取文件名，避免 uri 里带出目录分隔符
      const slash: number = name.lastIndexOf('/');
      const fileName: string = slash >= 0 ? name.substring(slash + 1) : name;
      const target: string = joinPath(dir, fileName);
      writeBytesToFile(target, bytes);
      imported++;
    } catch (e) {
      Logger.warn('导入字体失败: ' + uri);
    }
  }
  return imported;
}
