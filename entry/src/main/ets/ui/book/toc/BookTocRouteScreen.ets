import { BookTocScreen } from './BookTocScreen';

/**
 * 目录页的路由外壳。
 * Kotlin 源: ui/book/toc/TocScreen.kt 里的 TocRouteScreen（编排层）+ MainNavKey 的 MainRouteToc
 *
 * 上游 TocRouteScreen 做的是：从 navBackStackEntry 取 bookUrl / initialPage → ViewModel.LoadBook →
 * ActivityResultLauncher（导出书签）→ TocScreen。鸿蒙端把路由交给宿主（ui/main 那边），
 * 本文件只保留「收参 + 回传」两件事，不碰导航栈，也不改 ui/main：
 *
 *   BookTocRouteScreen({
 *     bookUrl: route.bookUrl,                 // 上游 MainRouteToc(bookUrl, initialPage)
 *     onBack: () => { onNavigateBack() },
 *     onOpenChapter: (index: number) => {     // 对应上游点章节后的 ReadBookActivity 跳转
 *       // 宿主：带着 index 进阅读页（上游 MainRouteReadBook + durChapterIndex）
 *     }
 *   })
 *
 * initialPage（上游 0=目录 / 1=书签 / 2=笔记）本批只实现目录页，所以没有这个参数；
 * 书签页与笔记页是后续卡，见 ui/book/toc/PORTING.md。
 */
@Component
export struct BookTocRouteScreen {
  @Prop bookUrl: string = '';
  onBack: () => void = () => {};
  onOpenChapter: (chapterIndex: number) => void = () => {};
  onOpenTocRulePreview: () => void = () => {};

  build() {
    BookTocScreen({
      bookUrl: this.bookUrl,
      onBack: () => {
        this.onBack();
      },
      onOpenChapter: (chapterIndex: number) => {
        this.onOpenChapter(chapterIndex);
      },
      onOpenTocRulePreview: () => {
        this.onOpenTocRulePreview();
      }
    })
  }
}
