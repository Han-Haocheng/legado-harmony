import { AppModule } from '../../../di/AppModule';
import { Book } from '../../../data/entities/Book';
import { BookGroup } from '../../../data/entities/BookGroup';
import { Logger } from '../../../utils/AppLog';
import { BookshelfView } from '../../../view/BookshelfView';
import { BookshelfManagePanel } from './BookshelfManagePanel';
import {
  SHELF_ORDER_DESC,
  SHELF_SORT_TIME,
  shelfSortDefaultOrder,
  sortBooksByCode
} from './BookshelfViewModel';
import { MainNavigator } from '../MainNavigator';
import {
  APP_EVENT_SOURCE_CHANGED,
  AppEventBus,
  AppEventPayload,
  SourceChangedEvent
} from '../../../utils/AppEventBus';

/**
 * 底部面板：0 无 / 1 编辑书籍 / 2 新建分组。
 *
 * 旧单页里还有「移动到分组」（3 号面板）：它操作的是详情页正在看的那本书，
 * 详情页现在是独立目的地（ui/main/routes/BookInfoRouteScreen.ets），面板跟着搬过去了，
 * 书架这一层不再持有它。
 */
const SHEET_NONE: number = 0;
const SHEET_EDIT_BOOK: number = 1;
const SHEET_GROUP_EDITOR: number = 2;

/**
 * 书架 Tab。上游：ui/main/bookshelf/BookshelfRouteScreen（BookshelfScreen.kt 的宿主部分）
 *
 * 书架本体仍是 view/BookshelfView.ets（只 import 不改），本组件承担上游
 * BookshelfRouteScreen 的职责：装载书籍/分组、维护当前分组与排序、握手编辑书籍与分组面板、
 * 把「更多」菜单里的动作交回宿主（MainScreen）跳路由。
 *
 * 与旧 pages/Index.ets 的差别只有一个：备份/恢复、替换净化、TXT 分章、书源管理、搜书
 * 从「宿主里 if/else 盖一层」改成导航栈里的目的地，因此这里只保留回调，不再持有那些页面状态。
 */
@Component
export struct BookshelfRouteScreen {
  @State books: Book[] = [];
  /** 全量书架，books 是它在当前分组下的投影 */
  @State allBooks: Book[] = [];
  @State groups: BookGroup[] = [];
  @State currentGroupId: number = 0;
  @State loading: boolean = false;
  @State activeSheet: number = SHEET_NONE;
  /** 管理面板：多选/批量/排序/分组（前端面用 ArkUI 标准组件重设计） */
  @State manageMode: boolean = false;
  @State editName: string = '';
  @State editAuthor: string = '';
  @State groupDraft: string = '';
  /** 0=网格 1=列表（PersistentStorage 持久化，注册在 pages/Index.ets） */
  @StorageLink('shelfLayout') shelfLayout: number = 0;
  /**
   * 排序码：与上游 bookSort 一致（0 进度时间 / 1 最新章节 / 2 书名 / 3 order / 4 双时间 / 5 作者 / 6 加入时间）。
   * 键与主书架（BookshelfScreen）共用，注册在 pages/Index.ets 的 PersistentStorage.persistProp。
   */
  @StorageLink('shelfSortCode') sortCode: number = SHELF_SORT_TIME;
  /** 排序方向（上游 bookshelfSortOrder：0 升序 / 1 降序） */
  @StorageLink('shelfSortOrder') sortOrder: number = SHELF_ORDER_DESC;
  /** 别的页面改动了书架数据（详情页删书/改书、备份恢复、退出阅读）时递增 */
  @StorageLink('shelfRefreshTick') @Watch('onShelfRefreshRequested') shelfRefreshTick: number = 0;
  private editTarget: Book = new Book();
  /**
   * 换源事件的退订句柄（AppEventBus.subscribe 的返回值）。
   * 初值给空函数：aboutToAppear / aboutToDisappear 都能无脑调用，不需要判空。
   * ArkTS 页面生命周期里 aboutToDisappear 不保证一定执行（进程被杀就不会跑），
   * 所以订阅前先退订一次，残留登记不会让一次换源触发两次 reload。
   */
  private offSourceChanged: () => void = () => {};

