import { ReadTheme } from '../../../common/Constants';
import { BookSourceView } from '../../../view/BookSourceView';

/**
 * 书源管理。上游：MainRouteBookSourceManage → ui/book/source/BookSourceManageActivity
 *
 * 列表本体是 view/BookSourceView.ets（自己装载、自己导入、自己弹确认框），
 * 这里只接「返回」与「进编辑页」两条线。
 */
@Component
export struct BookSourceManageRouteScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  onBack: () => void = () => {};
  onEditSource: (sourceUrl: string) => void = () => {};

  build() {
    BookSourceView({
      theme: this.theme,
      onBack: () => {
        this.onBack();
      },
      onEditSource: (sourceUrl: string) => {
        this.onEditSource(sourceUrl);
      }
    })
  }
}
