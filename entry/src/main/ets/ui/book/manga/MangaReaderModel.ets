/**
 * 漫画阅读器模型 —— 上游 ui/book/manga/MangaReaderViewModel.kt（1,515 行）中「本端可做」的部分：
 * 会话初始化（书/目录/设置）、章节页加载、翻页与章间跳转、进度写回、菜单/弹层/设置分类、设置写回。
 *
 * 明确不搬（能力或依赖不具备，PORTING.md 有逐条原因）：
 *  - 翻译叠加层（气泡遮罩 + 修复 + OCR + 排版）：上游依赖 ONNX Runtime + ML Kit + Paddle 模型，
 *    鸿蒙 SDK 没有这些运行时，assets/manga-inpaint 只有许可证没有模型；
 *  - Coil 图片管线（渐进加载/边色采样/降采样请求）：本端用 ArkUI Image + PixelMap 解码，语义不同；
 *  - 跨章预合成列表（ChapterTransition/ChapterEdge 的状态机）：本端按章加载，翻到章边界用「上一章/下一章」
 *    按钮或手势，不做预拼接（缓存下载见 #353 PR2 的 CacheActions sheet）；
 *  - 换源/书源操作/缓存操作弹层、自动阅读的完整计时器（只保留速度设置与开关状态）。
 *
 * 数据链（#353 PR1 接线）：章节页**不再由本类自带 loader 取**，改走上游同一条链路
 * `MangaReaderDataGateway.loadChapter` → `data/repository/manga/MangaReaderDataRepository`：
 * 本地 CBZ/zip 走 `LocalMangaLoader`，其余走仓储内部的 `MangaChapterPageLoader`（extractImageUrls 仍是唯一 canonical）。
 *
 * 进度口径与上游一致：Book.durChapterIndex + Book.durChapterPos（页下标），经 BookRepository.upReadProgress 落库。
 */
import { Book, ReadConfig } from '../../../data/entities/Book';
import { BookChapter } from '../../../data/entities/BookChapter';
import { BookChapterDao } from '../../../data/dao/BookChapterDao';
import { BookRepository } from '../../../data/repository/BookRepository';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { MangaSettings } from '../../../help/config/settings/MangaSettings';
import { MangaFooterConfig } from '../../../data/model/MangaFooterConfig';
import { BookSource } from '../../../data/entities/BookSource';
import { AppModule } from '../../../di/AppModule';
import { ChangeSourceCandidate, ChangeSourceUseCase } from '../info/ChangeSourceUseCase';
import { Logger } from '../../../utils/AppLog';
import {
  MangaChapterItem,
  MangaPageItem,
  MangaPageLoadState,
  MangaReaderSettings,
  MangaReaderSheet,
  MangaReaderSettingsCategory,
  MangaReaderSettingKey,
  MangaReaderUiState,
  MangaSourceChoice,
  mangaPageKey
} from './MangaReaderContract';
import { MangaReaderDataGateway } from '../../../domain/gateway/MangaReaderDataGateway';
import { MangaChapterContent } from '../../../domain/model/manga/MangaReaderSessionModels';
import { MangaColorFilterConfig } from './config/MangaReaderConfig';
import { MangaCacheRange, mangaCacheRangeOf } from './MangaCacheRangePolicy';

export class MangaReaderModel {
  private readonly books: BookRepository;
  private readonly chapterDao: BookChapterDao;
  private readonly onState: (state: MangaReaderUiState) => void;
  /**
   * 章节页来源：上游 MangaReaderViewModel 走 MangaReaderDataGateway.loadChapter，由
   * data/repository/manga/MangaReaderDataRepository 分发（本地 CBZ/zip → LocalMangaLoader，其余 → 该仓储内部
   * 的 MangaChapterPageLoader）。本端 UI 侧不再自带第二份 loader（见 PORTING.md「数据链接线」）。
   */
  private readonly dataGateway: MangaReaderDataGateway;
  private book: Book | null = null;
  private rawChapters: BookChapter[] = [];
  private chapterItems: MangaChapterItem[] = [];
  state: MangaReaderUiState = new MangaReaderUiState();