  onOpenInfo: (book: Book) => void = () => {};
  onOpenShelfSearch: () => void = () => {};
  onOpenSourceSearch: () => void = () => {};
  onOpenSourceManage: () => void = () => {};
  onOpenReplaceRules: () => void = () => {};
  onOpenTxtTocRule: () => void = () => {};
  onOpenBackup: () => void = () => {};
  onOpenWebServiceTab: () => void = () => {};
  /**
   * 集成接线（agent-4）：书架管理。上游是书架下拉的「书架管理」（BookshelfScreen.kt:745-755），
   * 落 MainRouteCache(groupId)；本端按路由约定把 0（全部）翻成 -1（全部），0 留给未分组。
   */
  onOpenBookshelfManage: (groupId: number) => void = () => {};

  aboutToAppear(): void {
    this.bindSourceChanged();
    this.reload();
  }

  aboutToDisappear(): void {
    // 换源订阅只活在本页：离开就退订。退订函数幂等（AppEventBus 按登记对象身份移除），重复调用无副作用
    this.offSourceChanged();
    this.offSourceChanged = () => {};
  }

  /**
   * 换源（AppEventBus 的 SOURCE_CHANGED，投递点 data/repository/manga/MangaReaderActionRepository.changeSource
   * 与 ui/book/info/BookInfoViewModel 的换源分支）之后重读书架。
   *
   * 复用既有通道，不新增第二套刷新机制：这里只往 'shelfRefreshTick' 加一拍，真正的重读仍由
   * @StorageLink('shelfRefreshTick') @Watch('onShelfRefreshRequested') -> reload() 完成
   * （与备份恢复、详情页改书、退出阅读走同一条路）。
   *
   * 订阅前先退订旧句柄：上一轮如果没走 aboutToDisappear（进程被杀 / 页面重建），
   * 残留登记会让同一次换源跑两遍 reload。
   */
  private bindSourceChanged(): void {
    this.offSourceChanged();
    this.offSourceChanged = AppEventBus.subscribe(APP_EVENT_SOURCE_CHANGED,
      (event: AppEventPayload): void => {
        if (!(event instanceof SourceChangedEvent)) {
          return;
        }
        // 书架关心「有书换了源」这件事本身，不看是哪一本：整表重读一次最省事也最不容易漏
        MainNavigator.requestShelfRefresh();
      });
  }

