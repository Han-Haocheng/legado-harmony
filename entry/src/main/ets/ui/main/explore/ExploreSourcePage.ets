/**
 * 发现源二级页（书源发现书单，上游 feature/explore/ExploreShowScreen.kt 对应物的 UI 重生长）。
 *
 * 2026-12-13 用户令（issue #183）：原 ExploreRouteScreen 已于 #176 删除（发现页改侧栏源列表），
 * 本页按新 UI 重生长「点书源 → 源二级页」：
 *   - 页签 = 该书源发现地址规则的标题（BookSource.exploreKinds() 的 kind.title，全部分类都给页签；
 *     type ≠ url 的分类是 JS 交互控件，页签在、内容明示不可用，不摆假内容）；
 *   - 内容 = Grid + LazyForEach 书籍网格（封面 + 书名/作者，书架同构；LazyForEach 复用
 *     ui/main/routes/ListDataSource 的 IDataSource 包装，不造第二份数据源）；
 *   - 点书 = 回调 onOpenBook，宿主 MainNavGraph 复用既有 ROUTE_BOOK_INFO（BookInfoParam）链路；
 *   - 顶栏 = 页内 AppBar（返回键 + 源名左对齐）。本路由不在 MainNavGraph.routeUsesSystemTitleBar
 *     白名单（该表标题取静态 routeTitleOf，带不了动态源名），沿用既有 L2 屏「壳 hideTitleBar +
 *     页内 AppBar」房法（与 BookCacheManageScreen 等页一致）；
 *   - 分页 = 上游 {{page}} 模板：首屏取第 1 页，Grid onReachEnd 自动 page+1，空页即到底。
 *
 * 数据链（全是既有真实实现，页面不摆假数据）：
 *   ExploreBooksUseCase(gateway = ExploreRepositoryImpl)
 *     -> ExploreRepositoryImpl.exploreBooks -> WebBook.exploreBookSuspend
 *     -> AnalyzeUrl.getStrResponseAwait（{{page}}/{{key}}/{{baseUrl}} 由 AnalyzeUrl.create 渲染）
 *     -> BookList.analyzeBookList（AnalyzeRule 解析书源 ruleExplore）
 *     -> searchBookDao.insert（命中落 searchBooks 缓存，这是本页唯一写库动作）。
 *
 * 已知限制（登记进 ui/main/PORTING.md「发现源二级页」节）：
 *  - 规则里的 @js: / <js> 由 WebBook / AnalyzeUrl 显式抛错；exploreUrl 的 <js> 生成走
 *    BookSource.exploreKinds 的显式报错分支。错误原文进错误态（文案 + 重试按钮），不吞不改。
 *    js-subsystem 车道落地前，JS 依赖规则持续显式报错（issue #183 已知登记）。
 *  - 分类切换共用一份 books 状态：切页签即重取第 1 页（旧书单页同行为），不做每分类缓存。
 */
import { ReadTheme } from '../../../common/Constants';
import { AppModule } from '../../../di/AppModule';
import { BookSource } from '../../../data/entities/BookSource';
import { SearchBook } from '../../../data/entities/SearchBook';
import { ExploreKind, ExploreKindType } from '../../../data/entities/rule/ExploreKind';
import { ExploreRepositoryImpl } from '../../../data/repository/ExploreRepository';
import { ExploreBooksUseCase, ExploreResult } from '../../../domain/usecase/ExploreBooksUseCase';
import { Logger } from '../../../utils/AppLog';
import { FileUtils } from '../../../utils/FileUtils';
import { ListDataSource } from '../routes/ListDataSource';
import { HosColors, HosRadius, HosSpacing, HosType } from '../../theme/HosTokens';
import { WidgetColors } from '../../widget/WidgetTheme';
import { AppBar } from '../../common';

/** 网格封面高（3 列网格的 3:4 封面档；几何字面量 2026-12-13 起由 check-ui 解禁） */
const COVER_HEIGHT: number = 140;
/** 网格列数（书架同构 3 列） */
const GRID_COLUMNS: string = '1fr 1fr 1fr';

/**
 * 书籍网格（Grid + GridItem + LazyForEach；独立成组件让 @Preview 能给 mock 数据，不触碰 AppModule）。
 * 封面：coverUrl 为 http(s) 直接喂 Image（书源封面本就是网络地址），本地路径走 FileUtils.fileUrl；
 * 两者都垫不住时（无封面 / 加载失败），Stack 底层的首字母色块露出。
 */
