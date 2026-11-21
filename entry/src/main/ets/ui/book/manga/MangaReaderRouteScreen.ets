/**
 * 漫画阅读器的页面栈入口 —— 上游 ui/book/manga/MangaReaderRouteScreen.kt（350 行）的 ArkUI 对应物。
 *
 * 与 ui/main 的对接契约（本文件不改 ui/main）：
 *   MangaReaderRouteScreen({ theme, bookUrl, chapterIndex, onExit })
 *  - bookUrl：必填，Book.bookUrl；
 *  - chapterIndex：-1 表示从书籍进度（durChapterIndex/durChapterPos）继续，>=0 表示指定章；
 *  - onExit：宿主接到导航返回（返回栈由 ui/main 负责）。
 *
 * 上游 RouteScreen 还承担：Activity Result（保存图片/选择图片）、生命周期前后台上报、Intent 参数解析
 * （chapterChanged 等）。本端没有 Android Intent/Activity Result，保存图片等动作未接（PORTING.md 已登记）。
 */
import { ReadTheme } from '../../../common/Constants';
import { MangaReaderView } from './MangaReaderView';

@Component
export struct MangaReaderRouteScreen {
  @Prop theme: number = ReadTheme.LIGHT;
  @Prop bookUrl: string = '';
  @Prop chapterIndex: number = -1;
  onExit: () => void = () => {};

  build() {
    MangaReaderView({
      theme: this.theme,
      bookUrl: this.bookUrl,
      chapterIndex: this.chapterIndex,
      onExit: (): void => {
        this.onExit();
      }
    })
  }
}
