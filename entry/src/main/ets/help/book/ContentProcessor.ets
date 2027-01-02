// Kotlin 源: app/src/main/java/io/legado/app/help/book/ContentProcessor.kt（抽取版 src/.../ContentProcessor.kt）
//
// 逐行等价转写。方法名 / 局部变量名 / 分支顺序 / 正则字面量 / 阶段顺序与 Kotlin 抽取版一一对应。
// 与 JVM 语义显式对齐的地方（换成 JS 惯用写法会静默偏航）：
//   1. Kotlin 的 \s 是**ASCII** 空白集，JS 的 \s 是 Unicode 空白集。上游正则里的 \s 一律显式写成
//      [ \t\n\u000B\f\r]，连 "标题里空白 -> \s*" 这条替换也同样处理，否则含 U+3000 / U+00A0
//      的标题会在鸿蒙端被误判为匹配（golden 的 s17 就是这条的守卫）。
//   2. Regex.escape(Kotlin) = Pattern.quote：把 ^ $ . * + ? ( ) [ ] { } | \ 逐字符转义。
//   3. escapeRegex(legado) 的字符集是 [{}()\[\].+*?^$\\|]，与 Pattern.quote 不同，分开实现。
//   4. Kotlin String.trim() 的判据是 Character.isWhitespace || isSpaceChar（含 U+3000 / U+00A0，
//      不含 U+0085 / U+FEFF），不能用 JS trim()（它含 FEFF、不含 0x1C-0x1F）。
//   5. Kotlin String.lines() 按 \r\n / \n / \r 切分，保留尾部空串；不能用 JS trim 后按 \n 切。
//   6. String.replace(regex, replacement) 走 Java appendReplacement 语义（$n 组引用、\ 转义），
//      由 ReplaceRuleEngine.replaceAllWithGroups 承载；String.replace(old, new) 由 replaceLiteralAll 承载。
//   7. 超时看门狗 / @js: 的 Rhino eval / 简繁转换词典 / jsoup 富文本解析 / Room 读写 —— 都是平台边界，
//      在 Kotlin 抽取版里已按同一口径处理，这里保持一致（见 README 的边界表）。

import { ReplaceRule } from "../../data/entities/ReplaceRule";
import { replaceAllWithGroups, replaceLiteralAll } from "../../utils/ReplaceRuleEngine";
import { escapeRegex } from "../../utils/StringExtensions";
import { ContentHelp } from "./ContentHelp";
import { paragraphs, transform, transformPlainText } from "./MixedContentSegments";
import {
  ReaderChapterSource,
  ReaderChapterSourceParser,
  ReaderHtmlSemanticTextResolver,
} from "../../feature/reader/core/source/ReaderChapterSource";
import { ReaderSemanticContract, ReaderSemanticViolation } from "../../feature/reader/core/semantic/ReaderSemanticContract";

/** 简繁转换的平台边界（上游 ChineseUtils + quick-transfer 词典）。null = 不做转换。 */
export interface ChineseConverter {
  /** type：1 = 繁转简（上游 t2s），2 = 简转繁（上游 s2t） */
  convert(text: string, type: number): string;
}

/** 上游 ContentProcessor.SettingsSnapshot */
export interface SettingsSnapshot {
  chineseConverterType: number;
  adaptSpecialStyle: boolean;
  replaceEnableDefault: boolean;
}

/** 上游 BookContent 的抽取版（去掉 localPresentation）；字符串形态 = contents.join("\n") */
export interface BookContent {
  sameTitleRemoved: boolean;
  contents: string[];
  effectiveReplaceRules: ReplaceRule[];
}

/** 上游 Book 在 getContent 路径上真正被用到的三样东西 */
export interface BookLike {
  name: string;
  getUseReplaceRule(defaultReplaceEnabled: boolean): boolean;
  getReSegment(): boolean;
}

/** 上游 BookChapter 在 getContent 路径上用到的字段 */
export interface ChapterLike {
  title: string;
  index: number;
}

