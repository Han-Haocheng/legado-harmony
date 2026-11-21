/**
 * RSS 订阅页宿主 —— 上游 ui/main/rss/RssScreen.kt 的入口层（源列表 → 分类 → 文章 → 阅读）。
 *
 * 本文件把 ui/rss/** 的五个页面串成一个可用的栈式导航，供 ui/main/rss/RssRouteScreen.ets（导航骨架）
 * 直接嵌入：
 *
 *   RssHomeView()
 *     ├─ RssSourceView     订阅源管理（新建/导入/编辑/删除/开关）
 *     ├─ RssSortView       分类（sortUrl 解析结果 + 搜索）
 *     ├─ RssArticlesView   文章列表（4 种布局 + 下拉刷新 + 触底加载）
 *     ├─ RssReadView       正文阅读（RichText 渲染）
 *     ├─ RssFavoritesView  收藏（分组/多选/批量删除）
 *     └─ RssSourceEditView 源编辑
 *
 * 上游这一个 Tab 里还有「订阅源列表 + 该源文章」同屏的形态；本端按页面栈拆分（ArkUI 没有 Compose
 * 嵌套 LazyColumn 的等价物，同屏双列表在小屏上不可用），分页层级与上游菜单入口一致。
 */
import { ReadTheme } from '../../common/Constants';
import { RssArticle } from '../../data/entities/RssArticle';
import { RssSource } from '../../data/entities/RssSource';
import { RssModule } from './RssModule';
import { RssArticlesView } from './article/RssArticlesView';
import { RssSortView } from './article/RssSortView';
import { RssFavoritesView } from './favorites/RssFavoritesView';
import { RssReadView } from './read/RssReadView';
import { RssSourceEditView } from './source/edit/RssSourceEditView';
import { RssSourceView } from './source/RssSourceView';

const PAGE_SOURCES: number = 0;
const PAGE_SORT: number = 1;
const PAGE_ARTICLES: number = 2;
const PAGE_READ: number = 3;
const PAGE_FAVORITES: number = 4;
const PAGE_EDIT: number = 5;

@Component
export struct RssHomeView {
  @Prop theme: number = ReadTheme.LIGHT;
  @StorageProp('readTheme') storageTheme: number = ReadTheme.LIGHT;

  @State page: number = PAGE_SOURCES;
  @State currentSource: RssSource = new RssSource();
  @State sortName: string = '';
  @State sortUrl: string = '';
  @State searchKey: string = '';
  @State articleStyle: number = 0;
  @State editUrl: string = '';
  @State readTitle: string = '';
  @State readOrigin: string = '';
  @State readLink: string = '';
  @State readOpenUrl: string = '';

  private themeValue(): number {
    return this.theme;
  }

  private async openSort(sourceUrl: string, sourceName: string): Promise<void> {
    try {
      const source: RssSource | null = await RssModule.sources.getByKey(sourceUrl);
      if (source !== null) {
        this.currentSource = source;
        this.articleStyle = source.articleStyle;
      }
    } catch (err) {
      // 源读不到也让分类页自己兜底（RssSortView.initDataSource 会造一个空源）
    }
    this.sortName = sourceName;
    this.page = PAGE_SORT;
  }

  private openArticles(sortName: string, sortUrl: string, searchKey: string): void {
    this.sortName = sortName;
    this.sortUrl = sortUrl;
    this.searchKey = searchKey;
    this.page = PAGE_ARTICLES;
  }

  private openRead(article: RssArticle): void {
    this.readTitle = article.title;
    this.readOrigin = article.origin;
    this.readLink = article.link;
    this.readOpenUrl = '';
    this.page = PAGE_READ;
  }

  private openFavoriteRead(title: string, origin: string, link: string): void {
    this.readTitle = title;
    this.readOrigin = origin;
    this.readLink = link;
    this.readOpenUrl = '';
    this.page = PAGE_READ;
  }

  private async refreshSource(): Promise<void> {
    try {
      const source: RssSource | null = await RssModule.sources.getByKey(this.currentSource.sourceUrl);
      if (source !== null) {
        this.currentSource = source;
        this.articleStyle = source.articleStyle;
      }
    } catch (err) {
      // 保持旧值
    }
  }

  build() {
    Stack() {
      if (this.page === PAGE_SOURCES) {
        RssSourceView({
          theme: this.themeValue(),
          onBack: () => {},
          onOpenSource: (sourceUrl: string, sourceName: string): void => {
            this.openSort(sourceUrl, sourceName);
          },
          onEditSource: (sourceUrl: string): void => {
            this.editUrl = sourceUrl;
            this.page = PAGE_EDIT;
          },
          onOpenFavorites: (): void => {
            this.page = PAGE_FAVORITES;
          }
        })
      } else if (this.page === PAGE_SORT) {
        RssSortView({
          theme: this.themeValue(),
          sourceUrl: this.currentSource.sourceUrl,
          onBack: (): void => {
            this.page = PAGE_SOURCES;
          },
          onOpenArticles: (sortName: string, sortUrl: string, searchKey: string): void => {
            this.openArticles(sortName, sortUrl, searchKey);
          }
        })
      } else if (this.page === PAGE_ARTICLES) {
        RssArticlesView({
          theme: this.themeValue(),
          source: this.currentSource,
          sortName: this.sortName,
          sortUrl: this.sortUrl,
          searchKey: this.searchKey,
          articleStyle: this.articleStyle,
          title: this.currentSource.sourceName,
          onBack: (): void => {
            this.refreshSource();
            this.page = PAGE_SORT;
          },
          onOpenRead: (article: RssArticle): void => {
            this.openRead(article);
          },
          onSwitchLayout: (): void => {
            this.refreshSource();
          }
        })
      } else if (this.page === PAGE_READ) {
        RssReadView({
          theme: this.themeValue(),
          title: this.readTitle,
          origin: this.readOrigin,
          link: this.readLink,
          openUrl: this.readOpenUrl,
          onBack: (): void => {
            this.page = PAGE_ARTICLES;
          }
        })
      } else if (this.page === PAGE_FAVORITES) {
        RssFavoritesView({
          theme: this.themeValue(),
          onBack: (): void => {
            this.page = PAGE_SOURCES;
          },
          onOpenRead: (title: string, origin: string, link: string): void => {
            this.openFavoriteRead(title, origin, link);
          }
        })
      } else {
        RssSourceEditView({
          theme: this.themeValue(),
          sourceUrl: this.editUrl,
          onBack: (): void => {
            this.page = PAGE_SOURCES;
          },
          onSaved: (sourceUrl: string): void => {
            this.page = PAGE_SOURCES;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
