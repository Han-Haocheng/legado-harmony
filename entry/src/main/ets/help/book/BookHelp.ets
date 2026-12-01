// 上游 io.legado.app.help.book.BookHelp 的批次 1 转写（Kotlin -> ArkTS）。
//
// 覆盖范围（上游行号）：
//   1011-1027  formatBookName / formatBookAuthor
//   1029-1031  jaccardSimilarity（org.apache.commons.text.similarity.JaccardSimilarity 等价实现）
//   1033-1083  getDurChapter(Int, String?, List<BookChapter>, Int)
//   1085-1092  getDurChapter(Book, List<BookChapter>)     -> getDurChapterForBook（参数化形式）
//   1094-1145  chapterNamePattern1/2、regexA、getChapterNum、regexOther、regexB、regexC、getPureChapterName
// 依赖转写：AppPattern.nameRegex/authorRegex、StringUtils.fullToHalf/chineseNumToInt/stringToInt/chnMap。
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

// ===========================================================================
// 2. StringUtils（fullToHalf / chineseNumToInt / stringToInt / chnMap）
// ===========================================================================
//
// Kotlin/JVM 与 JS 的真实差异，逐条按 JVM 行为实现：
//   a. 正则 \s 方言：Java \s = [ \t\n\x0B\f\r]，JS \s 含 U+00A0/U+3000 等 —— 显式展开。
//   b. Integer.parseInt 严格解析（可选符号 + 十进制数字，32 位越界抛异常）；
//      JS 的 parseInt/Number 接受 ""、"12abc"、1e3 —— 用正则 + 范围检查复刻。
//   c. Int 算术溢出按 32 位回绕（Math.imul / x|0），Int 除法向零截断。
//   d. ChnMap[ch]!! 的 NullPointerException 必须抛出并让外层 runCatching 吃到 -1。

/** Kotlin NullPointerException 的等价物（对应 !!）。 */
export class NullPointerException extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'NullPointerException';
  }
}

/** Kotlin NumberFormatException（Integer.parseInt 抛这个）。 */
export class NumberFormatException extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'NumberFormatException';
  }
}

/** Int 乘法（32 位回绕）。 */
function mulI(a: number, b: number): number {
  return Math.imul(a, b);
}

/** Int 加法（32 位回绕）。 */
function addI(a: number, b: number): number {
  return (a + b) | 0;
}

/** Int 除法（向零截断）。 */
function intDiv(a: number, b: number): number {
  return (a / b) | 0;
}

/** Kotlin Int 差值（32 位回绕）。 */
function diffI(a: number, b: number): number {
  return (a - b) | 0;
}

/** 上游 StringUtils.chnMap：中文数字表（每次访问新建，这里进程内一次，等价）。 */
function buildChnMap(): Map<number, number> {
  const map: Map<number, number> = new Map<number, number>();
  let cnStr: string = '零一二三四五六七八九十';
  for (let i: number = 0; i <= 10; i++) {
    map.set(cnStr.charCodeAt(i), i);
  }
  cnStr = '〇壹贰叁肆伍陆柒捌玖拾';
  for (let i: number = 0; i <= 10; i++) {
    map.set(cnStr.charCodeAt(i), i);
  }
  map.set('两'.charCodeAt(0), 2);
  map.set('百'.charCodeAt(0), 100);
  map.set('佰'.charCodeAt(0), 100);
  map.set('千'.charCodeAt(0), 1000);
  map.set('仟'.charCodeAt(0), 1000);
  map.set('万'.charCodeAt(0), 10000);
  map.set('亿'.charCodeAt(0), 100000000);
  return map;
}

const CHN_MAP: Map<number, number> = buildChnMap();

/** Kotlin ChnMap[ch]!! —— 缺键抛 NullPointerException。 */
function mustGet(ch: number): number {
  const value: number | undefined = CHN_MAP.get(ch);
  if (value === undefined) {
    throw new NullPointerException('no chn num for code ' + ch);
  }
  return value;
}

/** java.lang.Integer.parseInt 的等价物：严格十进制、32 位范围，越界/非法抛 NumberFormatException。 */
export function javaParseInt(text: string): number {
  if (!/^[+-]?[0-9]+$/.test(text)) {
    throw new NumberFormatException('For input string: "' + text + '"');
  }
  const value: number = Number(text);
  if (value > 2147483647 || value < -2147483648) {
    throw new NumberFormatException('For input string: "' + text + '"');
  }
  return value | 0;
}