export interface ContentProcessorOptions {
  book: BookLike;
  chapter: ChapterLike;
  settings: SettingsSnapshot;
  /** 上游 findEnabledByTitleScope(bookName, bookOrigin)，已按 sortOrder 升序 */
  titleReplaceRules: ReplaceRule[];
  /** 上游 findEnabledByContentScope(bookName, bookOrigin)，已按 sortOrder 升序 */
  contentReplaceRules: ReplaceRule[];
  /** 上游 removeSameTitleCache（下载阶段已去标题的 "nr" 文件名）；鸿蒙端没有下载阶段，传空集 */
  removeSameTitleCache: Set<string>;
  /** 上游 chapter.getFileName("nr")；没有下载阶段时传任意值（集合为空即不命中） */
  chapterFileName: string;
  /** 上游 ReadBookConfig.paragraphIndent（默认两个全角空格） */
  defaultParagraphIndent?: string;
  chineseConverter?: ChineseConverter | null;
  /** 上游 isAndroid8 = Build.VERSION.SDK_INT in 26..27 */
  isAndroid8?: boolean;
  /** 上游 AppLog.put / toastOnUi */
  logger?: (message: string) => void;
}

/** AppPattern.spaceRegex，但按 JVM 的 ASCII \s 语义展开 */
const SPACE_REGEX: RegExp = /[ \t\n\u000B\f\r]+/g;

/** AppPattern.rnRegex */
const RN_REGEX: RegExp = /[\r\n]/g;

/** 正则元字符全集（Pattern.quote 的等价物） */
const REGEX_SPECIALS: string = "\\^$.*+?()[]{}|";

/** 展开后的 ASCII 空白字符类（出现在正则**源码**里，所以是反斜杠字面量） */
const ASCII_WS: string = "[ \\t\\n\\u000B\\f\\r]";

/** 标题里空白 -> 允许任意 ASCII 空白（上游 "\\\\s*"） */
const ASCII_WS_STAR: string = "[ \\t\\n\\u000B\\f\\r]*";

/** Kotlin Regex.escape(text) = Pattern.quote(text) */
function regexEscape(text: string): string {
  let out: string = "";
  for (let i = 0; i < text.length; i++) {
    const ch: string = text.charAt(i);
    if (REGEX_SPECIALS.indexOf(ch) >= 0) out += "\\";
    out += ch;
  }
  return out;
}

/** Kotlin Char.isWhitespace() = Character.isWhitespace || isSpaceChar（不含 U+0085 / U+FEFF） */
function kotlinWhitespace(code: number): boolean {
  if (code === 0x09 || code === 0x0a || code === 0x0b || code === 0x0c || code === 0x0d || code === 0x20) return true;
  if (code >= 0x1c && code <= 0x1f) return true;
  if (code === 0xa0 || code === 0x1680) return true;
  if (code >= 0x2000 && code <= 0x200a) return true;
  if (code === 0x2028 || code === 0x2029 || code === 0x202f || code === 0x205f || code === 0x3000) return true;
  return false;
}

/** Kotlin String.trim() */
function kotlinTrim(text: string): string {
  let start: number = 0;
  let end: number = text.length;
  while (start < end && kotlinWhitespace(text.charCodeAt(start))) start++;
  while (end > start && kotlinWhitespace(text.charCodeAt(end - 1))) end--;
  return text.substring(start, end);
}

/** Kotlin String.lines()：\r\n / \n / \r 三种换行，保留尾部空串（"" -> [""]） */
function kotlinLines(text: string): string[] {
  const out: string[] = [];
  let start: number = 0;
  for (let i = 0; i < text.length; i++) {
    const code: number = text.charCodeAt(i);
    if (code === 0x0d) {
      out.push(text.substring(start, i));
      if (i + 1 < text.length && text.charCodeAt(i + 1) === 0x0a) i++;
      start = i + 1;
    } else if (code === 0x0a) {
      out.push(text.substring(start, i));
      start = i + 1;
    }
  }
  out.push(text.substring(start));
  return out;
}

/** Kotlin String.isNotBlank() */
function isNotBlank(text: string): boolean {
  for (let i = 0; i < text.length; i++) {
    if (!kotlinWhitespace(text.charCodeAt(i))) return true;
  }
  return false;
}

