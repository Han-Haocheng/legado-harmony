import { AppServices } from '../service/AppServices';
import { Book } from '../model/Book';
import { BookChapter } from '../model/BookChapter';
import { ReadConfig } from '../model/ReadConfig';
import { Logger } from '../common/Logger';
import { ReadTheme } from '../common/Constants';
import { AppTheme, ThemeColors } from './Theme';
import { SettingsSheet } from './SettingsSheet';
import { ContentProcessor } from '../service/ContentProcessor';
import { createContentProcessor } from '../service/BookContentAdapter';
import { ReplaceRule } from '../model/ReplaceRule';
import { BookmarkSheet } from './BookmarkSheet';
import { Bookmark } from '../model/Bookmark';
import { MarkingSheet } from './MarkingSheet';
import { BookMarking } from '../model/BookMarking';
import { ReaderPage } from '../reader/model/ReaderPage';
import { ReaderPaginator, ReaderPaginationConfig } from '../reader/layout/ReaderPaginator';
import { TextLayoutService } from '../service/TextLayoutService';
import { BookSearchService, SearchResult } from '../service/BookSearchService';

const SHEET_TOC: number = 1;
const SHEET_SETTINGS: number = 2;
const SHEET_BOOKMARK: number = 3;
const SHEET_SEARCH: number = 4;
const SHEET_MARKING: number = 5;

/**
 * 章节列表懒加载数据源，避免上千章一次性创建组件。
 */
class ChapterDataSource implements IDataSource {
  private data: BookChapter[] = [];
  private listeners: DataChangeListener[] = [];

  setData(data: BookChapter[]): void {
    this.data = data;
    for (let i = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataReloaded();
    }
  }

  totalCount(): number {
    return this.data.length;
  }

  getData(index: number): BookChapter {
    return this.data[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const pos: number = this.listeners.indexOf(listener);
    if (pos >= 0) {
      this.listeners.splice(pos, 1);
    }
  }
}

/**
 * 阅读页：正文 + 目录 + 设置。章节切换时写回阅读进度。
 */
@Component
export struct ReaderView {
  @Prop book: Book;
  @Prop config: ReadConfig;
  onExit: () => void = () => {};

  @State chapters: BookChapter[] = [];
  @State chapterIndex: number = 0;
  @State content: string = '';
  @State loading: boolean = false;
  /** 半模态内容类型；关闭时不变，避免收起动画期间切换内容 */
  @State sheetType: number = SHEET_TOC;
  @State sheetVisible: boolean = false;
  @State bookmarks: Bookmark[] = [];
  @State markings: BookMarking[] = [];
  @State searchKeyword: string = '';
  @State searchResults: SearchResult[] = [];
  @State searching: boolean = false;
  /** 分页结果；为空时回退到滚动模式 */
  @State pages: ReaderPage[] = [];
  @State pageIndex: number = 0;
  private areaWidthPx: number = 0;
  /** 进入阅读页的时间，退出时结算阅读时长 */
  private enterTimeMs: number = 0;
  private areaHeightPx: number = 0;
  @State toast: string = '';

  private scroller: Scroller = new Scroller();
  private tocSource: ChapterDataSource = new ChapterDataSource();

  aboutToAppear(): void {
    this.enterTimeMs = Date.now();
    this.initReader();
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.config.theme);
  }

  // ------------------------------------------------------------ 排版取值
  // @Prop 深拷贝会丢类原型，ReadConfig 的访问器别名（fontSize / lineHeight /
  // pagePadding / showChapterTitle）与实例方法在这里一律不可用，所有派生值都按
  // 真实字段就地重算；单位口径与上游 LegacyReaderPaginationStyleFactory 逐项对应。

  /** 正文行高（vp）= 字号 × lineSpacingExtra / 10（12 即 1.2 倍） */
  private lineHeightVp(): number {
    return this.config.textSize * (this.config.lineSpacingExtra / 10);
  }

  /** 段距（vp）= 行高 × paragraphSpacing / 10，与上游 paragraphSpacingPx 同口径 */
  private paragraphSpacingVp(): number {
    return this.lineHeightVp() * (this.config.paragraphSpacing / 10);
  }

