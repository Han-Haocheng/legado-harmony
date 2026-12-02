/**
 * 发现书单（上游 feature/explore/ExploreShowScreen.kt + ExploreShowViewModel.kt 的鸿蒙首版）。
 *
 * 数据链路（全是既有真实实现，页面不摆假数据）：
 *   ExploreBooksUseCase(gateway = ExploreRepositoryImpl)
 *     -> ExploreRepositoryImpl.exploreBooks -> WebBook.exploreBookSuspend
 *     -> AnalyzeUrl.getStrResponseAwait（help/http 真请求，{{page}}/{{key}}/{{baseUrl}} 由 AnalyzeUrl.create 渲染）
 *     -> BookList.analyzeBookList（AnalyzeRule 解析书源 ruleExplore）
 *     -> searchBookDao.insert（命中落 searchBooks 缓存，这是本页唯一写库动作）
 *   分类：BookSource.exploreKinds()（本地解析 exploreUrl，不发请求）。
 *
 * 能力边界（如实呈现，不摆假按钮）：
 *  - 只支持 type = url 的分类：text / button / toggle / select 四类上游要 ExploreKindUiUseCase
 *    执行 JS 动作（ExploreJsPort + ExploreInfoMapPort），端上这两个端口没有实现，
 *    所以这些分类不渲染成按钮；整源只有交互分类时给空态说明，不假装能点。
 *  - loginCheckJs 与规则里的 @js: / <js> / @webjs: / @XPath: 由 WebBook / AnalyzeUrl 显式抛错，
 *    本页把错误原文显示在错误条里，不吞、不改成空列表。
 *  - 分页：上游按 {{page}} 模板取页；本页「加载更多」用 page + 1 再取一页，取到空页即视为到底。
 *
 * 组件：顶栏 Row、分类横向 Scroll、List + ListItem + LazyForEach、Refresh（下拉重取第 1 页）。
 */
import { ReadTheme } from '../../../common/Constants';
import { AppModule } from '../../../di/AppModule';
import { BookSource } from '../../../data/entities/BookSource';
import { SearchBook } from '../../../data/entities/SearchBook';
import { ExploreKind, ExploreKindType } from '../../../data/entities/rule/ExploreKind';
import { ExploreRepositoryImpl } from '../../../data/repository/ExploreRepository';
import { ExploreBooksUseCase, ExploreResult } from '../../../domain/usecase/ExploreBooksUseCase';
import { Logger } from '../../../utils/AppLog';
import { ListDataSource } from '../routes/ListDataSource';
import { HosColors, HosFontPx, HosRadius, HosSpacing, HosType } from '../../theme/HosTokens';
import { WidgetColors } from '../../widget/WidgetTheme';

/** 无封面时的色块候选（与书架 / 搜书页同一套取色习惯） */
const COVER_COLORS: string[] = ['#C0633F', '#4A7C8C', '#7A6BAE', '#5C8C5C', '#B2833F', '#A3556E'];