@Component
struct ExploreBookGrid {
  /** 懒加载数据源（整表替换走 reset()，与本屏其余列表同一房法） */
  dataSource: ListDataSource = new ListDataSource([]);
  onOpenBook: (book: SearchBook) => void = () => {};
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;

  private coverSrcOf(book: SearchBook): string {
    const url: string = book.coverUrl === null ? '' : book.coverUrl;
    if (url.length === 0) {
      return '';
    }
    return url.indexOf('http') === 0 ? url : FileUtils.fileUrl(url);
  }

  private initialOf(name: string): string {
    return name.length > 0 ? name.substring(0, 1) : '书';
  }

  @Builder
  coverBox(book: SearchBook) {
    Stack({ alignContent: Alignment.Center }) {
      Text(this.initialOf(book.name))
        .fontSize(HosType.title1)
        .fontColor(HosColors.textSecondary)
        .width('100%')
        .height(COVER_HEIGHT)
        .textAlign(TextAlign.Center)
        .backgroundColor(HosColors.componentNormal)
      if (this.coverSrcOf(book).length > 0) {
        Image(this.coverSrcOf(book))
          .width('100%')
          .height(COVER_HEIGHT)
          .objectFit(ImageFit.Cover)
      }
    }
    .width('100%')
    .borderRadius(HosRadius.card)
    .clip(true)
  }