  onShelfRefreshRequested(): void {
    this.reload();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 1800 });
  }

  private async reload(): Promise<void> {
    try {
      const list: Book[] = await AppModule.books.getAll();
      // 先取分组再排序：分组上的 bookSort 会覆盖全局排序码（上游 sortBooks 第一行）
      await this.loadGroups();
      this.allBooks = this.sortBooks(list);
      this.applyGroupFilter();
    } catch (err) {
      Logger.error('reload failed: ' + JSON.stringify(err));
      this.toast('读取书架失败');
    }
  }

  /**
   * 按当前排序方式排列书架。
   * 实现只有一份：BookshelfViewModel.sortBooksByCode（→ BookshelfRepository.sortBooks），
   * 本屏不再自带比较器。
   */
  private sortBooks(list: Book[]): Book[] {
    return sortBooksByCode(list, this.currentGroupEntity(), this.sortCode, this.sortOrder);
  }

  /** 当前分组实体（分组上设了 bookSort >= 0 时覆盖全局排序码） */
  private currentGroupEntity(): BookGroup | null {
    if (this.currentGroupId === 0) {
      return null;
    }
    for (const group of this.groups) {
      if (group.groupId === this.currentGroupId) {
        return group;
      }
    }
    return null;
  }

  private async loadGroups(): Promise<void> {
    try {
      this.groups = await AppModule.bookGroups.queryAll();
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
      this.toast('书名不能为空');
      return;
    }
    try {
      const book: Book = Book.copyOf(this.editTarget);
      book.name = name;
      book.author = this.editAuthor.trim();
      await AppModule.books.update(book);
      this.activeSheet = SHEET_NONE;
      await this.reload();
      this.toast('已保存');
    } catch (err) {
      Logger.error('saveBookEdit failed: ' + (err as Error).message);
      this.toast('保存失败');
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
      await AppModule.bookGroups.insert(group);
      this.activeSheet = SHEET_NONE;
      await this.loadGroups();
      this.toast('已创建分组');
    } catch (err) {
      Logger.error('saveGroup failed: ' + (err as Error).message);
      this.toast('创建分组失败');
    }
  }

  private async importBook(): Promise<void> {
    if (this.loading) {
      return;
    }
    this.loading = true;
    try {
      const importedList: Book[] = await AppModule.importer.importLocalBooks();
      if (importedList.length === 1) {
        await this.reload();
        this.toast('已导入《' + importedList[0].name + '》');
      } else if (importedList.length > 1) {
        await this.reload();
        this.toast('已导入 ' + importedList.length.toString() + ' 本书');
      }
    } catch (err) {
      Logger.error('import failed: ' + JSON.stringify(err));
      this.toast('导入失败，请确认文件格式');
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
      await AppModule.books.delete(book.bookUrl);
      await AppModule.chapters.delByBook(book.bookUrl);
      await this.reload();
      this.toast('已删除《' + book.name + '》');
    } catch (err) {
      Logger.error('delete failed: ' + JSON.stringify(err));
      this.toast('删除失败');
    }
  }

  private activeSheetHeight(): number {
    if (this.activeSheet === SHEET_EDIT_BOOK) {
      return 320;
    }
    return 260;
  }

  @Builder
  activeSheetContent() {
    if (this.activeSheet === SHEET_EDIT_BOOK) {
      this.editBookSheet()
    } else if (this.activeSheet === SHEET_GROUP_EDITOR) {
      this.groupEditor()
    }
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
            this.activeSheet = SHEET_NONE;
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
            this.activeSheet = SHEET_NONE;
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

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.manageMode) {
        BookshelfManagePanel({
          onExit: () => {
            this.manageMode = false;
            this.reload();
          },
          onDataChanged: () => {
            this.reload();
          }
        })
      } else {
      BookshelfView({
        books: this.books,
        groups: this.groups,
        currentGroupId: this.currentGroupId,
        layoutMode: this.shelfLayout,
        onSelectGroup: (groupId: number) => {
          this.selectGroup(groupId);
        },
        onCreateGroup: () => {
          this.openGroupEditor();
        },
        onToggleLayout: () => {
          this.shelfLayout = this.shelfLayout === 0 ? 1 : 0;
        },
        onPickSort: (code: number) => {
          // 旧 5 档每个档位方向固定；迁移后按档位给默认方向，方向仍可由书架排序面板单独改
          this.sortCode = code;
          this.sortOrder = shelfSortDefaultOrder(code);
          this.allBooks = this.sortBooks(this.allBooks);
          this.applyGroupFilter();
        },
        onOpenInfo: (book: Book) => {
          this.onOpenInfo(book);
        },
        onOpen: (book: Book) => {
          this.onOpenInfo(book);
        },
        onEditBook: (book: Book) => {
          this.openEditBook(book);
        },
        onImport: () => {
          this.importBook();
        },
        onDelete: (book: Book) => {
          this.confirmDelete(book);
        },
        onOpenSearch: () => {
          this.onOpenShelfSearch();
        },
        onOpenSourceSearch: () => {
          this.onOpenSourceSearch();
        },
        onOpenSources: () => {
          this.onOpenSourceManage();
        },
        onOpenReplace: () => {
          this.onOpenReplaceRules();
        },
        onOpenTocRules: () => {
          this.onOpenTxtTocRule();
        },
        onBackup: () => {
          this.onOpenBackup();
        },
        onOpenWeb: () => {
          // 上游没有「书架 → Web 服务」，Web 服务在「我的」页；这里切到那个 Tab
          this.onOpenWebServiceTab();
        },
        // 集成接线（agent-4）：本层 currentGroupId 的 0 表示「全部」，路由约定 -1 才是全部
        onOpenManage: () => {
          this.onOpenBookshelfManage(this.currentGroupId === 0 ? -1 : this.currentGroupId);
        }
      })

      // 管理入口：进入多选 / 批量 / 排序 / 分组
      Row() {
        Text('管理')
          .fontSize(13)
          .fontColor('#333333')
          .backgroundColor('#F0EDE8')
          .borderRadius(16)
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .margin({ bottom: 16, right: 12 })
          .accessibilityText('进入书架管理')
          .onClick(() => {
            this.manageMode = true;
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .hitTestBehavior(HitTestMode.Transparent)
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
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.activeSheet !== SHEET_NONE, this.activeSheetContent(), {
      height: this.activeSheetHeight(),
      dragBar: true,
      showClose: false,
      onDisappear: () => {
        this.activeSheet = SHEET_NONE;
      }
    })
  }
}
