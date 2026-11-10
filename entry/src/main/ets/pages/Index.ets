import { common } from '@kit.AbilityKit';
import { AppServices } from '../service/AppServices';
import { Book, BookReadConfig } from '../data/entities/Book';
import { BookType } from '../constant/BookType';
import { ReadConfig } from '../help/config/ReadBookConfig';
import { Logger } from '../utils/AppLog';
import { BookshelfView } from '../view/BookshelfView';
import { ReaderView } from '../view/ReaderView';
import { ReplaceRuleView } from '../view/ReplaceRuleView';
import { ReplaceRule } from '../data/entities/ReplaceRule';
import { Bookmark } from '../data/entities/Bookmark';
import { BackupService, AndroidBackupData } from '../service/BackupService';
import { relocateChapterIndex } from '../help/book/BookHelp';
import { BookInfoView } from '../view/BookInfoView';
import { BookChapter } from '../data/entities/BookChapter';
import { BookGroup } from '../data/entities/BookGroup';
import { TxtTocRule } from '../data/entities/TxtTocRule';
import { TxtTocRuleView } from '../view/TxtTocRuleView';
import { ShelfSearchView } from '../view/ShelfSearchView';
import { BookSourceImport, BookSourceImportResult } from '../service/BookSourceImport';
import { BookSourceView } from '../view/BookSourceView';
import { BookSourceEditView } from '../view/BookSourceEditView';
import { WebService, WebServiceStatus } from '../service/WebService';
import { SourceSearchView } from '../view/SourceSearchView';
import { OnlineBookParser } from '../service/OnlineBookParser';

/** 底部面板类型 */
const SHEET_BACKUP: number = 1;
const SHEET_EDIT_BOOK: number = 2;
const SHEET_GROUP_PICKER: number = 3;
const SHEET_GROUP_EDITOR: number = 4;
const SHEET_WEB: number = 5;

/**
 * 应用壳：书架 / 阅读页二选一，负责服务初始化与书架数据刷新。
 */
@Entry
@Component
struct Index {
  @State books: Book[] = [];
  @State readerVisible: boolean = false;
  @State currentBook: Book = new Book();
  @State loading: boolean = false;
  @State toast: string = '';
  @State readConfig: ReadConfig = new ReadConfig();
  @State replaceVisible: boolean = false;
  @State replaceRules: ReplaceRule[] = [];
  @State infoVisible: boolean = false;
  @State infoChapters: BookChapter[] = [];
  @State infoLoading: boolean = false;
  @State groups: BookGroup[] = [];
  @State currentGroupId: number = 0;
  /** 全量书架，books 是它在当前分组下的投影 */
  @State allBooks: Book[] = [];
  /** 当前打开的底部面板：0 无 / 1 备份 / 2 编辑书籍 / 3 选分组 / 4 新建分组 */
  @State activeSheet: number = 0;
  @State tocRuleVisible: boolean = false;
  @State tocRules: TxtTocRule[] = [];
  @State searchVisible: boolean = false;
  /** 书源管理页 */
  @State sourceVisible: boolean = false;
  /** 在线搜书页（用书源搜书） */
  @State sourceSearchVisible: boolean = false;
  /** 书源编辑页（S3）：与列表页同一个 if/else 分支，关掉后列表页会重新挂载并重读库 */
  @State sourceEditVisible: boolean = false;
  /** 正在编辑的书源 URL；空串 = 新建 */
  @State editingSourceUrl: string = '';
  /** 内置 Web 服务开关状态（地址形如 http://192.168.x.x:1122） */
  @State webRunning: boolean = false;
  @State webAddress: string = '';
  @State webMessage: string = '';
  @State webBusy: boolean = false;
  @State groupDraft: string = '';
  /** 0=网格 1=列表（PersistentStorage 持久化） */
  @StorageLink('shelfLayout') shelfLayout: number = 0;
  /** 0=阅读时间 1=书名 2=添加时间 */
  @StorageLink('shelfSort') shelfSort: number = 0;
  @State editName: string = '';
  @State editAuthor: string = '';
  private editTarget: Book = new Book();

  aboutToAppear(): void {
    PersistentStorage.persistProp('shelfLayout', 0);
    PersistentStorage.persistProp('shelfSort', 0);
    this.initServices();
  }

  /** 打开替换净化规则页并刷新列表 */
  private async openReplace(): Promise<void> {
    this.replaceVisible = true;
    await this.loadReplaceRules();
  }

  private async loadReplaceRules(): Promise<void> {
    try {
      this.replaceRules = await AppServices.replaceRules.queryAll();
    } catch (err) {
      Logger.error('loadReplaceRules failed: ' + (err as Error).message);
      this.showToast('规则加载失败');
    }
  }

  private async toggleRule(rule: ReplaceRule): Promise<void> {
    try {
      await AppServices.replaceRules.setEnabled(rule.id, !rule.isEnabled);
      await this.loadReplaceRules();
    } catch (err) {
      Logger.error('toggleRule failed: ' + (err as Error).message);
      this.showToast('操作失败');
    }
  }

  private async deleteRule(rule: ReplaceRule): Promise<void> {
    try {
      await AppServices.replaceRules.delete(rule.id);
      await this.loadReplaceRules();
      this.showToast('已删除');
    } catch (err) {
      Logger.error('deleteRule failed: ' + (err as Error).message);
      this.showToast('删除失败');
    }
  }

