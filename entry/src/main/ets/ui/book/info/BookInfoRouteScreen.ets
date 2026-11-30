import { pasteboard } from '@kit.BasicServicesKit';
import { ReadTheme } from '../../../common/Constants';
import { Logger } from '../../../utils/AppLog';
import { SearchBook } from '../../../service/source/schedule/SourceScheduler';
import {
  BookInfoEffect,
  BookInfoEffectKind,
  BookInfoIntent,
  BookInfoIntentKind
} from './BookInfoContract';
import { BookInfoScreen } from './BookInfoScreen';
import { BookInfoViewModel } from './BookInfoViewModel';
import {
  APP_EVENT_SOURCE_CHANGED,
  AppEventBus,
  AppEventPayload,
  SourceChangedEvent
} from '../../../utils/AppEventBus';

/**
 * 书籍详情页宿主。上游：ui/book/info/BookInfoRouteScreen.kt（348 行）
 *
 * 上游这一层做的事：initData 时机、生命周期 ON_RESUME 刷新书架态、effects 收集与分派
 * （toast / finish / 打开阅读页 / 打开目录 / 打开编辑页 / 打开书源登录 / 打开搜索 /
 * 文件选择器 / 生物验证）。鸿蒙侧保留结构，能落地的落地：
 *
 *   ShowMessage        → toast
 *   Finish             → onBack()
 *   OpenReader         → onOpenReader(...)
 *   OpenToc            → onOpenToc(bookUrl)
 *   OpenBookInfoEdit   → onOpenBookInfoEdit(bookUrl)
 *   OpenSourceLogin    → onOpenSourceLogin(sourceUrl)
 *   CopyText           → 系统剪贴板
 *   OpenSearch         → onOpenSearch(keyword)
 *   （OpenFile / 生物验证 / 文件选择器 / WebView 简介 —— 对应能力未移植，见 BookInfoScreen 页尾说明）
 *
 * 组件名为什么不是 BookInfoRouteScreen：ui/main/routes/BookInfoRouteScreen.ets 里已有一个同名
 * 结构体。ArkUI 的 @Component 按名字全局注册，同名会撞（实测报「Property 'xxx' is not assignable
 * to the same property in base type 'CustomComponent'」，很难查）。导航图注册时用本组件：
 *   BookInfoDetailHost
 * 上一版那个 ui/main/routes/BookInfoRouteScreen.ets 属于导航骨架波次的过渡件，
 * 由 Lead 在切换注册时删除。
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
  /**
   * 换源事件的退订句柄（AppEventBus.subscribe 的返回值）。
   * 初值给空函数，生命周期里可以无脑先退订再订阅；aboutToDisappear 不保证一定执行（进程被杀），
   * 靠「先退订」保证不会残留登记导致一次换源重读两遍。
   */
  private offSourceChanged: () => void = () => {};

  onBack: () => void = () => {};
  onOpenReader: (bookUrl: string, inBookshelf: boolean, chapterChanged: boolean) => void =
    () => {};
  onOpenToc: (bookUrl: string) => void = () => {};
  onOpenBookInfoEdit: (bookUrl: string) => void = () => {};
  onOpenSourceLogin: (sourceUrl: string) => void = () => {};
  onOpenSearch: (keyword: string) => void = () => {};
  /** 集成接线（agent-4）：书籍知识页（上游 onOpenKnowledgeList(bookUrl)，BookInfoRouteScreen.kt:75/211） */
  onOpenKnowledgeList: (bookUrl: string) => void = () => {};
  /** 书架数据可能变了（入架/删书/改分组/改备注），由导航宿主决定怎么刷新 */
  onShelfChanged: () => void = () => {};

  aboutToAppear(): void {
    // ViewModel 的状态收口（syncState）回调这里：await 之后才改状态的异步动作用它补一次重渲染
    this.vm.onChanged = () => {
      this.version = this.version + 1;
    };
    this.bindSourceChanged();
    this.initData();
  }

  aboutToDisappear(): void {
    // 换源订阅只活在本页：离开就退订（幂等，重复调用无副作用）
    this.offSourceChanged();
    this.offSourceChanged = () => {};
    // 上游在 ON_RESUME 刷新书架态；鸿蒙侧在离开本页时统一通知一次
    this.onShelfChanged();
  }

  /**
   * 本书换了书源（AppEventBus 的 SOURCE_CHANGED）之后重读本页。
   *
   * 只处理当前这本书：事件带 bookUrl，换的是别的书就不动。
   * 本页自己发起的换源也会收到一次（上游 BookInfoViewModel.kt:1229 就是在本页投递这条事件）：
   * 重新 initData 只重读库里的书 / 目录 / 书源，不打网络，重复执行是幂等的；
   * 书架由书架页自己的订阅（'shelfRefreshTick' 通道）刷新，这里不重复通知。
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
      this.toast('加载书籍失败');
    }
    this.version = this.version + 1;
    this.runEffects();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
  }

  private async copyText(text: string): Promise<void> {
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      await pasteboard.getSystemPasteboard().setData(data);
      this.toast('已复制');
    } catch (err) {
      this.toast('复制失败');
    }
  }

  /** 上游 effects 收集处 */
  private runEffects(): void {
    const effects: BookInfoEffect[] = this.vm.drainEffects();
    for (const effect of effects) {
      if (effect.kind === BookInfoEffectKind.SHOW_MESSAGE) {
        this.toast(effect.message);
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
