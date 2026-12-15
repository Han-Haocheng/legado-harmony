import { pasteboard } from '@kit.BasicServicesKit';
import { ReadTheme } from '../../../common/Constants';
import { Logger } from '../../../utils/AppLog';
import { SearchBook } from '../../../service/source/schedule/SourceScheduler';
import {
  BookInfoEffect,
  BookInfoEffectKind,
  BookInfoIntent,
  BookInfoIntentKind,
  BookInfoMenuAction,
  BookInfoSheetKind,
  BookInfoUiState,
  BookInfoBookUi
} from './BookInfoContract';
import { BookInfoScreen } from './BookInfoScreen';
import { BookInfoViewModel } from './BookInfoViewModel';
import {
  APP_EVENT_SOURCE_CHANGED,
  AppEventBus,
  AppEventPayload,
  SourceChangedEvent
} from '../../../utils/AppEventBus';
import { MainNavBackGate } from '../../main/MainNavBackGate';
import { BookChapter } from '../../../data/entities/BookChapter';
import { TocHierarchy } from '../toc/TocHierarchy';
import { BookSheet, BookSheetTab, bookSheetLastTab, saveBookSheetLastTab } from '../../common';
import { detailMenuIntentOf } from './detail/DetailOverlays';
import { AppModule } from '../../../di/AppModule';
import { Bookmark } from '../../../data/entities/Bookmark';
import { BookMarking } from '../../../data/entities/BookMarking';
import { ShellFeedback } from '../../shell/ShellFeedback';

/**
 * 书籍详情页宿主（W2-D 壳车道重写版）。上游：ui/book/info/BookInfoRouteScreen.kt（348 行）。
 *
 * 与旧版（页内 Stack 叠层）的差异：宿主把 UiState.sheet 的 kind 直接传给屏（屏内单层 bindSheet）；
 * 返回语义 = MainNavBackGate（系统返回键直接弹栈，页内 sheet 打开时先收 sheet）。
 * effects 分派表保持 1:1：
 *
 *   ShowMessage        → ShellFeedback（HDS 反馈；HdsSnackBar 需 UIContext，取不到时退 AppToast）
 *   Finish             → onBack()
 *   OpenReader         → onOpenReader(...)
 *   OpenToc            → openTocSheet()（ui/common/TocSheet 目录底栏，2026-12-13 目录入口统一）
 *   OpenBookInfoEdit   → onOpenBookInfoEdit(bookUrl)
 *   OpenSourceLogin    → onOpenSourceLogin(sourceUrl)
 *   CopyText           → 系统剪贴板
 *   OpenSearch         → onOpenSearch(keyword)
 *   NavigateToBookInfo → onOpenBookInfo(name, author, origin, coverPath)（相关书籍/冲突副本跳转）
 *   NavigateToExploreShow → onOpenExploreShow(sourceUrl)（相关书籍 More）
 *   （OpenFile / 生物验证 / 文件选择器 / WebView 简介 —— 对应能力未移植，见 BookInfoScreen 说明）
 *
 * 组件名 BookInfoDetailHost：ui/main/routes/ 里曾有同名过渡件（@Component 按名字全局注册，
 * 同名会撞编译错），导航图注册时用本组件名（与旧版一致，MainNavGraph 零改动面）。
 */
@Component
export struct BookInfoDetailHost {
  /** 路由参数（上游 MainRouteBookInfo 的字段） */
  @Prop bookUrl: string = '';
  @Prop name: string = '';
  @Prop author: string = '';
  @Prop origin: string = '';
  @Prop coverPath: string = '';

  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  /** ViewModel 状态变化的驱动计数 */
  @State version: number = 0;
  private vm: BookInfoViewModel = new BookInfoViewModel();
  /** 换源事件的退订句柄（AppEventBus.subscribe 的返回值） */
  private offSourceChanged: () => void = () => {};
  /** 返回闸门注册键（本路由名） */
  private static readonly ROUTE: string = 'book_info';

