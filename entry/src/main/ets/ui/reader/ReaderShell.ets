/**
 * 阅读器壳（reader-complete 车道，Goal #183）。
 *
 * 上游对应：MainRouteReadBook → ui/book/read/ReadBookActivity 的导航宿主职责——
 * 接路由参数、开书、加载/错误态、退出回流。阅读菜单/亮度/常亮/音量键/朗读/自动翻页
 * 全部内聚在 view/ReaderView.ets（菜单本就是阅读页芯的功能点，面板与动作直达本类方法，
 * 不做壳↔芯跨组件路由），壳不重复第二套（AGENTS.md §5.1 替换即删除）。
 */
import { HdsNavDestination, HdsNavDestinationTitleMode, HdsNavigationTitleBarOptions, HdsNavigationTitle, TitleBarContentOptions, HdsNavigationMenuContentOptions, HdsNavigationMenuItemOptions, HdsNavigationIconOptions } from '@kit.UIDesignKit';
import { AppModule } from '../../di/AppModule';
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { ReadBookConfig } from '../../help/config/ReadBookConfig';
import { Logger } from '../../utils/AppLog';
import { MainNavigator } from '../../ui/main/MainNavigator';
import { HosType, HosSpacing } from '../theme/HosTokens';
import { ReaderView } from '../../view/ReaderView';
import { ReaderChrome } from './ReaderChrome';
import { ReadTheme } from '../../common/Constants';
import { ReaderBottomBar, ReaderContentForm, contentFormOf } from './ReaderBottomBar';
import {
  ReaderBottomActionJump,
  ReaderMenuActionId,
  menuLabelOf,
  MENU_AUTO_READ_ACTIVE,
  MENU_LABEL_BOOK_SHEET,
} from './ReaderMenuDefs';
import { MangaReaderView } from '../book/manga/MangaReaderView';
import { VideoPlayerScreen } from '../book/video/VideoPlayerScreen';

/** #430：上栏尾入口（书籍信息底栏）组件读数句柄（UiTest 组件树，卡面判据「面板 tab 读数」的入口句柄） */
export const READER_TOPBAR_TAIL_ENTRY_ID = 'reader_topbar_tail_entry';
/** #451：阅读页芯挂载句柄（ReaderShell.chromeBody → ReaderView）——组件树读数断言 config 传递走通的查找 id */
export const READER_VIEW_ID = 'reader_view';

@Component
export struct ReaderShell {
  @Prop bookUrl: string = '';
  /** -1 = 按库里进度打开（MainNavKey.ReadBookParam.chapterIndex 的说明） */
  @Prop chapterIndex: number = -1;
  /** #433 C5：本屏阅读主题（漫画芯的取色输入；文本芯仍由芯自己 onBottomStateChange 上行覆盖下栏主题） */
  @StorageProp('readTheme') readTheme: number = ReadTheme.LIGHT;
  @State book: Book = new Book();
  /** #433 C5 / #434 C6：内容形态（openBook 里取 contentFormOf(book.type)）：
   *  text → ReaderView 芯；manga → MangaReaderView 芯；video → VideoPlayerScreen 芯 */
  @State contentForm: string = ReaderContentForm.TEXT;
  @State config: ReadBookConfig = new ReadBookConfig();
  @State ready: boolean = false;
  @State failed: boolean = false;
  /**
   * #429 C1：上下栏显隐状态机——进入即常驻（true）；#432 C4 接线完成。
   * #432 C4：主体中央点按在 ReaderView 内上行 onChromeToggle 回调 → 本类唯一入口 toggleChrome()；
   * chromeVisible 再下行给 ReaderView（页眉/页脚提示行让位判据）与 ReaderChrome（栏让位 / 标题栏显隐）。
   */
  @State chromeVisible: boolean = true;
  /** #430：当前章名（上栏 subTitle 数据源）——初始取库里 dur_chapter_title，换章后由芯 onChapterChange 上行 */
  @State chapterTitle: string = '';
  /** #430：上栏尾入口（书籍信息底栏）→ 芯内既有 BookSheet 的壳→芯信号（tick 自增一次开一次） */
  @State tailEntryTick: number = 0;
  /** #431 C3：下栏数据上行镜像（进度读数 / 自动翻页状态位 / 阅读主题）——芯 notifyBottomState 为唯一出口 */
  @State bottomProgressText: string = '';
  @State bottomAutoReadActive: boolean = false;
  /** #434 C6：视频形态下栏行1 左键状态位（播放中 = true）——上行出口 = VideoPlayerScreen.onBottomStateChange */
  @State bottomPlaying: boolean = false;
  @State bottomTheme: number = ReadTheme.LIGHT;
  /** #431 C3：下栏命令下行序号（seq 自增触发芯 @Watch；载荷走 ReaderBottomActionJump 单槽，只消费一次） */
  @State bottomActionSeq: number = 0;

