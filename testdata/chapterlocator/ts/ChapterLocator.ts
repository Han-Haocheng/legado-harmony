import { authorRegex, nameRegex } from './AppPattern.ts';
import { JaccardSimilarity } from './JaccardSimilarity.ts';
import { fullToHalf, intMath, stringToInt } from './StringUtils.ts';

export { chineseNumToInt, fullToHalf, stringToInt } from './StringUtils.ts';
export { JaccardSimilarity } from './JaccardSimilarity.ts';
export { authorRegex, nameRegex } from './AppPattern.ts';

/**
 * 上游 io.legado.app.help.book.BookHelp 的批次 1 转写（Kotlin → TS/ArkTS）。
 *
 * 逐行对应关系（上游行号）：
 *   1011-1027  formatBookName / formatBookAuthor
 *   1029-1031  jaccardSimilarity
 *   1033-1083  getDurChapter(Int, String?, List<BookChapter>, Int)
 *   1085-1092  getDurChapter(Book, List<BookChapter>)   -> 见本章 getDurChapterForBook
 *   1094-1099  chapterNamePattern1
 *   1101-1105  chapterNamePattern2
 *   1107-1109  regexA
 *   1111-1120  getChapterNum
 *   1122-1127  regexOther
 *   1129-1132  regexB
 *   1134-1137  regexC
 *   1139-1145  getPureChapterName
 *
 * 保真约束：同分支顺序、同默认值、同常量（0.96 / 正负 10 / 0）。上游 List<BookChapter> 只读取
 * chapter.title，因此这里收 strings（章节标题数组），调用方 map 一次即可。
 *
 * 正则方言（Java -> JS，逐条按 JVM 实测语义改写；证据见 batch1/ab/ 与 README）：
 *   1. Java \s = [ \t\n\x0B\f\r]；JS \s 另含 U+00A0/U+3000/U+2028 等 —— 显式展开。
 *   2. Java . 不匹配 \n \r \u0085 \u2028 \u2029（实测 \u000B 与 \f 是匹配的）—— 显式展开成取反字符类。
 *   3. Java $ 在没有 MULTILINE 时也匹配「末尾行终止符之前」（实测 Regex("a$") 命中 "a\n"），
 *      JS $ 只认输入末尾 —— JAVA_END 复刻。
 *   4. Java 允许 \u20000 这种 5 位码点转义；JS 无 u 标志时 \u20000 会被读成 \u2000 接 '0'。
 *      上游 regexOther 的 \u20000-\u2A6DF / \u2A700-\u2EBEF 必须写成 \u{20000} 并用 u 标志。
 *   5. Kotlin 的 replace(Regex, "") 是全局替换 —— 对应正则都带 g。
 *   6. Kotlin trim { it <= ' ' } 只裁 code <= 32 的字符，JS trim() 会裁 U+00A0/U+3000 —— 手写 trimLow。
 */

const JAVA_WS: string = '[ \t\n\u000B\f\r]';
const JAVA_ANY_NO_LINE_TERM: string = '[^\n\r\u0085\u2028\u2029]';
/** Java $ 的等价断言：输入末尾，或末尾行终止符之前。 */
const JAVA_END: string = '(?=$|(?:\r\n|[\n\r\u0085\u2028\u2029])$)';
const CHAPTER_NUM: string = '[\\d零〇一二两三四五六七八九十百千万壹贰叁肆伍陆柒捌玖拾佰仟]';

/** 上游字符串里含有 $ 的正则：逐个字符替换成 JAVA_END（避免 String.replace 的 $ 转义语义）。 */
function withJavaEnd(source: string): string {
  let out = '';
  for (let i = 0; i < source.length; i++) {
    const ch = source.charAt(i);
    out += ch === '$' ? JAVA_END : ch;
  }
  return out;
}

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
 *
 * 注意（golden 实测）：上游源码里写的是 \\u20000-\\u2A6DF 这类「五位」转义，Kotlin 字符串里
 * 反斜杠已转义成单个反斜杠，Java 正则于是把 \u2000 当成 U+2000、把多出来的 0 当字面量：
 *   [^\w\u4E00-\u9FEF〇\u3400-\u4DBF\u2000 0-\u2A6D F \u2A70 0-\u2EBE F]
 * 其中 0-\u2A6D 与 0-\u2EBE 是真正的区间，等价于「除 0x30..0x2EBE 与明确列出的字符外都剔除」。
 * 结果：增补平面（B 区以后）字符实际会被剔除，U+200B 之类落在 0x2EBE 内的控制符反而保留。
 * 这是上游的真实行为，golden 已固化，必须照抄 —— 所以这里不加 u 标志，也不改写成 \u{20000}。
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

