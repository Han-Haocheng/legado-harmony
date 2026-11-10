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
import { display } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { EpubBookParser } from '../service/EpubBookParser';
import {
  IMAGE_PLACEHOLDER,
  ReaderContentBlock,
  ReaderContentBlocks,
  ReaderImagePathResolver,
  ReaderImageSize
} from '../reader/model/ReaderContentBlock';
import { ReaderContentBlockLayout } from '../service/ReaderContentBlockLayout';
import { ReaderImageLoader, ReaderLoadedImage } from './ReaderImageLoader';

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

/** ReaderPageRenderItem 的构造参数。 */
interface ReaderPageRenderItemOptions {
  kind: 'Text' | 'Image';
  text?: string;
  imagePath?: string;
  pixelMap?: image.PixelMap;
  widthVp?: number;
  heightVp?: number;
}

/**
 * 图片页的渲染单元：一段文字或一张已解码图片。
 *
 * 图片页不能按页文本（page.text 里图片是 U+FFFC）渲染，只能回到分页器产出的元素：
 * 逐字元素按 paragraphIndex 并回段落文字，图片元素单独成项。文本页仍走原来的
 * pageParagraphs() 路径，保证既有排版不变。
 */
class ReaderPageRenderItem {
  readonly kind: 'Text' | 'Image';
  readonly text: string;
  readonly imagePath: string;
  /** kind === 'Image' 时保证非 null（加载失败的图片在构造前已降级成「[图片]」文本项）。 */
  readonly pixelMap: image.PixelMap | null;
  readonly widthVp: number;
  readonly heightVp: number;

  constructor(options: ReaderPageRenderItemOptions) {
    this.kind = options.kind;
    this.text = options.text !== undefined ? options.text : '';
    this.imagePath = options.imagePath !== undefined ? options.imagePath : '';
    this.pixelMap = options.pixelMap !== undefined ? options.pixelMap : null;
    this.widthVp = options.widthVp !== undefined ? options.widthVp : 0;
    this.heightVp = options.heightVp !== undefined ? options.heightVp : 0;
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
  /** 正文块（文本 + 图片）：分页输入；图片取不到时在加载阶段被替换成「[图片]」文本块 */
  @State contentBlocks: ReaderContentBlock[] = [];
  private areaWidthPx: number = 0;
  /** 进入阅读页的时间，退出时结算阅读时长 */
  private enterTimeMs: number = 0;
  private areaHeightPx: number = 0;
  @State toast: string = '';

  private scroller: Scroller = new Scroller();
  private tocSource: ChapterDataSource = new ChapterDataSource();
  /** 正文图片解码缓存（换章清空，见 ReaderImageLoader） */
  private imageLoader: ReaderImageLoader = new ReaderImageLoader();
  /** 图片包内路径 → 原始像素尺寸；分页按它算图片块占位高度 */
  private imageSizes: Map<string, ReaderImageSize> = new Map<string, ReaderImageSize>();
  /** 图片字节读取器：只有本地 EPUB 有；TXT 书为 null（正文里不会有图片块） */
  private imageParser: EpubBookParser | null = null;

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

  /** 当前页是否含图片元素：含图片才走元素渲染分支，纯文本页保持既有按段渲染 */
  private pageHasImage(): boolean {
    if (this.pages.length === 0 || this.pageIndex < 0 || this.pageIndex >= this.pages.length) {
      return false;
    }
    for (const element of this.pages[this.pageIndex].elements) {
      if (element.kind === 'Image') {
        return true;
      }
    }
    return false;
  }

  /**
   * 图片页的渲染单元：逐字元素按 paragraphIndex 并回段落，图片元素按分页算出的宽高单独成项。
   *
   * 为什么不能直接用页文本：分页器把图片写成 U+FFFC 占位符（page.text），拿它渲染只会显示
   * 一个豆腐块。图片页必须回到元素层，图片才能变成 Image() 组件。
   *
   * 文本仍按段落流式排版（与文本页同一套字号/行距），不逐行绝对定位：分页器的行坐标是按
   * 逐字测量算的，和 ArkUI 实际排版有亚像素差，硬套绝对坐标反而会跳行。
   */
  private pageRenderItems(): ReaderPageRenderItem[] {
    const items: ReaderPageRenderItem[] = [];
    if (this.pages.length === 0 || this.pageIndex < 0 || this.pageIndex >= this.pages.length) {
      return items;
    }
    const page: ReaderPage = this.pages[this.pageIndex];
    const density: number = TextLayoutService.densityPx();
    let text: string = '';
    let paragraphIndex: number = -1;
    for (const element of page.elements) {
      if (element.kind === 'Text') {
        if (text.length > 0 && element.paragraphIndex !== paragraphIndex) {
          items.push(new ReaderPageRenderItem({ kind: 'Text', text: text }));
          text = '';
        }
        if (text.length === 0) {
          paragraphIndex = element.paragraphIndex;
        }
        text += element.value;
        continue;
      }
      if (element.kind === 'Image') {
        if (text.length > 0) {
          items.push(new ReaderPageRenderItem({ kind: 'Text', text: text }));
          text = '';
        }
        const loaded: ReaderLoadedImage | null = this.imageLoader.get(element.source);
        if (loaded === null) {
          // 解码缓存里没有（超限淘汰 / 换章后未重新解码）：占位一行，绝不空着
          items.push(new ReaderPageRenderItem({ kind: 'Text', text: IMAGE_PLACEHOLDER }));
          continue;
        }
        items.push(new ReaderPageRenderItem({
          kind: 'Image',
          imagePath: element.source,
          pixelMap: loaded.pixelMap,
          widthVp: element.bounds.width / density,
          heightVp: element.bounds.height / density
        }));
      }
    }
    if (text.length > 0) {
      items.push(new ReaderPageRenderItem({ kind: 'Text', text: text }));
    }
    return items;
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
      this.contentBlocks = [];
      return;
    }
    this.loading = true;
    try {
      const chapter: BookChapter = this.chapters[this.chapterIndex];
      const parser = AppServices.parserOf(this.book);
      const raw: string = await parser.loadChapterContent(this.book, chapter);
      // 正文处理只走这一处，阶段顺序与上游 ContentProcessor 一致：
      //   缩进 → null 哨兵 → 去重复标题 → 段落重排 → 简繁转换 → 替换净化 → 加标题 → NBSP → 切段。
      // 规则读取留在调用方（管线本身同步）；阅读页自己渲染章节标题，这里 includeTitle 传 false 避免标题重复。
      const rules: ReplaceRule[] = await AppServices.replaceRules.queryAll();
      // 图片通道：只有本地 EPUB 解析器能按包内路径取字节；TXT 书传 null（标签按旧行为剥掉）
      const imageParser: EpubBookParser | null = parser instanceof EpubBookParser ? parser : null;
      this.imageParser = imageParser;
      this.imageLoader.clear();
      const resolver: ReaderImagePathResolver | null =
        imageParser === null ? null : this.imageResolverFor(chapter, imageParser);
      // 首行缩进由管线阶段 0 拼进正文（渲染层没有缩进通道），所以要把阅读设置传进工厂
      const processor: ContentProcessor = createContentProcessor(
        this.book, chapter, rules, this.config.paragraphIndent, resolver);
      const paragraphs: string[] = processor.getContent(raw, false).contents;
      // 段落 → 正文块（文本 / 图片），再把图片字节读出来解码：失败的在 prepareChapterImages 里降级成「[图片]」
      this.contentBlocks = await this.prepareChapterImages(ReaderContentBlocks.fromParagraphs(paragraphs));
      // 书签/划线摘录与滚动兜底仍用纯文本投影（图片投影成「[图片]」，不把标签漏给用户）
      this.content = ReaderContentBlocks.textProjection(this.contentBlocks);
      this.pages = [];
      this.pageIndex = 0;
      this.paginateChapter();
    } catch (err) {
      Logger.error('loadChapter failed: ' + JSON.stringify(err));
      this.content = '';
      this.contentBlocks = [];
      this.showToast('正文加载失败');
    } finally {
      this.loading = false;
    }
  }