  /** 上游 Config.isTitleSizeRelative()：null 时按旧值自动识别，< 8 视为相对偏移 */
  private isTitleSizeRelative(): boolean {
    const relative: boolean | null = this.config.titleSizeRelative;
    return relative === null ? this.config.titleSize < 8 : relative;
  }

  /** 上游 Config.resolvedTitleSizeSp()：相对模式 = 正文字号 + 偏移，下限 1sp */
  private titleSizeVp(): number {
    const size: number = this.isTitleSizeRelative()
      ? this.config.textSize + this.config.titleSize
      : this.config.titleSize;
    return Math.max(size, 1);
  }

  /** 上游 resolveWeight()：1 粗体 / 2 细体 / 100..900 直取 / 其余常规 */
  private textWeight(): number {
    const weight: number = this.config.textBold;
    if (weight === 1) {
      return 900;
    }
    if (weight === 2) {
      return 300;
    }
    if (weight >= 100 && weight <= 900) {
      return weight;
    }
    return 400;
  }

  /** 正文区域背景：白天 / 护眼读 bgStr，夜间读 bgStrNight（与 SettingsSheet 同口径） */
  private pageBackground(): string {
    return this.config.theme === ReadTheme.DARK ? this.config.bgStrNight : this.config.bgStr;
  }

  /** 正文颜色：白天 / 护眼读 textColor，夜间读 textColorNight */
  private textColor(): string {
    return this.config.theme === ReadTheme.DARK ? this.config.textColorNight : this.config.textColor;
  }

  /** 正文颜色 '#RRGGBB' / '#AARRGGBB' -> ARGB 数值（只给分页块的样式快照用） */
  private textColorArgb(): number {
    const raw: string = this.textColor();
    const hex: string = raw.charAt(0) === '#' ? raw.substring(1) : raw;
    const value: number = parseInt(hex, 16);
    if (Number.isNaN(value)) {
      return 0xff111111;
    }
    if (hex.length <= 6) {
      // 不透明色补上 alpha；加法而不是位或，避免 32 位整数符号问题
      return 0xff000000 + value;
    }
    return value;
  }

  /**
   * 分页器在段末往页文本里写 '\n'（段间不加分隔符的续行不写），所以按 '\n' 切出的非空项就是本页的段落。
   * 空项只可能出现在段末正好落在页尾时的终止符，丢掉它才不会在页脚多出一行。
   */
  private splitParagraphs(text: string): string[] {
    const lines: string[] = text.split('\n');
    const out: string[] = [];
    for (let i = 0; i < lines.length; i++) {
      if (lines[i].length > 0) {
        out.push(lines[i]);
      }
    }
    return out;
  }

  /** 当前页的段落（分页模式渲染单位） */
  private pageParagraphs(): string[] {
    if (this.pages.length === 0 || this.pageIndex < 0 || this.pageIndex >= this.pages.length) {
      return [];
    }
    return this.splitParagraphs(this.pages[this.pageIndex].text);
  }

  /** 整章段落（分页失败回退到滚动模式时用） */
  private contentParagraphs(): string[] {
    return this.splitParagraphs(this.content);
  }

  /** 段后间距：最后一段不加，否则页尾会多出一段空白（分页时也没给它留位置） */
  private paragraphSpacingFor(index: number): number {
    return index + 1 < this.pageParagraphs().length ? this.paragraphSpacingVp() : 0;
  }

  /** 上游 titleMode：0 居左 / 1 居中 / 2 隐藏，即 2 表示不显示章节标题 */
  private showChapterTitle(): boolean {
    return this.config.titleMode !== 2;
  }

  private currentTitle(): string {
    if (this.chapterIndex >= 0 && this.chapterIndex < this.chapters.length) {
      return this.chapters[this.chapterIndex].title;
    }
    return '';
  }

  private progressText(): string {
    const total: number = this.chapters.length;
    if (total <= 0) {
      return '--';
    }
    // 章节级百分比：按章节数折算，章节内再按页码细分
    const pages: number = Math.max(this.pages.length, 1);
    const within: number = pages > 1 ? this.pageIndex / pages : 0;
    const percent: number = Math.round(((this.chapterIndex + within) * 100) / total);
    const chapterPart: string = (this.chapterIndex + 1).toString() + '/' + total.toString();
    const pagePart: string = pages > 1 ? ' · ' + (this.pageIndex + 1).toString() + '/' + pages.toString() : '';
    return chapterPart + pagePart + ' · ' + percent.toString() + '%';
  }