  private async saveRule(rule: ReplaceRule): Promise<void> {
    try {
      if (rule.id === 0) {
        await AppServices.replaceRules.insert(rule);
      } else {
        await AppServices.replaceRules.update(rule);
      }
      await this.loadReplaceRules();
      this.showToast('已保存');
    } catch (err) {
      Logger.error('saveRule failed: ' + (err as Error).message);
      this.showToast('保存失败');
    }
  }

  /** 备份与恢复入口：面板里三选一 */
  private openBackup(): void {
    this.activeSheet = SHEET_BACKUP;
  }

  /** Web 服务面板：打开时同步一次真实状态（可能上次已在运行） */
  private async openWebService(): Promise<void> {
    this.activeSheet = SHEET_WEB;
    await this.refreshWebStatus();
  }

  private async refreshWebStatus(): Promise<void> {
    const status: WebServiceStatus = await WebService.status();
    this.webRunning = status.running;
    this.webAddress = status.address;
    this.webMessage = status.message;
  }

  /** 启动/停止内置 Web 服务 */
  private async toggleWebService(): Promise<void> {
    if (this.webBusy) {
      return;
    }
    this.webBusy = true;
    try {
      const host = this.getUIContext().getHostContext();
      if (host === undefined) {
        this.showToast('未获取到应用上下文');
        return;
      }
      const status: WebServiceStatus = this.webRunning
        ? await WebService.stop()
        : await WebService.start(host as common.UIAbilityContext);
      this.webRunning = status.running;
      this.webAddress = status.address;
      this.webMessage = status.message;
      if (status.running) {
        this.showToast('Web 服务已启动');
      } else if (status.message.length > 0) {
        this.showToast(status.message);
      } else {
        this.showToast('Web 服务已停止');
      }
    } catch (err) {
      Logger.error('toggleWebService failed: ' + JSON.stringify(err));
      this.showToast('操作失败');
    } finally {
      this.webBusy = false;
    }
  }

  private async doExport(): Promise<void> {
    this.activeSheet = 0;
    this.loading = true;
    try {
      const host = this.getUIContext().getHostContext();
      if (host === undefined) {
        this.showToast('未获取到应用上下文');
        return;
      }
      const bookmarks: Bookmark[] = await AppServices.bookmarks.queryAll();
      const rules: ReplaceRule[] = await AppServices.replaceRules.queryAll();
      const config = await AppServices.settings.loadReadConfig();
      const saved: string | null =
        await BackupService.exportToFile(host as common.UIAbilityContext, BackupService.build(bookmarks, rules, config));
      this.showToast(saved === null ? '已取消' : '备份已导出');
    } catch (err) {
      Logger.error('doExport failed: ' + (err as Error).message);
      this.showToast('导出失败');
    } finally {
      this.loading = false;
    }
  }

  /** 从 Android 端 Legado 的 ZIP 备份恢复（书架 + 书签 + 划线笔记 + 规则 + 分组 + 排版） */
  private async doImportAndroid(): Promise<void> {
    this.activeSheet = 0;
    this.loading = true;
    try {
      const host = this.getUIContext().getHostContext();
      if (host === undefined) {
        this.showToast('未获取到应用上下文');
        return;
      }
      const data: AndroidBackupData | null =
        await BackupService.readAndroidZip(host as common.UIAbilityContext);
      if (data === null) {
        this.showToast('已取消');
        return;
      }
      if (data.books.length === 0 && data.bookmarks.length === 0 && data.markings.length === 0
        && data.groups.length === 0 && data.bookSources.length === 0 && data.replaceRules.length === 0
        && data.txtTocRules.length === 0 && data.readConfig === null) {
        this.showToast('备份里没有可用数据');
        return;
      }
      await AppServices.replaceRules.deleteAll();
      for (const rule of data.replaceRules) {
        await AppServices.replaceRules.insert(rule);
      }
      // 分组必须先入库：BookGroupRepository.insert 不保留上游 groupId（本地自增），
      // 书里的 group 得跟着换成新 id，否则导入的书全都落不到原分组。
      const groupIds: Map<number, number> = new Map<number, number>();
      for (const group of data.groups) {
        const localGroupId: number = await AppServices.bookGroups.insert(group);
        groupIds.set(group.groupId, localGroupId);
      }
      // 书与书签都是 INSERT OR REPLACE：bookUrl 唯一、书签主键是 time，
      // 重复导入同一份备份只会覆盖，不会产生重复行。
      for (const book of data.books) {
        const mappedGroupId: number | undefined = groupIds.get(book.group);
        // 内置分组（在读/未读/本地…，负 id）或分组没进备份时落到「全部」
        book.group = mappedGroupId === undefined ? 0 : mappedGroupId;
        await AppServices.books.insert(book);
      }
      for (const bookmark of data.bookmarks) {
        await AppServices.bookmarks.insert(bookmark);
      }
      // 划线笔记同样是 INSERT OR REPLACE（主键 time），重复导入同一份备份只会覆盖；
      // bookUrl 已在解析阶段按书名 + 作者补齐（上游经典备份没有这一列）。
      for (const marking of data.markings) {
        await AppServices.markings.insert(marking);
      }
      // 书源按 bookSourceUrl 去重：库里已有则整行覆盖（备份里带着源的最新配置），没有才插入。
      // 不做 deleteAll：上游 Restore 对 bookSource.json 的语义就是逐条 insert(REPLACE)，
      // 备份里没有的源（用户后来新增的）必须保留。
      const sourceResult: BookSourceImportResult =
        await BookSourceImport.importList(data.bookSources, AppServices.bookSources);
      await AppServices.txtTocRules.deleteAll();
      for (const tocRule of data.txtTocRules) {
        await AppServices.txtTocRules.insert(tocRule);
      }
      // readConfig 为 null 表示备份里没有这份配置，此时不能拿默认值覆盖用户当前排版
      if (data.readConfig !== null) {
        await AppServices.settings.saveReadConfig(data.readConfig);
        this.readConfig = data.readConfig;
      }
      await this.loadGroups();
      await this.reload();
      this.showToast('已恢复 ' + data.books.length.toString() + ' 本书、'
        + data.bookmarks.length.toString() + ' 条书签、'
        + data.markings.length.toString() + ' 条划线笔记、'
        + data.replaceRules.length.toString() + ' 条净化规则、'
        + data.groups.length.toString() + ' 个分组、'
        + data.txtTocRules.length.toString() + ' 条分章规则'
        + (data.bookSources.length === 0 ? '' : '、书源 ' + sourceResult.summary())
        + (data.readConfig === null ? '' : '、阅读排版'));
    } catch (err) {
      Logger.error('doImportAndroid failed: ' + (err as Error).message);
      this.showToast('恢复失败：' + (err as Error).message);
    } finally {
      this.loading = false;
    }
  }

