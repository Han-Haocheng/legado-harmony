/**
 * 全局搜索路由壳（ROUTE_SEARCH 宿主）—— 规格 v2 §2.5「全局搜索三域合并页」（issue #183）。
 *
 * 旧壳只包 BookSearchRouteScreen（发现域单域页）；三域合并后实现在
 * ui/main/search/GlobalSearchScreen.ets（本壳保持 MainNavGraph 的宿主契约：
 * SearchRouteScreen 名字与 onBack / onBookAdded 回调不动，dispatch 面零缩）。
 * 上游：MainRouteSearch → ui/book/search/SearchScreen（发现域语义并入合并页发现分区）。
 */
import { GlobalSearchScreen } from '../search/GlobalSearchScreen';

@Component
export struct SearchRouteScreen {
  /** 进入时带的关键字（上游 MainRouteSearch(key)） */
  @Prop initialKeyword: string = '';
  /** 进入时带的范围串（上游 MainRouteSearch(scopeRaw)） */
  @Prop initialScopeRaw: string = '';
  onBack: () => void = () => {};
  onBookAdded: (bookName: string) => void = () => {};

  build() {
    GlobalSearchScreen({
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