  constructor(books: BookRepository, chapterDao: BookChapterDao, dataGateway: MangaReaderDataGateway,
    onState: (state: MangaReaderUiState) => void) {
    this.books = books;
    this.chapterDao = chapterDao;
    this.dataGateway = dataGateway;
    this.onState = onState;
  }

  private emit(): void {
    this.onState(this.state);
  }

  /** 可读章索引（卷不占号；与上游目录行号口径一致：跳过 isVolume） */
  private firstReadableIndex(from: number): number {
    for (let i = Math.max(0, from); i < this.rawChapters.length; i++) {
      if (!this.rawChapters[i].isVolume) {
        return i;
      }
    }
    return -1;
  }

  private lastReadableIndex(before: number): number {
    for (let i = Math.min(this.rawChapters.length - 1, before); i >= 0; i--) {
      if (!this.rawChapters[i].isVolume) {
        return i;
      }
    }
    return -1;
  }

  /** 上游 Initialize：bookUrl → 书、目录、设置、读进度，然后打开章节 */
  async init(bookUrl: string, chapterIndex: number): Promise<void> {
    this.state.loading = true;
    this.emit();
    try {
      const book: Book | null = await this.books.getBook(bookUrl);
      if (book === null) {
        this.state.errorMessage = '书籍不存在';
        this.state.loading = false;
        this.emit();
        return;
      }
      this.book = book;
      this.state.bookUrl = book.bookUrl;
      this.state.bookName = book.name;
      this.state.bookAuthor = book.author;
      this.state.sourceName = book.origin;
      this.state.inBookshelf = book.groupId >= 0;
      const list: BookChapter[] = await this.chapterDao.getChapterList(bookUrl);
      this.rawChapters = list;
      this.chapterItems = [];
      for (let i = 0; i < list.length; i++) {
        const item: MangaChapterItem = new MangaChapterItem();
        item.index = i;
        item.title = list[i].getDisplayTitle();
        item.url = list[i].url;
        item.isVolume = list[i].isVolume;
        this.chapterItems.push(item);
      }
      this.state.chapterCount = list.length;
      this.refreshSettings();
      let target: number = chapterIndex >= 0 ? chapterIndex : book.durChapterIndex;
      if (target < 0 || target >= list.length) {
        target = 0;
      }
      const readable: number = this.firstReadableIndex(target);
      if (readable < 0) {
        this.state.errorMessage = '没有可读章节';
        this.state.loading = false;
        this.emit();
        return;
      }
      const page: number = target === book.durChapterIndex ? Math.max(0, book.durChapterPos) : 0;
      await this.openChapter(readable, page);
      this.state.loading = false;
      this.emit();
    } catch (err) {
      Logger.error('manga init failed: ' + (err as Error).message);
      this.state.errorMessage = (err as Error).message;
      this.state.loading = false;
      this.emit();
    }
  }

  chapters(): MangaChapterItem[] {
    return this.chapterItems;
  }

  /** 上游 reloadContent：重读当前章（失败后重试） */
  async reloadContent(): Promise<void> {
    await this.openChapter(this.state.chapterIndex, this.state.currentPage);
  }

  /** 上游 OpenChapter：加载章页，成功则落进度 */
  async openChapter(chapterIndex: number, pageIndex: number): Promise<void> {
    const book: Book | null = this.book;
    if (book === null) {
      return;
    }
    if (chapterIndex < 0 || chapterIndex >= this.rawChapters.length) {
      return;
    }
    const chapter: BookChapter = this.rawChapters[chapterIndex];
    if (chapter.isVolume) {
      const next: number = this.firstReadableIndex(chapterIndex + 1);
      if (next >= 0) {
        await this.openChapter(next, 0);
      }
      return;
    }
    this.state.chapterLoading = true;
    this.state.errorMessage = '';
    this.emit();
    try {
      const content: MangaChapterContent = await this.dataGateway.loadChapter(book.bookUrl, chapterIndex);
      const pages: MangaPageItem[] = [];
      for (let i = 0; i < content.pages.length; i++) {
        const item: MangaPageItem = new MangaPageItem();
        item.key = mangaPageKey(book.bookUrl, chapterIndex, i);
        item.imageUrl = content.pages[i].imageUrl;
        item.chapterIndex = chapterIndex;
        item.chapterName = chapter.getDisplayTitle();
        item.pageIndex = i;
        item.pageCount = content.pages[i].pageCount;
        item.loadState = MangaPageLoadState.QUEUED;
        pages.push(item);
      }
      this.state.pages = pages;
      this.state.chapterIndex = chapterIndex;
      this.state.chapterName = chapter.getDisplayTitle();
      this.state.chapterUrl = chapter.url;
      this.state.currentPage = pages.length === 0 ? 0 : Math.min(Math.max(0, pageIndex), pages.length - 1);
      this.state.errorMessage = pages.length === 0 ? '本章没有图片' : '';
      this.state.chapterLoading = false;
      this.emit();
      await this.saveProgress();
    } catch (err) {
      Logger.error('manga chapter load failed: ' + (err as Error).message);
      this.state.pages = [];
      this.state.chapterIndex = chapterIndex;
      this.state.chapterName = chapter.getDisplayTitle();
      this.state.currentPage = 0;
      this.state.errorMessage = (err as Error).message.length === 0 ? '章节加载失败' : (err as Error).message;
      this.state.chapterLoading = false;
      this.emit();
    }
  }