  onBack: () => void = () => {};
  onOpenReader: (bookUrl: string, inBookshelf: boolean, chapterChanged: boolean) => void =
    () => {};
  /** 目录底栏点章节：带章 index 进阅读页（2026-12-13 集成波新增出参） */
  onOpenChapter: (bookUrl: string, chapterIndex: number) => void = () => {};
  onOpenBookInfoEdit: (bookUrl: string) => void = () => {};
  onOpenSourceLogin: (sourceUrl: string) => void = () => {};
  onOpenSearch: (keyword: string) => void = () => {};
  /** 集成接线（agent-4）：书籍知识页（上游 onOpenKnowledgeList(bookUrl)） */
  onOpenKnowledgeList: (bookUrl: string) => void = () => {};
  /** 相关书籍/冲突副本 → 另一本书详情（上游 onNavigateToBookInfo） */
  onOpenBookInfo: (name: string, author: string, origin: string, coverPath: string) => void = () => {};
  /** 相关书籍 More → 发现页书单（上游 onNavigateToExploreShow） */
  onOpenExploreShow: (sourceUrl: string) => void = () => {};
  /** 书架数据可能变了（入架/删书/改分组/改备注），由导航宿主决定怎么刷新 */
  onShelfChanged: () => void = () => {};

  aboutToAppear(): void {
    this.vm.onChanged = (): void => {
      this.version = this.version + 1;
      if (this.tocSheetVisible) {
        // 目录底栏开着时数据面变化（刷新/重分章完成）实时回读
        this.tocSheetChapters = this.tocDisplayChapters();
      }
    };
    // 标题栏书名发布（pages/Index.ets 的 ROUTE_BOOK_INFO 分支读 shellDetailTitle）
    AppStorage.setOrCreate<string>('shellDetailTitle', this.name.length > 0 ? this.name : '书籍详情');
    this.bindSourceChanged();
    MainNavBackGate.register(BookInfoDetailHost.ROUTE, (): boolean => {
      const sheetKind: number = this.vm === null ? BookInfoSheetKind.NONE : this.vm.snapshot().sheet;
      if (sheetKind !== BookInfoSheetKind.NONE) {
        this.handleIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_SHEET));
        return true;
      }
      if (this.vm !== null && this.vm.snapshot().dialog === 1) {
        this.handleIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_DIALOG));
        return true;
      }
      return false;
    });
    this.initData();
  }

  aboutToDisappear(): void {
    MainNavBackGate.clear(BookInfoDetailHost.ROUTE);
    // 换源订阅只活在本页：离开就退订（幂等，重复调用无副作用）
    this.offSourceChanged();
    this.offSourceChanged = () => {};
    // 上游在 ON_RESUME 刷新书架态；鸿蒙侧在离开本页时统一通知一次
    this.onShelfChanged();
  }

  /**
   * 本书换了书源（AppEventBus 的 SOURCE_CHANGED）之后重读本页。
   * 只处理当前这本书：事件带 bookUrl，换的是别的书就不动。
   */
  private bindSourceChanged(): void {
    this.offSourceChanged();
    this.offSourceChanged = AppEventBus.subscribe(APP_EVENT_SOURCE_CHANGED,
      (event: AppEventPayload): void => {
        if (!(event instanceof SourceChangedEvent) || event.bookUrl !== this.bookUrl) {
          return;
        }
        this.reloadAfterSourceChanged();
      });
  }

  private reloadAfterSourceChanged(): void {
    this.initData().catch((err: Error): void => {
      Logger.error('BookInfoDetailHost reload after source changed failed: ' + err.message);
    });
  }

  private async initData(): Promise<void> {
    try {
      await this.vm.initData(this.bookUrl, this.name, this.author, this.origin, this.coverPath);
    } catch (err) {
      Logger.error('BookInfoDetailHost initData failed: ' + (err as Error).message);
      ShellFeedback.show(this.getUIContext(), '加载书籍失败');
    }
    this.version = this.version + 1;
    this.runEffects();
  }

  private async copyText(text: string): Promise<void> {
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      await pasteboard.getSystemPasteboard().setData(data);
      ShellFeedback.show(this.getUIContext(), '已复制');
    } catch (err) {
      ShellFeedback.show(this.getUIContext(), '复制失败');
    }
  }

  /** 上游 effects 收集处 */
  private runEffects(): void {
    const effects: BookInfoEffect[] = this.vm.drainEffects();
    for (const effect of effects) {
      if (effect.kind === BookInfoEffectKind.SHOW_MESSAGE) {
        ShellFeedback.show(this.getUIContext(), effect.message);
      } else if (effect.kind === BookInfoEffectKind.FINISH) {
        this.onShelfChanged();
        this.onBack();
      } else if (effect.kind === BookInfoEffectKind.OPEN_READER) {
        this.onOpenReader(effect.bookUrl, effect.inBookshelf, effect.chapterChanged);
      } else if (effect.kind === BookInfoEffectKind.OPEN_TOC) {
        // 2026-12-13 目录入口统一：详情页目录动作就地拉起共享目录底栏（不再路由目录页）
        this.openTocSheet();
      } else if (effect.kind === BookInfoEffectKind.OPEN_BOOK_INFO_EDIT) {
        this.onOpenBookInfoEdit(effect.bookUrl);
      } else if (effect.kind === BookInfoEffectKind.OPEN_BOOK_SOURCE_EDIT) {
        // 书源编辑入口（详情页菜单里的「编辑书源」在菜单里未开放，保留分派位置）
      } else if (effect.kind === BookInfoEffectKind.OPEN_SOURCE_LOGIN) {
        this.onOpenSourceLogin(effect.sourceUrl);
      } else if (effect.kind === BookInfoEffectKind.COPY_TEXT) {
        this.copyText(effect.text);
      } else if (effect.kind === BookInfoEffectKind.OPEN_SEARCH) {
        this.onOpenSearch(effect.text);
      } else if (effect.kind === BookInfoEffectKind.OPEN_KNOWLEDGE) {
        this.onOpenKnowledgeList(effect.bookUrl);
      } else if (effect.kind === BookInfoEffectKind.NAVIGATE_TO_BOOK_INFO) {
        this.onOpenBookInfo(effect.navName, effect.navAuthor, effect.navOrigin, effect.navCoverPath);
      } else if (effect.kind === BookInfoEffectKind.NAVIGATE_TO_EXPLORE_SHOW) {
        this.onOpenExploreShow(effect.sourceUrl);
      }
    }
  }

  private handleIntent(intent: BookInfoIntent): void {
    this.vm.onIntent(intent);
    this.runEffects();
    this.version = this.version + 1;
    if (intent.kind === BookInfoIntentKind.SELECT_GROUP
      || intent.kind === BookInfoIntentKind.SELECT_COVER
      || intent.kind === BookInfoIntentKind.UPDATE_REMARK) {
      this.onShelfChanged();
    }
  }

  private async searchInSource(sourceUrl: string, keyword: string): Promise<SearchBook[]> {
    return await this.vm.searchInSource(sourceUrl, keyword);
  }

  // ---------------- 目录底栏（ui/common/TocSheet；2026-12-13 目录入口统一） ----------------

  /** 目录底栏显示态（OPEN_TOC effect 拉起；#284 起承载统一书籍底栏） */
  @State tocSheetVisible: boolean = false;
  /** 目录底栏数据（正/倒序 + 刷新后重取） */
  @State tocSheetChapters: BookChapter[] = [];
  /** 目录底栏倒序镜像 */
  @State tocSheetReversed: boolean = false;
  /** 书籍底栏当前标签（默认=目录；记忆上次选中） */
  @State bookSheetTab: number = BookSheetTab.TOC;
  /** 书籍底栏书目投影（BookInfoBookUi 契约模型；与阅读页/书架宿主同一模型） */
  @State bookSheetInfo: BookInfoBookUi = new BookInfoBookUi();
  /** 书签列表（书签标签读删走 AppModule.bookmarks） */
  @State sheetBookmarks: Bookmark[] = [];
  /** 划线笔记列表（笔记标签读删走 AppModule.markings） */
  @State sheetMarkings: BookMarking[] = [];

  private openTocSheet(): void {
    if (this.vm === null || this.vm.chapterListSnapshot().length === 0) {
      return; // 目录为空不给进（VM onTocClick 已拦，这里兜底）
    }
    this.tocSheetChapters = this.tocDisplayChapters();
    this.bookSheetTab = bookSheetLastTab();
    this.bookSheetInfo = this.buildSheetInfo();
    this.loadSheetLists();
    this.tocSheetVisible = true;
  }

  /** 屏快照（VM 未装配时给空态默认值；更多菜单条件位与头部入参同源） */
  private sheetState(): BookInfoUiState {
    return this.vm === null ? new BookInfoUiState() : this.vm.snapshot();
  }

  /** 书籍底栏「书籍信息」标签的书目投影（直接取契约模型 BookInfoBookUi，不再经中间模型） */
  private buildSheetInfo(): BookInfoBookUi {
    const ui: BookInfoUiState = this.sheetState();
    const book: BookInfoBookUi | null = ui.book;
    if (book === null) {
      // 书籍行还没加载：至少给出书名/作者，其余字段留空由 DetailInfoRow 回退 '--'
      const fallback: BookInfoBookUi = new BookInfoBookUi();
      fallback.name = this.name;
      fallback.author = this.author;
      return fallback;
    }
    return book;
  }

  /** 书签/笔记标签数据：AppModule 既有仓储读（与 ReaderView 同口径） */
  private async loadSheetLists(): Promise<void> {
    try {
      this.sheetBookmarks = await AppModule.bookmarks.getByBook(this.name, this.author);
      this.sheetMarkings = await AppModule.markings.getByBook(this.name, this.author, null);
    } catch (err) {
      Logger.error('BookInfoDetailHost loadSheetLists failed: ' + (err as Error).message);
    }
  }

  /** 书签跳转：带章进阅读页（与目录跳章同一通道） */
  private jumpSheetBookmark(bm: Bookmark): void {
    this.tocSheetVisible = false;
    this.onOpenChapter(this.bookUrl, bm.chapterIndex);
  }

  private async deleteSheetBookmark(bm: Bookmark): Promise<void> {
    try {
      await AppModule.bookmarks.delete(bm.time);
      await this.loadSheetLists();
      ShellFeedback.show(this.getUIContext(), '已删除书签');
    } catch (err) {
      Logger.error('deleteSheetBookmark failed: ' + (err as Error).message);
      ShellFeedback.show(this.getUIContext(), '删除书签失败');
    }
  }

  /** 划线笔记跳转：chapterIndex 可空（上游 BookMarking.chapterIndex: Int?），空则不跳 */
  private jumpSheetNote(marking: BookMarking): void {
    if (marking.chapterIndex === null) {
      return;
    }
    this.tocSheetVisible = false;
    this.onOpenChapter(this.bookUrl, marking.chapterIndex);
  }

  private async deleteSheetNote(marking: BookMarking): Promise<void> {
    try {
      await AppModule.markings.delete(marking.id);
      await this.loadSheetLists();
      ShellFeedback.show(this.getUIContext(), '已删除划线');
    } catch (err) {
      Logger.error('deleteSheetNote failed: ' + (err as Error).message);
      ShellFeedback.show(this.getUIContext(), '删除划线失败');
    }
  }

  /** 标签切换落位 + 记忆上次选中（详情页宿主同阅读页宿主一套口径） */
  private onSheetTabChange(tab: number): void {
    this.bookSheetTab = tab;
    saveBookSheetLastTab(tab);
    if (tab === BookSheetTab.INFO) {
      this.bookSheetInfo = this.buildSheetInfo();
    }
  }

  /** 展示序：正序 = chapters 表序；倒序 = TocHierarchy.reverse（上游 reverseTocHierarchy 口径） */
  private tocDisplayChapters(): BookChapter[] {
    const list: BookChapter[] = this.vm === null ? [] : this.vm.chapterListSnapshot();
    if (!this.tocSheetReversed) {
      return list;
    }
    return TocHierarchy.reverse(list);
  }

  private durIndexForSheet(): number {
    const book = this.vm === null ? null : this.vm.snapshot().book;
    return book === null ? -1 : book.durChapterIndex;
  }

  private durTitleForSheet(): string {
    const book = this.vm === null ? null : this.vm.snapshot().book;
    return book === null || book.durChapterTitle === null ? '' : book.durChapterTitle;
  }

  private tocSheetJump(position: number): void {
    if (position < 0 || position >= this.tocSheetChapters.length) {
      return;
    }
    this.tocSheetVisible = false;
    // 展示序下标 → 章节 index（倒序时下标 ≠ index，必须经数组映射）；带章进阅读页
    this.onOpenChapter(this.bookUrl, this.tocSheetChapters[position].index);
  }

  private tocReverse(): void {
    this.tocSheetReversed = !this.tocSheetReversed;
    this.tocSheetChapters = this.tocDisplayChapters();
  }

  private async tocRefresh(): Promise<void> {
    if (this.vm === null) {
      return;
    }
    if (!this.vm.snapshot().inBookshelf) {
      // 未入架书（搜索/探索进入）：走既有重分章链（在线 scheduler.toc / 本地重解析），完成经 onChanged 回读
      this.handleIntent(BookInfoIntent.of(BookInfoIntentKind.REFRESH_BOOK));
      return;
    }
    await this.vm.reloadChapterList();
    this.tocSheetChapters = this.tocDisplayChapters();
  }

  @Builder
  tocSheetPanel() {
    BookSheet({
      tab: this.bookSheetTab,
      onTabChange: (tab: number): void => {
        this.onSheetTabChange(tab);
      },
      chapters: this.tocSheetChapters,
      durIndex: this.durIndexForSheet(),
      durTitle: this.durTitleForSheet(),
      onChapterClick: (position: number): void => {
        this.tocSheetJump(position);
      },
      onReverse: (): void => {
        this.tocReverse();
      },
      onRefresh: (): void => {
        this.tocRefresh();
      },
      onLocate: (): void => {
        // 回当前章：带库内进度进阅读页（阅读页打开即落当前章）
        this.tocSheetVisible = false;
        this.onOpenReader(this.bookUrl, true, false);
      },
      bookInfo: this.bookSheetInfo,
      chapterCount: this.sheetState().chapterCount,
      inBookshelf: this.sheetState().inBookshelf,
      bookSourceUi: this.sheetState().bookSourceUi,
      deleteAlertEnabled: this.sheetState().deleteAlertEnabled,
      bookPrivate: this.sheetState().bookPrivate,
      showFullDetailEntry: false,
      onInfoRead: (): void => {
        this.tocSheetVisible = false;
        this.onOpenReader(this.bookUrl, true, false);
      },
      onInfoToc: (): void => {
        this.bookSheetTab = BookSheetTab.TOC;
        saveBookSheetLastTab(BookSheetTab.TOC);
      },
      onInfoChangeSource: (): void => {
        // 先收底栏再进换源面板：规格 §3.3 层级两层制，不做 sheet 叠 sheet
        this.tocSheetVisible = false;
        this.handleIntent(BookInfoIntent.of(BookInfoIntentKind.CHANGE_SOURCE_CLICK));
      },
      onInfoGroup: (): void => {
        this.tocSheetVisible = false;
        this.handleIntent(BookInfoIntent.of(BookInfoIntentKind.SELECT_GROUP));
      },
      onInfoEditInfo: (): void => {
        this.tocSheetVisible = false;
        this.handleIntent(BookInfoIntent.menu(BookInfoMenuAction.EDIT));
      },
      onInfoShare: (): void => {
        this.tocSheetVisible = false;
        this.handleIntent(BookInfoIntent.menu(BookInfoMenuAction.SHARE));
      },
      onInfoMenuAction: (key: string): void => {
        // 键 → 动作 = detail/DetailOverlays 单源映射（禁第二套菜单动作表）
        this.tocSheetVisible = false;
        this.handleIntent(detailMenuIntentOf(key));
      },
      onOpenFullDetail: (): void => {
        // 本宿主即整页：升格入口已由 showFullDetailEntry=false 隐藏，此处仅满足契约
      },
      bookmarks: this.sheetBookmarks,
      markings: this.sheetMarkings,
      showAddActions: false,
      onBookmarkJump: (bm: Bookmark): void => {
        this.jumpSheetBookmark(bm);
      },
      onBookmarkDelete: (bm: Bookmark): void => {
        this.deleteSheetBookmark(bm);
      },
      onBookmarkAdd: (): void => {
      },
      onNoteJump: (marking: BookMarking): void => {
        this.jumpSheetNote(marking);
      },
      onNoteDelete: (marking: BookMarking): void => {
        this.deleteSheetNote(marking);
      },
      onNoteAdd: (): void => {
      }
    })
  }

  build() {
    // bindSheet 是内建组件的通用事件：包一层 Stack 挂底栏，不直接链在自定义组件上
    Stack() {
      BookInfoScreen({
        vm: this.vm,
        version: this.version,
        theme: this.theme,
        onIntent: (intent: BookInfoIntent) => {
          this.handleIntent(intent);
        },
        onBack: () => {
          this.onBack();
        },
        onSearchInSource: (sourceUrl: string, keyword: string) => {
          return this.searchInSource(sourceUrl, keyword);
        }
      })
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.tocSheetVisible, this.tocSheetPanel(), {
      // 官方半模态两档（ux-design 半模态直板机 Size-Medium / Size-Regular），禁自算高度
      detents: [SheetSize.MEDIUM, SheetSize.LARGE],
      dragBar: true,
      showClose: true,
      onDisappear: () => {
        this.tocSheetVisible = false;
      }
    })
  }
}