  private async doImport(): Promise<void> {
    this.activeSheet = 0;
    this.loading = true;
    try {
      const host = this.getUIContext().getHostContext();
      if (host === undefined) {
        this.showToast('未获取到应用上下文');
        return;
      }
      const text: string | null = await BackupService.importFromFile(host as common.UIAbilityContext);
      if (text === null) {
        this.showToast('已取消');
        return;
      }
      const data = BackupService.parse(text);
      await AppServices.bookmarks.deleteAll();
      await AppServices.replaceRules.deleteAll();
      for (const bm of data.bookmarks) {
        await AppServices.bookmarks.insert(bm);
      }
      for (const rule of data.replaceRules) {
        await AppServices.replaceRules.insert(rule);
      }
      await AppServices.settings.saveReadConfig(data.readConfig);
      this.readConfig = data.readConfig;
      this.showToast('已恢复 ' + data.bookmarks.length.toString() + ' 条书签、' + data.replaceRules.length.toString() + ' 条规则');
    } catch (err) {
      Logger.error('doImport failed: ' + (err as Error).message);
      this.showToast('恢复失败：' + (err as Error).message);
    } finally {
      this.loading = false;
    }
  }

  onBackPress(): boolean {
    if (this.replaceVisible) {
      this.replaceVisible = false;
      return true;
    }
    if (this.searchVisible) {
      this.searchVisible = false;
      return true;
    }
    if (this.tocRuleVisible) {
      this.tocRuleVisible = false;
      return true;
    }
    if (this.sourceSearchVisible) {
      // 搜书页的「加入书架」成功后由 onSourceBookAdded 关页；这里处理普通返回
      this.sourceSearchVisible = false;
      return true;
    }
    if (this.sourceEditVisible) {
      // 编辑页自己的顶栏「返回」会做丢弃确认；系统返回键直接关页，不静默改库
      this.sourceEditVisible = false;
      return true;
    }
    if (this.sourceVisible) {
      this.sourceVisible = false;
      return true;
    }
    if (this.infoVisible) {
      this.infoVisible = false;
      this.reload();
      return true;
    }
    if (this.readerVisible) {
      this.readerVisible = false;
      this.reload();
      return true;
    }
    return false;
  }

  private async initServices(): Promise<void> {
    this.loading = true;
    try {
      const host = this.getUIContext().getHostContext();
      if (host === undefined) {
        this.showToast('初始化失败：未获取到应用上下文');
        return;
      }
      await AppServices.init(host as common.UIAbilityContext);
      this.readConfig = await AppServices.settings.loadReadConfig();
      await this.reload();
    } catch (err) {
      Logger.error('initServices failed: ' + JSON.stringify(err));
      this.showToast('初始化失败，请重启应用');
    } finally {
      this.loading = false;
    }
  }

  private async reload(): Promise<void> {
    try {
      const list: Book[] = await AppServices.books.queryAll();
      this.allBooks = this.sortBooks(list);
      await this.loadGroups();
      this.applyGroupFilter();
    } catch (err) {
      Logger.error('reload failed: ' + JSON.stringify(err));
      this.showToast('读取书架失败');
    }
  }

  /** 按当前排序方式排列书架 */
  private sortBooks(list: Book[]): Book[] {
    const copy: Book[] = list.slice();
    if (this.shelfSort === 1) {
      copy.sort((a: Book, b: Book) => a.name.localeCompare(b.name));
    } else if (this.shelfSort === 2) {
      copy.sort((a: Book, b: Book) => b.addTime - a.addTime);
    } else {
      copy.sort((a: Book, b: Book) => b.durChapterTime - a.durChapterTime);
    }
    return copy;
  }

  private async loadGroups(): Promise<void> {
    try {
      this.groups = await AppServices.bookGroups.queryAll();
    } catch (err) {
      Logger.error('loadGroups failed: ' + (err as Error).message);
      this.groups = [];
    }
  }

  /** 当前分组下的书籍投影；分组被删或不存在时回退到全部 */
  private applyGroupFilter(): void {
    if (this.currentGroupId === 0) {
      this.books = this.allBooks;
      return;
    }
    const target: Book[] = this.allBooks.filter((b: Book) => b.groupId === this.currentGroupId);
    this.books = target;
  }

  private selectGroup(groupId: number): void {
    this.currentGroupId = groupId;
    this.applyGroupFilter();
  }