  async nextChapter(): Promise<void> {
    const next: number = this.firstReadableIndex(this.state.chapterIndex + 1);
    if (next >= 0) {
      await this.openChapter(next, 0);
    } else {
      this.state.errorMessage = '没有下一章';
      this.emit();
    }
  }

  async previousChapter(): Promise<void> {
    const prev: number = this.lastReadableIndex(this.state.chapterIndex - 1);
    if (prev >= 0) {
      await this.openChapter(prev, 0);
    } else {
      this.state.errorMessage = '没有上一章';
      this.emit();
    }
  }

  /** 视口翻页回调（只更新状态与进度，不在这里做动画） */
  setCurrentPage(page: number): void {
    if (page === this.state.currentPage) {
      return;
    }
    this.state.currentPage = page;
    this.emit();
    this.saveProgress();
  }

  /** 页加载状态（本端 Image 不提供下载进度，只用于 失败/重试） */
  markPageState(pageIndex: number, loadState: number, message: string): void {
    const pages: MangaPageItem[] = this.state.pages;
    if (pageIndex < 0 || pageIndex >= pages.length) {
      return;
    }
    pages[pageIndex].loadState = loadState;
    pages[pageIndex].errorMessage = message;
    this.state.pages = pages.slice(0);
    this.emit();
  }

  retryPage(pageIndex: number): void {
    this.markPageState(pageIndex, MangaPageLoadState.QUEUED, '');
  }

  async saveProgress(): Promise<void> {
    const book: Book | null = this.book;
    if (book === null) {
      return;
    }
    try {
      await this.books.upReadProgress(book.bookUrl, this.state.chapterIndex, this.state.currentPage);
    } catch (err) {
      Logger.error('manga save progress failed: ' + (err as Error).message);
    }
  }

  // ------------------------------------------------------------ 菜单/弹层

  toggleMenu(): void {
    this.state.menuVisible = !this.state.menuVisible;
    this.emit();
  }

  openSheet(sheet: number): void {
    this.state.activeSheet = sheet;
    this.state.menuVisible = true;
    this.emit();
  }

  closeSheet(): void {
    this.state.activeSheet = MangaReaderSheet.NONE;
    this.emit();
  }

  openSettings(category: number): void {
    this.state.settingsCategory = category;
    this.state.activeSheet = MangaReaderSheet.SETTINGS;
    this.emit();
  }

  closeSettings(): void {
    this.state.activeSheet = MangaReaderSheet.NONE;
    this.emit();
  }

  toggleAutoRead(): void {
    this.state.autoReadEnabled = !this.state.autoReadEnabled;
    this.emit();
  }

  // ------------------------------------------------------------ 设置

