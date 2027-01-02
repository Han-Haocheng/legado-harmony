// 上游 io.legado.app.help.book.BookHelp 的批次 1 转写（Kotlin -> ArkTS）。
//
// 覆盖范围（上游行号）：
//   1011-1027  formatBookName / formatBookAuthor
//   1029-1031  jaccardSimilarity（org.apache.commons.text.similarity.JaccardSimilarity 等价实现）
//   1033-1083  getDurChapter(Int, String?, List<BookChapter>, Int)
//   1085-1092  getDurChapter(Book, List<BookChapter>)     -> getDurChapterForBook（参数化形式）
//   1094-1145  chapterNamePattern1/2、regexA、getChapterNum、regexOther、regexB、regexC、getPureChapterName
// 依赖转写：AppPattern.nameRegex/authorRegex、StringUtils（utils/StringUtils.ets 的 canonical）。
//
// 保真约束：同分支顺序、同默认值、同常量（0.96 / 正负 10 / 0）。上游 List<BookChapter> 只读 title，
// 因此这里收 string[]（标题数组），调用方 map 一次。golden 见 .refs/bookhelp-case/batch1/（220 场景 1053 页）。
//
// Java -> JS 正则方言（逐条按 JVM 实测语义改写，证据见 batch1/ab/ 与 README）：
//   1. Java \s = [ \t\n\x0B\f\r]；JS \s 另含 U+00A0/U+3000/U+2028 等 —— 显式展开。
//   2. Java . 不匹配 \n \r \u0085 \u2028 \u2029（实测 \u000B 与 \f 是匹配的）—— 显式展开成取反字符类。
//   3. Java $ 没有 MULTILINE 时也匹配「末尾行终止符之前」（实测 Regex("a$") 命中 "a\n"），
//      JS $ 只认输入末尾 —— JAVA_END 复刻。
//   4. Kotlin 的 replace(Regex, "") 是全局替换 —— 对应正则都带 g。
//   5. Kotlin trim { it <= ' ' } 只裁 code <= 32 的字符；JS trim() 会裁 U+00A0/U+3000 —— 手写 trimLow。
//   6. 上游 regexOther 的 \u20000-\u2A6DF 是「五位」转义，Java 实际读成 \u2000 加字面量 0，
//      于是真正的字符类是「除 0x30..0x2EBE 外都剔除」。这是上游真实行为（golden 已固化），照抄、不要"修好"。

import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookSource } from '../../data/entities/BookSource';
import { StringUtils } from '../../utils/StringUtils';
import { fileIo as fs } from '@kit.CoreFileKit';
import { connection } from '@kit.NetworkKit';
import { image } from '@kit.ImageKit';
import { AppPattern } from '../../constant/AppPattern';
import { BookImageFileStore } from './BookImageFileStore';
import { isChapterImageCacheComplete as chapterImageCacheComplete } from './ChapterImageCache';
import { ContentProcessor } from './ContentProcessor';
import { countReadableTextLength } from '../../utils/HtmlFormatter';
import { md5Encode16 } from '../../utils/MD5Utils';
import { UrlUtil } from '../../utils/UrlUtil';
import { getAbsoluteURL } from '../../utils/NetworkUtils';
import { FileUtils } from '../../utils/FileUtils';
import { isEpub, isLocal, isLocalTxt, isOnLineTxt } from './BookExtensions';
import { LocalBook } from '../../model/localBook/LocalBook';
import { Logger } from '../../utils/AppLog';
import { EncoderUtils, BASE64_DEFAULT } from '../../utils/EncoderUtils';
import { utf8Encode } from '../../utils/Charsets';
import { AnalyzeUrl } from '../../model/analyzeRule/AnalyzeUrl';
import { ImageUtils } from '../../utils/ImageUtils';
import { StrResponse } from '../http/StrResponse';

// ===========================================================================
// 1. JaccardSimilarity（commons-text 1.15.0 等价实现）
// ===========================================================================
//
// 依据（.refs/bookhelp-case/batch1/ab/jaccard-ab.txt）：
//   - javap -p -c 反查 commons-text 1.15.0（= gradle/libs.versions.toml 的 commonsText 版本）：
//     两侧 length 都为 0 -> 1.0；仅一侧为 0 -> 0.0；否则
//       union = left ∪ right，intersection = |left| + |right| - |union|，返回 1.0 * intersection / |union|。
//     全程没有 Math.round —— 1.15.0 与 1.10.0 都没有两位四舍五入。
//   - 真 jar 实测（1809 对语料，逐位比对）：与新实现 IDENTICAL；
//     25/26 -> 0.9615384615384616（不是 0.96），0.96 阈值对这种差异敏感。
//   - 元素粒度：StringSimilarityInput.at(i) 返回 Character，即 UTF-16 code unit。
//     必须按 charCodeAt 迭代，不能用 [...str]（按码点迭代会把补充平面字符合成一个元素）。

export class JaccardSimilarity {
  apply(left: string, right: string): number {
    const leftLength: number = left.length;
    const rightLength: number = right.length;
    if (leftLength === 0 && rightLength === 0) {
      return 1.0;
    }
    if (leftLength === 0 || rightLength === 0) {
      return 0.0;
    }
    const leftSet: Set<number> = new Set<number>();
    for (let i: number = 0; i < leftLength; i++) {
      leftSet.add(left.charCodeAt(i));
    }
    const rightSet: Set<number> = new Set<number>();
    for (let i: number = 0; i < rightLength; i++) {
      rightSet.add(right.charCodeAt(i));
    }
    const unionSet: Set<number> = new Set<number>(leftSet);
    rightSet.forEach((code: number): void => {
      unionSet.add(code);
    });
    const intersection: number = leftSet.size + rightSet.size - unionSet.size;
    return 1.0 * intersection / unionSet.size;
  }
}

// 2. StringUtils（fullToHalf / chineseNumToInt / stringToInt / chnMap）已收口到 utils/StringUtils.ets（§5.1 替换即删除）

// ===========================================================================
// 3. AppPattern 的两条正则（上游 AppPattern.kt 35-36 行）
// ===========================================================================

const JAVA_WS: string = '[ \t\n\u000B\f\r]';
const JAVA_NON_WS: string = '[^ \t\n\u000B\f\r]';
const JAVA_ANY_NO_LINE_TERM: string = '[^\n\r\u0085\u2028\u2029]';
/** Java $ 的等价断言：输入末尾，或末尾行终止符之前。 */
const JAVA_END: string = '(?=$|(?:\r\n|[\n\r\u0085\u2028\u2029])$)';
const CHAPTER_NUM: string = '[\\d零〇一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]';

/** 上游：val nameRegex = Regex("\\s+作\\s*者.*|\\s+\\S+\\s+著") */
const nameRegex: RegExp = new RegExp(
  JAVA_WS + '+作' + JAVA_WS + '*者' + JAVA_ANY_NO_LINE_TERM + '*|' +
    JAVA_WS + '+' + JAVA_NON_WS + '+' + JAVA_WS + '+著',
  'g'
);

/** 上游：val authorRegex = Regex("^\\s*作\\s*者[:：\\s]+|\\s+著") */
const authorRegex: RegExp = new RegExp(
  '^' + JAVA_WS + '*作' + JAVA_WS + '*者[:：' + JAVA_WS.substring(1, JAVA_WS.length - 1) + ']+|' +
    JAVA_WS + '+著',
  'g'
);