  private openEditBook(book: Book): void {
    this.editTarget = Book.copyOf(book);
    this.editName = book.name;
    this.editAuthor = book.author;
    this.activeSheet = SHEET_EDIT_BOOK;
  }

  private async saveBookEdit(): Promise<void> {
    const name: string = this.editName.trim();
    if (name.length === 0) {
      this.showToast('书名不能为空');
      return;
    }
    try {
      const book: Book = Book.copyOf(this.editTarget);
      book.name = name;
      book.author = this.editAuthor.trim();
      await AppServices.books.update(book);
      this.activeSheet = 0;
      await this.reload();
      this.showToast('已保存');
    } catch (err) {
      Logger.error('saveBookEdit failed: ' + (err as Error).message);
      this.showToast('保存失败');
    }
  }

  private async openTocRules(): Promise<void> {
    this.tocRuleVisible = true;
    await this.loadTocRules();
  }

  private async loadTocRules(): Promise<void> {
    try {
      this.tocRules = await AppServices.txtTocRules.queryAll();
    } catch (err) {
      Logger.error('loadTocRules failed: ' + (err as Error).message);
      this.showToast('分章规则加载失败');
    }
  }

  private async toggleTocRule(rule: TxtTocRule): Promise<void> {
    try {
      await AppServices.txtTocRules.setEnabled(rule.id, !rule.enable);
      await this.loadTocRules();
    } catch (err) {
      Logger.error('toggleTocRule failed: ' + (err as Error).message);
      this.showToast('操作失败');
    }
  }

  private async deleteTocRule(rule: TxtTocRule): Promise<void> {
    try {
      await AppServices.txtTocRules.delete(rule.id);
      await this.loadTocRules();
      this.showToast('已删除');
    } catch (err) {
      Logger.error('deleteTocRule failed: ' + (err as Error).message);
      this.showToast('删除失败');
    }
  }

  private openGroupPicker(): void {
    this.activeSheet = SHEET_GROUP_PICKER;
  }

  /** 把当前书移到指定分组 */
  private async moveToGroup(groupId: number): Promise<void> {
    try {
      await AppServices.bookGroups.moveBook(this.currentBook.bookUrl, groupId);
      this.activeSheet = 0;
      await this.reload();
      this.showToast('已移动');
    } catch (err) {
      Logger.error('moveToGroup failed: ' + (err as Error).message);
      this.showToast('移动失败');
    }
  }

  private openGroupEditor(): void {
    this.groupDraft = '';
    this.activeSheet = SHEET_GROUP_EDITOR;
  }

  private async saveGroup(): Promise<void> {
    const name: string = this.groupDraft.trim();
    if (name.length === 0) {
      return;
    }
    try {
      const group: BookGroup = new BookGroup();
      group.groupName = name;
      group.order = this.groups.length;
      await AppServices.bookGroups.insert(group);
      this.activeSheet = 0;
      await this.loadGroups();
      this.showToast('已创建分组');
    } catch (err) {
      Logger.error('saveGroup failed: ' + (err as Error).message);
      this.showToast('创建分组失败');
    }
  }

  private showToast(message: string): void {
    this.toast = message;
    setTimeout(() => {
      if (this.toast === message) {
        this.toast = '';
      }
    }, 1800);
  }

  /**
   * 打开书籍详情：加载目录。
   *
   * 在线书的目录只在 chapters 表里（阅读页 ReaderView.initReader 也只查这张表），从 Android 备份
   * 导入的在线书没有章节行，直接打开就会是「目录 0 章」。所以目录为空且是**在线书**时补拉一次：
   * 本地书不在这里补（导入时已经解析过，重解析入口仍是详情页的「重新解析目录」）。
   */
  private async openInfo(book: Book): Promise<void> {
    this.currentBook = Book.copyOf(book);
    this.infoVisible = true;
    this.infoLoading = true;
    try {
      this.infoChapters = await AppServices.chapters.queryAll(book.bookUrl);
    } catch (err) {
      Logger.error('load chapters failed: ' + (err as Error).message);
      this.infoChapters = [];
    } finally {
      this.infoLoading = false;
    }
    if (this.infoChapters.length === 0) {
      if (AppServices.isLocalBook(this.currentBook)) {
        // 本地书目录为空多半是「文件不在鸿蒙端能读的位置」（详见 emptyLocalTocHint），
        // 重解析也只会再得到 0 章：直接说清原因，别留一个「目录 0 章」的空态。
        const hint: string = Index.emptyLocalTocHint(this.currentBook);
        if (hint.length > 0) {
          this.showToast(hint);
        }
      } else {
        this.infoChapters = await this.pullOnlineToc();
      }
    }
  }

  /**
   * 本地书目录为空的诊断文案（只提示，不做补救）：
   *   - webDav:: 书：正文在 WebDAV 服务器上，鸿蒙端还没有 WebDAV 客户端，TxtBookParser 读不到文件；
   *   - content:// 书：Android SAF 路径，鸿蒙端打不开（Android 备份里原样搬过来的）。
   * 其它情况（文件被删 / 编码识别不出章节）保持旧行为，不自作主张提示。
   */
  private static emptyLocalTocHint(book: Book): string {
    if (book.origin.startsWith(BookType.webDavTag)) {
      return '这本书在 WebDAV 上，当前版本还读不了远程文件';
    }
    if (book.bookUrl.indexOf('content://') === 0) {
      return '这是 Android 备份里的文件路径，鸿蒙端打不开，请重新导入文件';
    }
    return '';
  }