  /** 全局设置 + 书级设置合成快照（上游 MangaReaderSettings 的构建口径） */
  private refreshSettings(): void {
    const book: Book | null = this.book;
    const readConfig: ReadConfig | null = book === null ? null : book.readConfig;
    const scrollMode: number | null = readConfig === null ? null : readConfig.mangaScrollMode;
    this.state.settings = MangaReaderSettings.from(SettingsGateways.manga.currentSettings, scrollMode);
    this.state.colorFilter = readConfig === null || readConfig.mangaColorFilter === null
      ? '' : readConfig.mangaColorFilter;
    const filter: MangaColorFilterConfig = MangaColorFilterConfig.fromJson(this.state.colorFilter);
    this.state.settings.filterRed = filter.r;
    this.state.settings.filterGreen = filter.g;
    this.state.settings.filterBlue = filter.b;
    this.state.settings.filterAlpha = filter.a;
    this.state.settings.filterLight = filter.l;
  }

  /** 设置项写回：书级（滚动模式/背景/滤镜）进 Book，其余进全局 MangaSettings */
  async updateNumberSetting(key: string, value: number): Promise<void> {
    const book: Book | null = this.book;
    if (key === MangaReaderSettingKey.SCROLL_MODE) {
      this.state.settings.scrollMode = value;
      if (book !== null) {
        const config: ReadConfig = readConfigOf(book);
        config.mangaScrollMode = value;
        await this.books.update(book);
      }
      this.emit();
      return;
    }
    if (key === MangaReaderSettingKey.BACKGROUND_COLOR) {
      this.state.settings.backgroundColor = value;
      if (book !== null) {
        const config: ReadConfig = readConfigOf(book);
        config.mangaBackground = value.toString();
        await this.books.update(book);
      }
      this.emit();
      return;
    }
    if (isFilterKey(key) && book !== null) {
      const config: ReadConfig = readConfigOf(book);
      const filter: MangaColorFilterConfig = MangaColorFilterConfig.fromJson(config.mangaColorFilter);
      applyFilter(filter, key, value);
      config.mangaColorFilter = filter.toJson();
      await this.books.update(book);
      this.refreshSettings();
      this.emit();
      return;
    }
    if (isFooterKey(key)) {
      applyFooterInt(this.state.settings, key, value);
      persistFooterBool(key, value !== 0);
      this.emit();
      return;
    }
    SettingsGateways.manga.update((current: MangaSettings): MangaSettings => {
      applyMangaSettingNumber(current, key, value);
      return current;
    });
    this.refreshSettings();
    this.emit();
  }

  async updateBoolSetting(key: string, value: boolean): Promise<void> {
    if (key === MangaReaderSettingKey.AUTO_BACKGROUND) {
      SettingsGateways.manga.update((current: MangaSettings): MangaSettings => {
        current.autoBackground = value;
        return current;
      });
      this.refreshSettings();
      this.emit();
      return;
    }
    if (isFooterKey(key)) {
      applyFooterBool(this.state.settings, key, value);
      persistFooterBool(key, value);
      this.emit();
      return;
    }
    SettingsGateways.manga.update((current: MangaSettings): MangaSettings => {
      applyMangaSettingBool(current, key, value);
      return current;
    });
    this.refreshSettings();
    this.emit();
  }

  /** 双页开关成组提交（与上游一次 copy 原子写一致） */
  async updateDoublePage(mode: number, coverSingle: boolean, invert: boolean, shift: boolean): Promise<void> {
    this.state.settings.doublePageMode = mode;
    this.state.settings.doublePageCoverSingle = coverSingle;
    this.state.settings.doublePageInvert = invert;
    this.state.settings.doublePageShift = shift;
    SettingsGateways.manga.update((current: MangaSettings): MangaSettings => {
      current.doublePageMode = mode;
      current.doublePageCoverSingle = coverSingle;
      current.doublePageInvert = invert;
      current.doublePageShift = shift;
      return current;
    });
    this.emit();
  }

  /** 上游 autoBackground：按页边色决定背景（本端简化为黑/白两档，见 PORTING.md） */
  autoBackgroundColor(): number {
    if (!this.state.settings.autoBackground) {
      return this.state.settings.backgroundColor;
    }
    return 0xFF000000;
  }

  // ------------------------------------------------------------ 源操作 / 缓存（#353 PR2）

  /** 上游 MangaReaderIntent.OpenSourceActions → showSheet(MangaReaderSheet.SourceActions) */
  openSourceActions(): void {
    this.openSheet(MangaReaderSheet.SOURCE_ACTIONS);
  }