/**
 * 正文处理管线，阶段与顺序（与上游一致，不可交换）：
 *   0. 段落缩进 = paragraphIndent ?? 全局默认
 *   1. content == "null" 哨兵：整个处理段跳过（仍会加标题并切段）
 *   2. 去重复标题（原标题 -> 净化后标题兜底）
 *   3. 段落重排（reSegment 且 book.getReSegment()）
 *   4. 简繁转换（chineseConverterType 1/2，注入式）
 *   5. 替换净化（先逐行 trim，再按 sortOrder 顺序逐条替换，只记录真正改了正文的规则）
 *   6. 用户编辑正文 / 划线高亮：未翻译（Room 边界）
 *   7. 加章节标题（getDisplayTitle）
 *   8. Android 8 的 NBSP 修补（参数）
 *   9. 切段（标题不缩进，其余每段加 indent）
 */
export class ContentProcessor {
  // ---------------------------------------------------------------------------
  // 语义内容修订号（上游 ContentProcessor.kt:45-69 companion）
  //   semanticRevision(bookUrl) / chapterRevision(bookUrl, chapterIndex) /
  //   invalidateSemanticContent(bookUrl, chapterIndex = null)。
  // 逻辑面 1:1：revision 是全局单调计数；整书失效盖过所有分章条目（并清掉分章表里该书的键）；
  // 分章失效同时推进整书修订号（bookRevisions）。原 companion 的 processors / upReplaceRules 等
  // 其余成员不在本端（ContentProcessor 在鸿蒙端为构造注入的处理器，无全局缓存表）。
  // ---------------------------------------------------------------------------
  private static revisionCounter: number = 0;
  private static bookRevisions: Map<string, number> = new Map<string, number>();
  private static wholeBookRevisions: Map<string, number> = new Map<string, number>();
  private static chapterRevisions: Map<string, number> = new Map<string, number>();
  private static readonly CHAPTER_KEY_SEP: string = "\u0000";

  /** 上游 companion: semanticRevision(bookUrl): Long = bookRevisions[bookUrl] ?: 0 */
  static semanticRevision(bookUrl: string): number {
    const value: number | undefined = ContentProcessor.bookRevisions.get(bookUrl);
    return value === undefined ? 0 : value;
  }

  /** 上游 companion: chapterRevision(bookUrl, chapterIndex): Long = max(whole, chapter) */
  static chapterRevision(bookUrl: string, chapterIndex: number): number {
    const whole: number | undefined = ContentProcessor.wholeBookRevisions.get(bookUrl);
    const chapter: number | undefined =
      ContentProcessor.chapterRevisions.get(ContentProcessor.chapterKey(bookUrl, chapterIndex));
    const wholeValue: number = whole === undefined ? 0 : whole;
    const chapterValue: number = chapter === undefined ? 0 : chapter;
    return Math.max(wholeValue, chapterValue);
  }

  /** 上游 companion: invalidateSemanticContent(bookUrl: String, chapterIndex: Int? = null) */
  static invalidateSemanticContent(bookUrl: string, chapterIndex: number | null = null): void {
    ContentProcessor.revisionCounter++;
    const next: number = ContentProcessor.revisionCounter;
    if (chapterIndex === null) {
      ContentProcessor.mergeMax(ContentProcessor.wholeBookRevisions, bookUrl, next);
      const prefix: string = bookUrl + ContentProcessor.CHAPTER_KEY_SEP;
      const toRemove: string[] = [];
      ContentProcessor.chapterRevisions.forEach((_value: number, key: string): void => {
        if (key.startsWith(prefix)) {
          toRemove.push(key);
        }
      });
      for (let i: number = 0; i < toRemove.length; i++) {
        ContentProcessor.chapterRevisions.delete(toRemove[i]);
      }
    } else {
      ContentProcessor.mergeMax(ContentProcessor.chapterRevisions,
        ContentProcessor.chapterKey(bookUrl, chapterIndex), next);
    }
    ContentProcessor.mergeMax(ContentProcessor.bookRevisions, bookUrl, next);
  }