  @Builder
  bookCell(item: Object) {
    Column({ space: HosSpacing.xs }) {
      this.coverBox(item as SearchBook)
      Text((item as SearchBook).name)
        .fontSize(HosType.body2)
        .fontColor(HosColors.textPrimary)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      Text((item as SearchBook).author.length > 0 ? (item as SearchBook).author : '佚名')
        .fontSize(HosType.caption)
        .fontColor(HosColors.textSecondary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(HosSpacing.sm)
    .borderRadius(HosRadius.card)
    .backgroundColor(HosColors.surface)
    .accessibilityText((item as SearchBook).name + ' ' + (item as SearchBook).author)
    .onClick(() => {
      this.onOpenBook(item as SearchBook);
    })
  }

  build() {
    Grid() {
      LazyForEach(this.dataSource, (item: Object) => {
        GridItem() {
          this.bookCell(item)
        }
      }, (item: Object) => 'b_' + (item as SearchBook).bookUrl)
    }
    .columnsTemplate(GRID_COLUMNS)
    .columnsGap(HosSpacing.sm)
    .rowsGap(HosSpacing.sm)
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .cachedCount(6)
  }
}

@Component
export struct ExploreSourcePage {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  /** 书源主键（上游 MainRouteExploreShow.bookSourceUrl；FindScreen 点来源传入） */
  @Prop bookSourceUrl: string = '';
  onBack: () => void = () => {};
  /** 点一本书：宿主负责跳详情页（复用 ROUTE_BOOK_INFO 链路，本组件不碰导航） */
  onOpenBook: (book: SearchBook) => void = () => {};

  @State sourceName: string = '';
  @State kinds: ExploreKind[] = [];
  @State kindIndex: number = -1;
  @State books: SearchBook[] = [];
  @State page: number = 1;
  @State hasMore: boolean = true;
  @State loading: boolean = true;
  @State refreshing: boolean = false;
  @State loadingMore: boolean = false;
  @State error: string = '';

  private explorer: ExploreBooksUseCase | null = null;
  private dataSource: ListDataSource = new ListDataSource([]);

  aboutToAppear(): void {
    this.init();
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  private messageOf(err: Object): string {
    return err instanceof Error ? (err as Error).message : String(err);
  }

  private currentKind(): ExploreKind | null {
    if (this.kindIndex < 0 || this.kindIndex >= this.kinds.length) {
      return null;
    }
    return this.kinds[this.kindIndex];
  }

  /** 当前页签是否为非网址分类（text/button/toggle/select：需要 JS 绑定，端上明示不可用） */
  private currentKindIsNonUrl(): boolean {
    const kind: ExploreKind | null = this.currentKind();
    return kind !== null && kind.type !== ExploreKindType.url;
  }

  /** 首屏：取书源 -> 解析分类 -> 取第 1 页 */
  private async init(): Promise<void> {
    this.loading = true;
    this.error = '';
    try {
      // 三个 DAO 都取 AppModule 的既有槽位（bookDao / bookSourceDao / searchBookDao）
      const repo: ExploreRepositoryImpl = new ExploreRepositoryImpl(AppModule.book, AppModule.bookSourceDao,
        AppModule.searchBook);
      this.explorer = new ExploreBooksUseCase(repo);
      const source: BookSource | null = await repo.getBookSource(this.bookSourceUrl);
      if (source === null) {
        this.error = '书源不存在或已删除：' + this.bookSourceUrl;
        return;
      }
      this.sourceName = source.bookSourceName.length > 0 ? source.bookSourceName : this.bookSourceUrl;
      if (!source.enabledExplore) {
        this.error = '这个书源的「发现」已被关闭（enabledExplore = false），可在书源编辑里打开';
        return;
      }
      // 页签=全部 exploreKinds（2026-12-13 用户令口径）；抓书只对 type=url 发起，其余分类明示不可用
      const all: ExploreKind[] = await repo.getSourceExploreKinds(this.bookSourceUrl);
      this.kindIndex = 0;
      this.kinds = all;
      if (all.length === 0) {
        this.error = '这个书源没有配置发现规则（exploreUrl 为空）';
        return;
      }
      await this.loadPage(1, true);
    } catch (err) {
      this.error = '打开发现页失败：' + this.messageOf(err);
      Logger.error('ExploreSourcePage.init failed: ' + this.messageOf(err));
    } finally {
      this.loading = false;
    }
  }

  /**
   * 取一页。moduleUrl 取当前分类的 kind.url（非 url 分类不发起请求）；
   * 命中会经 gateway.saveSearchBooks 落库，因此每次成功取页都是一次真实的库写入。
   */
  private async loadPage(nextPage: number, replace: boolean): Promise<void> {
    const uc: ExploreBooksUseCase | null = this.explorer;
    if (uc === null) {
      return;
    }
    const kind: ExploreKind | null = this.currentKind();
    if (kind === null || kind.type !== ExploreKindType.url) {
      return;
    }
    try {
      const result: ExploreResult = await uc.execute(this.bookSourceUrl, kind.url, null, nextPage, null);
      const merged: SearchBook[] = replace ? result.books : this.books.concat(result.books);
      this.books = merged;
      this.dataSource.reset(merged as Object[]);
      this.page = nextPage;
      this.hasMore = result.books.length > 0;
      this.error = '';
    } catch (err) {
      this.error = '取书单失败：' + this.messageOf(err);
      Logger.error('ExploreSourcePage.load failed: ' + this.messageOf(err));
    }
  }

  private async refreshList(): Promise<void> {
    this.refreshing = true;
    await this.loadPage(1, true);
    this.refreshing = false;
  }

  private async loadMore(): Promise<void> {
    if (this.loadingMore || !this.hasMore || this.loading) {
      return;
    }
    this.loadingMore = true;
    await this.loadPage(this.page + 1, false);
    this.loadingMore = false;
  }

  /** 切页签：清空当前书单重取第 1 页（非 url 分类不发请求，走明示不可用空态） */
  private async selectKind(index: number): Promise<void> {
    if (index === this.kindIndex || index < 0 || index >= this.kinds.length) {
      return;
    }
    this.kindIndex = index;
    this.books = [];
    this.dataSource.reset([] as Object[]);
    this.page = 1;
    this.hasMore = true;
    this.error = '';
    const kind: ExploreKind = this.kinds[index];
    if (kind.type !== ExploreKindType.url) {
      return;
    }
    this.loading = true;
    await this.loadPage(1, true);
    this.loading = false;
  }

  /** 通用状态块（加载中 / 错误 + 重试 / 明示不可用 / 空态），页签内与整页两处复用 */
  @Builder
  stateArea(title: string, detail: string, actionText: string, action: () => void) {
    Column({ space: HosSpacing.sm }) {
      if (title.length === 0) {
        LoadingProgress().width(36).height(36).color(HosColors.emphasize)
      } else {
        Text(title)
          .fontSize(HosType.subtitle1)
          .fontColor(this.colors().text)
          .textAlign(TextAlign.Center)
          .width('100%')
      }
      if (detail.length > 0) {
        Text(detail)
          .fontSize(HosType.body3)
          .fontColor(this.colors().subText)
          .textAlign(TextAlign.Center)
          .width('100%')
          .lineHeight(18)
      }
      if (actionText.length > 0) {
        Button(actionText)
          .fontSize(HosType.body2)
          .constraintSize({ minHeight: 32 })
          .margin({ top: 4 })
          .backgroundColor(HosColors.emphasize)
          .fontColor(HosColors.onEmphasize)
          .accessibilityText(actionText)
          .onClick(() => {
            action();
          })
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ left: 24, right: 24 })
  }

  /** 页签内正文：非 url 分类明示不可用；url 分类 = 加载/错误/空/网格四态 */
  @Builder
  kindBody(index: number) {
    if (index !== this.kindIndex) {
      Column()
    } else if (this.loading) {
      this.stateArea('', '', '', () => {})
    } else if (this.error.length > 0) {
      this.stateArea('书单没有取回来', this.error, '重试', (): void => {
        this.init();
      })
    } else if (this.currentKindIsNonUrl()) {
      this.stateArea('这个分类不是网址分类',
        'text / button / toggle / select 分类需要书源 JS 绑定，端上没有 JS 引擎，暂时无法展示', '', (): void => {})
    } else if (this.books.length === 0) {
      this.stateArea('这个分类还没有书', '下拉可以重取；也可能是书源这一页确实为空', '', (): void => {})
    } else {
      Column() {
        Refresh({ refreshing: $$this.refreshing }) {
          ExploreBookGrid({
            dataSource: this.dataSource,
            onOpenBook: (book: SearchBook): void => {
              this.onOpenBook(book);
            }
          })
        }
        .layoutWeight(1)
        .onRefreshing(() => {
          this.refreshList();
        })
        Row({ space: HosSpacing.sm }) {
          if (this.loadingMore) {
            LoadingProgress().width(20).height(20).color(HosColors.emphasize)
            Text('正在加载…')
              .fontSize(HosType.caption)
              .fontColor(HosColors.textSecondary)
          } else if (!this.hasMore && this.page > 1) {
            Text('已经到底了')
              .fontSize(HosType.caption)
              .fontColor(HosColors.textTertiary)
          }
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: HosSpacing.sm, bottom: HosSpacing.lg })
      }
      .width('100%')
      .height('100%')
    }
  }

  /** 顶部页签条：页签=exploreKinds 标题（滚动条式，分类多的书源可横向滚） */
  @Builder
  tabLabel(index: number, kind: ExploreKind) {
    Text(kind.title.length > 0 ? kind.title : ('分类 ' + (index + 1).toString()))
      .fontSize(HosType.body2)
      .fontColor(index === this.kindIndex ? HosColors.emphasize : HosColors.textSecondary)
      .padding({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.sm, bottom: HosSpacing.sm })
      .accessibilityText('发现分类：' + kind.title)
  }

  build() {
    Column() {
      AppBar({
        title: this.sourceName.length > 0 ? this.sourceName : '发现',
        backLabel: '返回',
        onBack: (): void => {
          this.onBack();
        }
      })
      if (this.kinds.length > 0 && this.kindIndex >= 0) {
        Tabs({ barPosition: BarPosition.Start, index: this.kindIndex }) {
          ForEach(this.kinds, (kind: ExploreKind, index: number) => {
            TabContent() {
              this.kindBody(index)
            }
              .tabBar(this.tabLabel(index, kind))
          }, (kind: ExploreKind, index: number) => 'kind_' + index.toString() + '_' + kind.title)
        }
          .barMode(BarMode.Scrollable)
          .barBackgroundColor(this.colors().background)
          .layoutWeight(1)
          .width('100%')
          .onChange((index: number) => {
            this.selectKind(index);
          })
      } else if (this.loading) {
        Column() {
          this.stateArea('', '', '', (): void => {})
        }
          .layoutWeight(1)
          .width('100%')
      } else if (this.error.length > 0) {
        Column() {
          this.stateArea('发现页没有打开', this.error, '重试', (): void => {
            this.init();
          })
        }
          .layoutWeight(1)
          .width('100%')
      } else {
        Column() {
          this.stateArea('这个书源还没有可展示的分类', '', '', (): void => {})
        }
          .layoutWeight(1)
          .width('100%')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
  }
}

// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------

function previewGridDataSource(): ListDataSource {
  const ds: ListDataSource = new ListDataSource([]);
  const titles: string[] = ['诡秘之主', '修真四万年', '临渊行', '大奉打更人', '夜色暗涌时', '星域四万年'];
  const rows: SearchBook[] = [];
  for (let i: number = 0; i < titles.length; i++) {
    const b: SearchBook = new SearchBook();
    b.name = titles[i];
    b.author = '佚名';
    b.bookUrl = 'https://preview.example.com/book/' + i.toString();
    rows.push(b);
  }
  ds.reset(rows as Object[]);
  return ds;
}

@Preview({ title: '发现源二级页·书籍网格', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct ExploreSourcePageGridPreview {
  build() {
    Column() {
      ExploreBookGrid({
        dataSource: previewGridDataSource(),
        onOpenBook: (book: SearchBook): void => {
          Logger.info('preview open: ' + book.name);
        }
      })
    }
    .width('100%')
    .height('100%')
    .padding(HosSpacing.md)
    .backgroundColor(HosColors.background)
  }
}