/** 上游字符串里含有 $ 的正则：逐个字符替换成 JAVA_END（避开 String.replace 的 $ 转义语义）。 */
function withJavaEnd(source: string): string {
  let out: string = '';
  for (let i: number = 0; i < source.length; i++) {
    const ch: string = source.charAt(i);
    out += ch === '$' ? JAVA_END : ch;
  }
  return out;
}

// ===========================================================================
// 3.5 内容 / 图片缓存批（上游 BookHelp.kt:229-990）的模块级状态与文件/图探测边界
// ===========================================================================
//
// 平台边界（平台替身，档 4；登记见 docs/known-deviations.md「BookHelp 内容/图片缓存批」）：
//   - java.io.File -> 路径 string + @kit.CoreFileKit fileIo（与 BookImageFileStore.ets 同口径）；
//   - imageFiles = BookImageFileStore(validate = checkImage)：ImageKit 同步尺寸探测 + SVG 宽高解析；
//   - AnalyzeUrl.getInputStreamAwait/getResponseAwait -> getStrResponseAwait() + raw.body.bytes()；
//     data: URI 在本文件 Base64 解码；ProgressResponseBody 只影响进度回调，不进 golden 语义；
//   - appDb.bookChapterDao.update / updateOffsets / getChapterList、ReadSettings.tocCountWords、
//     DownloadCacheSettings.threadCount、EventBus SAVE_CONTENT、BookHelp.cachePath 走注入点
//     （setCachePath / setContentSinks；di/AppModule 待接线）；
//   - onEachParallel(concurrency) -> 串行遍历：失败数与落盘结果一致，onProgress 顺序固定 0..total；
//   - TextFile.clear()：产品 TextFile 无静态缓存（TxtFileAdapter 持有单实例缓存），本批不调用。

const CACHE_IMAGE_FOLDER_NAME: string = 'images';

let cachePathValue: string = '';
let chapterUpdateSink: (chapter: BookChapter) => void = (_chapter: BookChapter): void => {};
let chapterOffsetsSink: (bookUrl: string, index: number, diff: number) => void =
  (_bookUrl: string, _index: number, _diff: number): void => {};
let contentSavedSink: (book: Book, chapter: BookChapter) => void =
  (_book: Book, _chapter: BookChapter): void => {};
let tocCountWordsProvider: () => boolean = (): boolean => true;
let threadCountProvider: () => number = (): number => 16;
let chapterListProvider: (bookUrl: string) => Promise<BookChapter[]> =
  (_bookUrl: string): Promise<BookChapter[]> => Promise.resolve([]);

/** BookHelp 内容缓存批的组合根注入面（未注入时取与上游默认设置一致的值） */
export interface BookHelpContentSinks {
  updateChapter: (chapter: BookChapter) => void;
  updateOffsets: (bookUrl: string, index: number, diff: number) => void;
  postSaveContent: (book: Book, chapter: BookChapter) => void;
  tocCountWords: () => boolean;
  threadCount: () => number;
  chapterList: (bookUrl: string) => Promise<BookChapter[]>;
}

/** 上游 androidx.collection.LruCache(256)（访问序）+ getImage 的章节原图定位缓存 */
class LocatedImageCache {
  private readonly maxSize: number = 256;
  private readonly entries: Map<string, string> = new Map<string, string>();

  get(key: string): string | undefined {
    const value: string | undefined = this.entries.get(key);
    if (value === undefined) {
      return undefined;
    }
    this.entries.delete(key);
    this.entries.set(key, value);
    return value;
  }

  put(key: string, value: string): void {
    this.entries.delete(key);
    this.entries.set(key, value);
    while (this.entries.size > this.maxSize) {
      let oldestKey: string = '';
      this.entries.forEach((_value: string, keyIt: string): void => {
        if (oldestKey.length === 0) {
          oldestKey = keyIt;
        }
      });
      if (oldestKey.length === 0) {
        break;
      }
      this.entries.delete(oldestKey);
    }
  }

  remove(key: string): void {
    this.entries.delete(key);
  }
}

const locatedChapterImages: LocatedImageCache = new LocatedImageCache();

function existsPath(path: string): boolean {
  try {
    fs.accessSync(path);
    return true;
  } catch (e) {
    return false;
  }
}

function isFilePath(path: string): boolean {
  try {
    return fs.statSync(path).isFile();
  } catch (e) {
    return false;
  }
}

function isDirPath(path: string): boolean {
  try {
    return fs.statSync(path).isDirectory();
  } catch (e) {
    return false;
  }
}

function readTextUtf8(file: string): string {
  return fs.readTextSync(file, { encoding: 'utf-8' });
}