  private static chapterKey(bookUrl: string, chapterIndex: number): string {
    return bookUrl + ContentProcessor.CHAPTER_KEY_SEP + chapterIndex.toString();
  }

  /** ConcurrentHashMap.merge(key, next) { a, b -> maxOf(a, b) } */
  private static mergeMax(map: Map<string, number>, key: string, next: number): void {
    const old: number | undefined = map.get(key);
    map.set(key, old === undefined ? next : Math.max(old, next));
  }

  private readonly book: BookLike;
  private readonly chapter: ChapterLike;
  private readonly settings: SettingsSnapshot;
  private readonly titleReplaceRules: ReplaceRule[];
  private readonly contentReplaceRules: ReplaceRule[];
  private readonly removeSameTitleCache: Set<string>;
  private readonly chapterFileName: string;
  private readonly defaultParagraphIndent: string;
  private readonly chineseConverter: ChineseConverter | null;
  private readonly isAndroid8: boolean;
  private readonly logger: (message: string) => void;

  constructor(options: ContentProcessorOptions) {
    this.book = options.book;
    this.chapter = options.chapter;
    this.settings = options.settings;
    this.titleReplaceRules = options.titleReplaceRules;
    this.contentReplaceRules = options.contentReplaceRules;
    this.removeSameTitleCache = options.removeSameTitleCache;
    this.chapterFileName = options.chapterFileName;
    this.defaultParagraphIndent = options.defaultParagraphIndent !== undefined
      ? options.defaultParagraphIndent
      : "　　";
    this.chineseConverter = options.chineseConverter !== undefined ? options.chineseConverter : null;
    this.isAndroid8 = options.isAndroid8 !== undefined ? options.isAndroid8 : false;
    this.logger = options.logger !== undefined
      ? options.logger
      : (message: string): void => {
        // 上游 AppLog.put + toastOnUi；默认丢弃
      };
  }

