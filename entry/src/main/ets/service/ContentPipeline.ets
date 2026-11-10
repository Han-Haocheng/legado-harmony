import { Book, BookReadConfig } from '../model/Book';
import { BookChapter } from '../model/BookChapter';
import { ReplaceRule } from '../model/ReplaceRule';
import { Logger } from '../common/Logger';
import { ContentHelp } from './ContentHelp';
import { applyReplaceRules } from './ReplaceRuleEngine';
import { AppServices } from './AppServices';

/**
 * 正文处理管线的唯一入口，对齐上游 `help/book/ContentProcessor.kt` 的 getContent 顺序：
 *
 *   去重复标题 → 段落重排（reSegment 开关）→ 替换净化规则
 *
 * 上游这中间还有简繁转换和用户编辑（bookContentProcess），鸿蒙端尚未实现；
 * 跳过这两步不影响剩余三步的相对顺序。
 *
 * 与上游的差异：
 *   1. 上游把替换规则缓存在 ContentProcessor 实例里，这里每次 process 现读一次库。
 *      规则量很小（几十条），换来「改规则立即生效」，也避免缓存失效逻辑。
 *   2. 上游的 removeSameTitleCache 用于跳过下载阶段已经去掉过标题的章节；鸿蒙端没有下载阶段，
 *      每章都按标题尝试一次。
 *   3. 上游 reSegment 抛错会让整章加载失败，这里逐级 try/catch，某级失败只跳过该级。
 *
 * 调用约定（收敛点）：
 *   正文加载方（ReaderView.loadChapter、BookSearchService.search）只调一次 process，
 *   自己不要再做替换净化或段落重排，否则顺序会和上游不一致、两处正文也可能不同。
 */
export class ContentPipeline {
  /**
   * 每本书的段落重排开关，读 `Book.config.reSegment`（默认 false）。
   * readConfig 为空表示这本书还没有任何阅读配置，等同于关闭。
   */
  static isReSegmentEnabled(book: Book): boolean {
    const config: BookReadConfig | null = book.readConfig;
    if (config === null || config === undefined) {
      return false;
    }
    return config.reSegment === true;
  }

  /**
   * 处理一章正文：去重复标题 → 段落重排 → 替换净化。这是正文处理的唯一对外入口。
   *
   * 三级独立回退：任何一级抛错都只跳过该级（保留上一级的结果）并记日志，
   * 保证单个章节的排版/规则缺陷不会让整章不可读。
   */
  static async process(book: Book, chapter: BookChapter, raw: string): Promise<string> {
    if (raw.length === 0) {
      return raw;
    }
    // 规则只读一次：第 1 级「按净化后的标题再匹配」和第 3 级共用同一份
    const rules: ReplaceRule[] = await ContentPipeline.loadReplaceRules();
    let content: string = raw;
    content = ContentPipeline.removeDuplicateTitle(book, chapter, content, rules);
    content = ContentPipeline.resegment(book, chapter, content);
    content = ContentPipeline.applyReplace(content, rules);
    return content;
  }

  /**
   * 读替换规则。读库失败按「没有规则」处理并记日志，不影响正文加载。
   */
  private static async loadReplaceRules(): Promise<ReplaceRule[]> {
    try {
      return await AppServices.replaceRules.queryAll();
    } catch (err) {
      Logger.error('ContentPipeline load replace rules failed: ' + (err as Error).message);
      return [];
    }
  }

  /**
   * 第 1 级：去重复标题。
   *
   * 上游正则是 `^(\s|\p{P}|书名)*标题(\s)*`，命中就整段删掉。这里同样处理：
   * 先按章节原标题匹配；匹配不到再按「经标题净化规则处理过的标题」匹配一次
   * （对应上游 useReplace 分支：有些书的章节名在正文里已被净化规则改写过）。
   */
  private static removeDuplicateTitle(book: Book, chapter: BookChapter, content: string, rules: ReplaceRule[]): string {
    const title: string = chapter === undefined || chapter === null ? '' : chapter.title;
    if (title.trim().length === 0) {
      return content;
    }
    try {
      const bookName: string = ContentPipeline.escapeRegex(book.name);
      let end: number = ContentPipeline.matchTitlePrefix(content, bookName, title);
      if (end < 0 && rules.length > 0) {
        const displayTitle: string = applyReplaceRules(title, rules, true);
        if (displayTitle.length > 0 && displayTitle !== title) {
          end = ContentPipeline.matchTitlePrefix(content, bookName, displayTitle);
        }
      }
      if (end <= 0) {
        return content;
      }
      return content.substring(end);
    } catch (err) {
      Logger.warn('ContentPipeline remove duplicate title failed: ' + (err as Error).message);
      return content;
    }
  }

  /**
   * 正文开头是否就是「章节标题」。命中返回标题前缀的结束下标（不含），未命中返回 -1。
   *
   * 与上游一致：标题里的空白按 `\s*` 处理（标题常被排版成「第一章   少年」），
   * 标题前允许有空白、标点和书名。`\p{P}` 需要 u 标志，见 ContentHelp 的同类用法。
   */
  private static matchTitlePrefix(content: string, bookName: string, title: string): number {
    const titlePattern: string = ContentPipeline.escapeRegex(title).replace(/[ \t\n\u000B\f\r]+/g, '\\s*');
    // 书名可能为空，空分支会让 (\s|\p{P}|) 里的空替代项参与回溯，去掉更安全
    const leadPattern: string = bookName.length > 0 ? '(\\s|\\p{P}|' + bookName + ')*' : '(\\s|\\p{P})*';
    const pattern: string = '^' + leadPattern + titlePattern + '(\\s)*';
    const regex: RegExp = new RegExp(pattern, 'u');
    const match: RegExpMatchArray | null = content.match(regex);
    if (match === null) {
      return -1;
    }
    return match[0].length;
  }

  /**
   * 第 2 级：段落重排。开关关闭时原样返回（同一引用）。
   */
  private static resegment(book: Book, chapter: BookChapter, content: string): string {
    if (!ContentPipeline.isReSegmentEnabled(book)) {
      return content;
    }
    const chapterName: string = chapter === undefined || chapter === null ? '' : chapter.title;
    try {
      return ContentHelp.reSegment(content, chapterName);
    } catch (err) {
      Logger.error('ContentHelp.reSegment failed: ' + (err as Error).message);
      return content;
    }
  }

  /**
   * 第 3 级：替换净化规则。规则引擎内部已逐条兜错（单条规则失败保留原文继续下一条），
   * 这里再包一层，兜住规则集合为空之外的意外失败。
   */
  private static applyReplace(content: string, rules: ReplaceRule[]): string {
    if (rules.length === 0) {
      return content;
    }
    try {
      return applyReplaceRules(content, rules, false);
    } catch (err) {
      Logger.error('applyReplaceRules failed: ' + (err as Error).message);
      return content;
    }
  }

  /** 正则元字符转义（Kotlin 用 \Q..\E，JS 没有，只能逐字符加反斜杠）。 */
  private static escapeRegex(text: string): string {
    let out: string = '';
    for (let i = 0; i < text.length; i++) {
      const ch: string = text.charAt(i);
      if ('\\^$.*+?()[]{}|'.indexOf(ch) >= 0) {
        out += '\\';
      }
      out += ch;
    }
    return out;
  }
}