  onExit: () => void = () => {};

  /** #429：切换上下栏显隐（唯一入口，C4 #432 接到主体点按） */
  toggleChrome(): void {
    this.chromeVisible = !this.chromeVisible;
  }

  // ========== #429 C1：三区槽位。槽内容分别归 C2(#430) / C3(#431)；C1 不放内容，
  // 以免与 ReaderView 既有自绘上下栏形成第二套实现（AGENTS.md §5.1 替换即删除） ==========

  /** 主体槽：阅读页芯（菜单 / 亮度 / 朗读等阅读页功能点内聚在 ReaderView，见文件头） */
  @Builder
  chromeBody() {
    // #451 判据②：外面包一层带 id 的 Column，作为「芯挂载」的组件树读数句柄——该节点在场即证明
    // bodySlot 执行到了 ReaderView 挂载（即 config 传递路径走通）；@Prop config 保持无初始值，
    // 缺传仍是编译错误，不新增兜底分支。
    Column() {
      if (this.contentForm === ReaderContentForm.MANGA) {
        // #433 C5：漫画主体并入统一壳——翻页/缩放/目录/弹层与本书设置面板仍内聚在芯内（不跨组件路由），
        // 壳只承载上下栏与命令投递；芯内错误态的「返回」仍走 onExit，顶栏返回由 HdsNavDestination 承载。
        MangaReaderView({
          theme: this.readTheme,
          bookUrl: this.bookUrl,
          chapterIndex: this.chapterIndex,
          bottomActionSeq: this.bottomActionSeq,
          onExit: (): void => {
            this.onExit();
          },
          onChromeToggle: (): void => {
            this.toggleChrome();
          },
          onChapterChange: (chapterTitle: string): void => {
            this.chapterTitle = chapterTitle;
          },
          onBottomStateChange: (progressText: string, autoReadActive: boolean, theme: number): void => {
            this.bottomProgressText = progressText;
            this.bottomAutoReadActive = autoReadActive;
            this.bottomTheme = theme;
          }
        })
      } else if (this.contentForm === ReaderContentForm.VIDEO) {
        // #434 C6：视频主体并入统一壳——播放主体与章节/设置弹层仍内聚在芯内（不跨组件路由），
        // 壳只承载上下栏与命令投递；上下栏显隐由主体点按上行 onChromeToggle（形态同漫画芯）。
        VideoPlayerScreen({
          bookUrl: this.bookUrl,
          bottomActionSeq: this.bottomActionSeq,
          // 本屏无错误态返回按钮（退出走壳的 HdsNavDestination 返回/系统返回），故不传 onExit
          onChromeToggle: (): void => {
            this.toggleChrome();
          },
          onChapterChange: (chapterTitle: string): void => {
            this.chapterTitle = chapterTitle;
          },
          // #434 C6：视频档下栏读数上行（进度文本 / 播放中状态位）；与文本、漫画芯的三参出口不同域，不混用
          onBottomStateChange: (progressText: string, playing: boolean): void => {
            this.bottomProgressText = progressText;
            this.bottomPlaying = playing;
          }
        })
      } else {
        ReaderView({
          book: this.book,
          // #432 C4：上下栏显隐下行（提示行让位判据）+ 主体点按上行（toggleChrome 唯一入口）
          chromeVisible: this.chromeVisible,
          onChromeToggle: (): void => {
            this.toggleChrome();
          },
          config: this.config,
          tailEntryTick: this.tailEntryTick,
          bottomActionSeq: this.bottomActionSeq,
          onChapterChange: (chapterTitle: string): void => {
            this.chapterTitle = chapterTitle;
          },
          // #431 C3：下栏读数/状态位上行的唯一接收点（进度文本、自动翻页状态位、阅读主题）
          onBottomStateChange: (progressText: string, autoReadActive: boolean, theme: number): void => {
            this.bottomProgressText = progressText;
            this.bottomAutoReadActive = autoReadActive;
            this.bottomTheme = theme;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .id(READER_VIEW_ID)
  }

  /** 上栏已由 HdsNavDestination 标题栏承载（#430：mainTitle=书名 / subTitle=章名 / 尾入口=标题栏尾菜单），
   * C1 的自绘上栏槽按「替换即删除」随本卡移除（AGENTS.md §5.1）；主体让位走 ReaderChrome 让位段。 */

  /** 下栏槽（#431 C3）：两行命令栏，按内容类型分叉；text 形态由 C3 实现，manga 行2 由 C5(#433)、video 行1/行2 由 C6(#434) 填充 */
  @Builder
  chromeBottom() {
    ReaderBottomBar({
      // #433 C5：形态取 openBook 里定下的 contentForm（与 chromeBody 同一输入，不两处各判一次）
      contentForm: this.contentForm,
      progressText: this.bottomProgressText,
      autoReadActive: this.bottomAutoReadActive,
      // #434 C6：视频形态行1 左键状态位（text/manga 形态不用）
      videoPlaying: this.bottomPlaying,
      theme: this.bottomTheme,
      onAction: (actionId: string): void => {
        // 壳→芯：载荷进单槽 + seq 自增触发芯 @Watch（形态同 SettingSearchTarget 的 seq + 单槽）
        ReaderBottomActionJump.push(actionId);
        this.bottomActionSeq++;
      }
    })
  }

  aboutToAppear(): void {
    this.openBook();
  }

  aboutToDisappear(): void {
    MainNavigator.requestShelfRefresh();
  }

  private async openBook(): Promise<void> {
    let loaded: Book | null = null;
    try {
      loaded = await AppModule.books.getBook(this.bookUrl);
    } catch (err) {
      Logger.error('load book failed: ' + JSON.stringify(err));
      this.failed = true;
      return;
    }
    if (loaded === null) {
      this.failed = true;
      return;
    }
    const book: Book = Book.copyOf(loaded);
    // #433 C5：形态由书类型位定（constant/BookType.ets 的 image 位 → manga），与下栏 contentFormOf 同一判据
    this.contentForm = contentFormOf(book.type);
    if (this.contentForm === ReaderContentForm.MANGA) {
      // 漫画档不进文本档的两件前置：① 不加载 ReadBookConfig（漫画设置真源在 MangaReaderView →
      // MangaReaderModel，设置面按 #473 契约）；② 不在此写进度（MangaReaderModel.init → saveProgress
      // （MangaReaderModel.ets:257-263）已用既有 BookRepository.upReadProgress 落库，壳再写一次即双写）。
      this.book = book;
      this.chapterTitle = book.durChapterTitle ?? '';
      this.ready = true;
      return;
    }
    if (this.contentForm === ReaderContentForm.VIDEO) {
      // #434 C6 视频档：同样不进文本档的两件前置——① 不加载 ReadBookConfig（视频设置面是 VideoSettingsPanel，
      // 真源在 ui/book/video/**）；② 不在此写进度（本路由参数只有 bookUrl、无指定章，进度读数由视频芯自己持有）。
      this.book = book;
      this.chapterTitle = book.durChapterTitle ?? '';
      this.ready = true;
      return;
    }
    try {
      this.config = await AppModule.settings.loadReadConfig();
    } catch (err) {
      Logger.error('loadReadConfig failed: ' + JSON.stringify(err));
    }
    if (this.chapterIndex >= 0) {
        book.durChapterIndex = this.chapterIndex;
        // #249：目录带章入口（详情页 TocSheet / 书内搜索）点章进阅读页，进度必须落库，
        // 否则 books 表 dur_chapter_index 停 0、退出后按库里进度回不到点开的章。走既有
        // BookRepository.upReadProgress 链（SQL 写 dur_chapter_index/pos/time），不新造存储路径；
        // 失败只记日志不阻塞进阅读页。chapterIndex < 0（书架续读）不动库，续读语义不变。
        // #253：章名同步写 dur_chapter_title（既有 getChapter 单行查询，书卡进度行才不显 latest 章）；
        // 目录未解析（getChapter 空命中）时落空串，dur_chapter_title 不残留旧值。
        try {
          const chapter: BookChapter | null =
            await AppModule.chapters.getChapter(book.bookUrl, this.chapterIndex);
          await AppModule.books.upReadProgress(book.bookUrl, book.durChapterIndex, 0, chapter?.title ?? '');
        } catch (err) {
          Logger.error('saveProgress on toc-entry failed: ' + JSON.stringify(err));
        }
      }
    this.book = book;
    // #430：上栏 subTitle 初始值 = 库里章名（#253 落的 dur_chapter_title）；换章后由芯 onChapterChange 上行
    this.chapterTitle = book.durChapterTitle ?? '';
    this.ready = true;
  }

  /** #430：上栏 options = 书名(mainTitle) + 章名(subTitle) + 尾入口菜单（书籍信息底栏）。SDK 形状：
   * HdsNavigationTitle.mainTitle/subTitle（hdsBaseComponent.d.ets:1693/:1702）；尾入口落
   * TitleBarContentOptions.menu（:1878）→ HdsNavigationMenuContentOptions.value（:1633）→
   * HdsNavigationMenuItemOptions = HdsNavigationBadgeIconOptions（:1061/:1569），icon/label/action/componentId
   * 同 pages/Index.ets:117-151 仓内既有用法；标题栏常驻 MINI 模式高度 56vp（:866-872）。 */
  private titleBarOf(mainTitle: string, subTitle: string): HdsNavigationTitleBarOptions {
    const options: HdsNavigationTitleBarOptions = {};
    const title: HdsNavigationTitle = { mainTitle: mainTitle };
    if (subTitle.length > 0) {
      title.subTitle = subTitle;
    }
    const content: TitleBarContentOptions = {};
    content.title = title;
    const menu: HdsNavigationMenuContentOptions = {};
    if (this.contentForm === ReaderContentForm.MANGA) {
      // #433 C5：漫画上栏尾入口 = 原 MangaReaderView.topBar 右侧三入口的迁入（自动 / 换源 / 缓存）；
      // 「目录」「设置」按 #424 §四 归下栏行2（本栏不重复挂）；「书籍信息底栏」是文本档入口
      // （漫画无 BookSheet），漫画档不挂。命令与下栏走同一条壳→芯单槽（见 tailCommandItem）。
      menu.value = [
        this.tailCommandItem($r('sys.symbol.scope'), ReaderMenuActionId.AUTO_READ,
          this.bottomAutoReadActive ? MENU_AUTO_READ_ACTIVE : menuLabelOf(ReaderMenuActionId.AUTO_READ)),
        this.tailCommandItem($r('sys.symbol.swap'), ReaderMenuActionId.MANGA_SOURCE,
          menuLabelOf(ReaderMenuActionId.MANGA_SOURCE)),
        this.tailCommandItem($r('sys.symbol.folder'), ReaderMenuActionId.MANGA_CACHE,
          menuLabelOf(ReaderMenuActionId.MANGA_CACHE))
      ];
    } else if (this.contentForm !== ReaderContentForm.VIDEO) {
      const item: HdsNavigationMenuItemOptions = {};
      const entry: HdsNavigationIconOptions = {};
      entry.icon = $r('sys.symbol.info_circle');
      entry.label = MENU_LABEL_BOOK_SHEET;
      entry.componentId = READER_TOPBAR_TAIL_ENTRY_ID;
      entry.action = (): void => {
        this.tailEntryTick++;
      };
      item.content = entry;
      menu.value = [item];
    }
    // #434 C6 视频档：本屏暂无尾入口承载面（书籍信息底栏 BookSheet 的宿主是各阅读芯，视频芯未接 info 契约），
    // 故不挂尾菜单（menu.value 保持空）；上栏仍共用 C2 的书名(mainTitle)/章名(subTitle) 两行。
    if (this.contentForm !== ReaderContentForm.VIDEO) {
      content.menu = menu;
    }
    options.content = content;
    return options;
  }

  /** #433 C5：漫画上栏尾入口项。命令与下栏走同一条壳→芯单槽（ReaderBottomActionJump + bottomActionSeq 自增），
   *  芯侧消费点 = MangaReaderView.onBottomActionSeqChange（形态同 ReaderView.onBottomActionSeqChange）。 */
  private tailCommandItem(icon: Resource, actionId: string, label: string): HdsNavigationMenuItemOptions {
    const item: HdsNavigationMenuItemOptions = {};
    const entry: HdsNavigationIconOptions = {};
    entry.icon = icon;
    entry.label = label;
    entry.action = (): void => {
      ReaderBottomActionJump.push(actionId);
      this.bottomActionSeq++;
    };
    item.content = entry;
    return item;
  }

  build() {
    HdsNavDestination() {
      if (this.ready) {
        // #429 C1：统一阅读壳三区骨架——上下栏进入即常驻、浮在主体之前（z 序 90），
        // 主体高度 = 视口 − 上栏 − 下栏；栏内容分别由 C2(#430) / C3(#431) 填充。
        ReaderChrome({
          chromeVisible: this.chromeVisible,
          // #451 定式：@Builder 方法经 @BuilderParam 跨组件传递时必须用「只含方法调用的箭头」包一层，
          // 否则 this 漂到调用点 ReaderChrome，chromeBody 内 this.config 为 undefined（官方对照表见
          // ArkTS 18-arkts-rules/arkts-ui-extension.md §2.2：this.m → 调用点；() => { this.m() } → 声明组件）。
          bodySlot: () => { this.chromeBody() },
          bottomSlot: () => { this.chromeBottom() }
        })
      } else if (this.failed) {
        // 书已不在书架/加载失败：文案态，返回键回书架
        Column() {
          Text('这本书不在书架上了')
            .fontSize(HosType.body2)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        // 加载态：正文就绪前的过渡
        Column() {
          LoadingProgress()
            .width(40)
            .height(40)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      }
    }
    .titleBar(this.titleBarOf(this.ready ? (this.book.name.length > 0 ? this.book.name : '阅读') : (this.failed ? '阅读' : '正在打开…'), this.chapterTitle))
    .titleMode(HdsNavDestinationTitleMode.MINI)
    // #430：标题栏常驻口径——显隐只跟随 C1 的 chromeVisible（toggleChrome），不再对 ready 置 true
    .hideTitleBar(!this.chromeVisible)
    .onBackPressed(() => {
      this.onExit();
      return true;
    })
  }
}

// ========== 预览段（@Preview，仅 DevEco 预览器；产品代码不引用本段） ==========

/** 静态 mock 骨架：不依赖 AppModule 运行时，预览壳加载态 */
@Builder
function ReaderShellLoadingSkeleton() {
  Column({ space: HosSpacing.md }) {
    Text('ReaderShell · 加载态（标题栏常驻，显隐跟随 chromeVisible）')
      .fontSize(HosType.body2)
      .textAlign(TextAlign.Center)
    LoadingProgress()
      .width(40)
      .height(40)
  }
  .width('100%')
  .height('100%')
  .justifyContent(FlexAlign.Center)
}

/** 静态 mock 骨架：预览壳错误态 */
@Builder
function ReaderShellFailedSkeleton() {
  Column() {
    Text('这本书不在书架上了')
      .fontSize(HosType.body2)
      .textAlign(TextAlign.Center)
  }
  .width('100%')
  .height('100%')
  .justifyContent(FlexAlign.Center)
}

@Preview({ title: 'ReaderShellLoading', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct ReaderShellLoadingPreview {
  build() {
    Column() {
      ReaderShellLoadingSkeleton()
    }
  }
}

@Preview({ title: 'ReaderShellFailed', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct ReaderShellFailedPreview {
  build() {
    Column() {
      ReaderShellFailedSkeleton()
    }
  }
}