  /** 图片路径解析闭包：把当前章节的 <img src> 解析成 EPUB 包内路径，取不到返回 null */
  private imageResolverFor(chapter: BookChapter, parser: EpubBookParser): ReaderImagePathResolver {
    return (src: string): string | null => {
      const path: string = parser.resolveImagePath(this.book, chapter, src);
      return path.length > 0 ? path : null;
    };
  }

  /**
   * 读取并解码本章图片：成功的图片块保留（原始像素尺寸记进 imageSizes），失败的替换成「[图片]」文本块。
   *
   * 为什么在加载阶段一次做完：分页需要图片原始像素尺寸、渲染需要 PixelMap，两者都是异步的；
   * 放进 build() 会把渲染变成异步流程。图片型 EPUB 通常一章一张图，一次加载的开销可以接受；
   * 解码结果有上限缓存（ReaderImageLoader.CACHE_LIMIT），超出的按最旧淘汰。
   */
  private async prepareChapterImages(blocks: ReaderContentBlock[]): Promise<ReaderContentBlock[]> {
    this.imageSizes = new Map<string, ReaderImageSize>();
    const parser: EpubBookParser | null = this.imageParser;
    if (parser === null) {
      return this.replaceImagesWithPlaceholder(blocks);
    }
    const maxWidthPx: number = Math.max(this.contentWidthPx(), 1);
    const maxHeightPx: number = Math.max(this.contentHeightPx(), 1);
    const out: ReaderContentBlock[] = [];
    for (const block of blocks) {
      if (block.kind !== 'Image') {
        out.push(block);
        continue;
      }
      const bytes: ArrayBuffer | null = await parser.readImageBytes(this.book, block.imagePath);
      if (bytes === null) {
        out.push(ReaderContentBlock.text(IMAGE_PLACEHOLDER));
        continue;
      }
      const loaded: ReaderLoadedImage | null = await this.imageLoader.decode(
        block.imagePath, bytes, maxWidthPx, maxHeightPx);
      if (loaded === null) {
        out.push(ReaderContentBlock.text(IMAGE_PLACEHOLDER));
        continue;
      }
      this.imageSizes.set(block.imagePath, new ReaderImageSize(loaded.widthPx, loaded.heightPx));
      out.push(block);
    }
    return out;
  }