function writeTextUtf8(file: string, content: string): void {
  const f = fs.openSync(file, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
  try {
    fs.writeSync(f.fd, content);
  } finally {
    fs.closeSync(f);
  }
}

function deleteFileQuietly(file: string): void {
  try {
    fs.unlinkSync(file);
  } catch (e) {
    // 不存在即视为已删除（对应 Kotlin File.delete()）
  }
}

function listDirNames(dir: string): string[] {
  try {
    return fs.listFileSync(dir);
  } catch (e) {
    return [];
  }
}

function toArrayBuffer(bytes: Uint8Array): ArrayBuffer {
  const copy: ArrayBuffer = new ArrayBuffer(bytes.length);
  new Uint8Array(copy).set(bytes);
  return copy;
}

function writeBytesAt(fd: number, bytes: Uint8Array, offset: number): void {
  fs.writeSync(fd, toArrayBuffer(bytes), { offset: offset, length: bytes.length });
}

function readBytesAt(fd: number, offset: number, length: number): Uint8Array {
  const buffer: ArrayBuffer = new ArrayBuffer(length);
  const readLen: number = fs.readSync(fd, buffer, { offset: offset, length: length });
  return new Uint8Array(buffer, 0, readLen);
}

function pathOfUri(uri: string): string {
  if (uri.startsWith('file://')) {
    return uri.substring('file://'.length);
  }
  return uri;
}

function trailingNewlines(text: string): string {
  let i: number = text.length - 1;
  while (i >= 0 && (text.charAt(i) === '\n' || text.charAt(i) === '\r')) {
    i--;
  }
  return text.substring(i + 1);
}

function dataUriBytes(url: string): Uint8Array | null {
  if (!url.startsWith('data:')) {
    return null;
  }
  const match: RegExpExecArray | null = /^data:.*?;base64,(.*)/.exec(url);
  if (match === null) {
    return null;
  }
  return EncoderUtils.base64DecodeToByteArray(match[1], BASE64_DEFAULT);
}

function parseSvgAttr(tag: string, name: string): string | null {
  const re: RegExp = new RegExp('\\b' + name + '\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\')');
  const m: RegExpExecArray | null = re.exec(tag);
  if (m === null) {
    return null;
  }
  return m[1] !== undefined ? m[1] : m[2];
}

function svgLength(value: string | null): number {
  if (value === null) {
    return 0;
  }
  const m: RegExpExecArray | null = /^\s*([0-9]+(?:\.[0-9]+)?)/.exec(value);
  if (m === null) {
    return 0;
  }
  const n: number = parseFloat(m[1]);
  if (Number.isNaN(n) || n <= 0) {
    return 0;
  }
  return Math.trunc(n);
}

/** 上游 SvgUtils.getSize 的宽高判据（documentWidth/Height 或 viewBox） */
function svgSize(text: string): number[] | null {
  const lower: string = text.toLowerCase();
  const start: number = lower.indexOf('<svg');
  if (start < 0) {
    return null;
  }
  const end: number = text.indexOf('>', start);
  if (end < 0) {
    return null;
  }
  const tag: string = text.substring(start, end + 1);
  let width: number = svgLength(parseSvgAttr(tag, 'width'));
  let height: number = svgLength(parseSvgAttr(tag, 'height'));
  const viewBox: string | null = parseSvgAttr(tag, 'viewBox');
  if (viewBox !== null) {
    const parts: string[] = viewBox.trim().split(/[\s,]+/);
    if (parts.length === 4) {
      const vbWidth: number = parseFloat(parts[2]);
      const vbHeight: number = parseFloat(parts[3]);
      if (width <= 0 && !Number.isNaN(vbWidth) && vbWidth > 0) {
        width = Math.trunc(vbWidth);
      }
      if (height <= 0 && !Number.isNaN(vbHeight) && vbHeight > 0) {
        height = Math.trunc(vbHeight);
      }
    }
  }
  if (width > 0 && height > 0) {
    return [width, height];
  }
  return null;
}

/** 上游 BookHelp.checkImage：位图宽高 > 0 或 SVG 宽高 > 0 */
function checkImage(file: string): boolean {
  try {
    const source: image.ImageSource = image.createImageSource(file);
    try {
      const info: image.ImageInfo = source.getImageInfoSync();
      if (info.size.width > 0 && info.size.height > 0) {
        return true;
      }
    } finally {
      source.release().then((): void => {}, (): void => {});
    }
  } catch (e) {
    // 非位图（如 SVG）走下面的 SVG 宽高探测
  }
  try {
    const text: string = readTextUtf8(file);
    return svgSize(text) !== null;
  } catch (e) {
    return false;
  }
}

/** 上游 appCtx.isWifiConnect（只认 WIFI 承载） */
function isWifiConnect(): boolean {
  try {
    const network: connection.NetHandle = connection.getDefaultNetSync();
    if (network === null || network === undefined || network.netId === 0) {
      return false;
    }
    const caps: connection.NetCapabilities = connection.getNetCapabilitiesSync(network);
    if (caps === null || caps === undefined) {
      return false;
    }
    const types: connection.NetBearType[] = caps.bearerTypes;
    for (let i: number = 0; i < types.length; i++) {
      if (types[i] === connection.NetBearType.BEARER_WIFI) {
        return true;
      }
    }
    return false;
  } catch (e) {
    return false;
  }
}

const imageFiles: BookImageFileStore = new BookImageFileStore(checkImage);

// ===========================================================================
// 4. BookHelp 切片
// ===========================================================================

/** 上游 1094-1099 */
const chapterNamePattern1: RegExp = new RegExp(
  JAVA_ANY_NO_LINE_TERM + '*?第(' + CHAPTER_NUM + '+)[章节篇回集话]'
);

/** 上游 1101-1105 */
const chapterNamePattern2: RegExp = new RegExp(
  '^(?:' + CHAPTER_NUM + '+[,:、])*(' + CHAPTER_NUM + '+)(?:[,:、]|\\.[^\\d])'
);

/** 上游 1107-1109 */
const regexA: RegExp = new RegExp(JAVA_WS, 'g');

/**
 * 上游 1122-1127：所有非字母数字中日韩文字 CJK区+扩展A-F区。
 * 见文件头第 6 条：上游的五位转义在 Java 里退化成 0x30..0x2EBE 区间，这里保持同一字符类文本。
 */
const regexOther: RegExp = new RegExp(
  '[^\\w\\u4E00-\\u9FEF〇\\u3400-\\u4DBF\\u20000-\\u2A6DF\\u2A700-\\u2EBEF]',
  'g'
);

/** 上游 1129-1132：章节序号，排除处于结尾的状况，避免将章节名替换为空字串 */
const regexB: RegExp = new RegExp(
  withJavaEnd(
    '^' + JAVA_ANY_NO_LINE_TERM + '*?第(?:' + CHAPTER_NUM + '+)[章节篇回集话](?!$)|' +
      '^(?:' + CHAPTER_NUM + '+[,:、])*(?:' + CHAPTER_NUM + '+)(?:[,:、](?!$)|\\.(?=[^\\d]))'
  ),
  'g'
);

/** 上游 1134-1137：前后附加内容，整个章节名都在括号中时只剔除首尾括号，避免将章节名替换为空字串 */
const regexC: RegExp = new RegExp(
  withJavaEnd(
    '(?!^)(?:[〖【《〔\\[{(][^〖【《〔\\[{()〕》》】〗\\]}]+)?[)〕》》】〗\\]}]$|' +
      '^[〖【《〔\\[{(](?:[^〖【《〔\\[{()〕》》】〗\\]}]+[〕》》】〗\\]}])?(?!$)'
  ),
  'g'
);

/** 上游 1029-1031 */
export const jaccardSimilarity: JaccardSimilarity = new JaccardSimilarity();

/** Kotlin trim { it <= ' ' } */
function trimLow(text: string): string {
  let start: number = 0;
  let end: number = text.length;
  while (start < end && text.charCodeAt(start) <= 32) {
    start++;
  }
  while (end > start && text.charCodeAt(end - 1) <= 32) {
    end--;
  }
  return text.substring(start, end);
}

/** 上游 1011-1018：格式化书名（去掉「作者：…」「某某 著」尾巴并裁掉首尾 code<=32 的字符）。 */
function formatBookName(name: string): string {
  return trimLow(name.replace(nameRegex, ''));
}

/** 上游 1020-1027：格式化作者。 */
function formatBookAuthor(author: string): string {
  return trimLow(author.replace(authorRegex, ''));
}

/** 上游 1111-1120：从章节名解析章节序号，解析不到返回 -1。 */
function getChapterNum(chapterName: string | null): number {
  if (chapterName === null) {
    return -1;
  }
  const chapterName1: string = StringUtils.fullToHalf(chapterName).replace(regexA, '');
  const matched1: RegExpExecArray | null = chapterNamePattern1.exec(chapterName1);
  const matched2: RegExpExecArray | null = matched1 === null ? chapterNamePattern2.exec(chapterName1) : null;
  const digits: string | null = matched1 !== null ? matched1[1] : (matched2 !== null ? matched2[1] : null);
  return StringUtils.stringToInt(digits === null ? '-1' : digits);
}

/** 上游 1139-1145：取纯章节名（去序号、去括号附加内容、去标点）。 */
function getPureChapterName(chapterName: string | null): string {
  if (chapterName === null) {
    return '';
  }
  return StringUtils.fullToHalf(chapterName)
    .replace(regexA, '')
    .replace(regexB, '')
    .replace(regexC, '')
    .replace(regexOther, '');
}

/** getDurChapter 的落点与「是否由标题/序号匹配得出」。 */
class ChapterLocate {
  /** 落点 index（与上游返回值逐位一致） */
  index: number = 0;
  /** 上游 return 分支的条件：nameSim > 0.96 || abs(newNum - oldChapterNum) < 1 */
  matched: boolean = false;
}

/**
 * 上游 1033-1083 的方法体。上游末尾写作 if (cond) newIndex else fallback，
 * 这里拆成 matched = cond 与 index = 二选一，两者等价，index 与上游逐位相同。
 */
function locateChapter(
  oldDurChapterIndex: number,
  oldDurChapterName: string | null,
  newChapterTitles: string[],
  oldChapterListSize: number = 0
): ChapterLocate {
  const outcome: ChapterLocate = new ChapterLocate();
  if (oldDurChapterIndex <= 0) {
    outcome.index = 0;
    outcome.matched = true;
    return outcome;
  }
  if (newChapterTitles.length === 0) {
    outcome.index = oldDurChapterIndex;
    outcome.matched = true;
    return outcome;
  }
  const oldChapterNum: number = getChapterNum(oldDurChapterName);
  const oldName: string = getPureChapterName(oldDurChapterName);
  const newChapterSize: number = newChapterTitles.length;
  // 上游 Kotlin Int 语义：乘法/减法按 32 位回绕，除法向零截断。
  const durIndex: number = oldChapterListSize === 0
    ? oldDurChapterIndex
    : (Math.imul(oldDurChapterIndex, oldChapterListSize) / newChapterSize) | 0;
  const min: number = Math.max(0, Math.min(oldDurChapterIndex, durIndex) - 10);
  const max: number = Math.min(newChapterSize - 1, Math.max(oldDurChapterIndex, durIndex) + 10);
  let nameSim: number = 0.0;
  let newIndex: number = 0;
  let newNum: number = 0;
  if (oldName.length > 0) {
    for (let i: number = min; i <= max; i++) {
      const newName: string = getPureChapterName(newChapterTitles[i]);
      const temp: number = jaccardSimilarity.apply(oldName, newName);
      if (temp > nameSim) {
        nameSim = temp;
        newIndex = i;
      }
    }
  }
  if (nameSim < 0.96 && oldChapterNum > 0) {
    for (let i: number = min; i <= max; i++) {
      const temp: number = getChapterNum(newChapterTitles[i]);
      if (temp === oldChapterNum) {
        newNum = temp;
        newIndex = i;
        break;
      } else if (Math.abs((temp - oldChapterNum) | 0) < Math.abs((newNum - oldChapterNum) | 0)) {
        newNum = temp;
        newIndex = i;
      }
    }
  }
  outcome.matched = nameSim > 0.96 || Math.abs((newNum - oldChapterNum) | 0) < 1;
  outcome.index = outcome.matched
    ? newIndex
    : Math.min(Math.max(0, newChapterSize - 1), oldDurChapterIndex);
  return outcome;
}

/** 上游 1033-1083（原签名，返回落点 index）。 */
function getDurChapter(
  oldDurChapterIndex: number,
  oldDurChapterName: string | null,
  newChapterTitles: string[],
  oldChapterListSize: number = 0
): number {
  return locateChapter(oldDurChapterIndex, oldDurChapterName, newChapterTitles, oldChapterListSize).index;
}

/** 上游 1085-1092 重载的参数化形式（上游读 oldBook.durChapterIndex / durChapterTitle / totalChapterNum）。 */
function getDurChapterForBook(
  durChapterIndex: number,
  durChapterTitle: string | null,
  totalChapterNum: number,
  newChapterTitles: string[]
): number {
  return getDurChapter(durChapterIndex, durChapterTitle, newChapterTitles, totalChapterNum);
}

/**
 * 鸿蒙端集成钩子（非上游函数）：把上游结果映射成「旧契约」——
 * 命中返回新 index，未命中返回 -1，供 pages/Index.ets 保留「按标题重定位 / 未找到 / 越界收敛」三条提示。
 *
 * 规则：
 *   - 旧标题为空：没有可用于重定位的信息，返回 -1（与原手写版一致）；
 *   - 其余：上游 matched 为真返回 index，否则 -1。
 */
function relocateChapterIndex(
  oldDurChapterIndex: number,
  oldDurChapterName: string | null,
  newChapterTitles: string[],
  oldChapterListSize: number = 0
): number {
  if (oldDurChapterName === null || oldDurChapterName.length === 0) {
    return -1;
  }
  const outcome: ChapterLocate = locateChapter(oldDurChapterIndex, oldDurChapterName, newChapterTitles, oldChapterListSize);
  return outcome.matched ? outcome.index : -1;
}

// ===========================================================================
// 5. 按书缓存目录边界（合并自 service/localBook/import/BookHelp.ets）
// ===========================================================================
//
// 上游 BookHelp.clearCache(book)（BookHelp.kt:123-126）与 updateCacheFolder(oldBook, newBook)
// （BookHelp.kt:135-157）操作的是 <book_cache>/<书目录>（鸿蒙端缓存根 =
// filesDir + '/book_cache'，见 di/AppModule.ets）。本层是 help，不能反向依赖 data/，
// 所以保留成可注入的 sink；**真实现由组合根 di/AppModule.init 注入**
// （BookCacheMaintenanceRepository.clearBookCacheDir / moveBookCacheDir），
// 调用方 LocalBook / ChangeSourceUseCase / BookImportRepository 等无需感知。
//
// 历史坑（2026-12-01 修）：本文件默认空实现、而唯一注册点
// service/localBook/import/ImportPlatform.ets 注册的也是空 lambda，于是删书与换源都
// 「报成功但磁盘不降」；该注册点已删除（它还会覆盖组合根注入的真实现）。
// 合并前这两条边界和 formatBookName/formatBookAuthor 一起在 service/localBook/import/BookHelp.ets，
// 与本文件是同一上游文件的两份声明（同名 class BookHelp），批 4 收进这里。

let clearCacheSink: (book: Book) => void = (_book: Book): void => {};
let updateCacheFolderSink: (oldBook: Book, newBook: Book) => void =
  (_oldBook: Book, _newBook: Book): void => {};

/**
 * 上游 help/book/BookHelp.kt 的 object BookHelp -> ArkTS 静态类。
 *
 * 调用形态与上游逐字对应：BookHelp.getDurChapter(...) / BookHelp.formatBookName(...)。
 * 上游 private 的 getChapterNum / getPureChapterName 保持文件内可见（不导出）；
 * 本端自造的 ChapterLocate / locateChapter 属实现细节，同样不导出。
 *
 * 本端独有：relocateChapterIndex 是鸿蒙端集成钩子（不属上游），
 * 把「是否按标题重定位成功」映射成 index / -1 供 pages/Index.ets 使用，一并收进本类。
 */
export class BookHelp {
  /**
   * 边界：上游 BookHelp.clearCache / updateCacheFolder 的平台实现注入点。
   * 默认空实现只用于「组合根还没跑」的极端场景；正常启动后由 di/AppModule.init 覆盖成
   * BookCacheMaintenanceRepository.clearBookCacheDir / moveBookCacheDir。
   */
  static setSinks(
    clearCache: (book: Book) => void,
    updateCacheFolder: (oldBook: Book, newBook: Book) => void,
  ): void {
    clearCacheSink = clearCache;
    updateCacheFolderSink = updateCacheFolder;
  }

  /** 上游 BookHelp.clearCache(book) */
  static clearCache(book: Book): void {
    clearCacheSink(book);
  }

  /** 上游 BookHelp.updateCacheFolder(oldBook, newBook) */
  static updateCacheFolder(oldBook: Book, newBook: Book): void {
    updateCacheFolderSink(oldBook, newBook);
  }

  /** 上游 1011-1018 */
  static formatBookName(name: string): string {
    return formatBookName(name);
  }

  /** 上游 1020-1027 */
  static formatBookAuthor(author: string): string {
    return formatBookAuthor(author);
  }

  /** 上游 1033-1083（Int 重载） */
  static getDurChapter(
    oldDurChapterIndex: number,
    oldDurChapterName: string | null,
    newChapterTitles: string[],
    oldChapterListSize: number = 0
  ): number {
    return getDurChapter(oldDurChapterIndex, oldDurChapterName, newChapterTitles, oldChapterListSize);
  }

  /** 上游 1085-1092（Book 重载）：只读 durChapterIndex / durChapterTitle / totalChapterNum */
  static getDurChapterForBook(
    durChapterIndex: number,
    durChapterTitle: string | null,
    totalChapterNum: number,
    newChapterTitles: string[]
  ): number {
    return getDurChapterForBook(durChapterIndex, durChapterTitle, totalChapterNum, newChapterTitles);
  }

  /** 本端独有：命中返回新 index，未命中返回 -1 */
  static relocateChapterIndex(
    oldDurChapterIndex: number,
    oldDurChapterName: string | null,
    newChapterTitles: string[],
    oldChapterListSize: number = 0
  ): number {
    return relocateChapterIndex(oldDurChapterIndex, oldDurChapterName, newChapterTitles, oldChapterListSize);
  }

  // -------------------------------------------------------------------------
  // 6. 内容 / 图片缓存批（上游 BookHelp.kt:229-990）
  // -------------------------------------------------------------------------

  /** 上游 BookHelp.cachePath（注入值 = <filesDir>/book_cache；C 类根见 docs/known-deviations.md） */
  static get cachePath(): string {
    return cachePathValue;
  }

  /** 组合根注入缓存根（di/AppModule 待接线） */
  static setCachePath(path: string): void {
    cachePathValue = path;
  }

  /** 组合根注入 DAO / 设置 / 事件 sink（di/AppModule 待接线） */
  static setContentSinks(sinks: BookHelpContentSinks): void {
    chapterUpdateSink = sinks.updateChapter;
    chapterOffsetsSink = sinks.updateOffsets;
    contentSavedSink = sinks.postSaveContent;
    tocCountWordsProvider = sinks.tocCountWords;
    threadCountProvider = sinks.threadCount;
    chapterListProvider = sinks.chapterList;
  }

  private static requireCachePath(): string {
    if (cachePathValue.length === 0) {
      throw new Error('BookHelp.cachePath 未注入：di/AppModule 待接线（见 docs/known-deviations.md「BookHelp 内容/图片缓存批」）');
    }
    return cachePathValue;
  }

  /** 上游 229-243 saveContent */
  static saveContent(bookSource: BookSource, book: Book, bookChapter: BookChapter, content: string): void {
    try {
      BookHelp.saveText(book, bookChapter, content);
      // 上游 //saveImages(bookSource, book, bookChapter, content) 保持注释状态
      contentSavedSink(book, bookChapter);
    } catch (e) {
      const message: string = (e as Error).message;
      Logger.warn('保存正文失败 ' + book.name + ' ' + bookChapter.title + '\n' + message);
    }
  }

  /** 上游 245-279 saveText */
  static saveText(book: Book, bookChapter: BookChapter, content: string, saveToSource: boolean = false,
    notifyContentChange: boolean = true): void {
    if (content.length === 0) {
      return;
    }
    if (isLocalTxt(book) && saveToSource) {
      try {
        BookHelp.saveToLocalTxt(book, bookChapter, content);
        // 上游 TextFile.clear()：产品 TextFile 无静态缓存（见文件头平台边界）
      } catch (e) {
        const message: string = (e as Error).message;
        Logger.warn('修改本地TXT失败: ' + message);
      }
    }
    // 保存阅读缓存文本(.nb)
    const file: string = BookHelp.getChapterContentFile(book, bookChapter);
    const parent: string = FileUtils.parentOf(file);
    if (parent.length > 0) {
      FileUtils.createFolderIfNotExist(parent);
    }
    writeTextUtf8(file, content);
    if (notifyContentChange) {
      ContentProcessor.invalidateSemanticContent(book.bookUrl, bookChapter.index);
    }
    if (isOnLineTxt(book) && tocCountWordsProvider()) {
      // 正文里携带的 <img src="data:base64">、内联 SVG 等富文本源码不计入字数
      const readableLength: number = countReadableTextLength(content);
      const wordCount: string = StringUtils.wordCountFormat(readableLength);
      bookChapter.wordCount = wordCount;
      chapterUpdateSink(bookChapter);
    }
  }

  /** 上游 287-353 saveToLocalTxt（UTF-8 字符集；非 UTF-8 显式抛错，见 known-deviations） */
  private static saveToLocalTxt(book: Book, bookChapter: BookChapter, content: string): void {
    const start: number | null = bookChapter.start;
    const end: number | null = bookChapter.end;
    if (start === null || end === null) {
      return;
    }
    const charset = book.fileCharset();
    if (charset.name !== 'UTF-8' && charset.name !== 'UTF8') {
      throw new Error('saveToLocalTxt 仅支持 UTF-8 编码（产品 CharsetCodec 无 GBK 编码器）: ' + charset.name);
    }
    const path: string = pathOfUri(book.bookUrl);
    const oldTitle: string = bookChapter.title;
    const fd = fs.openSync(path, fs.OpenMode.READ_WRITE);
    try {
      const totalLength: number = fs.statSync(path).size;
      const oldLength: number = end - start;
      const readLen: number = oldLength > 32 ? 32 : oldLength;
      let gap: string = '';
      if (readLen > 0) {
        const lastBytes: Uint8Array = readBytesAt(fd.fd, end - readLen, readLen);
        const lastString: string = charset.decode(lastBytes);
        gap = trailingNewlines(lastString);
      }
      const newContent: string = oldTitle + '\n' + content + gap;
      const newBytes: Uint8Array = utf8Encode(newContent);
      const diff: number = newBytes.length - oldLength;
      if (diff !== 0) {
        const remaining: number = totalLength - end;
        if (remaining > 0) {
          const bufferSize: number = 1024 * 1024;
          let pos: number = totalLength;
          while (pos > end) {
            const readSize: number = (pos - end > bufferSize) ? bufferSize : (pos - end);
            const bytes: Uint8Array = readBytesAt(fd.fd, pos - readSize, readSize);
            writeBytesAt(fd.fd, bytes, pos - readSize + diff);
            pos -= readSize;
          }
        }
        if (diff < 0) {
          fs.truncateSync(fd.fd, totalLength + diff);
        }
      }
      writeBytesAt(fd.fd, newBytes, start);
      // 更新数据库中的偏移量
      if (diff !== 0) {
        chapterOffsetsSink(book.bookUrl, bookChapter.index, diff);
      }
      bookChapter.end = start + newBytes.length;
      chapterUpdateSink(bookChapter);
    } finally {
      fs.closeSync(fd);
    }
  }

  /** 上游 355-360 flowImages（Flow<String> -> string[]） */
  static flowImages(bookChapter: BookChapter, content: string): string[] {
    const result: string[] = [];
    const pattern: RegExp = new RegExp(AppPattern.imgPattern.source, 'g');
    let match: RegExpExecArray | null = pattern.exec(content);
    while (match !== null) {
      const src: string = match[1] !== undefined ? match[1] : '';
      if (src.length > 0) {
        result.push(getAbsoluteURL(bookChapter.url, src));
      }
      if (match[0].length === 0) {
        pattern.lastIndex++;
      }
      match = pattern.exec(content);
    }
    return result;
  }

  /** 上游 362-369 countImagesInContent */
  static countImagesInContent(bookChapter: BookChapter, content: string): number {
    let count: number = 0;
    const pattern: RegExp = new RegExp(AppPattern.imgPattern.source, 'g');
    let match: RegExpExecArray | null = pattern.exec(content);
    while (match !== null) {
      const src: string = match[1] !== undefined ? match[1] : '';
      if (src.length > 0) {
        count++;
      }
      if (match[0].length === 0) {
        pattern.lastIndex++;
      }
      match = pattern.exec(content);
    }
    return count;
  }

  /** 上游 371-381 hasExplicitImageContent（BookCachePort） */
  static hasExplicitImageContent(book: Book, bookChapter: BookChapter): boolean {
    if (!BookHelp.hasContent(book, bookChapter)) {
      return false;
    }
    let complete: boolean = true;
    const chapterKey: string = bookChapter.index.toString() + '.' + md5Encode16(bookChapter.url);
    BookHelp.forEachImageSrc(book, bookChapter, (src: string): void => {
      const image: string = BookHelp.getImageForChapter(book, bookChapter, src);
      if (!imageFiles.hasDownloadChapter(image, chapterKey) || !imageFiles.isValid(image)) {
        complete = false;
      }
    });
    return complete;
  }

  /** 上游 383-414 saveImages（BookCachePort；返回失败数，0 表示全部成功或无需下载） */
  static async saveImages(bookSource: BookSource, book: Book, bookChapter: BookChapter, content: string,
    concurrency: number = threadCountProvider(),
    onProgress: ((completed: number, total: number) => Promise<void>) | null = null,
    explicitDownload: boolean = false): Promise<number> {
    // 上游 onEachParallel(concurrency)；本端串行（见文件头平台边界）
    const imageUrls: string[] = BookHelp.flowImages(bookChapter, content);
    const total: number = imageUrls.length;
    if (onProgress !== null) {
      await onProgress(0, total);
    }
    if (total === 0) {
      return 0;
    }
    let completed: number = 0;
    let failures: number = 0;
    const explicitChapter: string | null = explicitDownload
      ? bookChapter.index.toString() + '.' + md5Encode16(bookChapter.url)
      : null;
    for (let i: number = 0; i < imageUrls.length; i++) {
      const ok: boolean = await BookHelp.saveImage(bookSource, book, imageUrls[i], bookChapter,
        false, false, (): void => {}, explicitChapter);
      if (!ok) {
        failures++;
      }
      completed++;
      if (onProgress !== null) {
        await onProgress(completed, total);
      }
    }
    return failures;
  }

  /** 上游 416-435 saveImage */
  static async saveImage(bookSource: BookSource | null, book: Book, src: string,
    chapter: BookChapter | null = null, onlineOnly: boolean = false, loadOnlyWifi: boolean = false,
    onDownload: () => void = (): void => {},
    explicitDownloadChapter: string | null = null): Promise<boolean> {
    const image: string = chapter !== null
      ? BookHelp.getImageForChapter(book, chapter, src)
      : BookHelp.getImage(book, src);
    const chapterTitle: string | null = chapter !== null ? chapter.title : null;
    return await BookHelp.saveImageFile(bookSource, book, src, image, chapterTitle, onlineOnly, loadOnlyWifi,
      onDownload, explicitDownloadChapter, false);
  }

  /** 上游 437-462 saveImageFile */
  private static async saveImageFile(bookSource: BookSource | null, book: Book, src: string, image: string,
    chapterTitle: string | null, onlineOnly: boolean, loadOnlyWifi: boolean, onDownload: () => void,
    explicitDownloadChapter: string | null = null, forceRefresh: boolean = false): Promise<boolean> {
    try {
      // 按实际书籍文件串行获取；等待者重新检查有效性，成功时不重复联网
      return await imageFiles.withFileLock(image, async (): Promise<boolean> => {
        if (explicitDownloadChapter !== null) {
          imageFiles.retainDownload(image, explicitDownloadChapter);
        }
        if (!forceRefresh && imageFiles.isValid(image)) {
          if (!onlineOnly) {
            imageFiles.setOnline(image, false);
          }
          imageFiles.touch(image);
          return true;
        }
        onDownload();
        const analyzeUrl: AnalyzeUrl = AnalyzeUrl.create(src, null, null, '', bookSource, null);
        if (onlineOnly && loadOnlyWifi && !isWifiConnect() && !analyzeUrl.urlNoQuery.startsWith('data:')) {
          throw new Error('WiFi not available, loadOnlyWifi enabled');
        }
        // 同文件获取互斥，跨图片并发只遵循书源自身的限流配置
        if (!onlineOnly) {
          imageFiles.setOnline(image, false);
        } else if (!existsPath(image)) {
          imageFiles.setOnline(image, true);
        }
        const bytes: Uint8Array = await BookHelp.fetchImageBytes(analyzeUrl, onlineOnly);
        if (ImageUtils.skipDecode(bookSource, false)) {
          imageFiles.write(image, bytes, (): void => {});
          return true;
        }
        const decoded: Uint8Array | null = ImageUtils.decodeBytes(src, bytes, false, bookSource, book);
        if (decoded === null) {
          Logger.warn(book.name + ' ' + (chapterTitle === null ? '' : chapterTitle) + ' 图片 ' + src + ' 下载失败 解码为空');
          return false;
        }
        imageFiles.write(image, decoded, (): void => {});
        return true;
      });
    } catch (e) {
      const message: string = (e as Error).message;
      Logger.warn(book.name + ' ' + (chapterTitle === null ? '' : chapterTitle) + ' 图片 ' + src + ' 下载失败\n' + message);
      return false;
    }
  }

  /** 上游 imageInputStream：data: URI 本地解码；其余经 AnalyzeUrl 响应体取字节（ProgressResponseBody 不计） */
  private static async fetchImageBytes(analyzeUrl: AnalyzeUrl, reportProgress: boolean): Promise<Uint8Array> {
    const dataBytes: Uint8Array | null = dataUriBytes(analyzeUrl.urlNoQuery);
    if (dataBytes !== null) {
      return dataBytes;
    }
    const response: StrResponse = await analyzeUrl.getStrResponseAwait();
    if (reportProgress && !response.raw.isSuccessful()) {
      throw new Error('HTTP ' + response.raw.code.toString());
    }
    return response.raw.body.bytes();
  }

  /** 上游 578-596 isChapterImageCacheComplete(book, chapter, failures)（BookCachePort） */
  static isChapterImageCacheComplete(book: Book, bookChapter: BookChapter, failures: number): boolean {
    return chapterImageCacheComplete(failures, failures === 0 && BookHelp.hasImageContent(book, bookChapter));
  }

  /** 上游 624-627 getChapterContentDir：book_cache/<书>/<章节名主体> */
  private static getChapterContentDir(book: Book, bookChapter: BookChapter): string {
    const fileName: string = bookChapter.getFileName();
    const dot: number = fileName.lastIndexOf('.');
    const subject: string = dot >= 0 ? fileName.substring(0, dot) : fileName;
    return FileUtils.getPath(BookHelp.requireCachePath(), [book.getFolderName(), subject]);
  }

  /** 上游 629-635 getChapterContentFile */
  static getChapterContentFile(book: Book, bookChapter: BookChapter, suffix: string = 'nb'): string {
    return FileUtils.getPath(BookHelp.getChapterContentDir(book, bookChapter), [bookChapter.getFileName(suffix)]);
  }

  /** 上游 637-638 legacyChapterContentFile */
  private static legacyChapterContentFile(book: Book, chapter: BookChapter, suffix: string = 'nb'): string {
    return FileUtils.getPath(BookHelp.requireCachePath(), [book.getFolderName(), chapter.getFileName(suffix)]);
  }

  /** 上游 641-644 cachedChapterContentFile：新布局优先，历史缓存保留原位 */
  private static cachedChapterContentFile(book: Book, chapter: BookChapter, suffix: string = 'nb'): string {
    const current: string = BookHelp.getChapterContentFile(book, chapter, suffix);
    if (isFilePath(current)) {
      return current;
    }
    return BookHelp.legacyChapterContentFile(book, chapter, suffix);
  }

  /** 上游 648-666 getImage(book, src)：旧布局优先，否则经 locatedChapterImages 定位于章节子目录（缓存命中复用） */
  static getImage(book: Book, src: string): string {
    const legacy: string = BookHelp.getImageFile(BookHelp.bookImageDir(book), src);
    if (isFilePath(legacy)) {
      return legacy;
    }
    const cached: string | undefined = locatedChapterImages.get(legacy);
    if (cached !== undefined && isFilePath(cached)) {
      return cached;
    }
    const bookDir: string = FileUtils.parentOf(FileUtils.parentOf(legacy));
    const fileName: string = legacy.substring(legacy.lastIndexOf('/') + 1);
    const names: string[] = listDirNames(bookDir);
    let located: string | null = null;
    for (let i: number = 0; i < names.length; i++) {
      const entry: string = bookDir + '/' + names[i];
      if (isDirPath(entry) && names[i] !== CACHE_IMAGE_FOLDER_NAME) {
        const candidate: string = FileUtils.getPath(entry, [CACHE_IMAGE_FOLDER_NAME, fileName]);
        if (isFilePath(candidate)) {
          located = candidate;
          break;
        }
      }
    }
    if (located !== null) {
      locatedChapterImages.put(legacy, located);
      return located;
    }
    // 刷新仅删除原图时沿用原目的地，调用方持有的路径与重下载后的路径保持一致
    if (cached !== undefined && isDirPath(FileUtils.parentOf(cached))) {
      return cached;
    }
    locatedChapterImages.remove(legacy);
    return legacy;
  }

  /** 上游 647-671 getImage(book, bookChapter, src)（ArkTS 无重载：按章名 getImageForChapter） */
  static getImageForChapter(book: Book, bookChapter: BookChapter, src: string): string {
    return BookHelp.chapterImageFile(book, BookHelp.chapterImageDirForChapter(book, bookChapter), src);
  }

  /** 上游 647-662：优先当前章节目录，未命中回退历史布局 */
  private static chapterImageFile(book: Book, dir: string, src: string): string {
    const current: string = BookHelp.getImageFile(dir, src);
    const legacy: string = BookHelp.getImageFile(BookHelp.bookImageDir(book), src);
    if (!isFilePath(current) && isFilePath(legacy)) {
      return legacy;
    }
    return current;
  }

  private static getImageFile(dir: string, src: string): string {
    return FileUtils.getPath(dir, [md5Encode16(src) + '.' + BookHelp.getImageSuffix(src)]);
  }

  private static bookImageDir(book: Book): string {
    return FileUtils.getPath(BookHelp.requireCachePath(), [book.getFolderName(), CACHE_IMAGE_FOLDER_NAME]);
  }

  private static chapterImageDirForChapter(book: Book, bookChapter: BookChapter): string {
    return FileUtils.getPath(BookHelp.getChapterContentDir(book, bookChapter), [CACHE_IMAGE_FOLDER_NAME]);
  }

  private static chapterImageDirForSubject(book: Book, chapterSubject: string): string {
    return FileUtils.getPath(BookHelp.requireCachePath(),
      [book.getFolderName(), chapterSubject, CACHE_IMAGE_FOLDER_NAME]);
  }

  /** 上游 687-690 writeImage(book, src, bytes) */
  static writeImage(book: Book, src: string, bytes: Uint8Array): void {
    imageFiles.write(BookHelp.getImage(book, src), bytes);
  }

  /** 上游 692-696 writeImage(book, bookChapter, src, bytes) */
  static writeImageForChapter(book: Book, bookChapter: BookChapter, src: string, bytes: Uint8Array): void {
    imageFiles.write(BookHelp.getImageForChapter(book, bookChapter, src), bytes);
  }

  /** 上游 698-704 isImageExist */
  static isImageExist(book: Book, src: string): boolean {
    return existsPath(BookHelp.getImage(book, src));
  }

  static isImageExistForChapter(book: Book, bookChapter: BookChapter, src: string): boolean {
    return existsPath(BookHelp.getImageForChapter(book, bookChapter, src));
  }

  /** 上游 706-708 getImageSuffix */
  static getImageSuffix(src: string): string {
    return UrlUtil.getSuffix(src, 'jpg');
  }

  /** 上游 751-770 getChapterFiles */
  static getChapterFiles(book: Book): string[] {
    const fileNames: Set<string> = new Set<string>();
    if (isLocalTxt(book)) {
      return [];
    }
    const bookDir: string = FileUtils.createFolderIfNotExist(
      FileUtils.getPath(BookHelp.requireCachePath(), [book.getFolderName()]));
    const names: string[] = listDirNames(bookDir);
    for (let i: number = 0; i < names.length; i++) {
      const entry: string = bookDir + '/' + names[i];
      if (isDirPath(entry)) {
        const children: string[] = listDirNames(entry);
        for (let j: number = 0; j < children.length; j++) {
          fileNames.add(children[j]);
        }
      } else {
        fileNames.add(names[i]);
      }
    }
    const out: string[] = [];
    fileNames.forEach((name: string): void => {
      out.push(name);
    });
    return out;
  }

  /** 上游 775-779 countCachedChapters（DAO 读走注入的 async provider） */
  static async countCachedChapters(book: Book): Promise<number> {
    const chapters: BookChapter[] = await chapterListProvider(book.bookUrl);
    let count: number = 0;
    for (let i: number = 0; i < chapters.length; i++) {
      if (chapters[i].isVolume || BookHelp.hasContent(book, chapters[i])) {
        count++;
      }
    }
    return count;
  }

  /** 上游 784-787 isChapterCacheComplete */
  static isChapterCacheComplete(book: Book, bookChapter: BookChapter): boolean {
    if (isLocal(book)) {
      return BookHelp.hasContent(book, bookChapter);
    }
    return BookHelp.hasImageFilesCached(book, bookChapter);
  }

  /** 上游 789-797 hasContent（BookCachePort） */
  static hasContent(book: Book, bookChapter: BookChapter): boolean {
    if (isLocalTxt(book) || (bookChapter.isVolume && bookChapter.url.startsWith(bookChapter.title))) {
      return true;
    }
    return isFilePath(BookHelp.cachedChapterContentFile(book, bookChapter));
  }

  /** 上游 802-816 hasImageFilesCached（只查文件存在，不做解码校验） */
  static hasImageFilesCached(book: Book, bookChapter: BookChapter): boolean {
    if (!BookHelp.hasContent(book, bookChapter)) {
      return false;
    }
    let ret: boolean = true;
    BookHelp.forEachImageSrc(book, bookChapter, (src: string): void => {
      if (!BookHelp.isImageExistForChapter(book, bookChapter, src)) {
        ret = false;
      }
    });
    return ret;
  }

  /** 上游 819-829 hasImageContent（BookCachePort；含解码校验） */
  static hasImageContent(book: Book, bookChapter: BookChapter): boolean {
    if (!BookHelp.hasContent(book, bookChapter)) {
      return false;
    }
    let ret: boolean = true;
    BookHelp.forEachImageSrc(book, bookChapter, (src: string): void => {
      if (!imageFiles.isValid(BookHelp.getImageForChapter(book, bookChapter, src))) {
        ret = false;
      }
    });
    return ret;
  }

  /** 上游 831-873 forEachImageSrc(book, bookChapter, action)（inline -> 回调） */
  private static forEachImageSrc(book: Book, bookChapter: BookChapter,
    action: (src: string) => void): void {
    const file: string = BookHelp.cachedChapterContentFile(book, bookChapter);
    if (existsPath(file)) {
      BookHelp.forEachImageSrcInFile(file, (src: string): void => {
        action(getAbsoluteURL(bookChapter.url, src));
      });
      return;
    }
    const content: string | null = BookHelp.getContent(book, bookChapter);
    if (content !== null) {
      const pattern: RegExp = new RegExp(AppPattern.imgPattern.source, 'g');
      let match: RegExpExecArray | null = pattern.exec(content);
      while (match !== null) {
        const src: string = match[1] !== undefined ? match[1] : '';
        if (src.length > 0) {
          action(getAbsoluteURL(bookChapter.url, src));
        }
        if (match[0].length === 0) {
          pattern.lastIndex++;
        }
        match = pattern.exec(content);
      }
    }
  }

  /** 上游 842-858 forEachImageSrc(file, action)：8KB 窗口流式扫 <img src> */
  private static forEachImageSrcInFile(file: string, action: (src: string) => void): void {
    const chunkSize: number = 8192;
    const content: string = readTextUtf8(file);
    let buffer: string = '';
    let pos: number = 0;
    while (pos < content.length) {
      const end: number = Math.min(pos + chunkSize, content.length);
      buffer += content.substring(pos, end);
      pos = end;
      buffer = BookHelp.consumeImageSrcMatches(buffer, action);
      buffer = BookHelp.trimImageScanBuffer(buffer);
    }
    BookHelp.consumeImageSrcMatches(buffer, action);
  }

  /** 上游 860-872 consumeImageSrcMatches */
  private static consumeImageSrcMatches(buffer: string, action: (src: string) => void): string {
    let lastEnd: number = 0;
    const pattern: RegExp = new RegExp(AppPattern.imgPattern.source, 'g');
    let match: RegExpExecArray | null = pattern.exec(buffer);
    while (match !== null) {
      const src: string = match[1] !== undefined ? match[1] : '';
      if (src.length === 0) {
        if (match[0].length === 0) {
          pattern.lastIndex++;
        }
        match = pattern.exec(buffer);
        continue;
      }
      action(src);
      lastEnd = match.index + match[0].length;
      if (match[0].length === 0) {
        pattern.lastIndex++;
      }
      match = pattern.exec(buffer);
    }
    if (lastEnd > 0) {
      return buffer.substring(lastEnd);
    }
    return buffer;
  }

  /** 上游 874-881 trimImageScanBuffer */
  private static trimImageScanBuffer(buffer: string): string {
    const maxBufferSize: number = 16 * 1024;
    if (buffer.length <= maxBufferSize) {
      return buffer;
    }
    const partialImgStart: number = buffer.lastIndexOf('<img');
    const keepFrom: number = partialImgStart >= 0 ? partialImgStart : Math.max(buffer.length - 1024, 0);
    return buffer.substring(keepFrom);
  }

  /** 上游 904-921 getContent（BookCachePort） */
  static getContent(book: Book, bookChapter: BookChapter): string | null {
    const file: string = BookHelp.cachedChapterContentFile(book, bookChapter);
    if (existsPath(file)) {
      const string: string = readTextUtf8(file);
      if (string.length > 0) {
        return string;
      }
      // 过期的空缓存不能被读成「加载失败」：删掉让它重新加载
      deleteFileQuietly(file);
    }
    if (isLocal(book)) {
      const string: string | null = LocalBook.getContent(book, bookChapter);
      if (string !== null && isEpub(book)) {
        BookHelp.saveText(book, bookChapter, string, false, false);
      }
      return string;
    }
    return null;
  }

  /** 上游 923-925 getCachedContentLength */
  static getCachedContentLength(book: Book, bookChapter: BookChapter): number | null {
    const info: CachedContentInfo | null = BookHelp.getCachedContentInfo(book, bookChapter);
    return info === null ? null : info.contentLength;
  }

  /** 上游 930-968 getCachedContentInfo（流式读改整文件读：结果一致，长度按 UTF-16 码元计） */
  static getCachedContentInfo(book: Book, bookChapter: BookChapter): CachedContentInfo | null {
    const file: string = BookHelp.cachedChapterContentFile(book, bookChapter);
    if (!isFilePath(file)) {
      return null;
    }
    try {
      const content: string = readTextUtf8(file);
      const length: number = content.length;
      if (length > 2147483647) {
        return new CachedContentInfo(2147483647, content.substring(0, 1024));
      }
      if (length > 0) {
        const prefix: string = content.substring(0, Math.min(1024, length));
        return new CachedContentInfo(length, prefix);
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  /** 上游 973-985 delContent：删新/旧正文文件 + 删空的章节目录 + 语义缓存失效 */
  static delContent(book: Book, bookChapter: BookChapter): void {
    const file: string = BookHelp.getChapterContentFile(book, bookChapter);
    deleteFileQuietly(file);
    deleteFileQuietly(BookHelp.legacyChapterContentFile(book, bookChapter));
    const parent: string = FileUtils.parentOf(file);
    if (parent.length > 0) {
      try {
        fs.rmdirSync(parent);
      } catch (e) {
        // 非空（章节目录里可能还有图片）删不掉，不误删
      }
    }
    ContentProcessor.invalidateSemanticContent(book.bookUrl, bookChapter.index);
  }
}

/** 上游 BookHelp.CachedContentInfo(contentLength: Int, prefix: String) */
export class CachedContentInfo {
  readonly contentLength: number;
  readonly prefix: string;

  constructor(contentLength: number, prefix: string) {
    this.contentLength = contentLength;
    this.prefix = prefix;
  }
}
