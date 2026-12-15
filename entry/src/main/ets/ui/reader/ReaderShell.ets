/**
 * 阅读器壳（reader-complete 车道，Goal #183）。
 *
 * 上游对应：MainRouteReadBook → ui/book/read/ReadBookActivity 的导航宿主职责——
 * 接路由参数、开书、加载/错误态、退出回流。阅读菜单/亮度/常亮/音量键/朗读/自动翻页
 * 全部内聚在 view/ReaderView.ets（菜单本就是阅读页芯的功能点，面板与动作直达本类方法，
 * 不做壳↔芯跨组件路由），壳不重复第二套（AGENTS.md §5.1 替换即删除）。
 */
import { HdsNavDestination, HdsNavDestinationTitleMode, HdsNavigationTitleBarOptions, HdsNavigationTitle, TitleBarContentOptions } from '@kit.UIDesignKit';
import { AppModule } from '../../di/AppModule';
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { ReadBookConfig } from '../../help/config/ReadBookConfig';
import { Logger } from '../../utils/AppLog';
import { MainNavigator } from '../main/MainNavigator';
import { HosType, HosSpacing } from '../theme/HosTokens';
import { ReaderView } from '../../view/ReaderView';
import { ReaderChrome } from './ReaderChrome';

@Component
export struct ReaderShell {
  @Prop bookUrl: string = '';
  /** -1 = 按库里进度打开（MainNavKey.ReadBookParam.chapterIndex 的说明） */
  @Prop chapterIndex: number = -1;
  @State book: Book = new Book();
  @State config: ReadBookConfig = new ReadBookConfig();
  @State ready: boolean = false;
  @State failed: boolean = false;
  /**
   * #429 C1：上下栏显隐状态机——进入即常驻（true）。
   * 「点按主体切换」的语义沿用 ReaderView toggleMenu（view/ReaderView.ets:2803 注释）；
   * 该手势在 ReaderView 内（view/** 写域），本卡只提供状态与唯一入口 toggleChrome()，接线由 C4(#432) 完成。
   */
  @State chromeVisible: boolean = true;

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
    ReaderView({
      book: this.book,
      config: this.config,
      onExit: (): void => {
        this.onExit();
      }
    })
  }

  /** 上栏槽：C2(#430) 填返回 / 书名 / 章节名 / 书籍信息底栏入口 */
  @Builder
  chromeTop() {
    Column()
  }

  /** 下栏槽：C3(#431) 填两行命令栏（文本 / 图片 / 视频三形态） */
  @Builder
  chromeBottom() {
    Column()
  }

  aboutToAppear(): void {
    this.openBook();
  }

  aboutToDisappear(): void {
    MainNavigator.requestShelfRefresh();
  }

  private async openBook(): Promise<void> {
    try {
      this.config = await AppModule.settings.loadReadConfig();
    } catch (err) {
      Logger.error('loadReadConfig failed: ' + JSON.stringify(err));
    }
    try {
      const loaded: Book | null = await AppModule.books.getBook(this.bookUrl);
      if (loaded === null) {
        this.failed = true;
        return;
      }
      const book: Book = Book.copyOf(loaded);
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
      this.ready = true;
    } catch (err) {
      Logger.error('load book failed: ' + JSON.stringify(err));
      this.failed = true;
    }
  }

  private titleBarOf(mainTitle: string): HdsNavigationTitleBarOptions {
    const options: HdsNavigationTitleBarOptions = {};
    const title: HdsNavigationTitle = { mainTitle: mainTitle };
    const content: TitleBarContentOptions = {};
    content.title = title;
    options.content = content;
    return options;
  }

  build() {
    HdsNavDestination() {
      if (this.ready) {
        // #429 C1：统一阅读壳三区骨架——上下栏进入即常驻、浮在主体之前（z 序 90），
        // 主体高度 = 视口 − 上栏 − 下栏；栏内容分别由 C2(#430) / C3(#431) 填充。
        ReaderChrome({
          chromeVisible: this.chromeVisible,
          topSlot: this.chromeTop,
          bodySlot: this.chromeBody,
          bottomSlot: this.chromeBottom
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
    .titleBar(this.titleBarOf(this.ready ? (this.book.name.length > 0 ? this.book.name : '阅读') : (this.failed ? '阅读' : '正在打开…')))
    .titleMode(HdsNavDestinationTitleMode.MINI)
    .hideTitleBar(this.ready)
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
    Text('ReaderShell · 加载态（正文就绪后 hideTitleBar 全屏让位 ReaderView）')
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