  getContent(
    content: string,
    includeTitle: boolean = true,
    useReplace: boolean = true,
    chineseConvert: boolean = true,
    reSegment: boolean = true,
    paragraphIndent: string | null = null,
  ): BookContent {
    // 上游: val indent = paragraphIndent ?: ReadBookConfig.paragraphIndent
    const indent: string = paragraphIndent !== null ? paragraphIndent : this.defaultParagraphIndent;
    let mContent: string = content;
    let sameTitleRemoved: boolean = false;
    let effectiveReplaceRules: ReplaceRule[] | null = null;
    if (content !== "null") {
      //去除重复标题
      if (!this.removeSameTitleCache.has(this.chapterFileName)) {
        try {
          const name: string = regexEscape(this.book.name);
          let title: string = escapeRegex(this.chapter.title).replace(SPACE_REGEX, ASCII_WS_STAR);
          let match: RegExpExecArray | null = new RegExp(
            "^(" + ASCII_WS + "|\\p{P}|" + name + ")*" + title + "(" + ASCII_WS + ")*", "u",
          ).exec(mContent);
          if (match !== null) {
            mContent = mContent.substring(match.index + match[0].length);
            sameTitleRemoved = true;
          } else if (useReplace && this.book.getUseReplaceRule(this.settings.replaceEnableDefault)) {
            // 上游注：Regex.escape(getDisplayTitle(...))，这里**不再**把空白换成 \s*
            // Kotlin 是具名实参：getDisplayTitle(contentReplaceRules, chineseConvert = false,
            // chineseConverterType = ...)，useReplace 取默认 true。TS 没有具名实参，必须按位全写。
            title = regexEscape(this.getDisplayTitle(
              this.contentReplaceRules,
              true,
              false,
              this.settings.chineseConverterType,
            ));
            match = new RegExp(
              "^(" + ASCII_WS + "|\\p{P}|" + name + ")*" + title + "(" + ASCII_WS + ")*", "u",
            ).exec(mContent);
            if (match !== null) {
              mContent = mContent.substring(match.index + match[0].length);
              sameTitleRemoved = true;
            }
          }
        } catch (error) {
          this.logger("去除重复标题出错\n" + (error as Error).message);
        }
      }
      if (reSegment && this.book.getReSegment()) {
        mContent = ContentHelp.reSegment(mContent, this.chapter.title);
      }
      if (chineseConvert) {
        try {
          const converter: ChineseConverter | null = this.chineseConverter;
          const converterType: number = this.settings.chineseConverterType;
          let convert: ((text: string) => string) | null = null;
          if (converterType === 1 || converterType === 2) {
            if (converter !== null) {
              convert = (text: string): string => converter.convert(text, converterType);
            }
          }
          if (convert !== null) {
            const convertFn: (text: string) => string = convert;
            mContent = transform(
              mContent,
              (text: string): string => transformPlainText(text, convertFn),
              // 上游 rich 分支是 MixedContentSegments.transformHtmlText（jsoup 解析 DOM 改文本节点），
              // 属平台边界，抽取版退化为恒等：<usehtml> 段原样保留。
              (html: string): string => html,
            );
          }
        } catch (error) {
          this.logger("简繁转换出错");
        }
      }
      if (useReplace && this.book.getUseReplaceRule(this.settings.replaceEnableDefault)) {
        //替换
        effectiveReplaceRules = [];
        mContent = this.settings.adaptSpecialStyle
          ? transform(mContent, (text: string): string => this.trimLines(text), (html: string): string => html)
          : this.trimLines(mContent);
        for (const item of this.contentReplaceRules) {
          if (item.pattern.length === 0) {
            continue;
          }
          try {
            const applyOne = (text: string): string => {
              if (item.isRegex) {
                // 上游 replacement 以 "@js:" 开头时跑 Rhino eval，属平台边界：
                // 显式抛错落进下面的逐条 catch（保留原文 + 记日志），绝不静默当字面量替换。
                if (item.replacement.startsWith("@js:")) {
                  throw new Error("@js: 替换需要 Rhino");
                }
                return replaceAllWithGroups(text, item.pattern, item.replacement);
              }
              return replaceLiteralAll(text, item.pattern, item.replacement);
            };
            const tmp: string = this.settings.adaptSpecialStyle
              ? transform(mContent, applyOne, (html: string): string => html)
              : applyOne(mContent);
            if (mContent !== tmp) {
              effectiveReplaceRules.push(item);
              mContent = tmp;
            }
          } catch (error) {
            this.logger("替换净化: 规则 " + item.name + "替换出错.\n" + mContent);
          }
        }
      }
      // 用户编辑正文（bookContentProcessDao）与划线/高亮（bookMarkingDao -> BookContentProcessEngine）：
      // 都依赖 Room + 编辑引擎，本移植**未翻译**。上游整段被
      // if (contentProcesses.isNotEmpty() || markings.isNotEmpty()) 包住，
      // 两表为空时是空操作 —— 即「没有用户编辑」时跳过与上游行为等价。
      // 代价：BookContent 不再返回 effectiveContentProcesses。
    }
    if (includeTitle) {
      // Kotlin: getDisplayTitle(titleReplaceRules, useReplace = ..., chineseConverterType = ...)，
      // chineseConvert 取默认 true —— 标题也要做简繁转换。
      mContent = this.getDisplayTitle(
        this.titleReplaceRules,
        useReplace && this.book.getUseReplaceRule(this.settings.replaceEnableDefault),
        true,
        this.settings.chineseConverterType,
      ) + "\n" + mContent;
    }
    if (this.isAndroid8) mContent = mContent.split("\u00A0").join(" ");
    const contents: string[] = paragraphs(mContent, indent, this.settings.adaptSpecialStyle, includeTitle);
    return {
      sameTitleRemoved: sameTitleRemoved,
      contents: contents,
      effectiveReplaceRules: effectiveReplaceRules !== null ? effectiveReplaceRules : [],
    };
  }

  /** 上游 ContentProcessor: text.lines().joinToString("\n") { it.trim() } */
  private trimLines(text: string): string {
    const lines: string[] = kotlinLines(text);
    const trimmed: string[] = [];
    for (const line of lines) trimmed.push(kotlinTrim(line));
    return trimmed.join("\n");
  }

