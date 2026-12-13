/**
 * 全局搜索页（ROUTE_SEARCH 宿主）—— 规格 v2 §2.5「全局搜索三域合并页」（issue #183）。
 *
 * 上游没有对应物：上游的搜索分散在
 *   - ui/book/search/SearchActivity.kt（发现域：书源网络搜书）
 *   - ui/main/bookshelf/BookshelfViewModel.kt:1422 matchesSearchKey（书架域：本地过滤）
 *   - 订阅域无搜索（上游 RssArticlesViewModel.searchKey 是源内刷新参数，不是跨源检索）
 * 本页是鸿蒙侧的信息架构合并（规格 v2 冻结口径，用户拍板 2026-12-12）：
 *   ① 书籍域：本地书库精确优先（BookshelfQuery.matchesSearchKey 五字段，零网络）；
 *   ② 发现域：BookSearchRouteScreen 原样嵌入（BookSearchModel 链零改动），
 *      默认不挂载 = 不自动发网络请求，由「在发现源中搜索」按钮显式触发；
 *   ③ 订阅域：RssArticleDao 本地标题/内容检索（数据面零改动，C 类登记：
 *      docs/known-deviations.md「订阅域搜索为鸿蒙独有」）。
 *
 * 顶行三件一行：返回（左）+ 搜索框（中）+ 搜索类型下拉（右）（2026-12-13 布局指令）；
 * 提交时按当前域触发，域间跳转用「继续在本域搜索」按钮
 * （发现域由 epoch 重挂载驱动自动搜，见 SearchChildHost 注释）。
 * 宿主两种形态：① 书架/发现/订阅三页签 bindContentCover 全屏浮层（ModalTransition.DEFAULT
 * 自下而上转场，见各宿主屏 searchCoverContent）；② 深层流 ROUTE_SEARCH 路由保留（书籍详情
 * 带词搜索、阅读记录按名找书回退——上游 MainRouteSearch 语义）。
 * 搜索历史：复用 ui/book/search/SearchHistoryStore（RDB search_keywords，本地持久化、
 * 单条可删）——不另起 PersistentStorage 第二份历史（替换即删除，#183 规格 §2.5 发现域行）。
 *
 * 结果跳转（dispatch 面只增不减）：
 *   - 本地书短按 = 进阅读器（openShelfBook 同款分派，MainShell.ets:227 的视图侧复刻）；
 *     长按 = 书籍详情（ROUTE_BOOK_INFO）。
 *   - 发现域结果 onOpenBook → ROUTE_BOOK_INFO（SearchRouteScreen 时代该回调未接线，
 *     点结果无动作；本页补上，属只增不改）。
 *   - 订阅文章点击 → ROUTE_WEB_VIEW（url=link；正文渲染仍在订阅页栈内，搜索结果暂走网页）。
 */

import { Book } from '../../../data/entities/Book';
import { SearchKeyword } from '../../../data/entities/SearchKeyword';
import { RssArticle } from '../../../data/entities/RssArticle';
import { RssSource } from '../../../data/entities/RssSource';
import { AppModule } from '../../../di/AppModule';
import { BookshelfQuery } from '../../../data/repository/BookshelfQuery';
import { RssModule } from '../../rss/RssModule';
import { BookType } from '../../../constant/BookType';
import { MainNavigator } from '../MainNavigator';
import {
  BookInfoParam, BookSourceManageParam, ROUTE_BOOK_INFO, ROUTE_BOOK_SOURCE_MANAGE,
  ROUTE_WEB_VIEW, WebViewParam
} from '../MainNavKey';
import { HosColors, HosType, HosSpacing, HosSizes, HosRadius } from '../../theme/HosTokens';
import { ShellFeedback } from '../../shell/ShellFeedback';
import { Logger } from '../../../utils/AppLog';
import { SearchHistoryStore } from '../../book/search/SearchHistoryStore';
import { BookSearchRouteScreen } from '../../book/search/BookSearchRouteScreen';
import { ReadTheme } from '../../../common/Constants';
import { HosIcon } from '../../common/theme/icons/HosIcon';
import { AppIcons } from '../../common/theme/icons/AppIcons';

