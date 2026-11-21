import { ReadTheme } from '../../../common/Constants';
import { AppModule } from '../../../di/AppModule';
import { Book, ReadConfig } from '../../../data/entities/Book';
import { BookChapter } from '../../../data/entities/BookChapter';
import { BookGroup } from '../../../data/entities/BookGroup';
import { BookType } from '../../../constant/BookType';
import { BookHelp } from '../../../help/book/BookHelp';
import { OnlineBookParser } from '../../../service/OnlineBookParser';
import { Logger } from '../../../utils/AppLog';
import { BookInfoView } from '../../../view/BookInfoView';
import { MainNavigator } from '../MainNavigator';

/**
 * 书籍详情。上游：MainRouteBookInfo → ui/book/info/BookInfoScreen
 *
 * 目录装载、在线补目录、重新解析（按标题重定位进度）、段落重排开关、移动到分组、
 * 删书 —— 这些逻辑原本都在 pages/Index.ets 里，随目的地一起搬过来；
 * 唯一的行为差别是改完数据后不再由宿主手动 reload，而是 aboutToDisappear 时
 * 发一次书架刷新信号（等价上游的 FlowEventBus 刷新事件）。
 */
@Component
export struct BookInfoRouteScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop bookUrl: string = '';
  @State book: Book = new Book();
  @State chapters: BookChapter[] = [];
  @State loading: boolean = false;
  @State groups: BookGroup[] = [];
  @State sheetVisible: boolean = false;

  onBack: () => void = () => {};
  onReadBook: (bookUrl: string, chapterIndex: number) => void = () => {};

  aboutToAppear(): void {
    this.openInfo();
  }

  aboutToDisappear(): void {
    MainNavigator.requestShelfRefresh();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
  }

  /**
   * 打开书籍详情：加载目录。
   *
   * 在线书的目录只在 chapters 表里（阅读页 ReaderView.initReader 也只查这张表），从 Android 备份
   * 导入的在线书没有章节行，直接打开就会是「目录 0 章」。所以目录为空且是**在线书**时补拉一次：
   * 本地书不在这里补（导入时已经解析过，重解析入口仍是详情页的「重新解析目录」）。
   */
  private async openInfo(): Promise<void> {
    try {
      const loaded: Book | null = await AppModule.books.getBook(this.bookUrl);
      if (loaded === null) {
        this.toast('这本书不在书架上了');
        this.onBack();
        return;
      }
      this.book = Book.copyOf(loaded);
    } catch (err) {
      Logger.error('load book failed: ' + JSON.stringify(err));
      this.toast('读取书籍失败');
      this.onBack();
      return;
    }
    this.loading = true;
    try {
      this.chapters = await AppModule.chapters.getChapterList(this.bookUrl);
    } catch (err) {
      Logger.error('load chapters failed: ' + (err as Error).message);
      this.chapters = [];
    } finally {
      this.loading = false;
    }
    if (this.chapters.length === 0) {
      if (AppModule.isLocalBook(this.book)) {
        // 本地书目录为空多半是「文件不在鸿蒙端能读的位置」（详见 emptyLocalTocHint），
        // 重解析也只会再得到 0 章：直接说清原因，别留一个「目录 0 章」的空态。
        const hint: string = BookInfoRouteScreen.emptyLocalTocHint(this.book);
        if (hint.length > 0) {
          this.toast(hint);
        }
      } else {
        this.chapters = await this.pullOnlineToc();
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
    this.loading = true;
    // 拉目录是网络请求，期间用户可能已经切到别的书：回来先核对，别把 A 的目录贴到 B 的详情页上
    const bookUrl: string = this.book.bookUrl;
    try {
      const parser = AppModule.parserOf(this.book);
      const chapters: BookChapter[] = await parser.parseChapters(this.book);
      if (this.book.bookUrl !== bookUrl) {
        return [];
      }
      if (chapters.length === 0) {
        this.toast('没有解析出章节');
        return [];
      }
      this.toast('已拉取 ' + chapters.length.toString() + ' 章');
      return chapters;
    } catch (err) {
      Logger.error('pull online toc failed: ' + (err as Error).message);
      this.toast(OnlineBookParser.describe(err as Error));
      return [];
    } finally {
      this.loading = false;
    }
  }

  /**
   * 当前进度所在章节的标题；旧目录里取不到时返回空串。
   * 进度若停在卷上（老数据）：取卷内第一个可读章节的标题——重定位的候选只有可读章节，
   * 拿卷名去比 Jaccard 只会让重定位退化到兜底分支。
   */
  private progressChapterTitle(): string {
    const index: number = this.book.durChapterIndex;
    if (index < 0 || index >= this.chapters.length) {
      return '';
    }
    const chapter: BookChapter = this.chapters[index];
    if (!chapter.isVolume) {
      return chapter.title;
    }
    for (let i: number = index + 1; i < this.chapters.length; i++) {
      if (!this.chapters[i].isVolume) {
        return this.chapters[i].title;
      }
    }
    return '';
  }

  /**
   * 把目录下标收敛到可读章节（卷只是分组标题、没有正文）：先向卷内（向后）找，
   * 再向前找；整本目录都没有可读章节返回 -1。
   */
  private normalizeReadableIndex(position: number): number {
    if (position < 0 || position >= this.chapters.length) {
      return -1;
    }
    if (!this.chapters[position].isVolume) {
      return position;
    }
    for (let i: number = position + 1; i < this.chapters.length; i++) {
      if (!this.chapters[i].isVolume) {
        return i;
      }
    }
    for (let i: number = position - 1; i >= 0; i--) {
      if (!this.chapters[i].isVolume) {
        return i;
      }
    }
    return -1;
  }

  /**
   * 旧目录（chapters）里「进度所在可读章节」的可读序号：进度落在卷上时取卷内第一个
   * 可读章节，与 progressChapterTitle 的取法一致；目录没加载 / 进度越界返回 -1。
   */
  private previousReadableOrdinal(): number {
    const index: number = this.book.durChapterIndex;
    let ordinal: number = 0;
    for (let i: number = 0; i < this.chapters.length; i++) {
      if (this.chapters[i].isVolume) {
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
    for (let i: number = 0; i < this.chapters.length; i++) {
      if (!this.chapters[i].isVolume) {
        count++;
      }
    }
    return count;
  }

  /** 用当前分章规则重新解析目录（导入 TXT 分章规则后需要） */
  private async reparseChapters(): Promise<void> {
    this.loading = true;
    try {
      // 重解析会重新分章，index 不可沿用：先记下当前章节标题与旧章节数，解析完按标题回找
      const previousTitle: string = this.progressChapterTitle();
      // 旧章节数必须在覆盖 totalChapterNum 之前取：上游用它做「旧 N 章 -> 新 M 章」比例换算
      const previousChapterCount: number = this.book.totalChapterNum;
      // 旧侧（进度下标 / 旧章节数）也换成「可读章节」口径：BookHelp 用两者做比例换算，
      // 新候选已经滤掉卷，旧侧若还带着卷，比例会整体偏大、±10 章窗口可能错过真正的章。
      // 目录没加载出来时这两个值取不到，退回上游口径（进度下标 + totalChapterNum）。
      const oldReadableOrdinal: number = this.previousReadableOrdinal();
      const oldReadableCount: number = this.previousReadableCount();
      const parser = AppModule.parserOf(this.book);
      const chapters: BookChapter[] = await parser.parseChapters(this.book);
      if (chapters.length === 0) {
        this.toast('没有解析出章节');
        return;
      }
      // 在线解析器在 parseChapters 内部已经写库（见 service/OnlineBookParser.ets 文件头），
      // 这里再 replaceAll 一遍等于把 1700+ 行删掉重插两次；本地书仍由调用方负责落库。
      if (AppModule.isLocalBook(this.book)) {
        await AppModule.chapters.insert(this.book.bookUrl, chapters);
      }
      const book: Book = Book.copyOf(this.book);
      // 章节定位只认「可读章节」：卷没有正文，留在候选里会把进度定位到空章上。
      // BookHelp 是翻译产物、算法不动，只在调用侧把卷从候选里滤掉；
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
      const relocatedReadable: number = BookHelp.relocateChapterIndex(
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
      await AppModule.books.update(book);
      this.book = book;
      this.chapters = chapters;
      if (relocated >= 0) {
        this.toast('已重新解析 ' + chapters.length.toString() + ' 章，进度已按标题重定位');
      } else if (previousTitle.length > 0) {
        this.toast('已重新解析 ' + chapters.length.toString() + ' 章，未找到原章节，进度回到第 1 章');
      } else {
        this.toast('已重新解析 ' + chapters.length.toString() + ' 章');
      }
    } catch (err) {
      Logger.error('reparseChapters failed: ' + (err as Error).message);
      // 在线书的失败原因（找不到书源 / 只有 JS 规则 / 网络失败）要说到具体，不能只说「失败」
      this.toast(AppModule.isLocalBook(this.book)
        ? '重新解析失败'
        : OnlineBookParser.describe(err as Error));
    } finally {
      this.loading = false;
    }
  }

  /** 切换当前书的段落重排开关：写 readConfig.reSegment 后整本落库，再回传详情页 */
  private async setReSegment(enabled: boolean): Promise<void> {
    try {
      const book: Book = Book.copyOf(this.book);
      if (book.readConfig === null) {
        book.readConfig = new ReadConfig();
      }
      book.readConfig.reSegment = enabled;
      await AppModule.books.update(book);
      this.book = book;
      this.toast(enabled ? '已开启段落重排' : '已关闭段落重排');
    } catch (err) {
      Logger.error('setReSegment failed: ' + (err as Error).message);
      this.toast('保存失败');
    }
  }

  /** 从详情页开始阅读；index < 0 表示从上次进度继续 */
  private startRead(index: number): void {
    let target: number = -1;
    if (index >= 0) {
      // 详情页目录里卷也在列表里：点到卷就收敛到卷内第一个可读章节，别把进度落到空章
      const normalized: number = this.normalizeReadableIndex(index);
      target = normalized >= 0 ? normalized : index;
    }
    this.onReadBook(this.book.bookUrl, target);
  }

  private async loadGroups(): Promise<void> {
    try {
      this.groups = await AppModule.bookGroups.queryAll();
    } catch (err) {
      Logger.error('loadGroups failed: ' + (err as Error).message);
      this.groups = [];
    }
  }

  private async openGroupPicker(): Promise<void> {
    await this.loadGroups();
    this.sheetVisible = true;
  }

  /** 把当前书移到指定分组 */
  private async moveToGroup(groupId: number): Promise<void> {
    try {
      await AppModule.bookGroups.moveBook(this.book.bookUrl, groupId);
      this.sheetVisible = false;
      this.toast('已移动');
    } catch (err) {
      Logger.error('moveToGroup failed: ' + (err as Error).message);
      this.toast('移动失败');
    }
  }

  private confirmDelete(): void {
    const params: AlertDialogParamWithButtons = {
      title: '删除书籍',
      message: '确定删除《' + this.book.name + '》吗？章节缓存会一并清除。',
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
          this.deleteBook();
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  private async deleteBook(): Promise<void> {
    try {
      await AppModule.books.delete(this.book.bookUrl);
      await AppModule.chapters.delByBook(this.book.bookUrl);
      this.toast('已删除《' + this.book.name + '》');
      this.onBack();
    } catch (err) {
      Logger.error('delete failed: ' + JSON.stringify(err));
      this.toast('删除失败');
    }
  }

  @Builder
  groupPickerSheet() {
    Column({ space: 8 }) {
      Text('移动到分组')
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor('#333333')
        .width('100%')
        .margin({ bottom: 4 })
      List() {
        ListItem() {
          this.groupRow(0, '全部')
        }
        ForEach(this.groups, (group: BookGroup) => {
          ListItem() {
            this.groupRow(group.groupId, group.groupName)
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
  groupRow(groupId: number, label: string) {
    Row() {
      Text(label)
        .fontSize(15)
        .fontColor(this.book.groupId === groupId ? '#C0633F' : '#333333')
        .layoutWeight(1)
      if (this.book.groupId === groupId) {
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

  build() {
    Column() {
      BookInfoView({
        book: this.book,
        chapters: this.chapters,
        loading: this.loading,
        theme: this.theme,
        onBack: () => {
          this.onBack();
        },
        onRead: () => {
          this.startRead(-1);
        },
        onReadChapter: (index: number) => {
          this.startRead(index);
        },
        onDelete: () => {
          this.confirmDelete();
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
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.sheetVisible, this.groupPickerSheet(), {
      height: 360,
      dragBar: true,
      showClose: false,
      onDisappear: () => {
        this.sheetVisible = false;
      }
    })
  }
}