  /** 上游 MangaReaderIntent.OpenCacheActions → showSheet(MangaReaderSheet.CacheActions) */
  openCacheActions(): void {
    this.openSheet(MangaReaderSheet.CACHE_ACTIONS);
  }

  /**
   * 上游 MangaReaderIntent.RefreshChapter（MangaReaderViewModel.kt:264-272）：
   * setMenuVisible(false) → invalidateCurrentChapter → RetryChapter。
   * 本端：先丢落盘内容（动作仓储 invalidateChapter），再丢内存章缓存（网关 retainChapterResources），
   * 最后重取当前章。
   */
  async refreshChapter(): Promise<void> {
    const book: Book | null = this.book;
    if (book === null || this.state.chapterIndex < 0) {
      return;
    }
    const chapterIndex: number = this.state.chapterIndex;
    this.state.menuVisible = false;
    try {
      await AppModule.mangaReaderActionRepository.invalidateChapter(book.bookUrl, chapterIndex);
      // 传空集 = 丢掉全部保留章缓存（上游 retainChapterResources 的语义：释放窗口外的章资源）
      await this.dataGateway.retainChapterResources(book.bookUrl, new Set<number>());
    } catch (err) {
      Logger.warn('manga refreshChapter invalidate failed: ' + (err as Error).message);
    }
    await this.reloadContent();
  }

  /**
   * 换源面板：拉启用中的书源（排除当前源）。上游 MangaReaderIntent.ChangeSource 打开 ChangeSourceSheet；
   * 本端把「选源」并在同一 sheet 内（视图组织，见 PORTING.md §4.2b）。
   * 书源列表复用 AppModule.bookSources（与 BookInfoViewModel.openSourcePicker 同一入口）。
   */
  async loadSourceChoices(): Promise<void> {
    const book: Book | null = this.book;
    if (book === null) {
      return;
    }
    this.state.changeSourceLoading = true;
    this.state.changeSourceMessage = '';
    this.emit();
    const choices: MangaSourceChoice[] = [];
    try {
      const sources: BookSource[] = await AppModule.bookSources.getAllEnabled();
      for (let i = 0; i < sources.length; i++) {
        const source: BookSource = sources[i];
        if (source.bookSourceUrl === book.origin) {
          continue;
        }
        const choice: MangaSourceChoice = new MangaSourceChoice();
        choice.sourceUrl = source.bookSourceUrl;
        choice.sourceName = source.bookSourceName;
        choices.push(choice);
      }
    } catch (err) {
      Logger.error('manga loadSourceChoices failed: ' + (err as Error).message);
    }
    this.state.sourceChoices = choices;
    this.state.changeSourceLoading = false;
    this.emit();
  }

  /**
   * 上游 MangaReaderIntent.ChangeSourceBook(book, toc) → MangaReaderActionRepository.changeSource(
   * currentBookUrl, book, toc)。本端先按「书名 + 作者」在该源精确找书（canonical
   * ui/book/info/ChangeSourceUseCase.findCandidate，不新写第二套换源实现），再走动作仓储落库
   * （旧书删 / 新书插 / 目录替换 / 广播 SOURCE_CHANGED），最后按新书续读进度重开。
   */
  async changeSourceTo(sourceUrl: string): Promise<void> {
    const book: Book | null = this.book;
    if (book === null) {
      return;
    }
    const source: BookSource | null = await AppModule.bookSourceDao.getBookSource(sourceUrl);
    if (source === null) {
      this.state.changeSourceMessage = '书源不存在';
      this.emit();
      return;
    }
    this.state.changeSourceLoading = true;
    this.state.changeSourceMessage = '正在搜索…';
    this.emit();
    let candidate: ChangeSourceCandidate | null = null;
    try {
      candidate = await ChangeSourceUseCase.findCandidate(source, book.name, book.author);
    } catch (err) {
      Logger.error('manga changeSourceTo findCandidate failed: ' + (err as Error).message);
    }
    if (candidate === null) {
      this.state.changeSourceLoading = false;
      this.state.changeSourceMessage = '该源未找到同名书或目录';
      this.emit();
      return;
    }
    try {
      await AppModule.mangaReaderActionRepository.changeSource(book.bookUrl, candidate.book, candidate.chapters);
    } catch (err) {
      this.state.changeSourceLoading = false;
      this.state.changeSourceMessage = '换源失败：' + (err as Error).message;
      this.emit();
      return;
    }
    this.state.changeSourceLoading = false;
    this.state.changeSourceMessage = '';
    this.closeSheet();
    // 换源后按新书重开（进度由 migrateTo 搬进新书，故用 -1 = 续读）
    await this.init(candidate.book.bookUrl, -1);
  }