  private emptyHint(): string {
    if (this.chapters.length === 0) {
      return '未解析到章节，请返回书架重新导入';
    }
    return '本章暂无内容';
  }

  private showToast(message: string): void {
    this.toast = message;
    setTimeout(() => {
      if (this.toast === message) {
        this.toast = '';
      }
    }, 1600);
  }

  private async initReader(): Promise<void> {
    this.loading = true;
    try {
      const list: BookChapter[] = await AppServices.chapters.queryAll(this.book.bookUrl);
      this.chapters = list;
      let index: number = this.book.durChapterIndex;
      if (index < 0 || index >= list.length) {
        index = 0;
      }
      this.chapterIndex = index;
      this.tocSource.setData(list);
      await this.loadChapter();
    } catch (err) {
      Logger.error('initReader failed: ' + JSON.stringify(err));
      this.chapters = [];
      this.content = '';
    } finally {
      this.loading = false;
    }
  }

  private async loadChapter(): Promise<void> {
    if (this.chapters.length === 0) {
      this.content = '';
      return;
    }
    this.loading = true;
    try {
      const chapter: BookChapter = this.chapters[this.chapterIndex];
      const raw: string = await AppServices.parserOf(this.book).loadChapterContent(this.book, chapter);
      // 正文处理只走这一处，阶段顺序与上游 ContentProcessor 一致：
      //   缩进 → null 哨兵 → 去重复标题 → 段落重排 → 简繁转换 → 替换净化 → 加标题 → NBSP → 切段。
      // 规则读取留在调用方（管线本身同步）；阅读页自己渲染章节标题，这里 includeTitle 传 false 避免标题重复。
      const rules: ReplaceRule[] = await AppServices.replaceRules.queryAll();
      // 首行缩进由管线阶段 0 拼进正文（渲染层没有缩进通道），所以要把阅读设置传进工厂
      const processor: ContentProcessor = createContentProcessor(
        this.book, chapter, rules, this.config.paragraphIndent);
      this.content = processor.getContent(raw, false).contents.join('\n');
      this.pages = [];
      this.pageIndex = 0;
      this.paginateChapter();
    } catch (err) {
      Logger.error('loadChapter failed: ' + JSON.stringify(err));
      this.content = '';
      this.showToast('正文加载失败');
    } finally {
      this.loading = false;
    }
  }

  /** 打开书签面板并刷新列表 */
  private openSearch(): void {
    this.searchResults = [];
    this.sheetType = SHEET_SEARCH;
    this.sheetVisible = true;
  }

  private async doSearch(): Promise<void> {
    const key: string = this.searchKeyword.trim();
    if (key.length === 0 || this.searching) {
      return;
    }
    this.searching = true;
    try {
      this.searchResults = await BookSearchService.search(this.book, this.chapters, key);
      if (this.searchResults.length === 0) {
        this.showToast('没有找到匹配内容');
      }
    } catch (err) {
      Logger.error('search failed: ' + (err as Error).message);
      this.showToast('搜索失败');
    } finally {
      this.searching = false;
    }
  }

  private jumpToChapter(index: number): void {
    if (index < 0 || index >= this.chapters.length) {
      return;
    }
    this.sheetVisible = false;
    this.chapterIndex = index;
    this.loadChapter();
    this.saveProgress();
  }

  private async openBookmarks(): Promise<void> {
    await this.loadBookmarks();
    this.sheetType = SHEET_BOOKMARK;
    this.sheetVisible = true;
  }

  private async loadBookmarks(): Promise<void> {
    try {
      this.bookmarks = await AppServices.bookmarks.queryByBook(this.book.bookUrl);
    } catch (err) {
      Logger.error('loadBookmarks failed: ' + (err as Error).message);
      this.showToast('书签加载失败');
    }
  }