  /**
   * 在线书补目录：拉一次并落库（落库在 OnlineBookParser.parseChapters 里，见该文件头）。
   * 这里不做进度重定位——本来就没有旧目录，没有需要换算的进度；失败原因直出 toast，
   * 不要留下「目录 0 章」这种无信息量的空态。
   */
  private async pullOnlineToc(): Promise<BookChapter[]> {
    this.infoLoading = true;
    // 拉目录是网络请求，期间用户可能已经切到别的书：回来先核对，别把 A 的目录贴到 B 的详情页上
    const bookUrl: string = this.currentBook.bookUrl;
    try {
      const parser = AppServices.parserOf(this.currentBook);
      const chapters: BookChapter[] = await parser.parseChapters(this.currentBook);
      if (this.currentBook.bookUrl !== bookUrl) {
        return [];
      }
      if (chapters.length === 0) {
        this.showToast('没有解析出章节');
        return [];
      }
      this.showToast('已拉取 ' + chapters.length.toString() + ' 章');
      return chapters;
    } catch (err) {
      Logger.error('pull online toc failed: ' + (err as Error).message);
      this.showToast(OnlineBookParser.describe(err as Error));
      return [];
    } finally {
      this.infoLoading = false;
    }
  }

  private closeInfo(): void {
    this.infoVisible = false;
    this.reload();
  }

  /**
   * 当前进度所在章节的标题；旧目录里取不到时返回空串。
   * 进度若停在卷上（老数据）：取卷内第一个可读章节的标题——重定位的候选只有可读章节，
   * 拿卷名去比 Jaccard 只会让重定位退化到兜底分支。
   */
  private progressChapterTitle(): string {
    const index: number = this.currentBook.durChapterIndex;
    if (index < 0 || index >= this.infoChapters.length) {
      return '';
    }
    const chapter: BookChapter = this.infoChapters[index];
    if (!chapter.isVolume) {
      return chapter.title;
    }
    for (let i: number = index + 1; i < this.infoChapters.length; i++) {
      if (!this.infoChapters[i].isVolume) {
        return this.infoChapters[i].title;
      }
    }
    return '';
  }

  /**
   * 把目录下标收敛到可读章节（卷只是分组标题、没有正文）：先向卷内（向后）找，
   * 再向前找；整本目录都没有可读章节返回 -1。
   */
  private normalizeReadableIndex(position: number): number {
    if (position < 0 || position >= this.infoChapters.length) {
      return -1;
    }
    if (!this.infoChapters[position].isVolume) {
      return position;
    }
    for (let i: number = position + 1; i < this.infoChapters.length; i++) {
      if (!this.infoChapters[i].isVolume) {
        return i;
      }
    }
    for (let i: number = position - 1; i >= 0; i--) {
      if (!this.infoChapters[i].isVolume) {
        return i;
      }
    }
    return -1;
  }

  /**
   * 旧目录（infoChapters）里「进度所在可读章节」的可读序号：进度落在卷上时取卷内第一个
   * 可读章节，与 progressChapterTitle 的取法一致；目录没加载 / 进度越界返回 -1。
   */
  private previousReadableOrdinal(): number {
    const index: number = this.currentBook.durChapterIndex;
    let ordinal: number = 0;
    for (let i: number = 0; i < this.infoChapters.length; i++) {
      if (this.infoChapters[i].isVolume) {
        continue;
      }
      if (i >= index) {
        return ordinal;
      }
      ordinal++;
    }
    return -1;
  }

  /** 旧目录的可读章节数；目录没加载出来时返回 0（调用方回退到 totalChapterNum） */
  private previousReadableCount(): number {
    let count: number = 0;
    for (let i: number = 0; i < this.infoChapters.length; i++) {
      if (!this.infoChapters[i].isVolume) {
        count++;
      }
    }
    return count;
  }