/** 上游 StringUtils.fullToHalf：全角（U+FF01..U+FF5E 与 U+3000）转半角。 */
export function fullToHalf(input: string): string {
  let out: string = '';
  for (let i: number = 0; i < input.length; i++) {
    const code: number = input.charCodeAt(i);
    if (code === 12288) {
      out += String.fromCharCode(32);
      continue;
    }
    if (code >= 65281 && code <= 65374) {
      out += String.fromCharCode(code - 65248);
      continue;
    }
    out += input.charAt(i);
  }
  return out;
}

/** 上游 StringUtils.chineseNumToInt：中文数字转 Int。 */
export function chineseNumToInt(chNum: string): number {
  let result: number = 0;
  let tmp: number = 0;
  let billion: number = 0;

  // "一零二五" 形式
  if (chNum.length > 1 && /^[〇零一二三四五六七八九壹贰叁肆伍陆柒捌玖]$/.test(chNum)) {
    let digits: string = '';
    for (let i: number = 0; i < chNum.length; i++) {
      digits += String.fromCharCode(48 + mustGet(chNum.charCodeAt(i)));
    }
    return javaParseInt(digits);
  }

  // "一千零二十五", "一千二" 形式
  try {
    for (let i: number = 0; i < chNum.length; i++) {
      const tmpNum: number = mustGet(chNum.charCodeAt(i));
      if (tmpNum === 100000000) {
        result = addI(result, tmp);
        result = mulI(result, tmpNum);
        billion = addI(mulI(billion, 100000000), result);
        result = 0;
        tmp = 0;
      } else if (tmpNum === 10000) {
        result = addI(result, tmp);
        result = mulI(result, tmpNum);
        tmp = 0;
      } else if (tmpNum >= 10) {
        if (tmp === 0) {
          tmp = 1;
        }
        result = addI(result, mulI(tmpNum, tmp));
        tmp = 0;
      } else {
        tmp = (i >= 2 && i === chNum.length - 1 && mustGet(chNum.charCodeAt(i - 1)) > 10)
          ? intDiv(mulI(tmpNum, mustGet(chNum.charCodeAt(i - 1))), 10)
          : addI(mulI(tmp, 10), tmpNum);
      }
    }
    result = addI(result, addI(tmp, billion));
    return result;
  } catch (err) {
    // Kotlin: runCatching { ... }.getOrDefault(-1)
    return -1;
  }
}

/** 上游 StringUtils.stringToInt：先按十进制解析，失败再按中文数字解析。 */
export function stringToInt(str: string | null): number {
  if (str !== null) {
    const num: string = fullToHalf(str).replace(/[ \t\n\u000B\f\r]+/g, '');
    try {
      return javaParseInt(num);
    } catch (err) {
      return chineseNumToInt(num);
    }
  }
  return -1;
}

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
  const chapterName1: string = fullToHalf(chapterName).replace(regexA, '');
  const matched1: RegExpExecArray | null = chapterNamePattern1.exec(chapterName1);
  const matched2: RegExpExecArray | null = matched1 === null ? chapterNamePattern2.exec(chapterName1) : null;
  const digits: string | null = matched1 !== null ? matched1[1] : (matched2 !== null ? matched2[1] : null);
  return stringToInt(digits === null ? '-1' : digits);
}

/** 上游 1139-1145：取纯章节名（去序号、去括号附加内容、去标点）。 */
function getPureChapterName(chapterName: string | null): string {
  if (chapterName === null) {
    return '';
  }
  return fullToHalf(chapterName)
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
  const durIndex: number = oldChapterListSize === 0
    ? oldDurChapterIndex
    : intDiv(mulI(oldDurChapterIndex, oldChapterListSize), newChapterSize);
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
      } else if (Math.abs(diffI(temp, oldChapterNum)) < Math.abs(diffI(newNum, oldChapterNum))) {
        newNum = temp;
        newIndex = i;
      }
    }
  }
  outcome.matched = nameSim > 0.96 || Math.abs(diffI(newNum, oldChapterNum)) < 1;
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
}