  /** 在当前章节加书签（章节级定位，chapterPos 暂为 0） */
  private async addBookmark(): Promise<void> {
    try {
      const exists: boolean = await AppServices.bookmarks.exists(this.book.bookUrl, this.chapterIndex, 0);
      if (exists) {
        this.showToast('本章已有书签');
        return;
      }
      const chapter: BookChapter = this.chapters[this.chapterIndex];
      const bm: Bookmark = new Bookmark();
      bm.time = Date.now();
      bm.bookName = this.book.name;
      bm.bookAuthor = this.book.author;
      bm.bookUrl = this.book.bookUrl;
      bm.chapterIndex = this.chapterIndex;
      bm.chapterPos = 0;
      bm.chapterName = chapter === undefined ? '' : chapter.title;
      bm.content = this.content.length > 60 ? this.content.substring(0, 60) : this.content;
      await AppServices.bookmarks.insert(bm);
      await this.loadBookmarks();
      this.showToast('已添加书签');
    } catch (err) {
      Logger.error('addBookmark failed: ' + (err as Error).message);
      this.showToast('添加书签失败');
    }
  }

  private jumpToBookmark(bm: Bookmark): void {
    this.sheetVisible = false;
    if (bm.chapterIndex < 0 || bm.chapterIndex >= this.chapters.length) {
      this.showToast('章节已变化，无法跳转');
      return;
    }
    this.chapterIndex = bm.chapterIndex;
    this.loadChapter();
    this.saveProgress();
  }

  private async deleteBookmark(bm: Bookmark): Promise<void> {
    try {
      await AppServices.bookmarks.delete(bm.time);
      await this.loadBookmarks();
      this.showToast('已删除书签');
    } catch (err) {
      Logger.error('deleteBookmark failed: ' + (err as Error).message);
      this.showToast('删除书签失败');
    }
  }

  /** 打开划线笔记面板并刷新列表 */
  private async openMarkings(): Promise<void> {
    await this.loadMarkings();
    this.sheetType = SHEET_MARKING;
    this.sheetVisible = true;
  }

  private async loadMarkings(): Promise<void> {
    try {
      this.markings = await AppServices.markings.queryByBook(this.book.bookUrl);
    } catch (err) {
      Logger.error('loadMarkings failed: ' + (err as Error).message);
      this.showToast('划线加载失败');
    }
  }

  /** 本章第一段（非空行）；占位实现把它当作整章划线的摘录 */
  private firstParagraph(): string {
    const lines: string[] = this.content.split('\n');
    for (let i = 0; i < lines.length; i++) {
      const text: string = lines[i].trim();
      if (text.length > 0) {
        return text;
      }
    }
    return '';
  }

  /**
   * 占位：整章划线。真正的文本选择（长按选区 → 划线段落）后续再做，
   * 这里先取本章第一段作为 bookText、段首偏移作为 chapterPos 把链路跑通。
   */
  private async addChapterMarking(): Promise<void> {
    if (this.chapters.length === 0) {
      this.showToast('章节未加载');
      return;
    }
    const excerpt: string = this.firstParagraph();
    if (excerpt.length === 0) {
      this.showToast('本章暂无内容');
      return;
    }
    try {
      const existing: BookMarking[] = await AppServices.markings.queryByChapter(this.book.bookUrl, this.chapterIndex);
      for (let i = 0; i < existing.length; i++) {
        if (existing[i].bookText === excerpt) {
          this.showToast('本章已划线');
          return;
        }
      }
      const chapter: BookChapter = this.chapters[this.chapterIndex];
      const marking: BookMarking = new BookMarking();
      marking.time = Date.now();
      marking.bookName = this.book.name;
      marking.bookAuthor = this.book.author;
      marking.bookUrl = this.book.bookUrl;
      marking.chapterIndex = this.chapterIndex;
      marking.chapterPos = Math.max(this.content.indexOf(excerpt), 0);
      marking.chapterName = chapter === undefined ? '' : chapter.title;
      marking.bookText = excerpt;
      await AppServices.markings.insert(marking);
      await this.loadMarkings();
      this.showToast('已划线本章');
    } catch (err) {
      Logger.error('addChapterMarking failed: ' + (err as Error).message);
      this.showToast('划线失败');
    }
  }

