import { BookSearchRouteScreen } from '../../book/search/BookSearchRouteScreen';

/**
 * 搜书。上游：MainRouteSearch → ui/book/search/SearchScreen
 *
 * 实现已迁到 ui/book/search/**（上游同构结构）。本壳只负责把导航回调转成页面入参。
 */
@Component
export struct SearchRouteScreen {
  @Prop initialKeyword: string = '';
  @Prop initialScopeRaw: string = '';
  onBack: () => void = () => {};
  onBookAdded: (bookName: string) => void = () => {};

  build() {
    BookSearchRouteScreen({
      initialKeyword: this.initialKeyword,
      initialScopeRaw: this.initialScopeRaw,
      onBack: () => {
        this.onBack();
      },
      onBookAdded: (bookName: string) => {
        this.onBookAdded(bookName);
      }
    })
  }
}