/** 上游 1134-1137：前后附加内容，整个章节名都在括号中时只剔除首尾括号 */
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
  let start = 0;
  let end = text.length;
  while (start < end && text.charCodeAt(start) <= 32) {
    start++;
  }
  while (end > start && text.charCodeAt(end - 1) <= 32) {
    end--;
  }
  return text.substring(start, end);
}

/** 上游 1011-1018 */
export function formatBookName(name: string): string {
  return trimLow(name.replace(nameRegex, ''));
}

/** 上游 1020-1027 */
export function formatBookAuthor(author: string): string {
  return trimLow(author.replace(authorRegex, ''));
}

/** 上游 1111-1120 */
export function getChapterNum(chapterName: string | null): number {
  if (chapterName === null) {
    return -1;
  }
  const chapterName1 = fullToHalf(chapterName).replace(regexA, '');
  const matched1 = chapterNamePattern1.exec(chapterName1);
  const matched2 = matched1 === null ? chapterNamePattern2.exec(chapterName1) : null;
  const digits = matched1 !== null ? matched1[1] : (matched2 !== null ? matched2[1] : null);
  return stringToInt(digits === null ? '-1' : digits);
}

/** 上游 1139-1145 */
export function getPureChapterName(chapterName: string | null): string {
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
export class ChapterLocate {
  /** 落点 index（与上游返回值逐位一致） */
  index: number = 0;
  /** 上游 return 分支的条件：nameSim > 0.96 || abs(newNum - oldChapterNum) < 1 */
  matched: boolean = false;
}

/**
 * 上游 1033-1083 的方法体，额外把上游末尾的 return 分支条件记到 matched 里：
 * 上游写作 if (cond) newIndex else fallback，这里拆成 matched = cond 与 index = 二选一，
 * 两者等价，index 与上游逐位相同。
 */
export function locateChapter(
  oldDurChapterIndex: number,
  oldDurChapterName: string | null,
  newChapterTitles: string[],
  oldChapterListSize: number = 0
): ChapterLocate {
  const outcome = new ChapterLocate();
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
  const oldChapterNum = getChapterNum(oldDurChapterName);
  const oldName = getPureChapterName(oldDurChapterName);
  const newChapterSize = newChapterTitles.length;
  const durIndex = oldChapterListSize === 0
    ? oldDurChapterIndex
    : intMath.div(intMath.mul(oldDurChapterIndex, oldChapterListSize), newChapterSize);
  const min = Math.max(0, Math.min(oldDurChapterIndex, durIndex) - 10);
  const max = Math.min(newChapterSize - 1, Math.max(oldDurChapterIndex, durIndex) + 10);
  let nameSim = 0.0;
  let newIndex = 0;
  let newNum = 0;
  if (oldName.length > 0) {
    for (let i = min; i <= max; i++) {
      const newName = getPureChapterName(newChapterTitles[i]);
      const temp = jaccardSimilarity.apply(oldName, newName);
      if (temp > nameSim) {
        nameSim = temp;
        newIndex = i;
      }
    }
  }
  if (nameSim < 0.96 && oldChapterNum > 0) {
    for (let i = min; i <= max; i++) {
      const temp = getChapterNum(newChapterTitles[i]);
      if (temp === oldChapterNum) {
        newNum = temp;
        newIndex = i;
        break;
      } else if (Math.abs(intMath.diff(temp, oldChapterNum)) <
        Math.abs(intMath.diff(newNum, oldChapterNum))) {
        newNum = temp;
        newIndex = i;
      }
    }
  }
  outcome.matched = nameSim > 0.96 || Math.abs(intMath.diff(newNum, oldChapterNum)) < 1;
  outcome.index = outcome.matched
    ? newIndex
    : Math.min(Math.max(0, newChapterSize - 1), oldDurChapterIndex);
  return outcome;
}

/** 上游 1033-1083（原签名，返回落点 index）。 */
export function getDurChapter(
  oldDurChapterIndex: number,
  oldDurChapterName: string | null,
  newChapterTitles: string[],
  oldChapterListSize: number = 0
): number {
  return locateChapter(oldDurChapterIndex, oldDurChapterName, newChapterTitles, oldChapterListSize).index;
}

/**
 * 上游 1085-1092 重载的参数化形式（上游读 oldBook.durChapterIndex / durChapterTitle / totalChapterNum）。
 */
export function getDurChapterForBook(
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
 *   - 旧标题为空：没有可用来重定位的信息，返回 -1（与鸿蒙端手写版一致）；
 *   - 其余：上游 matched 为真返回 index，否则 -1。
 */
export function relocateChapterIndex(
  oldDurChapterIndex: number,
  oldDurChapterName: string | null,
  newChapterTitles: string[],
  oldChapterListSize: number = 0
): number {
  if (oldDurChapterName === null || oldDurChapterName.length === 0) {
    return -1;
  }
  const outcome = locateChapter(oldDurChapterIndex, oldDurChapterName, newChapterTitles, oldChapterListSize);
  return outcome.matched ? outcome.index : -1;
}
