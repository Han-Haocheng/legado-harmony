import { ReadTheme } from '../../../common/Constants';
import { BookSourceEditView } from '../../../view/BookSourceEditView';

/**
 * 书源编辑。上游：MainRouteBookSourceEdit → ui/book/source/edit/BookSourceEditActivity
 *
 * sourceUrl 为空表示新建，与上游 MainRouteBookSourceEdit(sourceUrl: String? = null) 一致。
 */
@Component
export struct BookSourceEditRouteScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop sourceUrl: string = '';
  onBack: () => void = () => {};

  build() {
    BookSourceEditView({
      theme: this.theme,
      sourceUrl: this.sourceUrl,
      onBack: () => {
        this.onBack();
      }
    })
  }
}
