import { AppModule } from '../../../di/AppModule';
import { Book } from '../../../data/entities/Book';
import { ReadBookConfig } from '../../../help/config/ReadBookConfig';
import { Logger } from '../../../utils/AppLog';
import { ReaderView } from '../../../view/ReaderView';
import { MainNavigator } from '../MainNavigator';
/* 旧令牌 import 已随迁移清空：../../theme/HosTokens */
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 阅读页宿主。上游：MainRouteReadBook → ui/book/read/ReadBookActivity
 *
 * view/ReaderView.ets 只吃 book + config，所以这里负责把两样读出来：
 * readConfig 每次重新 load（设置可能刚改过），book 从库里取，按 chapterIndex 落到目标章。
 * 退出时发一次书架刷新信号（旧单页 exitReader 里 reload 的那一步）。
 */
@Component
export struct ReadBookRouteScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @Prop bookUrl: string = '';
  /** -1 = 按库里进度打开（MainNavKey.ReadBookParam.chapterIndex 的说明） */
  @Prop chapterIndex: number = -1;
  @State book: Book = new Book();
  @State config: ReadBookConfig = new ReadBookConfig();
  @State ready: boolean = false;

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
        this.getUIContext().getPromptAction().showToast({ message: '这本书不在书架上了', duration: 2000 });
        this.onExit();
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
      this.onExit();
    }
  }

  build() {
    Column() {
      if (this.ready) {
        ReaderView({
          book: this.book,
          config: this.config,
          onExit: () => {
            this.onExit();
          }
        })
      } else {
        Column() {
          LoadingProgress()
            .width(40)
            .height(40)
            .color(KitTheme.scheme(this.kitRevision).primary)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(KitTheme.scheme(this.kitRevision).background)
      }
    }
    .width('100%')
    .height('100%')
  }
}