  private jumpToMarking(marking: BookMarking): void {
    this.sheetVisible = false;
    if (marking.chapterIndex < 0 || marking.chapterIndex >= this.chapters.length) {
      this.showToast('章节已变化，无法跳转');
      return;
    }
    this.chapterIndex = marking.chapterIndex;
    this.loadChapter();
    this.saveProgress();
  }

  private async deleteMarking(marking: BookMarking): Promise<void> {
    try {
      await AppServices.markings.delete(marking.time);
      await this.loadMarkings();
      this.showToast('已删除划线');
    } catch (err) {
      Logger.error('deleteMarking failed: ' + (err as Error).message);
      this.showToast('删除划线失败');
    }
  }

  /**
   * 把当前正文排版成页。尺寸未知或测量失败时清空 pages，界面回退到滚动模式。
   */
  private paginateChapter(): void {
    if (this.content.length === 0 || this.areaWidthPx <= 0 || this.areaHeightPx <= 0) {
      this.pages = [];
      return;
    }
    try {
      const density: number = TextLayoutService.densityPx();
      const fontSizePx: number = this.config.textSize * density;
      // 上游把行距存成 1/10 倍数（lineSpacingExtra = 12 即 1.2 倍），这里换算回倍数再乘字号
      const lineHeightPx: number = fontSizePx * (this.config.lineSpacingExtra / 10);
      const blocks = TextLayoutService.buildBlocks(
        this.getUIContext(), this.content, fontSizePx, lineHeightPx, this.textColorArgb());
      const config = new ReaderPaginationConfig({
        chapterIndex: this.chapterIndex,
        chapterTitle: this.currentTitle(),
        viewportWidthPx: Math.round(this.areaWidthPx),
        viewportHeightPx: Math.round(this.areaHeightPx),
        // 四边内边距各自取值（上游 paddingLeft/Top/Right/Bottom 分档存，面板里也是四个滑杆）
        paddingLeftPx: this.config.paddingLeft * density,
        paddingTopPx: this.config.paddingTop * density,
        paddingRightPx: this.config.paddingRight * density,
        paddingBottomPx: this.config.paddingBottom * density,
        lineHeightPx: lineHeightPx,
        baselineOffsetPx: lineHeightPx * 0.8,
        // 段距直接进分页：上游 paragraphSpacingPx = 正文行高 × paragraphSpacing / 10
        paragraphSpacingPx: lineHeightPx * (this.config.paragraphSpacing / 10)
      });
      const result: ReaderPage[] = ReaderPaginator.paginateBlocks(blocks, config);
      this.pages = result;
      if (this.pageIndex >= result.length) {
        this.pageIndex = Math.max(result.length - 1, 0);
      }
    } catch (err) {
      Logger.error('paginate failed: ' + (err as Error).message);
      this.pages = [];
    }
  }

  private prevPage(): void {
    if (this.pageIndex > 0) {
      this.pageIndex -= 1;
      this.saveProgress();
      return;
    }
    this.goChapter(-1);
  }

  private nextPage(): void {
    if (this.pageIndex + 1 < this.pages.length) {
      this.pageIndex += 1;
      this.saveProgress();
      return;
    }
    this.goChapter(1);
  }

  private async saveProgress(): Promise<void> {
    try {
      await AppServices.books.updateProgress(this.book.bookUrl, this.chapterIndex, this.pageIndex);
    } catch (err) {
      Logger.error('saveProgress failed: ' + JSON.stringify(err));
    }
  }

  private scrollToTop(): void {
    setTimeout(() => {
      this.scroller.scrollTo({ xOffset: 0, yOffset: 0 });
    }, 16);
  }

  private async goChapter(delta: number): Promise<void> {
    const target: number = this.chapterIndex + delta;
    if (target < 0) {
      this.showToast('已经是第一章');
      return;
    }
    if (target >= this.chapters.length) {
      this.showToast('已经是最后一章');
      return;
    }
    this.chapterIndex = target;
    await this.loadChapter();
    await this.saveProgress();
    this.scrollToTop();
  }