  /** 没有图片通道时把图片块降级成占位文本（理论上不会出现，兜住脏数据） */
  private replaceImagesWithPlaceholder(blocks: ReaderContentBlock[]): ReaderContentBlock[] {
    const out: ReaderContentBlock[] = [];
    for (const block of blocks) {
      out.push(block.kind === 'Image' ? ReaderContentBlock.text(IMAGE_PLACEHOLDER) : block);
    }
    return out;
  }

  /** 视口尺寸（px）：onAreaChange 还没测量时用屏幕尺寸兜底，图片解码上限不能是 1px */
  private viewportWidthPx(): number {
    if (this.areaWidthPx > 0) {
      return this.areaWidthPx;
    }
    try {
      return display.getDefaultDisplaySync().width;
    } catch (err) {
      return 720;
    }
  }

  private viewportHeightPx(): number {
    if (this.areaHeightPx > 0) {
      return this.areaHeightPx;
    }
    try {
      return display.getDefaultDisplaySync().height;
    } catch (err) {
      return 1280;
    }
  }

  /** 正文内容区宽/高（px）：分页与图片解码上限共用同一口径 */
  private contentWidthPx(): number {
    const density: number = TextLayoutService.densityPx();
    const width: number = this.viewportWidthPx() - (this.config.paddingLeft + this.config.paddingRight) * density;
    return width > 0 ? width : this.viewportWidthPx();
  }

  private contentHeightPx(): number {
    const density: number = TextLayoutService.densityPx();
    const height: number = this.viewportHeightPx() - (this.config.paddingTop + this.config.paddingBottom) * density;
    return height > 0 ? height : this.viewportHeightPx();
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
    if (this.contentBlocks.length === 0 || this.areaWidthPx <= 0 || this.areaHeightPx <= 0) {
      this.pages = [];
      return;
    }
    try {
      const density: number = TextLayoutService.densityPx();
      const fontSizePx: number = this.config.textSize * density;
      // 上游把行距存成 1/10 倍数（lineSpacingExtra = 12 即 1.2 倍），这里换算回倍数再乘字号
      const lineHeightPx: number = fontSizePx * (this.config.lineSpacingExtra / 10);
      // 文本块逐字测量复用 TextLayoutService；图片块按原始像素尺寸单独成块（ReaderMeasuredBlockImage）
      const blocks = ReaderContentBlockLayout.buildBlocks(
        this.getUIContext(), this.contentBlocks, fontSizePx, lineHeightPx,
        this.textColorArgb(), this.imageSizes);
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

  /**
   * 图片页正文：段落文字 + Image() 图片。
   *
   * Image() 的入参是 PixelMap（ArkUI 的 Image 只接受 PixelMap / ResourceStr / DrawableDescriptor，
   * 不接受 ArrayBuffer）：字节由 EpubBookParser.readImageBytes 从 zip 读出，再经 ReaderImageLoader
   * 用 ImageKit 解码。加载失败的图片在 pageRenderItems() 里已经降级成「[图片]」文本项。
   */
  @Builder
  imagePageItems() {
    ForEach(this.pageRenderItems(), (item: ReaderPageRenderItem, index: number) => {
      if (item.kind === 'Image') {
        Row() {
          if (item.pixelMap !== null) {
            Image(item.pixelMap)
              .width(item.widthVp)
              .height(item.heightVp)
              .objectFit(ImageFit.Contain)
              .accessibilityText('正文图片')
          }
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .margin({ bottom: this.paragraphSpacingVp() })
      } else {
        Text(item.text)
          .width('100%')
          .fontSize(this.config.textSize)
          .lineHeight(this.lineHeightVp())
          .fontColor(this.textColor())
          .fontWeight(this.textWeight())
          .margin({ bottom: this.paragraphSpacingVp() })
      }
    }, (item: ReaderPageRenderItem, index: number) => {
      return this.pageIndex.toString() + '|' + index.toString() + '|' + item.kind + '|' +
        (item.kind === 'Image' ? item.imagePath : item.text);
    })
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
              if (this.pageHasImage()) {
                // 图片页：按分页器产出的元素渲染（文本并回段落 + 图片用 Image()）
                this.imagePageItems()
              } else {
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