  /**
   * 上游 private fun cacheChapters(selection)（MangaReaderViewModel.kt:1078-1107）：
   * chapterCount 守卫 → FOLLOWING 在末章提示「没有下一章」并关 sheet → 关 sheet → 按 selection 入队。
   * 区间算法只用 canonical MangaCacheRangePolicy.mangaCacheRangeOf（不写第二份）。
   * 入队走 canonical 缓存入口 AppModule.cacheBookDownload.startByRange（上游 executeRange 的等价入口）。
   */
  async cacheChapters(selection: number): Promise<void> {
    const book: Book | null = this.book;
    if (book === null || this.state.chapterCount <= 0) {
      return;
    }
    const range: MangaCacheRange | null = mangaCacheRangeOf(selection, this.state.chapterIndex,
      this.state.chapterCount);
    if (range === null) {
      this.state.errorMessage = '没有下一章';
      this.closeSheet();
      this.emit();
      return;
    }
    this.closeSheet();
    try {
      await AppModule.cacheBookDownload.startByRange(book.bookUrl, range.start, range.end);
      this.state.errorMessage = '';
    } catch (err) {
      this.state.errorMessage = '缓存入队失败：' + (err as Error).message;
    }
    this.emit();
  }

  clearError(): void {
    this.state.errorMessage = '';
    this.emit();
  }

  dispose(): void {
    // 上游 releaseAllChapterResources()：仓储内部丢掉章缓存并关本地阅读器句柄
    this.dataGateway.releaseAllChapterResources();
  }
}

/** 上游 books.readConfig 的懒创建：库里没配置时先建一个再写书级设置 */
function readConfigOf(book: Book): ReadConfig {
  if (book.readConfig === null) {
    book.readConfig = new ReadConfig();
  }
  return book.readConfig;
}

function isFilterKey(key: string): boolean {
  return key === MangaReaderSettingKey.FILTER_RED || key === MangaReaderSettingKey.FILTER_GREEN ||
    key === MangaReaderSettingKey.FILTER_BLUE || key === MangaReaderSettingKey.FILTER_ALPHA ||
    key === MangaReaderSettingKey.FILTER_LIGHT;
}

function isFooterKey(key: string): boolean {
  return key === MangaReaderSettingKey.HIDE_FOOTER || key === MangaReaderSettingKey.HIDE_CHAPTER_NAME ||
    key === MangaReaderSettingKey.HIDE_PAGE_NUMBER || key === MangaReaderSettingKey.HIDE_PROGRESS;
}

function applyFilter(filter: MangaColorFilterConfig, key: string, value: number): void {
  if (key === MangaReaderSettingKey.FILTER_RED) {
    filter.r = value;
  } else if (key === MangaReaderSettingKey.FILTER_GREEN) {
    filter.g = value;
  } else if (key === MangaReaderSettingKey.FILTER_BLUE) {
    filter.b = value;
  } else if (key === MangaReaderSettingKey.FILTER_ALPHA) {
    filter.a = value;
  } else if (key === MangaReaderSettingKey.FILTER_LIGHT) {
    filter.l = value;
  }
}

function applyFooterBool(settings: MangaReaderSettings, key: string, value: boolean): void {
  if (key === MangaReaderSettingKey.HIDE_FOOTER) {
    settings.hideFooter = value;
  } else if (key === MangaReaderSettingKey.HIDE_CHAPTER_NAME) {
    settings.hideChapterName = value;
  } else if (key === MangaReaderSettingKey.HIDE_PAGE_NUMBER) {
    settings.hidePageNumber = value;
  } else if (key === MangaReaderSettingKey.HIDE_PROGRESS) {
    settings.hideProgress = value;
  }
}

function applyFooterInt(settings: MangaReaderSettings, key: string, value: number): void {
  // 页脚当前只有布尔项；数字通道保留，避免以后加数字项时改调用签名
  if (key.length === 0) {
    settings.hideFooter = value !== 0;
  }
}