  private async jumpTo(index: number): Promise<void> {
    this.sheetVisible = false;
    if (index < 0 || index >= this.chapters.length || index === this.chapterIndex) {
      return;
    }
    this.chapterIndex = index;
    await this.loadChapter();
    await this.saveProgress();
    this.scrollToTop();
  }

  private openToc(): void {
    this.tocSource.setData(this.chapters);
    this.sheetType = SHEET_TOC;
    this.sheetVisible = true;
  }

  private async exitReader(): Promise<void> {
    await this.saveProgress();
    if (this.enterTimeMs > 0) {
      await AppServices.books.addReadTime(this.book.bookUrl, Date.now() - this.enterTimeMs);
      this.enterTimeMs = 0;
    }
    this.onExit();
  }

  private applyConfig(next: ReadConfig): void {
    // 缩进是正文管线的产物，只重排分页不会变；其他排版参数只影响分页
    const indentChanged: boolean = next.paragraphIndent !== this.config.paragraphIndent;
    this.config = next;
    this.persistConfig(next);
    this.pageIndex = 0;
    if (indentChanged) {
      this.loadChapter();
      return;
    }
    // 字号/行距/段距/四边内边距/分段参数变了，已有分页作废重排
    this.paginateChapter();
  }

  private async persistConfig(next: ReadConfig): Promise<void> {
    try {
      await AppServices.settings.saveReadConfig(next);
    } catch (err) {
      Logger.error('saveReadConfig failed: ' + JSON.stringify(err));
    }
  }

  @Builder
  topBar() {
    Row() {
      Text('返回')
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ left: 8, right: 8, top: 10, bottom: 10 })
        .accessibilityText('返回书架')
        .onClick(() => {
          this.exitReader();
        })

      Column() {
        Text(this.book.name)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.currentTitle())
          .fontSize(11)
          .fontColor(this.colors().subText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)
      .padding({ left: 8, right: 8 })