@Component
export struct ExploreShowScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  /** 要展开的书源主键（上游 MainRouteExploreShow.bookSourceUrl） */
  @Prop bookSourceUrl: string = '';
  onBack: () => void = () => {};
  /** 点一本书：宿主负责跳详情页（本组件不碰导航） */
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
      const all: ExploreKind[] = await repo.getSourceExploreKinds(this.bookSourceUrl);
      const usable: ExploreKind[] = [];
      for (const kind of all) {
        if (kind.type === ExploreKindType.url) {
          usable.push(kind);
        }
      }
      this.kinds = usable;
      if (usable.length === 0) {
        this.error = all.length === 0
          ? '这个书源没有配置发现规则（exploreUrl 为空）'
          : '这个书源的发现分类是 JS 交互控件（text / button / toggle / select），端上没有 JS 绑定，暂时点不了';
        return;
      }
      this.kindIndex = 0;
      await this.loadPage(1, true);
    } catch (err) {
      this.error = '打开发现页失败：' + this.messageOf(err);
      Logger.error('ExploreShowScreen.init failed: ' + this.messageOf(err));
    } finally {
      this.loading = false;
    }
  }

  /**
   * 取一页。moduleUrl 为 null 时由 ExploreBooksUseCase 回落到书源 exploreUrl（与上游 resolveRequest 同序）。
   * 命中会经 gateway.saveSearchBooks 落库，因此每次成功取页都是一次真实的库写入。
   */
  private async loadPage(nextPage: number, replace: boolean): Promise<void> {
    const uc: ExploreBooksUseCase | null = this.explorer;
    if (uc === null) {
      return;
    }
    const kind: ExploreKind | null = this.currentKind();
    const moduleUrl: string | null = kind === null ? null : kind.url;
    try {
      const result: ExploreResult = await uc.execute(this.bookSourceUrl, moduleUrl, null, nextPage, null);
      const merged: SearchBook[] = replace ? result.books : this.books.concat(result.books);
      this.books = merged;
      this.dataSource.reset(merged as Object[]);
      this.page = nextPage;
      this.hasMore = result.books.length > 0;
      this.error = '';
    } catch (err) {
      this.error = '取书单失败：' + this.messageOf(err);
      Logger.error('ExploreShowScreen.load failed: ' + this.messageOf(err));
    }
  }

  private async refreshList(): Promise<void> {
    this.refreshing = true;
    await this.loadPage(1, true);
    this.refreshing = false;
  }

  private async loadMore(): Promise<void> {
    if (this.loadingMore || !this.hasMore) {
      return;
    }
    this.loadingMore = true;
    await this.loadPage(this.page + 1, false);
    this.loadingMore = false;
  }

  private async selectKind(index: number): Promise<void> {
    if (index === this.kindIndex) {
      return;
    }
    this.kindIndex = index;
    this.books = [];
    this.dataSource.reset([] as Object[]);
    this.hasMore = true;
    this.loading = true;
    await this.loadPage(1, true);
    this.loading = false;
  }

  private coverColor(name: string): string {
    let hash: number = 0;
    for (let i: number = 0; i < name.length; i++) {
      hash = (hash * 31 + name.charCodeAt(i)) % 9973;
    }
    return COVER_COLORS[hash % COVER_COLORS.length];
  }

  private initialOf(name: string): string {
    return name.length > 0 ? name.substring(0, 1) : '书';
  }

  @Builder
  kindChip(index: number, kind: ExploreKind) {
    Text(kind.title.length > 0 ? kind.title : ('分类 ' + (index + 1).toString()))
      .fontSize(HosType.caption)
      .fontColor(index === this.kindIndex ? HosColors.onEmphasize : this.colors().text)
      .backgroundColor(index === this.kindIndex ? HosColors.emphasize : this.colors().surface)
      .borderRadius(HosRadius.button)
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .margin({ right: HosSpacing.sm })
      .accessibilityText('发现分类：' + kind.title)
      .onClick(() => {
        this.selectKind(index);
      })
  }

  @Builder
  bookRow(item: Object) {
    ListItem() {
      Row({ space: HosSpacing.md }) {
        Text(this.initialOf((item as SearchBook).name))
          .width(44)
          .height(60)
          .fontSize(HosType.subtitle1)
          .fontColor(HosColors.onEmphasize)
          .textAlign(TextAlign.Center)
          .backgroundColor(this.coverColor((item as SearchBook).name))
          .borderRadius(HosRadius.button)
        Column({ space: HosSpacing.xs }) {
          Text((item as SearchBook).name)
            .fontSize(HosType.body2)
            .fontColor(this.colors().text)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text(((item as SearchBook).author.length > 0 ? (item as SearchBook).author : '佚名')
            + (((item as SearchBook).kind !== null && ((item as SearchBook).kind as string).length > 0)
              ? (' · ' + ((item as SearchBook).kind as string)) : ''))
            .fontSize(HosType.caption)
            .fontColor(this.colors().subText)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text(((item as SearchBook).latestChapterTitle !== null
            && ((item as SearchBook).latestChapterTitle as string).length > 0)
            ? ('最新：' + ((item as SearchBook).latestChapterTitle as string))
            : (((item as SearchBook).intro !== null) ? ((item as SearchBook).intro as string) : ''))
            .fontSize(HosType.caption)
            .fontColor(this.colors().subText)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 10 })
      .alignItems(VerticalAlign.Center)
      .accessibilityText((item as SearchBook).name + ' ' + (item as SearchBook).author)
      .onClick(() => {
        this.onOpenBook(item as SearchBook);
      })
    }
  }

  @Builder
  stateRow(title: string, detail: string, actionText: string, action: () => void) {
    ListItem() {
      Column({ space: HosSpacing.sm }) {
        Text(title)
          .fontSize(HosType.subtitle1)
          .fontColor(this.colors().text)
          .textAlign(TextAlign.Center)
          .width('100%')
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
      .height(240)
      .justifyContent(FlexAlign.Center)
      .padding({ left: 24, right: 24 })
    }
  }

  build() {
    Column() {
      Row() {
        Text('‹')
          .fontSize(HosFontPx.title1)
          .fontColor(this.colors().text)
          .width(44)
          .height(44)
          .textAlign(TextAlign.Center)
          .accessibilityText('返回')
          .onClick(() => {
            this.onBack();
          })
        Text(this.sourceName.length > 0 ? this.sourceName : '发现')
          .fontSize(HosType.title2)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text('刷新')
          .fontSize(HosType.body2)
          .fontColor(this.colors().subText)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .accessibilityText('刷新书单')
          .onClick(() => {
            this.refreshList();
          })
      }
      .width('100%')
      .padding({ left: 4, right: 12, top: 8, bottom: 4 })
      .alignItems(VerticalAlign.Center)

      if (this.kinds.length > 0) {
        Scroll() {
          Row() {
            ForEach(this.kinds, (kind: ExploreKind, index: number) => {
              this.kindChip(index, kind)
            }, (kind: ExploreKind, index: number) => 'kind_' + index.toString() + '_' + kind.title)
          }
          .padding({ left: 12, right: 12, top: 4, bottom: 8 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
      }

      Refresh({ refreshing: $$this.refreshing }) {
        List() {
          if (this.loading) {
            ListItem() {
              Column({ space: HosSpacing.sm }) {
                LoadingProgress().width(36).height(36)
                Text('正在取书单…')
                  .fontSize(HosType.body2)
                  .fontColor(this.colors().subText)
              }
              .width('100%')
              .height(200)
              .justifyContent(FlexAlign.Center)
            }
          } else if (this.error.length > 0) {
            this.stateRow('书单没有取回来', this.error, '重试', () => {
              this.init();
            })
          } else if (this.books.length === 0) {
            this.stateRow('这个分类还没有书', '下拉可以重取；也可能是书源这一页确实为空', '', () => {
            })
          } else {
            if (this.books.length > 0) {
              ListItem() {
                Text('共 ' + this.books.length.toString() + ' 本 · 第 ' + this.page.toString() + ' 页')
                  .fontSize(HosType.caption)
                  .fontColor(this.colors().subText)
                  .width('100%')
                  .padding({ left: 16, right: 16, top: 6, bottom: 6 })
              }
            }
            LazyForEach(this.dataSource, (item: Object) => {
              this.bookRow(item)
            }, (item: Object) => 'b_' + (item as SearchBook).bookUrl)
            if (this.hasMore) {
              ListItem() {
                Column() {
                  Button(this.loadingMore ? '正在加载…' : '加载更多')
                    .fontSize(HosType.body2)
                    .constraintSize({ minHeight: 32 })
                    .backgroundColor(this.colors().surface)
                    .fontColor(this.colors().text)
                    .enabled(!this.loadingMore)
                    .accessibilityText('加载下一页')
                    .onClick(() => {
                      this.loadMore();
                    })
                }
                .width('100%')
                .padding({ top: 10, bottom: 16 })
                .justifyContent(FlexAlign.Center)
              }
            }
          }
        }
        .layoutWeight(1)
        .width('100%')
        .backgroundColor(this.colors().surface)
        .divider({ strokeWidth: 0.5, color: HosColors.separator })
        .scrollBar(BarState.Off)
      }
      .layoutWeight(1)
      .width('100%')
      .onRefreshing(() => {
        this.refreshList();
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
  }
}
