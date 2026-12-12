import { HdsNavDestination, HdsNavDestinationTitleMode, HdsNavigationTitleBarOptions, HdsNavigationTitle, TitleBarContentOptions } from '@kit.UIDesignKit';
import { AppModule } from '../../di/AppModule';
import { Book } from '../../data/entities/Book';
import { ReadBookConfig } from '../../help/config/ReadBookConfig';
import { Logger } from '../../utils/AppLog';
import { MainNavigator } from '../main/MainNavigator';
import { HosType, HosSpacing } from '../theme/HosTokens';
import { ReaderView } from '../../view/ReaderView';

/**
 * 阅读器壳（W2 车道，issue #172 UI 重设计规格 v1 §4.5，用户裁决 3「先壳后芯」）。
 * 上游：MainRouteReadBook → ui/book/read/ReadBookActivity
 *
 * 壳（本文件）= HDS 化：加载态/错误态走 HdsNavDestination MINI 标题栏（56vp，系统返回键语义），
 * 正文就绪后 hideTitleBar 让出全屏给渲染核心。
 * 芯（零触碰）= view/ReaderView.ets 的 topBar/bottomBar/bindSheet/翻页/分页/测量——
 * 渲染核心文件不 import 修改、不换组件，正文阅读区保持 ReaderView 既有挂载点（接线层保留）。
 * 芯的 HDS 化（阅读菜单/朗读控制/SnackBar 反馈）单独立项，见本目录 PORTING.md 未做清单。
 */
@Component
export struct ReaderShell {
  @Prop bookUrl: string = '';
  /** -1 = 按库里进度打开（MainNavKey.ReadBookParam.chapterIndex 的说明） */
  @Prop chapterIndex: number = -1;
  @State book: Book = new Book();
  @State config: ReadBookConfig = new ReadBookConfig();
  @State ready: boolean = false;
  @State failed: boolean = false;

  onExit: () => void = () => {};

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
        // 正文阅读区容器：保持现有组件挂载点（ReaderView 既有接线，零触碰）
        ReaderView({
          book: this.book,
          config: this.config,
          onExit: () => {
            this.onExit();
          }
        })
      } else if (this.failed) {
        // 书已不在书架/加载失败：文案态（等价旧壳 showToast 分支），返回键回书架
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
      // MINI 标题栏返回键/系统返回键 → 出栈回书架（等价旧壳 onExit 语义）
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

@Preview({ title: 'ReaderShellLoading' })
@Component
struct ReaderShellLoadingPreview {
  build() {
    Column() {
      ReaderShellLoadingSkeleton()
    }
  }
}

@Preview({ title: 'ReaderShellFailed' })
@Component
struct ReaderShellFailedPreview {
  build() {
    Column() {
      ReaderShellFailedSkeleton()
    }
  }
}
