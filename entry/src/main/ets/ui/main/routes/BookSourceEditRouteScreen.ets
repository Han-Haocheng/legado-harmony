import { BookSourceRouteScreen } from '../../book/source/BookSourceRouteScreen';

/**
 * 书源编辑。上游：MainRouteBookSourceEdit → ui/book/source/edit/BookSourceEditScreen
 *
 * BookSourceRouteScreen 的 initialPage=1 表示直接进编辑页，sourceUrl 为空即新建。
 */
@Component
export struct BookSourceEditRouteScreen {
  @Prop sourceUrl: string = '';
  onBack: () => void = () => {};

  build() {
    BookSourceRouteScreen({
      initialPage: 1,
      sourceUrl: this.sourceUrl,
      onExit: () => {
        this.onBack();
      }
    })
  }
}
