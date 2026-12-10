import { BookCharacterDetailScreen, BookCharacterListScreen, BookCharacterNetworkScreen } from './BookCharacterScreens';
import { BookEventDetailScreen, BookEventListScreen } from './BookEventScreens';
import { BookKnowledgeDetailScreen, BookKnowledgeListScreen } from './BookKnowledgeScreens';
import { HosColors, HosType } from '../../theme/HosTokens';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 知识模块路由宿主。上游这一批是 6 个独立目的地（Navigation 3 的 route key）：
 *   BookKnowledgeListRoute / BookKnowledgeDetailRoute
 *   BookEventListRoute / BookEventDetailRoute
 *   BookCharacterListRoute / BookCharacterDetailRoute / BookCharacterNetworkRoute
 *
 * 鸿蒙端把它们收成一个入口 + 内部两层（tab 与 page）：
 *   tab  0 = 人物 / 1 = 事件 / 2 = 知识（对应上游三个列表页）
 *   page 0 = 列表 / 1 = 详情 / 2 = 关系网（仅人物）
 * 这样 ui/main/ 只需要挂一个 RouteScreen，不必为 7 个页面各注册一条路由。
 *
 * 上游列表页在「书籍详情 → 知识」入口打开（带 bookUrl）；本组件也要求宿主传 bookUrl。
 */
@Component
export struct BookKnowledgeRouteScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  /** 所属书籍（上游各 RouteScreen 的 bookUrl 参数） */
  bookUrl: string = '';
  /** 0 人物 / 1 事件 / 2 知识 */
  @State tab: number = 0;
  /** 0 列表 / 1 详情 / 2 关系网 */
  @State page: number = 0;
  /** 当前详情对象 id（空串 = 新建） */
  @State currentId: string = '';

  onBack: () => void = () => {};

  private openDetail(id: string): void {
    this.currentId = id;
    this.page = 1;
  }

  private backToList(): void {
    this.currentId = '';
    this.page = 0;
  }

  @Builder
  tabBar() {
    Row({ space: KitTheme.spacing.sm }) {
      Button($r('app.string.book_characters'))
        .fontSize(HosType.body3)
        .constraintSize({ minHeight: 32 })
        .layoutWeight(1)
        .backgroundColor(this.tab === 0 ? KitTheme.scheme(this.kitRevision).primary : HosColors.componentNormal)
        .fontColor(this.tab === 0 ? KitTheme.scheme(this.kitRevision).onPrimary : KitTheme.scheme(this.kitRevision).outline)
        .onClick(() => {
          this.tab = 0;
          this.page = 0;
        })
      Button('事件')
        .fontSize(HosType.body3)
        .constraintSize({ minHeight: 32 })
        .layoutWeight(1)
        .backgroundColor(this.tab === 1 ? KitTheme.scheme(this.kitRevision).primary : HosColors.componentNormal)
        .fontColor(this.tab === 1 ? KitTheme.scheme(this.kitRevision).onPrimary : KitTheme.scheme(this.kitRevision).outline)
        .onClick(() => {
          this.tab = 1;
          this.page = 0;
        })
      Button($r('app.string.book_info_knowledge'))
        .fontSize(HosType.body3)
        .constraintSize({ minHeight: 32 })
        .layoutWeight(1)
        .backgroundColor(this.tab === 2 ? KitTheme.scheme(this.kitRevision).primary : HosColors.componentNormal)
        .fontColor(this.tab === 2 ? KitTheme.scheme(this.kitRevision).onPrimary : KitTheme.scheme(this.kitRevision).outline)
        .onClick(() => {
          this.tab = 2;
          this.page = 0;
        })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 4, bottom: 4 })
  }

  build() {
    Column() {
      if (this.page === 0) {
        this.tabBar()
      }
      if (this.page === 1) {
        if (this.tab === 0) {
          BookCharacterDetailScreen({
            bookUrl: this.bookUrl,
            characterId: this.currentId,
            onBack: () => {
              this.backToList();
            },
            onOpenNetwork: () => {
              this.page = 2;
            }
          })
        } else if (this.tab === 1) {
          BookEventDetailScreen({
            bookUrl: this.bookUrl,
            eventId: this.currentId,
            onBack: () => {
              this.backToList();
            }
          })
        } else {
          BookKnowledgeDetailScreen({
            bookUrl: this.bookUrl,
            entryId: this.currentId,
            onBack: () => {
              this.backToList();
            }
          })
        }
      } else if (this.page === 2) {
        BookCharacterNetworkScreen({
          bookUrl: this.bookUrl,
          onBack: () => {
            this.page = 1;
          }
        })
      } else {
        if (this.tab === 0) {
          BookCharacterListScreen({
            bookUrl: this.bookUrl,
            onBack: () => {
              this.onBack();
            },
            onOpenDetail: (characterId: string) => {
              this.openDetail(characterId);
            }
          })
        } else if (this.tab === 1) {
          BookEventListScreen({
            bookUrl: this.bookUrl,
            onBack: () => {
              this.onBack();
            },
            onOpenDetail: (eventId: string) => {
              this.openDetail(eventId);
            }
          })
        } else {
          BookKnowledgeListScreen({
            bookUrl: this.bookUrl,
            onBack: () => {
              this.onBack();
            },
            onOpenDetail: (entryId: string) => {
              this.openDetail(entryId);
            }
          })
        }
      }
    }
    .width('100%')
    .height('100%')
  }
}
