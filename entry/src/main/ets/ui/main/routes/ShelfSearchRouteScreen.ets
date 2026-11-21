import { ReadTheme } from '../../../common/Constants';
import { AppModule } from '../../../di/AppModule';
import { Book } from '../../../data/entities/Book';
import { Logger } from '../../../utils/AppLog';
import { ShelfSearchView } from '../../../view/ShelfSearchView';

/**
 * 书架内搜索。上游：BookshelfScreen 顶栏内嵌的 SearchBar（BookshelfScreen.kt:1389）
 *
 * 上游把搜索做成书架页自己的一层 UI，不进导航栈；本移植的书架是 view/BookshelfView.ets
 * （只 import 不改），它的「搜索书架」只给了一个回调，所以先落成独立目的地。
 * 详情见 MainNavKey.ets 里 ROUTE_SHELF_SEARCH 的说明。
 */
@Component
export struct ShelfSearchRouteScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State books: Book[] = [];

  onBack: () => void = () => {};
  onOpenBook: (book: Book) => void = () => {};

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    try {
      this.books = await AppModule.books.getAll();
    } catch (err) {
      Logger.error('shelf search load failed: ' + JSON.stringify(err));
      this.books = [];
    }
  }

  build() {
    ShelfSearchView({
      books: this.books,
      theme: this.theme,
      onOpen: (book: Book) => {
        this.onOpenBook(book);
      },
      onBack: () => {
        this.onBack();
      }
    })
  }
}
