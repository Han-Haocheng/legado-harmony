import { pasteboard } from '@kit.BasicServicesKit';
import { ReadTheme } from '../../../common/Constants';
import { Logger } from '../../../utils/AppLog';
import { SearchBook } from '../../../service/source/schedule/SourceScheduler';
import {
  BookInfoEffect,
  BookInfoEffectKind,
  BookInfoIntent,
  BookInfoIntentKind,
  BookInfoSheetKind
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
 *   OpenToc            → onOpenToc(bookUrl)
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
  onOpenToc: (bookUrl: string) => void = () => {};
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
    this.vm.onChanged = () => {
      this.version = this.version + 1;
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
        this.onOpenToc(effect.bookUrl);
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

  build() {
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
}