  /**
   * 上游 BookChapter.getDisplayTitle（搬进管线，逻辑逐行保留）。
   *
   * 注意上游的 useReplace 对标题也生效，chineseConvert 默认 true：
   * 传 useReplace = false 时标题规则整段跳过，但简繁转换照做。
   * 与正文级的简繁转换不同，这一步上游**没有** try/catch：转换器抛错会直接冒出 getContent。
   */
  private getDisplayTitle(
    replaceRules: ReplaceRule[] | null,
    useReplace: boolean = true,
    chineseConvert: boolean = true,
    chineseConverterType: number,
  ): string {
    let displayTitle: string = this.chapter.title.replace(RN_REGEX, "");
    if (chineseConvert) {
      const converter: ChineseConverter | null = this.chineseConverter;
      if (converter !== null) {
        if (chineseConverterType === 1 || chineseConverterType === 2) {
          displayTitle = converter.convert(displayTitle, chineseConverterType);
        }
      }
    }
    if (useReplace && replaceRules !== null) {
      for (const item of replaceRules) {
        if (item.pattern.length === 0) {
          continue;
        }
        try {
          let mDisplayTitle: string;
          if (item.isRegex) {
            // 同上：@js: 与超时看门狗均为平台边界
            if (item.replacement.startsWith("@js:")) {
              throw new Error("@js: 替换需要 Rhino");
            }
            mDisplayTitle = replaceAllWithGroups(displayTitle, item.pattern, item.replacement);
          } else {
            mDisplayTitle = replaceLiteralAll(displayTitle, item.pattern, item.replacement);
          }
          if (isNotBlank(mDisplayTitle)) {
            displayTitle = mDisplayTitle;
          }
        } catch (error) {
          this.logger(item.name + "替换出错\n替换内容\n" + displayTitle);
        }
      }
    }
    return displayTitle;
  }

  /**
   * 段落输出 → 章节源（标记解析）。
   *
   * 与 {@link getContent} 是同一条流水线上前后相邻的两步（见 .refs/reader-source-case/README.md §5）：
   *   - MixedContentSegments.paragraphs 负责「切段」：普通段 / 整段 `<usehtml>…</usehtml>`，
   *     开关（adaptSpecialStyle）打开时标记按原文保留；
   *   - ReaderChapterSourceParser.parse 负责「解析」：`[newpage]` → PageBreak，
   *     `<usehtml>` → Html 块，其余 → Paragraph（段内 `<img>` 再切成行内 Image）。
   * 本方法只做接线，两侧内部逻辑一行未改。
   *
   * @param htmlSemanticTextResolver 富文本段的语义文本解析器（平台边界：把 HTML 片段变成可读文本）。
   *   为 null 时若本章真的含 `<usehtml>` 段，parse 会按上游口径抛 IllegalArgumentException
   *   （"Explicit HTML requires the platform resolver"），不会静默漏标记。
   */
  parseChapterSource(
    bookContent: BookContent,
    chapterIndex: number,
    includeTitle: boolean = false,
    htmlSemanticTextResolver: ReaderHtmlSemanticTextResolver | null = null,
  ): ReaderChapterSource {
    const source: ReaderChapterSource = ReaderChapterSourceParser.parse(
      chapterIndex,
      this.chapter.title,
      bookContent.contents,
      includeTitle,
      this.settings.adaptSpecialStyle,
      htmlSemanticTextResolver,
    );
    // ReaderSemanticContract 随闭包移植、此前没有调用方：在校验点顺手接上。
    // 违规只记日志不改流程：语义契约是投影自检，失败不应该让整章正文加载失败。
    const violations: ReaderSemanticViolation[] = ReaderSemanticContract.validate(source);
    if (violations.length > 0) {
      this.logger("章节语义契约违规 " + violations.length.toString() +
        " 条（首条 @" + violations[0].position.toString() + " " + violations[0].message + "）");
    }
    return source;
  }
}
