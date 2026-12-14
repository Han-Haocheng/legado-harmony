import { ReadTheme } from '../../../common/Constants';
import { BookSourceEditView } from '../../book/source/edit/BookSourceEditView';

/**
 * 书源编辑。上游：MainRouteBookSourceEdit → ui/book/source/edit/BookSourceEditScreen。
 * sourceUrl 为空 = 新建（上游 MainRouteBookSourceEdit(sourceUrl = null)）。
 *
 * 旧中间宿主 BookSourceRouteScreen（管理↔编辑页面栈）已随 issue #281 移除：
 * 书源管理页本体（BookSourceManageView/Model + 管理路由壳 + ROUTE_BOOK_SOURCE_MANAGE）删除，
 * 管理页职责由发现页承接；本路由保留编辑二级页（theme 沿用旧宿主默认 ReadTheme.LIGHT）。
 */
@Component
export struct BookSourceEditRouteScreen {
  @Prop sourceUrl: string = '';
  onBack: () => void = () => {};

  build() {
    BookSourceEditView({
      theme: ReadTheme.LIGHT,
      sourceUrl: this.sourceUrl,
      onBack: () => {
        this.onBack();
      }
    })
  }
}
