import { ReadTheme } from '../../../common/Constants';
import { AppModule } from '../../../di/AppModule';
import { Bookmark } from '../../../data/entities/Bookmark';
import { BookMarking } from '../../../data/entities/BookMarking';
import { ROUTE_ALL_BOOKMARK } from '../MainNavKey';
import { MainNavBackGate } from '../MainNavBackGate';
import { Logger } from '../../../utils/AppLog';
import { ListDataSource } from './ListDataSource';
import { HosColors, HosType } from '../../theme/HosTokens';
import { WidgetColors } from '../../widget/WidgetTheme';
import { AppToast } from '../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 书签与划线笔记（body）。上游：MainNavGraph.kt:1895 entry<MainRouteAllBookmark> →
 * ui/book/bookmark/AllBookmarkScreen.kt + AllBookmarkViewModel.kt。
 *
 * 只出 body：标题与返回由宿主单一 Navigation 的 NavDestination 承担。
 * 页内层级只有一个「总览 → 某本书明细」，回退由 MainNavBackGate 接管一次系统返回，
 * 已在总览时闸门返回 false，交给系统弹栈。
 *
 * 组件映射：AppTabRow（书签/笔记）→ Tabs + TabContent；LazyColumn → List + ListItem + LazyForEach（下拉刷新用 Refresh）；
 * SearchBar → Search；AlertDialog（删除确认）→ promptAction.showDialog；加载 → LoadingProgress。
 * 上游同页用 BookmarkBodyState 在总览/明细间切换，本端同样用页内状态，不起浮层。
 * 导出（txt/markdown）需要系统目录选择器，本批不提供，页面不摆导出按钮。
 *
 * 数据来自现有仓储：AppModule.bookmarkRepository（表 bookmarks）与 AppModule.bookMarkingRepository（表 book_marks），
 * 都由阅读页 ReaderView 写入；没数据时给明确空态，不填 mock。
 */

class BookGroupItem {
  key: string = '';
  bookName: string = '';
  bookAuthor: string = '';
  count: number = 0;
}

const TAB_BOOKMARK: number = 0;
const TAB_NOTE: number = 1;

