import { ReadTheme } from '../../../common/Constants';
import { SourceSearchView } from '../../../view/SourceSearchView';

/**
 * 搜书（用书源在线搜）。上游：MainRouteSearch → ui/book/search/SearchActivity
 *
 * 上游归属 ui/book/search；本波次先作为导航栈里的目的地挂在这里。
 * 「加入书架」成功后：提示书名、请求书架重读、退回栈上一层 —— 与旧单页
 * onSourceBookAdded 的行为一致（写库在搜书页里，宿主只负责收尾）。
 */
@Component
export struct SearchRouteScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  onBack: () => void = () => {};
  onBookAdded: (bookName: string) => void = () => {};

  build() {
    SourceSearchView({
      theme: this.theme,
      onBack: () => {
        this.onBack();
      },
      onAdded: (bookName: string) => {
        this.onBookAdded(bookName);
      }
    })
  }
}