      Text('书签')
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ left: 8, right: 8, top: 10, bottom: 10 })
        .accessibilityText('打开书签')
        .onClick(() => {
          this.openBookmarks();
        })

      Text('划线')
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ left: 8, right: 8, top: 10, bottom: 10 })
        .accessibilityText('打开划线笔记')
        .onClick(() => {
          this.openMarkings();
        })

      Text('目录')
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ left: 8, right: 8, top: 10, bottom: 10 })
        .accessibilityText('打开目录')
        .onClick(() => {
          this.openToc();
        })

      Text('设置')
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ left: 8, right: 4, top: 10, bottom: 10 })
        .accessibilityText('阅读设置')
        .onClick(() => {
          this.sheetType = SHEET_SETTINGS;
          this.sheetVisible = true;
        })
    }
    .width('100%')
    .height(52)
    .padding({ left: 12, right: 12 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  bottomBar() {
    Row() {
      Text('上一章')
        .fontSize(14)
        .fontColor(this.colors().accent)
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .padding({ top: 12, bottom: 12 })
        .accessibilityText('上一章')
        .onClick(() => {
          this.goChapter(-1);
        })

      Text(this.progressText())
        .fontSize(12)
        .fontColor(this.colors().subText)
        .width(150)
        .textAlign(TextAlign.Center)

      Text('下一章')
        .fontSize(14)
        .fontColor(this.colors().accent)
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .padding({ top: 12, bottom: 12 })
        .accessibilityText('下一章')
        .onClick(() => {
          this.goChapter(1);
        })
    }
    .width('100%')
    .backgroundColor(this.colors().surface)
  }

  @Builder
  tocContent() {
    Column() {
      Row() {
        Text('目录')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.colors().text)
        Blank()
        Text('搜索')
          .fontSize(14)
          .fontColor(this.colors().accent)
          .margin({ right: 12 })
          .accessibilityText('搜索本书内容')
          .onClick(() => {
            this.openSearch();
          })
        Text('共 ' + this.chapters.length.toString() + ' 章')
          .fontSize(12)
          .fontColor(this.colors().subText)
      }
      .width('100%')
      .height(48)
      .padding({ left: 16, right: 16 })

      List() {
        LazyForEach(this.tocSource, (item: BookChapter, index: number) => {
          ListItem() {
            Row() {
              Text((index + 1).toString())
                .fontSize(12)
                .fontColor(this.colors().subText)
                .width(44)
              Text(item.title)
                .fontSize(14)
                .fontColor(index === this.chapterIndex ? this.colors().accent : this.colors().text)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              if (index === this.chapterIndex) {
                Text('阅读中')
                  .fontSize(11)
                  .fontColor(this.colors().accent)
              }
            }
            .width('100%')
            .height(46)
            .padding({ left: 16, right: 16 })
            .accessibilityText('第' + (index + 1).toString() + '章 ' + item.title)
            .onClick(() => {
              this.jumpTo(index);
            })
          }
        }, (item: BookChapter) => item.bookUrl + '_' + item.index.toString())
      }
      .width('100%')
      .layoutWeight(1)
      .cachedCount(8)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().surface)
  }

  @Builder
  settingsContent() {
    SettingsSheet({
      config: this.config,
      onChange: (next: ReadConfig) => {
        this.applyConfig(next);
      },
      onClose: () => {
        this.sheetVisible = false;
      }
    })
  }

  @Builder
  searchContent() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        TextInput({ placeholder: '搜索本书内容', text: this.searchKeyword })
          .layoutWeight(1)
          .height(40)
          .onChange((value: string) => {
            this.searchKeyword = value;
          })
          .onSubmit(() => {
            this.doSearch();
          })
        Button(this.searching ? '搜索中' : '搜索')
          .height(40)
          .enabled(!this.searching && this.searchKeyword.trim().length > 0)
          .onClick(() => {
            this.doSearch();
          })
      }
      .width('100%')

      if (this.searchResults.length > 0) {
        Text('找到 ' + this.searchResults.length.toString() + ' 条')
          .fontSize(12)
          .fontColor(this.colors().subText)
          .width('100%')
      }
      List() {
        ForEach(this.searchResults, (item: SearchResult) => {
          ListItem() {
            Column({ space: 4 }) {
              Text(item.chapterTitle)
                .fontSize(13)
                .fontColor(this.colors().accent)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(item.snippet)
                .fontSize(14)
                .fontColor(this.colors().text)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding({ top: 8, bottom: 8 })
            .accessibilityText(item.chapterTitle + ' ' + item.snippet)
            .onClick(() => {
              this.jumpToChapter(item.chapterIndex);
            })
          }
        }, (item: SearchResult, index: number) => item.chapterIndex.toString() + '-' + index.toString())
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 12 })
  }

  /** 目录/搜索之外的半模态高度：书签 420、划线 460、设置 380 */
  private sheetHeight(): number {
    if (this.sheetType === SHEET_BOOKMARK) {
      return 420;
    }
    if (this.sheetType === SHEET_MARKING) {
      return 460;
    }
    return 380;
  }

  @Builder
  sheetContent() {
    if (this.sheetType === SHEET_TOC) {
      this.tocContent()
    } else if (this.sheetType === SHEET_SEARCH) {
      this.searchContent()
    } else if (this.sheetType === SHEET_BOOKMARK) {
      BookmarkSheet({
        bookmarks: this.bookmarks,
        theme: this.config.theme,
        onJump: (bm: Bookmark) => {
          this.jumpToBookmark(bm);
        },
        onDelete: (bm: Bookmark) => {
          this.deleteBookmark(bm);
        },
        onAdd: () => {
          this.addBookmark();
        }
      })
    } else if (this.sheetType === SHEET_MARKING) {
      MarkingSheet({
        markings: this.markings,
        theme: this.config.theme,
        onJump: (marking: BookMarking) => {
          this.jumpToMarking(marking);
        },
        onDelete: (marking: BookMarking) => {
          this.deleteMarking(marking);
        },
        onAdd: () => {
          this.addChapterMarking();
        }
      })
    } else {
      this.settingsContent()
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.topBar()

        Stack() {
          if (this.pages.length > 0) {
            Column() {
              if (this.showChapterTitle() && this.pageIndex === 0) {
                Text(this.currentTitle())
                  .width('100%')
                  .fontSize(this.titleSizeVp())
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.textColor())
                  .margin({
                    top: this.config.titleTopSpacing,
                    bottom: this.config.titleBottomSpacing
                  })
              }
              // 一段一个 Text：ArkUI 的 Text 没有段间距属性，只能按段拆开各自留 bottom margin
              ForEach(this.pageParagraphs(), (paragraph: string, index: number) => {
                Text(paragraph)
                  .width('100%')
                  .fontSize(this.config.textSize)
                  .lineHeight(this.lineHeightVp())
                  .fontColor(this.textColor())
                  .fontWeight(this.textWeight())
                  .margin({ bottom: this.paragraphSpacingFor(index) })
              }, (paragraph: string, index: number) => {
                // key 带上正文：只靠 index 时换页/换章会复用旧节点而不刷新
                return this.pageIndex.toString() + '|' + index.toString() + '|' + paragraph;
              })
            }
            .width('100%')
            .height('100%')
            .alignItems(HorizontalAlign.Start)
            .padding({
              left: this.config.paddingLeft,
              top: this.config.paddingTop,
              right: this.config.paddingRight,
              bottom: this.config.paddingBottom
            })

            Row() {
              Column()
                .width('34%')
                .height('100%')
                .onClick(() => {
                  this.prevPage();
                })
              Column()
                .layoutWeight(1)
                .height('100%')
              Column()
                .width('34%')
                .height('100%')
                .onClick(() => {
                  this.nextPage();
                })
            }
            .width('100%')
            .height('100%')
          } else {
            Scroll(this.scroller) {
          Column() {
            if (this.showChapterTitle()) {
              Text(this.currentTitle())
                .width('100%')
                .fontSize(this.titleSizeVp())
                .fontWeight(FontWeight.Bold)
                .fontColor(this.textColor())
                .margin({
                  top: this.config.titleTopSpacing,
                  bottom: this.config.titleBottomSpacing
                })
            }
            // 滚动兜底模式同样按段渲染；段后间距统一留，末段尾距对可滚动内容不可见
            ForEach(this.contentParagraphs(), (paragraph: string, index: number) => {
              Text(paragraph)
                .width('100%')
                .fontSize(this.config.textSize)
                .lineHeight(this.lineHeightVp())
                .fontColor(this.textColor())
                .fontWeight(this.textWeight())
                .margin({ bottom: this.paragraphSpacingVp() })
            }, (paragraph: string, index: number) => {
              return index.toString() + '|' + paragraph;
            })
            if (this.content.length === 0) {
              Text(this.loading ? '正在加载…' : this.emptyHint())
                .width('100%')
                .fontSize(14)
                .fontColor(this.colors().subText)
                .margin({ top: 12 })
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({
            left: this.config.paddingLeft,
            top: this.config.paddingTop,
            right: this.config.paddingRight,
            bottom: this.config.paddingBottom
          })
        }
            .width('100%')
            .height('100%')
            .scrollBar(BarState.Off)
          }
        }
        .width('100%')
        .layoutWeight(1)
        // 正文区域底色取阅读配置（bgStr / bgStrNight），工具栏与面板仍用主题色板
        .backgroundColor(this.pageBackground())
        .onAreaChange((oldValue: Area, newValue: Area) => {
          const w: number = Number(newValue.width) * TextLayoutService.densityPx();
          const h: number = Number(newValue.height) * TextLayoutService.densityPx();
          if (w > 0 && h > 0 && (Math.abs(w - this.areaWidthPx) > 2 || Math.abs(h - this.areaHeightPx) > 2)) {
            this.areaWidthPx = w;
            this.areaHeightPx = h;
            this.paginateChapter();
          }
        })

        this.bottomBar()
      }
      .width('100%')
      .height('100%')

      if (this.toast.length > 0) {
        Text(this.toast)
          .fontSize(14)
          .fontColor('#FFFFFF')
          .backgroundColor('#CC000000')
          .borderRadius(18)
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .margin({ bottom: 72 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
    .bindSheet(this.sheetVisible, this.sheetContent(), {
      height: (this.sheetType === SHEET_TOC || this.sheetType === SHEET_SEARCH) ? SheetSize.LARGE : this.sheetHeight(),
      dragBar: true,
      showClose: false,
      backgroundColor: this.colors().surface,
      onDisappear: () => {
        this.sheetVisible = false;
      }
    })
  }
}