@Component
export struct AllBookmarkRouteScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State loading: boolean = true;
  @State refreshing: boolean = false;
  @State loadError: string = '';
  @State tab: number = TAB_BOOKMARK;
  @State keyword: string = '';
  @State selectedKey: string = '';
  @State selectedTitle: string = '';
  @State emptyDetail: boolean = false;
  @State bookmarkTotal: number = 0;
  @State noteTotal: number = 0;

  private bookmarks: Bookmark[] = [];
  private markings: BookMarking[] = [];
  private groups: BookGroupItem[] = [];
  private overviewSource: ListDataSource = new ListDataSource([]);
  private detailSource: ListDataSource = new ListDataSource([]);
  private tabsController: TabsController = new TabsController();

  aboutToAppear(): void {
    MainNavBackGate.register(ROUTE_ALL_BOOKMARK, () => {
      if (this.selectedKey.length > 0) {
        this.backFromDetail();
        return true;
      }
      return false;
    });
    this.loadAll();
  }

  aboutToDisappear(): void {
    MainNavBackGate.clear(ROUTE_ALL_BOOKMARK);
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  private textColor(): ResourceColor {
    return this.colors().text;
  }

  private subColor(): ResourceColor {
    return this.colors().subText;
  }

  private bg(): ResourceColor {
    return this.colors().background;
  }

  private surface(): ResourceColor {
    return this.colors().surface;
  }


  private async loadAll(): Promise<void> {
    this.loading = true;
    try {
      this.bookmarks = await AppModule.bookmarkRepository.getAll();
      this.markings = await AppModule.bookMarkingRepository.flowAll();
      this.bookmarkTotal = this.bookmarks.length;
      this.noteTotal = this.markings.length;
      this.loadError = '';
      this.rebuild();
    } catch (err) {
      const message: string = (err as Error).message;
      Logger.error('AllBookmarkRouteScreen.load failed: ' + message);
      this.loadError = '读取书签失败：' + message;
    } finally {
      this.loading = false;
      this.refreshing = false;
    }
  }

  private groupKeyOf(bookName: string, bookAuthor: string): string {
    return bookName + '\u0001' + bookAuthor;
  }

  private accumulate(result: BookGroupItem[], index: Map<string, number>, bookName: string,
    bookAuthor: string): void {
    const key: string = this.groupKeyOf(bookName, bookAuthor);
    const at: number | undefined = index.get(key);
    if (at === undefined) {
      const item: BookGroupItem = new BookGroupItem();
      item.key = key;
      item.bookName = bookName.length > 0 ? bookName : '（未命名书籍）';
      item.bookAuthor = bookAuthor;
      item.count = 1;
      index.set(key, result.length);
      result.push(item);
    } else {
      const item: BookGroupItem = result[at];
      item.count = item.count + 1;
      result[at] = item;
    }
  }

  /** 总览：按书名 + 作者聚合（与上游 BookmarkBookKey 口径一致） */
  private rebuildGroups(): BookGroupItem[] {
    const result: BookGroupItem[] = [];
    const index: Map<string, number> = new Map<string, number>();
    if (this.tab === TAB_BOOKMARK) {
      for (const bookmark of this.bookmarks) {
        this.accumulate(result, index, bookmark.bookName, bookmark.bookAuthor);
      }
    } else {
      for (const marking of this.markings) {
        this.accumulate(result, index, marking.bookName, marking.bookAuthor);
      }
    }
    return result;
  }

  private bookmarksOf(key: string): Bookmark[] {
    const list: Bookmark[] = [];
    for (const bookmark of this.bookmarks) {
      if (this.groupKeyOf(bookmark.bookName, bookmark.bookAuthor) === key) {
        list.push(bookmark);
      }
    }
    list.sort((a: Bookmark, b: Bookmark): number => a.chapterIndex - b.chapterIndex);
    return list;
  }

  private markingsOf(key: string): BookMarking[] {
    const list: BookMarking[] = [];
    for (const marking of this.markings) {
      if (this.groupKeyOf(marking.bookName, marking.bookAuthor) === key) {
        list.push(marking);
      }
    }
    list.sort((a: BookMarking, b: BookMarking): number => a.createdAt - b.createdAt);
    return list;
  }

  private rebuild(): void {
    this.groups = this.rebuildGroups();
    const keyword: string = this.keyword.trim().toLowerCase();
    const overviewRows: BookGroupItem[] = [];
    for (const group of this.groups) {
      if (keyword.length === 0 || group.bookName.toLowerCase().indexOf(keyword) >= 0
        || group.bookAuthor.toLowerCase().indexOf(keyword) >= 0) {
        overviewRows.push(group);
      }
    }
    this.overviewSource.reset(overviewRows as Object[]);

    const detailRows: Object[] = [];
    if (this.selectedKey.length > 0) {
      if (this.tab === TAB_BOOKMARK) {
        for (const bookmark of this.bookmarksOf(this.selectedKey)) {
          if (keyword.length === 0 || bookmark.chapterName.toLowerCase().indexOf(keyword) >= 0
            || bookmark.content.toLowerCase().indexOf(keyword) >= 0) {
            detailRows.push(bookmark);
          }
        }
      } else {
        for (const marking of this.markingsOf(this.selectedKey)) {
          if (keyword.length === 0 || marking.chapterName.toLowerCase().indexOf(keyword) >= 0
            || marking.note.toLowerCase().indexOf(keyword) >= 0) {
            detailRows.push(marking);
          }
        }
      }
    }
    this.emptyDetail = this.selectedKey.length > 0 && detailRows.length === 0;
    this.detailSource.reset(detailRows);
  }

  private timeText(time: number): string {
    if (time <= 0) {
      return '';
    }
    const date: Date = new Date(time);
    const month: string = (date.getMonth() + 1 < 10 ? '0' : '') + (date.getMonth() + 1).toString();
    const day: string = (date.getDate() < 10 ? '0' : '') + date.getDate().toString();
    const hour: string = (date.getHours() < 10 ? '0' : '') + date.getHours().toString();
    const minute: string = (date.getMinutes() < 10 ? '0' : '') + date.getMinutes().toString();
    return date.getFullYear().toString() + '-' + month + '-' + day + ' ' + hour + ':' + minute;
  }

  private openGroup(item: BookGroupItem): void {
    this.selectedKey = item.key;
    this.selectedTitle = item.bookName;
    this.keyword = '';
    this.rebuild();
  }

  private backFromDetail(): void {
    this.selectedKey = '';
    this.selectedTitle = '';
    this.keyword = '';
    this.rebuild();
  }

  /** 删除确认走系统对话框（上游 AppAlertDialog 的等价物），确认后才动数据 */
  private confirmRemoveBookmark(bookmark: Bookmark): void {
    const title: string = bookmark.chapterName.length > 0 ? bookmark.chapterName
      : '第 ' + (bookmark.chapterIndex + 1).toString() + ' 章';
    this.getUIContext().getPromptAction().showDialog({
      title: '删除这条书签？',
      message: title,
      // showDialog 的 ButtonOptions.color 在 SDK 声明里是 string|Resource，不接受 ResourceColor，故此处直接取系统资源
      buttons: [{ text: '取消', color: $r('sys.color.ohos_id_color_text_secondary') }, { text: '删除', color: $r('sys.color.ohos_id_color_warning') }]
    }).then((result) => {
      if (result.index === 1) {
        this.removeBookmark(bookmark);
      }
    });
  }

  private async removeBookmark(bookmark: Bookmark): Promise<void> {
    try {
      await AppModule.bookmarkRepository.delete(bookmark);
      await this.loadAll();
      AppToast.show('已删除书签');
    } catch (err) {
      Logger.error('AllBookmarkRouteScreen.remove failed: ' + (err as Error).message);
      AppToast.show('删除失败：' + (err as Error).message);
    }
  }

  @Builder
  overviewRow(item: Object) {
    ListItem() {
      Row() {
        Column() {
          Text((item as BookGroupItem).bookName)
            .fontSize(HosType.subtitle1)
            .fontColor(this.textColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text(((item as BookGroupItem).bookAuthor.length > 0 ? (item as BookGroupItem).bookAuthor + ' · ' : '')
            + (item as BookGroupItem).count.toString() + ' 条')
            .fontSize(HosType.caption)
            .fontColor(this.subColor())
            .width('100%')
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Text('›')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).outline)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .accessibilityText((item as BookGroupItem).bookName + '，' + (item as BookGroupItem).count.toString() + ' 条，点按查看')
      .onClick(() => {
        this.openGroup(item as BookGroupItem);
      })
    }
  }

  @Builder
  detailRow(item: Object) {
    ListItem() {
      Row() {
        Column() {
          Text(this.tab === TAB_BOOKMARK
            ? ((item as Bookmark).chapterName.length > 0 ? (item as Bookmark).chapterName
              : ('第 ' + ((item as Bookmark).chapterIndex + 1).toString() + ' 章'))
            : ((item as BookMarking).chapterName.length > 0 ? (item as BookMarking).chapterName : '（章节未知）'))
            .fontSize(HosType.body2)
            .fontColor(this.textColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          if (this.tab === TAB_BOOKMARK) {
            if ((item as Bookmark).content.length > 0) {
              Text((item as Bookmark).content)
                .fontSize(HosType.body3)
                .fontColor(this.subColor())
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
                .margin({ top: 4 })
            }
            Text(this.timeText((item as Bookmark).time))
              .fontSize(HosType.caption)
              .fontColor(KitTheme.scheme(this.kitRevision).outline)
              .width('100%')
              .margin({ top: 4 })
          } else {
            Text((item as BookMarking).note.length > 0 ? (item as BookMarking).note : '（这条划线没有写备注）')
              .fontSize(HosType.body3)
              .fontColor(this.subColor())
              .maxLines(3)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              .margin({ top: 4 })
            Text(this.timeText((item as BookMarking).createdAt))
              .fontSize(HosType.caption)
              .fontColor(KitTheme.scheme(this.kitRevision).outline)
              .width('100%')
              .margin({ top: 4 })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        if (this.tab === TAB_BOOKMARK) {
          Button('删除')
            .fontSize(HosType.body3)
            .constraintSize({ minHeight: 30 })
            .backgroundColor(KitTheme.scheme(this.kitRevision).errorContainer)
            .fontColor(HosColors.warning)
            .accessibilityText('删除书签')
            .onClick(() => {
              this.confirmRemoveBookmark(item as Bookmark);
            })
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    }
  }

  @Builder
  emptyState(title: string, detail: string) {
    ListItem() {
      Column() {
        Text(title)
          .fontSize(HosType.subtitle1)
          .fontColor(this.textColor())
          .textAlign(TextAlign.Center)
        Text(detail)
          .fontSize(HosType.body3)
          .fontColor(this.subColor())
          .margin({ top: 8 })
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .height(240)
      .justifyContent(FlexAlign.Center)
      .padding({ left: 32, right: 32 })
    }
  }

  @Builder
  overviewList() {
    List() {
      if (this.overviewSource.totalCount() === 0) {
        if (this.tab === TAB_BOOKMARK) {
          this.emptyState('还没有任何书签',
            '书签由阅读页的「书签」按钮写入（表 bookmarks）；读完一本带目录的书后回到这页就能看到。'
              + (this.keyword.length > 0 ? '当前关键词也没有匹配项。' : ''))
        } else {
          this.emptyState('还没有任何划线笔记',
            '划线与笔记由阅读页选中正文后写入（表 book_marks）。'
              + (this.keyword.length > 0 ? '当前关键词也没有匹配项。' : ''))
        }
      } else {
        LazyForEach(this.overviewSource, (item: Object) => {
          this.overviewRow(item)
        }, (item: Object) => 'g_' + (item as BookGroupItem).key + '_' + (item as BookGroupItem).count.toString())
      }
      ListItem() {
        Column().height(24)
      }
    }
    .width('100%')
    .height('100%')
    .layoutWeight(1)
    .backgroundColor(this.surface())
    .scrollBar(BarState.Off)
    .divider({ strokeWidth: 1, color: KitTheme.scheme(this.kitRevision).outlineVariant })
  }

  @Builder
  detailList() {
    List() {
      if (this.emptyDetail) {
        this.emptyState(this.tab === TAB_BOOKMARK ? '这本书还没有书签' : '这本书还没有划线笔记',
          this.keyword.length > 0 ? '当前关键词没有匹配项' : '在阅读页添加后回到这里即可看到')
      } else {
        LazyForEach(this.detailSource, (item: Object) => {
          this.detailRow(item)
        }, (item: Object) => this.tab === TAB_BOOKMARK
          ? 'b_' + (item as Bookmark).time.toString()
          : 'm_' + (item as BookMarking).id)
      }
      ListItem() {
        Column().height(24)
      }
    }
    .width('100%')
    .height('100%')
    .layoutWeight(1)
    .backgroundColor(this.surface())
    .scrollBar(BarState.Off)
    .divider({ strokeWidth: 1, color: KitTheme.scheme(this.kitRevision).outlineVariant })
  }

  build() {
    Refresh({ refreshing: $$this.refreshing }) {
      Column() {
      if (this.selectedKey.length > 0) {
        Row() {
          Text(this.selectedTitle)
            .fontSize(HosType.body2)
            .fontColor(this.textColor())
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text('全部书签')
            .fontSize(HosType.body3)
            .fontColor(this.subColor())
            .accessibilityText('返回书签总览')
            .onClick(() => {
              this.backFromDetail();
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 4 })
      }

      Search({ value: $$this.keyword, placeholder: this.selectedKey.length > 0 ? '搜索章节或内容' : '搜索书名或作者' })
        .height(38)
        .margin({ left: 12, right: 12, bottom: 6 })
        .onChange((value: string) => {
          this.keyword = value;
          this.rebuild();
        })

      if (this.loading) {
        Column() {
          LoadingProgress().width(36).height(36)
          Text('正在读取书签…')
            .fontSize(HosType.body2)
            .fontColor(this.subColor())
            .margin({ top: 8 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.loadError.length > 0) {
        Column() {
          Text('书签读不出来')
            .fontSize(HosType.subtitle1)
            .fontColor(this.textColor())
          Text(this.loadError)
            .fontSize(HosType.body3)
            .fontColor(KitTheme.scheme(this.kitRevision).primary)
            .margin({ top: 8 })
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding({ left: 24, right: 24 })
      } else if (this.selectedKey.length > 0) {
        this.detailList()
      } else {
        Tabs({ barPosition: BarPosition.Start, index: this.tab, controller: this.tabsController }) {
          TabContent() {
            this.overviewList()
          }
          .tabBar('书签 ' + this.bookmarkTotal.toString())

          TabContent() {
            this.overviewList()
          }
          .tabBar('笔记 ' + this.noteTotal.toString())
        }
        .barMode(BarMode.Fixed)
        .layoutWeight(1)
        .width('100%')
        .onChange((index: number) => {
          if (this.tab !== index) {
            this.tab = index;
            this.selectedKey = '';
            this.keyword = '';
            this.rebuild();
          }
        })
      }
    }
      .width('100%')
      .height('100%')
      .backgroundColor(this.bg())
    }
    .layoutWeight(1)
    .width('100%')
    .onRefreshing(() => {
      this.refreshing = true;
      this.loadAll();
    })
  }
}