/**
 * 上游 MangaReaderViewModel.updateFooterSetting（MangaReaderViewModel.kt:1040-1060）：
 * 读 settings.footerConfig → GSON 反序列化 → 改一项 → GSON 序列化写回。
 * 本端等价：SettingsGateways.manga.update 改 MangaSettings.footerConfig，落 PreferKey.mangaFooterConfig
 * （上游 MangaSettingsRepository.kt:43/93），因此页脚开关跨会话、跨重启保持。
 */
function persistFooterBool(key: string, value: boolean): void {
  SettingsGateways.manga.update((current: MangaSettings): MangaSettings => {
    const config: MangaFooterConfig = MangaFooterConfig.fromJson(current.footerConfig);
    if (key === MangaReaderSettingKey.HIDE_FOOTER) {
      config.hideFooter = value;
    } else if (key === MangaReaderSettingKey.HIDE_CHAPTER_NAME) {
      config.hideChapterName = value;
    } else if (key === MangaReaderSettingKey.HIDE_PAGE_NUMBER) {
      config.hidePageNumber = value;
    } else if (key === MangaReaderSettingKey.HIDE_PROGRESS) {
      config.hideProgressRatio = value;
    }
    current.footerConfig = config.toJson();
    return current;
  });
}

function applyMangaSettingBool(current: MangaSettings, key: string, value: boolean): void {
  if (key === MangaReaderSettingKey.DISABLE_SCALE) {
    current.disableMangaScale = value;
  } else if (key === MangaReaderSettingKey.DISABLE_SCROLL_ANIMATION) {
    current.disableMangaScrollAnimation = value;
  } else if (key === MangaReaderSettingKey.DISABLE_CROSS_FADE) {
    current.disableMangaCrossFade = value;
  } else if (key === MangaReaderSettingKey.DISABLE_CLICK_SCROLL) {
    current.disableClickScroll = value;
  } else if (key === MangaReaderSettingKey.LONG_PRESS) {
    current.longClick = value;
  } else if (key === MangaReaderSettingKey.HIDE_TITLE) {
    current.hideTitle = value;
  } else if (key === MangaReaderSettingKey.ENABLE_GRAY) {
    current.enableGray = value;
  } else if (key === MangaReaderSettingKey.ENABLE_EINK) {
    current.enableEInk = value;
  } else if (key === MangaReaderSettingKey.VOLUME_KEY_PAGE) {
    current.volumeKeyPage = value;
  } else if (key === MangaReaderSettingKey.AUTO_BACKGROUND) {
    current.autoBackground = value;
  } else if (key === MangaReaderSettingKey.DOUBLE_PAGE_COVER_SINGLE) {
    current.doublePageCoverSingle = value;
  } else if (key === MangaReaderSettingKey.DOUBLE_PAGE_INVERT) {
    current.doublePageInvert = value;
  } else if (key === MangaReaderSettingKey.DOUBLE_PAGE_SHIFT) {
    current.doublePageShift = value;
  }
}

function applyMangaSettingNumber(current: MangaSettings, key: string, value: number): void {
  if (key === MangaReaderSettingKey.SIDE_PADDING) {
    current.webtoonSidePaddingDp = value;
  } else if (key === MangaReaderSettingKey.PAGE_SCALE_TYPE) {
    current.pageScaleType = value;
  } else if (key === MangaReaderSettingKey.ZOOM_START_POSITION) {
    current.zoomStartPosition = value;
  } else if (key === MangaReaderSettingKey.WIDE_PAGE_MODE) {
    current.widePageMode = value;
  } else if (key === MangaReaderSettingKey.DOUBLE_PAGE_MODE) {
    current.doublePageMode = value;
  } else if (key === MangaReaderSettingKey.EINK_THRESHOLD) {
    current.eInkThreshold = value;
  } else if (key === MangaReaderSettingKey.AUTO_READ_SPEED) {
    current.autoPageSpeed = value;
  } else if (key === MangaReaderSettingKey.BACKGROUND_COLOR) {
    current.background = value;
  } else if (key === MangaReaderSettingKey.SCROLL_MODE) {
    current.scrollMode = value;
  }
}