  /** 从详情页开始阅读；index < 0 表示从上次进度继续 */
  /** 用当前分章规则重新解析目录（导入 TXT 分章规则后需要） */
  private async reparseChapters(): Promise<void> {
    this.infoLoading = true;
    try {
      // 重解析会重新分章，index 不可沿用：先记下当前章节标题与旧章节数，解析完按标题回找
      const previousTitle: string = this.progressChapterTitle();
      // 旧章节数必须在覆盖 totalChapterNum 之前取：上游用它做「旧 N 章 -> 新 M 章」比例换算
      const previousChapterCount: number = this.currentBook.totalChapterNum;
      // 旧侧（进度下标 / 旧章节数）也换成「可读章节」口径：ChapterLocator 用两者做比例换算，
      // 新候选已经滤掉卷，旧侧若还带着卷，比例会整体偏大、±10 章窗口可能错过真正的章。
      // 目录没加载出来时这两个值取不到，退回上游口径（进度下标 + totalChapterNum）。
      const oldReadableOrdinal: number = this.previousReadableOrdinal();
      const oldReadableCount: number = this.previousReadableCount();
      const parser = AppServices.parserOf(this.currentBook);
      const chapters: BookChapter[] = await parser.parseChapters(this.currentBook);
      if (chapters.length === 0) {
        this.showToast('没有解析出章节');
        return;
      }
      // 在线解析器在 parseChapters 内部已经写库（见 service/OnlineBookParser.ets 文件头），
      // 这里再 replaceAll 一遍等于把 1700+ 行删掉重插两次；本地书仍由调用方负责落库。
      if (AppServices.isLocalBook(this.currentBook)) {
        await AppServices.chapters.replaceAll(this.currentBook.bookUrl, chapters);
      }
      const book: Book = Book.copyOf(this.currentBook);
      // 章节定位只认「可读章节」：卷没有正文，留在候选里会把进度定位到空章上。
      // ChapterLocator 是翻译产物、算法不动，只在调用侧把卷从候选里滤掉；
      // 它返回的是可读序号，再映射回真实章节下标（chapter.index）写回进度。
      const readableChapters: BookChapter[] = [];
      const readableTitles: string[] = [];
      for (const chapter of chapters) {
        if (chapter.isVolume) {
          continue;
        }
        readableChapters.push(chapter);
        readableTitles.push(chapter.title);
      }
      // 定位不到时退回第一个可读章节（下标 0 常常正好是卷标题）
      const firstReadable: number = readableChapters.length > 0 ? readableChapters[0].index : 0;
      book.totalChapterNum = chapters.length;
      book.latestChapterTitle = chapters[chapters.length - 1].title;
      // 上游 BookHelp.getDurChapter：第 N 章序号兜底 + 旧/新章节数比例换算 + 正负 10 章窗口 Jaccard(0.96)
      const relocatedReadable: number = relocateChapterIndex(
        oldReadableOrdinal >= 0 ? oldReadableOrdinal : book.durChapterIndex,
        previousTitle,
        readableTitles,
        oldReadableCount > 0 ? oldReadableCount : previousChapterCount);
      const relocated: number = relocatedReadable >= 0 && relocatedReadable < readableChapters.length
        ? readableChapters[relocatedReadable].index
        : -1;
      if (relocated >= 0) {
        book.durChapterIndex = relocated;
      } else if (previousTitle.length > 0) {
        // 有旧标题但对不上任何新章节：退回第 1 章（第一个可读章节）并明确提示
        book.durChapterIndex = firstReadable;
      } else if (book.durChapterIndex >= chapters.length) {
        // 旧目录没加载出来、没有可用的旧标题：保持原行为，只把越界 index 收敛到第一个可读章节
        book.durChapterIndex = firstReadable;
      }
      await AppServices.books.update(book);
      this.currentBook = book;
      this.infoChapters = chapters;
      if (relocated >= 0) {
        this.showToast('已重新解析 ' + chapters.length.toString() + ' 章，进度已按标题重定位');
      } else if (previousTitle.length > 0) {
        this.showToast('已重新解析 ' + chapters.length.toString() + ' 章，未找到原章节，进度回到第 1 章');
      } else {
        this.showToast('已重新解析 ' + chapters.length.toString() + ' 章');
      }
    } catch (err) {
      Logger.error('reparseChapters failed: ' + (err as Error).message);
      // 在线书的失败原因（找不到书源 / 只有 JS 规则 / 网络失败）要说到具体，不能只说「失败」
      this.showToast(AppServices.isLocalBook(this.currentBook)
        ? '重新解析失败'
        : OnlineBookParser.describe(err as Error));
    } finally {
      this.infoLoading = false;
    }
  }

  /** 切换当前书的段落重排开关：写 readConfig.reSegment 后整本落库，再回传详情页 */
  private async setReSegment(enabled: boolean): Promise<void> {
    try {
      const book: Book = Book.copyOf(this.currentBook);
      if (book.readConfig === null) {
        book.readConfig = new BookReadConfig();
      }
      book.readConfig.reSegment = enabled;
      await AppServices.books.update(book);
      this.currentBook = book;
      this.showToast(enabled ? '已开启段落重排' : '已关闭段落重排');
    } catch (err) {
      Logger.error('setReSegment failed: ' + (err as Error).message);
      this.showToast('保存失败');
    }
  }

  private async startRead(index: number): Promise<void> {
    const book: Book = Book.copyOf(this.currentBook);
    if (index >= 0) {
      // 详情页目录里卷也在列表里：点到卷就收敛到卷内第一个可读章节，别把进度落到空章
      const target: number = this.normalizeReadableIndex(index);
      book.durChapterIndex = target >= 0 ? target : index;
    }
    this.infoVisible = false;
    await this.openBook(book);
  }

  private async openBook(book: Book): Promise<void> {
    try {
      this.readConfig = await AppServices.settings.loadReadConfig();
    } catch (err) {
      Logger.error('loadReadConfig failed: ' + JSON.stringify(err));
    }
    this.currentBook = Book.copyOf(book);
    this.readerVisible = true;
  }

  private exitReader(): void {
    this.readerVisible = false;
    this.reload();
  }

  /** 搜书页「加入书架」成功：回书架、刷新并 toast（写库在搜书页里，宿主只负责收尾） */
  private async onSourceBookAdded(bookName: string): Promise<void> {
    this.sourceSearchVisible = false;
    await this.reload();
    this.showToast('《' + bookName + '》已加入书架');
  }

  private async importBook(): Promise<void> {
    if (this.loading) {
      return;
    }
    this.loading = true;
    try {
      const importedList: Book[] = await AppServices.importer.importLocalBooks();
      if (importedList.length === 1) {
        await this.reload();
        this.showToast('已导入《' + importedList[0].name + '》');
      } else if (importedList.length > 1) {
        await this.reload();
        this.showToast('已导入 ' + importedList.length.toString() + ' 本书');
      }
    } catch (err) {
      Logger.error('import failed: ' + JSON.stringify(err));
      this.showToast('导入失败，请确认文件格式');
    } finally {
      this.loading = false;
    }
  }