/** 三域序号（纯前端分区，路由不变；顶行下拉与入口默认聚焦域共用，export 供浮层宿主取值） */
export const DOMAIN_BOOKS: number = 0;
export const DOMAIN_DISCOVER: number = 1;
export const DOMAIN_RSS: number = 2;

/** 本地命中排序档位：书名全等 > 书名前缀 > 其余（任务口径「精确优先」；上游无此排序） */
function localRank(book: Book, key: string): number {
  const name: string = book.name.toLowerCase();
  if (name === key) {
    return 2;
  }
  if (name.indexOf(key) === 0) {
    return 1;
  }
  return 0;
}

/** 订阅域命中行（RssArticle 直传会带 RuleData 可变面，快照成纯展示行） */
class RssHitRow {
  origin: string = '';
  originName: string = '';
  title: string = '';
  link: string = '';
  type: number = 0;

  static of(article: RssArticle, originName: string): RssHitRow {
    const row: RssHitRow = new RssHitRow();
    row.origin = article.origin;
    row.originName = originName;
    row.title = article.title;
    row.link = article.link;
    row.type = article.type;
    return row;
  }
}

@Component
export struct GlobalSearchScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  /** 进入时带的关键字（上游 MainRouteSearch(key)；来自阅读记录/详情的「搜索书名」） */
  initialKeyword: string = '';
  /** 进入时带的范围串（上游 MainRouteSearch(scopeRaw)；带范围 = 明确要搜源，直接挂发现域） */
  initialScopeRaw: string = '';
  /** 进入时默认聚焦域（三页签入口各带本页域；顶行下拉可切，三分区逻辑不动） */
  initialDomain: number = DOMAIN_BOOKS;
  /** 宿主契约（SearchRouteScreen 同名透传）：回退由 MainNavGraph 决定 */
  onBack: () => void = () => {};
  /** 加书架成功：宿主负责提示 + 刷新书架 + 回退（MainNavGraph onBookAdded 原行为） */
  onBookAdded: (bookName: string) => void = () => {};
  /** 当前域（顶部三段切换） */
  @State domain: number = DOMAIN_BOOKS;
  /** 顶部 Search 框的即时值 */
  @State query: string = '';
  /** 已提交的关键字（三域共用；空 = 未提交） */
  @State committed: string = '';
  /** 搜索历史（SearchHistoryStore 快照） */
  @State history: SearchKeyword[] = [];
  /** 书籍域：本地书库快照 + 命中 */
  @State allBooks: Book[] = [];
  @State bookHits: Book[] = [];
  @State bookLoadError: string = '';
  /** 发现域：子页是否已挂载（挂载 = 已显式触发，允许发网络） */
  @State discoverMounted: boolean = false;
  /** 发现域子页出生时携带的关键字（换值 → 重挂载自动搜） */
  @State discoverKey: string = '';
  /** 发现域子页出生时携带的范围串（仅入口带范围时非空；页内按钮触发恒为空 = 全源） */
  @State discoverScope: string = '';
  /** 订阅域：结果与状态 */
  @State rssHits: RssHitRow[] = [];
  @State rssScanned: number = 0;
  @State rssSearching: boolean = false;
  @State rssDone: boolean = false;

  /** 历史仓储：复用搜书链的 SearchHistoryStore（RDB 持久化；仓储不可用退内存态） */
  private historyStore: SearchHistoryStore = GlobalSearchScreen.createHistoryStore();

  private static createHistoryStore(): SearchHistoryStore {
    try {
      return new SearchHistoryStore(AppModule.searchRepository);
    } catch (err) {
      Logger.warn('GlobalSearch 历史仓储不可用，退内存态：' + String(err));
      return new SearchHistoryStore(null);
    }
  }

  /** 顶行类型下拉选项（三分区序号 = 下标，Select.selected 直接用 domain） */
  private domainOptions: SelectOption[] = [
    { value: '书籍' },
    { value: '发现' },
    { value: '订阅' }
  ];

  aboutToAppear(): void {
    // 入口默认聚焦域（顶行下拉初始选中项；带 scopeRaw 的入口随后挂发现域覆盖此值）
    this.domain = this.initialDomain;
    this.loadBooks();
    this.refreshHistory();
    // 入口带词：书籍域先本地搜（精确优先口径）；带范围串 = 明确搜源，直接挂发现域
    if (this.initialKeyword.trim().length > 0) {
      this.query = this.initialKeyword;
      if (this.initialScopeRaw.trim().length > 0) {
        this.mountDiscover(this.initialKeyword, this.initialScopeRaw);
      } else {
        this.commitShared();
      }
    }
  }

  /** 本地书库快照（AppModule.books.getAll；失败给错误行不摆假数据） */
  private async loadBooks(): Promise<void> {
    try {
      this.allBooks = await AppModule.books.getAll();
      this.bookLoadError = '';
    } catch (err) {
      const message: string = (err as Error).message;
      Logger.error('GlobalSearch loadBooks failed: ' + message);
      this.bookLoadError = message;
    }
  }

  private async refreshHistory(): Promise<void> {
    try {
      this.history = await this.historyStore.all();
    } catch (err) {
      Logger.warn('GlobalSearch history load failed: ' + String(err));
    }
  }

  /** 顶部 Search 提交：按当前域触发（订阅/书籍本地即时；发现域挂子页） */
  private commitShared(): void {
    const key: string = this.query.trim();
    this.committed = key;
    if (key.length === 0) {
      this.bookHits = [];
      this.rssHits = [];
      this.rssDone = false;
      this.refreshHistory();
      return;
    }
    this.historyStore.save(key).then((items: SearchKeyword[]) => {
      this.history = items;
    }).catch((err: Error) => {
      Logger.warn('GlobalSearch history save failed: ' + err.message);
    });
    if (this.domain === DOMAIN_BOOKS) {
      this.searchLocal();
    } else if (this.domain === DOMAIN_RSS) {
      this.searchRss();
    } else {
      this.mountDiscover(key, '');
    }
  }

  /** 「继续在发现域搜索」入口：挂载/重挂载发现域子页并带词自动搜 */
  private mountDiscover(key: string, scopeRaw: string): void {
    this.domain = DOMAIN_DISCOVER;
    this.discoverMounted = true;
    this.discoverKey = key;
    this.discoverScope = scopeRaw;
  }

  /** 书籍域检索：BookshelfQuery 五字段（本地零网络；任务口径精确优先排序） */
  private searchLocal(): void {
    const key: string = this.committed.trim().toLowerCase();
    if (key.length === 0) {
      this.bookHits = [];
      return;
    }
    const hits: Book[] = [];
    for (const book of this.allBooks) {
      if (BookshelfQuery.matchesSearchKey(book.name, book.author, book.originName,
        book.kind, book.customTag, key)) {
        hits.push(book);
      }
    }
    hits.sort((a: Book, b: Book): number => {
      return localRank(b, key) - localRank(a, key);
    });
    this.bookHits = hits;
  }

  /** 订阅域检索：RssArticleDao 本地标题/内容（跨源；零网络，C 类登记见文件头） */
  private async searchRss(): Promise<void> {
    const key: string = this.committed.trim().toLowerCase();
    if (key.length === 0 || this.rssSearching) {
      return;
    }
    this.rssSearching = true;
    this.rssDone = false;
    this.rssHits = [];
    try {
      const sources: RssSource[] = await RssModule.sources.flowAll();
      const nameOf: Map<string, string> = new Map<string, string>();
      for (const src of sources) {
        nameOf.set(src.sourceUrl, src.sourceName);
      }
      const hits: RssHitRow[] = [];
      let scanned: number = 0;
      for (const src of sources) {
        // sort=''：与文章页「源直进」同一查询口径（flowByOriginSort）
        const articles: RssArticle[] = await RssModule.articles.flowByOriginSort(src.sourceUrl, '');
        scanned = scanned + articles.length;
        for (const article of articles) {
          const title: string = article.title.toLowerCase();
          const content: string = ((article.content === null ? '' : article.content) + ' '
            + (article.description === null ? '' : article.description)).toLowerCase();
          if (title.indexOf(key) >= 0 || content.indexOf(key) >= 0) {
            hits.push(RssHitRow.of(article, nameOf.get(src.sourceUrl) === undefined ? src.sourceUrl : (nameOf.get(src.sourceUrl) as string)));
          }
        }
      }
      this.rssHits = hits;
      this.rssScanned = scanned;
      this.rssDone = true;
    } catch (err) {
      const message: string = (err as Error).message;
      Logger.error('GlobalSearch rss search failed: ' + message);
      ShellFeedback.show(this.getUIContext(), '订阅检索失败：' + message);
      this.rssDone = true;
    } finally {
      this.rssSearching = false;
    }
  }

  /** 历史词回填：等同提交一次 */
  private useHistory(word: string): void {
    this.query = word;
    this.commitShared();
  }

  private async deleteHistory(item: SearchKeyword): Promise<void> {
    try {
      this.history = await this.historyStore.remove(item);
    } catch (err) {
      Logger.warn('GlobalSearch history remove failed: ' + String(err));
    }
  }

  /** 本地书短按 → 阅读器（MainShell.openShelfBook 的同款分派；MainShell 本车道禁碰） */
  private openLocalBook(book: Book): void {
    const bookType: number = book.type;
    if ((bookType & BookType.video) !== 0) {
      MainNavigator.navigateToRoute('read/video', GlobalSearchScreen.videoParam(book));
      return;
    }
    if ((bookType & BookType.image) !== 0 && (bookType & BookType.local) === 0) {
      MainNavigator.navigateToRoute('read/manga', GlobalSearchScreen.mangaParam(book));
      return;
    }
    if ((bookType & BookType.audio) !== 0) {
      MainNavigator.navigateToRoute('audio/play', GlobalSearchScreen.audioParam(book));
      return;
    }
    MainNavigator.navigateToRoute('read/book', GlobalSearchScreen.readParam(book));
  }

  private static readParam(book: Book): Object {
    return GlobalSearchScreen.paramWithUrl('ReadBookParam', book.bookUrl);
  }

  /** 统一的参数兜底（read/manga/audio/video 四类 Param 都是 { bookUrl } 单字段面） */
  private static paramWithUrl(kind: string, bookUrl: string): Object {
    const param: Map<string, string> = new Map<string, string>();
    param.set('kind', kind);
    param.set('bookUrl', bookUrl);
    return param as Object;
  }

  private static videoParam(book: Book): Object {
    return GlobalSearchScreen.paramWithUrl('VideoPlayerParam', book.bookUrl);
  }

  private static mangaParam(book: Book): Object {
    return GlobalSearchScreen.paramWithUrl('MangaReaderParam', book.bookUrl);
  }

  private static audioParam(book: Book): Object {
    return GlobalSearchScreen.paramWithUrl('AudioPlayParam', book.bookUrl);
  }

  /** 本地书长按 / 发现域结果 → 书籍详情（参数面与 MainNavGraph.openBookInfo 同） */
  private openBookInfo(book: Book): void {
    const param: BookInfoParam = new BookInfoParam();
    param.name = book.name;
    param.author = book.author;
    param.bookUrl = book.bookUrl;
    param.origin = book.origin;
    param.coverPath = book.coverUrl === null ? '' : book.coverUrl;
    MainNavigator.navigateToRoute(ROUTE_BOOK_INFO, param);
  }

  /** 发现域结果 → 书籍详情（SearchRouteScreen 时代未接线的回调，本页补上） */
  private openDiscoverBook(name: string, author: string, bookUrl: string, origin: string,
    coverUrl: string): void {
    const param: BookInfoParam = new BookInfoParam();
    param.name = name;
    param.author = author;
    param.bookUrl = bookUrl;
    param.origin = origin;
    param.coverPath = coverUrl;
    MainNavigator.navigateToRoute(ROUTE_BOOK_INFO, param);
  }

  private openSourceManage(): void {
    const param: BookSourceManageParam = new BookSourceManageParam();
    MainNavigator.navigateToRoute(ROUTE_BOOK_SOURCE_MANAGE, param);
  }

  /** 订阅文章 → 网页打开（正文阅读仍在订阅页栈；搜索结果面用 WebView，PORTING 登记） */
  private openRssHit(row: RssHitRow): void {
    const param: WebViewParam = new WebViewParam();
    param.url = row.link;
    param.from = row.title;
    MainNavigator.navigateToRoute(ROUTE_WEB_VIEW, param);
  }

  /** 发现域加书架成功：宿主回调（toast + 刷新书架 + 回退）+ 本页书籍域重载 */
  private handleBookAdded(bookName: string): void {
    this.onBookAdded(bookName);
    this.loadBooks();
  }

  private textColor(): ResourceColor {
    return HosColors.textPrimary;
  }

  private subColor(): ResourceColor {
    return HosColors.textSecondary;
  }

  /** 历史区：三域共用（发现域子页有自己的历史区，此条只在书籍/订阅域显示） */
  @Builder
  historyBar() {
    if (this.history.length > 0) {
      Column() {
        Text('搜索历史')
          .fontSize(HosType.caption)
          .fontColor(this.subColor())
          .width('100%')
          .padding({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.xs })
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.history, (item: SearchKeyword) => {
            Row() {
              Text(item.word)
                .fontSize(HosType.body3)
                .fontColor(this.textColor())
                .maxLines(1)
                .onClick(() => {
                  this.useHistory(item.word);
                })
              Text('×')
                .fontSize(HosType.body3)
                .fontColor(this.subColor())
                .margin({ left: HosSpacing.xs })
                .onClick(() => {
                  this.deleteHistory(item);
                })
            }
            .padding({ left: HosSpacing.sm, right: HosSpacing.sm, top: HosSpacing.xs, bottom: HosSpacing.xs })
            .margin({ left: HosSpacing.xs, right: HosSpacing.xs, top: HosSpacing.xs })
            .borderRadius(HosRadius.lg)
            .backgroundColor(HosColors.componentNormal)
          }, (item: SearchKeyword) => 'h_' + item.word + '_' + item.lastUseTime.toString())
        }
        .width('100%')
        .padding({ left: HosSpacing.sm, right: HosSpacing.sm })
      }
      .width('100%')
    }
  }

  /** 书籍域结果行（短按进阅读器，长按进详情） */
  @Builder
  bookRow(book: Book) {
    Row() {
      Column() {
        Text(book.name)
          .fontSize(HosType.body1)
          .fontColor(this.textColor())
          .maxLines(1)
        Text(book.author + (book.originName.length > 0 ? ' · ' + book.originName : ''))
          .fontSize(HosType.caption)
          .fontColor(this.subColor())
          .margin({ top: HosSpacing.xs })
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text('详情')
        .fontSize(HosType.caption)
        .fontColor(HosColors.activated)
    }
    .width('100%')
    .padding(HosSpacing.md)
    .borderRadius(HosRadius.lg)
    .backgroundColor(HosColors.componentNormal)
    .margin({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.xs })
    .onClick(() => {
      this.openLocalBook(book);
    })
    .gesture(LongPressGesture().onAction(() => {
      this.openBookInfo(book);
    }))
  }

  @Builder
  booksPane() {
    if (this.bookLoadError.length > 0) {
      Text('书架读不出来：' + this.bookLoadError)
        .fontSize(HosType.body3)
        .fontColor(HosColors.warning)
        .width('100%')
        .padding(HosSpacing.xl)
    } else if (this.committed.length === 0) {
      Text('输入关键字搜索本地书架（零网络，即时出结果）')
        .fontSize(HosType.body3)
        .fontColor(this.subColor())
        .width('100%')
        .padding(HosSpacing.xl)
    } else if (this.bookHits.length === 0) {
      Column() {
        Text('书架没有匹配「' + this.committed + '」的书籍')
          .fontSize(HosType.body2)
          .fontColor(this.subColor())
        Button('在发现源中搜索「' + this.committed + '」')
          .fontSize(HosType.body3)
          .constraintSize({ minHeight: HosSizes.smallButton })
          .margin({ top: HosSpacing.md })
          .backgroundColor(HosColors.emphasize)
          .fontColor(HosColors.onEmphasize)
          .onClick(() => {
            this.mountDiscover(this.committed, '');
          })
      }
      .width('100%')
      .padding(HosSpacing.xl)
      .alignItems(HorizontalAlign.Start)
    } else {
      Text('本地命中 ' + this.bookHits.length.toString() + ' / ' + this.allBooks.length.toString() + ' 本 · 短按阅读，长按详情')
        .fontSize(HosType.caption)
        .fontColor(this.subColor())
        .width('100%')
        .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.xs })
      List() {
        ForEach(this.bookHits, (book: Book) => {
          ListItem() {
            this.bookRow(book)
          }
        }, (book: Book) => 'b_' + book.bookUrl)
        ListItem() {
          Column().height(HosSizes.pageContentBottom / 2)
        }
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
    }
  }

  /** 发现域：默认不挂载（零网络）；「在发现源中搜索」显式触发后嵌入 BookSearchRouteScreen */
  @Builder
  discoverPane() {
    if (!this.discoverMounted) {
      Column() {
        Text('搜索书源需要联网')
          .fontSize(HosType.body2)
          .fontColor(this.textColor())
        Text('默认不自动发网络请求；点击下面的按钮才开始（复用搜书链路，多源并发）')
          .fontSize(HosType.body3)
          .fontColor(this.subColor())
          .margin({ top: HosSpacing.sm })
        Button(this.committed.length > 0
          ? '在发现源中搜索「' + this.committed + '」'
          : '输入关键字后在发现源中搜索')
          .fontSize(HosType.body3)
          .constraintSize({ minHeight: HosSizes.smallButton })
          .margin({ top: HosSpacing.lg })
          .backgroundColor(HosColors.emphasize)
          .fontColor(HosColors.onEmphasize)
          .enabled(this.committed.length > 0)
          .onClick(() => {
            this.mountDiscover(this.committed, '');
          })
      }
      .width('100%')
      .padding(HosSpacing.xl)
      .alignItems(HorizontalAlign.Start)
    } else {
      // 挂载后保持存活：visibility(None) 隐藏不卸载，切域往返不重搜（SearchChildHost 语义）
      Column() {
        BookSearchRouteScreen({
          initialKeyword: this.discoverKey,
          initialScopeRaw: this.discoverScope,
          onBack: () => {
            this.onBack();
          },
          onBookAdded: (bookName: string) => {
            this.handleBookAdded(bookName);
          },
          onOpenBook: (name: string, author: string, bookUrl: string, origin: string,
            coverUrl: string) => {
            this.openDiscoverBook(name, author, bookUrl, origin, coverUrl);
          },
          onOpenSourceManage: () => {
            this.openSourceManage();
          }
        })
      }
      .width('100%')
      .layoutWeight(1)
      .visibility(this.domain === DOMAIN_DISCOVER ? Visibility.Visible : Visibility.None)
    }
  }

  /** 订阅域结果行 */
  @Builder
  rssRow(row: RssHitRow) {
    Row() {
      Column() {
        Text(row.title)
          .fontSize(HosType.body1)
          .fontColor(this.textColor())
          .maxLines(2)
        Text(row.originName + (row.type === 1 ? ' · 图片' : (row.type === 2 ? ' · 视频' : '')))
          .fontSize(HosType.caption)
          .fontColor(this.subColor())
          .margin({ top: HosSpacing.xs })
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding(HosSpacing.md)
    .borderRadius(HosRadius.lg)
    .backgroundColor(HosColors.componentNormal)
    .margin({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.xs })
    .onClick(() => {
      this.openRssHit(row);
    })
  }

  @Builder
  rssPane() {
    if (this.committed.length === 0) {
      Text('在已订阅文章的标题与内容里查找（本地检索，零网络）')
        .fontSize(HosType.body3)
        .fontColor(this.subColor())
        .width('100%')
        .padding(HosSpacing.xl)
    } else if (this.rssSearching) {
      Column() {
        LoadingProgress()
          .width(HosSizes.icon + HosSpacing.lg)
          .height(HosSizes.icon + HosSpacing.lg)
        Text('正在检索订阅文章…')
          .fontSize(HosType.body3)
          .fontColor(this.subColor())
          .margin({ top: HosSpacing.sm })
      }
      .width('100%')
      .padding(HosSpacing.xl)
    } else if (!this.rssDone) {
      Column() {
        Text('在订阅文章中查找「' + this.committed + '」')
          .fontSize(HosType.body2)
          .fontColor(this.textColor())
        Button('在订阅文章中搜索「' + this.committed + '」')
          .fontSize(HosType.body3)
          .constraintSize({ minHeight: HosSizes.smallButton })
          .margin({ top: HosSpacing.md })
          .backgroundColor(HosColors.emphasize)
          .fontColor(HosColors.onEmphasize)
          .onClick(() => {
            this.searchRss();
          })
      }
      .width('100%')
      .padding(HosSpacing.xl)
      .alignItems(HorizontalAlign.Start)
    } else if (this.rssHits.length === 0) {
      Text('订阅文章（' + this.rssScanned.toString() + ' 篇）里没有匹配「' + this.committed + '」的内容')
        .fontSize(HosType.body3)
        .fontColor(this.subColor())
        .width('100%')
        .padding(HosSpacing.xl)
    } else {
      Text('命中 ' + this.rssHits.length.toString() + ' / ' + this.rssScanned.toString() + ' 篇 · 点击网页打开')
        .fontSize(HosType.caption)
        .fontColor(this.subColor())
        .width('100%')
        .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.xs })
      List() {
        ForEach(this.rssHits, (row: RssHitRow) => {
          ListItem() {
            this.rssRow(row)
          }
        }, (row: RssHitRow) => 'r_' + row.origin + '_' + row.link)
        ListItem() {
          Column().height(HosSizes.pageContentBottom / 2)
        }
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
    }
  }

  /** 顶行类型下拉的显示文案（域序号 → 名称） */
  private domainLabel(): string {
    if (this.domain === DOMAIN_DISCOVER) {
      return '发现';
    }
    if (this.domain === DOMAIN_RSS) {
      return '订阅';
    }
    return '书籍';
  }

  build() {
    Column() {
      // 顶行三件一行：返回（左）+ 搜索框（中）+ 搜索类型下拉（右）（2026-12-13 布局指令）。
      // $$this.query 只在本组件 build() 作用域内成立（CastCapsuleStyleScreen 教训），顶行不抽 @Builder。
      // 三域分区逻辑不动：下拉只切 this.domain，三分区 pane 与提交分派照旧。
      Row() {
        Row() {
          HosIcon({ name: AppIcons.BACK, label: '返回' })
        }
        .justifyContent(FlexAlign.Center)
        .constraintSize({ minHeight: HosSizes.mediumButton })
        .padding({ left: HosSpacing.sm, right: HosSpacing.sm })
        .onClick(() => {
          this.onBack();
        })

        Search({ value: $$this.query, placeholder: '搜索书籍 / 源内容 / 订阅文章' })
          .layoutWeight(1)
          .height(HosSizes.mediumButton)
          .onSubmit(() => {
            this.commitShared();
          })
          .onChange((value: string) => {
            this.query = value;
          })

        Select(this.domainOptions)
          .selected(this.domain)
          .value(this.domainLabel())
          .onSelect((index: number) => {
            this.domain = index;
            if (index === DOMAIN_BOOKS || index === DOMAIN_RSS) {
              this.refreshHistory();
            }
          })
      }
      .width('100%')
      .padding({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.xs })
      if (this.domain !== DOMAIN_DISCOVER) {
        this.historyBar()
      }
      if (this.domain === DOMAIN_BOOKS) {
        Column() {
          this.booksPane()
        }
        .width('100%')
        .layoutWeight(1)
      } else if (this.domain === DOMAIN_RSS) {
        Column() {
          this.rssPane()
        }
        .width('100%')
        .layoutWeight(1)
      } else {
        Column() {
          this.discoverPane()
        }
        .width('100%')
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.background)
  }
}

/**
 * ===== 预览段（#183 用户令：每个新组件附 @Preview 静态预览入口）=====
 * 产品代码分节线：以下预览不依赖 AppModule 运行时（AppModule 取不到时页面自带降级态，
 * 预览器恰好展示「书架读不出来/空态」分支，不崩不假绿）。
 * 预览含顶行三件一行（返回 + 搜索框 + 类型下拉）。
 */
@Preview({ title: 'GlobalSearchScreen', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct PreviewGlobalSearchScreen {
  build() {
    GlobalSearchScreen()
  }
}