  private confirmDelete(book: Book): void {
    const params: AlertDialogParamWithButtons = {
      title: '删除书籍',
      message: '确定删除《' + book.name + '》吗？章节缓存会一并清除。',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: '#D33A3A',
        action: () => {
          this.deleteBook(book);
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  private async deleteBook(book: Book): Promise<void> {
    try {
      await AppServices.books.delete(book.bookUrl);
      await AppServices.chapters.deleteByBook(book.bookUrl);
      this.infoVisible = false;
      await this.reload();
      this.showToast('已删除《' + book.name + '》');
    } catch (err) {
      Logger.error('delete failed: ' + JSON.stringify(err));
      this.showToast('删除失败');
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.searchVisible) {
        ShelfSearchView({
          books: this.allBooks,
          theme: this.readConfig.theme,
          onOpen: (book: Book) => {
            this.searchVisible = false;
            this.openInfo(book);
          },
          onBack: () => {
            this.searchVisible = false;
          }
        })
      } else if (this.tocRuleVisible) {
        TxtTocRuleView({
          rules: this.tocRules,
          theme: this.readConfig.theme,
          onToggle: (rule: TxtTocRule) => {
            this.toggleTocRule(rule);
          },
          onDelete: (rule: TxtTocRule) => {
            this.deleteTocRule(rule);
          },
          onBack: () => {
            this.tocRuleVisible = false;
          }
        })
      } else if (this.sourceEditVisible) {
        BookSourceEditView({
          theme: this.readConfig.theme,
          sourceUrl: this.editingSourceUrl,
          onBack: () => {
            this.sourceEditVisible = false;
          }
        })
      } else if (this.sourceVisible) {
        BookSourceView({
          theme: this.readConfig.theme,
          onBack: () => {
            this.sourceVisible = false;
          },
          onEditSource: (sourceUrl: string) => {
            this.editingSourceUrl = sourceUrl;
            this.sourceEditVisible = true;
          }
        })
      } else if (this.sourceSearchVisible) {
        SourceSearchView({
          theme: this.readConfig.theme,
          onBack: () => {
            this.sourceSearchVisible = false;
          },
          onAdded: (bookName: string) => {
            this.onSourceBookAdded(bookName);
          }
        })
      } else if (this.infoVisible) {
        BookInfoView({
          book: this.currentBook,
          chapters: this.infoChapters,
          loading: this.infoLoading,
          theme: this.readConfig.theme,
          onBack: () => {
            this.closeInfo();
          },
          onRead: () => {
            this.startRead(-1);
          },
          onReadChapter: (index: number) => {
            this.startRead(index);
          },
          onDelete: () => {
            this.confirmDelete(this.currentBook);
          },
          onMoveGroup: () => {
            this.openGroupPicker();
          },
          onReparse: () => {
            this.reparseChapters();
          },
          onReSegmentChange: (enabled: boolean) => {
            this.setReSegment(enabled);
          }
        })
      } else if (this.replaceVisible) {
        ReplaceRuleView({
          rules: this.replaceRules,
          onBack: () => {
            this.replaceVisible = false;
          },
          onToggle: (rule: ReplaceRule) => {
            this.toggleRule(rule);
          },
          onDelete: (rule: ReplaceRule) => {
            this.deleteRule(rule);
          },
          onSave: (rule: ReplaceRule) => {
            this.saveRule(rule);
          }
        })
      } else if (this.readerVisible) {
        ReaderView({
          book: this.currentBook,
          config: this.readConfig,
          onExit: () => {
            this.exitReader();
          }
        })
      } else {
        BookshelfView({
          books: this.books,
          groups: this.groups,
          currentGroupId: this.currentGroupId,
          onSelectGroup: (groupId: number) => {
            this.selectGroup(groupId);
          },
          onCreateGroup: () => {
            this.openGroupEditor();
          },
          layoutMode: this.shelfLayout,
          onToggleLayout: () => {
            this.shelfLayout = this.shelfLayout === 0 ? 1 : 0;
          },
          onOpenInfo: (book: Book) => {
            this.openInfo(book);
          },
          onEditBook: (book: Book) => {
            this.openEditBook(book);
          },
          onPickSort: (mode: number) => {
            this.shelfSort = mode;
            this.allBooks = this.sortBooks(this.allBooks);
            this.applyGroupFilter();
          },
          onOpen: (book: Book) => {
            this.openInfo(book);
          },
          onImport: () => {
            this.importBook();
          },
          onDelete: (book: Book) => {
            this.confirmDelete(book);
          },
          onOpenReplace: () => {
            this.openReplace();
          },
          onOpenTocRules: () => {
            this.openTocRules();
          },
          onOpenSearch: () => {
            this.searchVisible = true;
          },
          onBackup: () => {
            this.openBackup();
          },
          onOpenWeb: () => {
            this.openWebService();
          },
          onOpenSources: () => {
            this.sourceVisible = true;
          },
          onOpenSourceSearch: () => {
            this.sourceSearchVisible = true;
          }
        })
      }

      if (this.loading) {
        Column() {
          LoadingProgress()
            .width(40)
            .height(40)
            .color('#C0633F')
          Text('处理中…')
            .fontSize(13)
            .fontColor('#888888')
            .margin({ top: 8 })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#66000000')
      }

      if (this.toast.length > 0) {
        Text(this.toast)
          .fontSize(14)
          .fontColor('#FFFFFF')
          .backgroundColor('#CC000000')
          .borderRadius(18)
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .margin({ bottom: 48 })
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.activeSheet !== 0, this.activeSheetContent(), {
      height: this.activeSheetHeight(),
      dragBar: true,
      showClose: false,
      onDisappear: () => {
        this.activeSheet = 0;
      }
    })
  }

  private activeSheetHeight(): number {
    if (this.activeSheet === SHEET_BACKUP) {
      return 300;
    }
    if (this.activeSheet === SHEET_EDIT_BOOK) {
      return 320;
    }
    if (this.activeSheet === SHEET_GROUP_PICKER) {
      return 360;
    }
    if (this.activeSheet === SHEET_WEB) {
      return 320;
    }
    return 260;
  }

  @Builder
  activeSheetContent() {
    if (this.activeSheet === SHEET_BACKUP) {
      this.backupSheet()
    } else if (this.activeSheet === SHEET_EDIT_BOOK) {
      this.editBookSheet()
    } else if (this.activeSheet === SHEET_GROUP_PICKER) {
      this.groupPicker()
    } else if (this.activeSheet === SHEET_GROUP_EDITOR) {
      this.groupEditor()
    } else if (this.activeSheet === SHEET_WEB) {
      this.webSheet()
    }
  }

  @Builder
  backupSheet() {
    Column() {
      Text('备份与恢复')
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor('#333333')
        .width('100%')
        .margin({ bottom: 8 })
      this.backupRow('导出备份', '把书签、替换规则、阅读设置写成 JSON 文件', () => {
        this.doExport();
      })
      this.backupRow('从本应用备份恢复', '导入本应用导出的 JSON 备份', () => {
        this.doImport();
      })
      this.backupRow('从 Android 备份恢复', '导入 Legado 的 ZIP 备份（书架 + 书签 + 规则 + 书源 + 排版）', () => {
        this.doImportAndroid();
      })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
  }

  @Builder
  backupRow(title: string, hint: string, action: () => void) {
    Column({ space: 2 }) {
      Text(title)
        .fontSize(15)
        .fontColor('#333333')
        .width('100%')
      Text(hint)
        .fontSize(12)
        .fontColor('#999999')
        .width('100%')
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
    .accessibilityText(title + ' ' + hint)
    .onClick(() => {
      action();
    })
  }


  @Builder
  webSheet() {
    Column({ space: 12 }) {
      Text('Web 服务')
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor('#333333')
        .width('100%')
      Row() {
        Column({ space: 2 }) {
          Text('启用内置 Web 服务')
            .fontSize(15)
            .fontColor('#333333')
            .width('100%')
          Text('手机与电脑连同一局域网，浏览器打开下面地址即可访问书架')
            .fontSize(12)
            .fontColor('#999999')
            .width('100%')
        }
        .layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: this.webRunning })
          .enabled(!this.webBusy)
          .accessibilityText('Web 服务开关')
          .onChange((isOn: boolean) => {
            if (isOn !== this.webRunning) {
              this.toggleWebService();
            }
          })
      }
      .width('100%')

      if (this.webRunning) {
        Text(this.webAddress)
          .fontSize(15)
          .fontColor('#C0633F')
          .width('100%')
          .accessibilityText('Web 服务地址 ' + this.webAddress)
      }
      if (this.webMessage.length > 0) {
        Text(this.webMessage)
          .fontSize(12)
          .fontColor('#999999')
          .width('100%')
      }
      Text('端口 1122，被占用时自动顺延。最小版没有 token 校验，请只在可信局域网内开启。')
        .fontSize(12)
        .fontColor('#999999')
        .width('100%')
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
  }

  @Builder
  editBookSheet() {
    Column({ space: 12 }) {
      Text('编辑书籍信息')
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor('#333333')
        .width('100%')
      TextInput({ placeholder: '书名', text: this.editName })
        .height(44)
        .onChange((value: string) => {
          this.editName = value;
        })
      TextInput({ placeholder: '作者', text: this.editAuthor })
        .height(44)
        .onChange((value: string) => {
          this.editAuthor = value;
        })
      Row({ space: 12 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .backgroundColor('#F0EDE8')
          .fontColor('#333333')
          .onClick(() => {
            this.activeSheet = 0;
          })
        Button('保存')
          .layoutWeight(1)
          .height(44)
          .onClick(() => {
            this.saveBookEdit();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
  }

  @Builder
  groupPicker() {
    Column({ space: 8 }) {
      Text('移动到分组')
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor('#333333')
        .width('100%')
        .margin({ bottom: 4 })
      List() {
        ListItem() {
          this.groupPickerRow(0, '全部')
        }
        ForEach(this.groups, (group: BookGroup) => {
          ListItem() {
            this.groupPickerRow(group.groupId, group.groupName)
          }
        }, (group: BookGroup) => group.groupId.toString())
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
  }

  @Builder
  groupPickerRow(groupId: number, label: string) {
    Row() {
      Text(label)
        .fontSize(15)
        .fontColor(this.currentBook.groupId === groupId ? '#C0633F' : '#333333')
        .layoutWeight(1)
      if (this.currentBook.groupId === groupId) {
        Text('当前')
          .fontSize(12)
          .fontColor('#C0633F')
      }
    }
    .width('100%')
    .height(48)
    .accessibilityText('分组 ' + label)
    .onClick(() => {
      this.moveToGroup(groupId);
    })
  }

  @Builder
  groupEditor() {
    Column({ space: 12 }) {
      Text('新建分组')
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor('#333333')
        .width('100%')
      TextInput({ placeholder: '分组名称', text: this.groupDraft })
        .height(44)
        .onChange((value: string) => {
          this.groupDraft = value;
        })
      Row({ space: 12 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .backgroundColor('#F0EDE8')
          .fontColor('#333333')
          .onClick(() => {
            this.activeSheet = 0;
          })
        Button('保存')
          .layoutWeight(1)
          .height(44)
          .enabled(this.groupDraft.trim().length > 0)
          .onClick(() => {
            this.saveGroup();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
  }
}
