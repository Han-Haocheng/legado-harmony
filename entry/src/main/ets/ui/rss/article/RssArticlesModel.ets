/**
 * RSS 文章列表的取数/翻页逻辑 —— 上游 ui/rss/article/RssArticlesViewModel.kt（161 行）逐方法对应。
 *
 * 上游是 StateFlow + viewModelScope；本端是普通类 + async 方法，页面在回调里把字段赋给 @State
 * （ArkUI 没有 Compose 重组，状态提升由页面负责）。
 *
 * 关键行为照抄：
 *  - 刷新：page=1、order=now、逐条写 order--（越大越新），再插库；源配了 ruleNextPage 才 clearOld；
 *    hasMore = 本页非空 && ruleNextPage 非空（上游就是这个条件，单页源永远 hasMore=false）。
 *  - 加载更多：nextPageUrl 为空直接返回；page++；若本页首尾两条都已在库里（重复页）→ hasMore=false；
 *    否则写 order-- 后 append。
 *  - 失败：错误消息原样给页面 toast（上游 AppLog.put + stackTraceStr）。
 */
import { RssArticle } from '../../../data/entities/RssArticle';
import { RssSource } from '../../../data/entities/RssSource';
import { RssArticleDao } from '../../../data/dao/RssArticleDao';
import { Rss } from '../../../model/rss/Rss';
import { RssParseResult } from '../../../model/rss/RssParserDefault';

/** 上游 RssArticlesLoadState */
export class RssArticlesLoadState {
  isRefreshing: boolean = false;
  isLoadingMore: boolean = false;
  hasMore: boolean = true;
  errorMessage: string | null = null;

  /** 上游 val canLoadMore: hasMore && !isRefreshing && !isLoadingMore && errorMessage == null */
  canLoadMore(): boolean {
    return this.hasMore && !this.isRefreshing && !this.isLoadingMore && this.errorMessage === null;
  }

  copy(): RssArticlesLoadState {
    const next = new RssArticlesLoadState();
    next.isRefreshing = this.isRefreshing;
    next.isLoadingMore = this.isLoadingMore;
    next.hasMore = this.hasMore;
    next.errorMessage = this.errorMessage;
    return next;
  }
}

export class RssArticlesModel {
  private readonly dao: RssArticleDao;
  private readonly rss: Rss;
  private onState: (state: RssArticlesLoadState) => void;

  order: number = 0;
  private nextPageUrl: string | null = null;
  sortName: string = '';
  sortUrl: string = '';
  searchKey: string | null = null;
  page: number = 1;
  state: RssArticlesLoadState = new RssArticlesLoadState();

  constructor(dao: RssArticleDao, rss: Rss, onState: (state: RssArticlesLoadState) => void) {
    this.dao = dao;
    this.rss = rss;
    this.onState = onState;
    this.order = Date.now();
  }

  /** 上游 init(sortName, sortUrl, searchKey)：同参数不重置；换页签重置 page/nextPageUrl/loadState */
  init(sortName: string, sortUrl: string, searchKey: string | null): void {
    if (this.sortName === sortName && this.sortUrl === sortUrl && this.searchKey === searchKey) {
      return;
    }
    this.sortName = sortName;
    this.sortUrl = sortUrl;
    this.searchKey = searchKey;
    this.page = 1;
    this.nextPageUrl = null;
    this.state = new RssArticlesLoadState();
    this.emit();
  }

  private emit(): void {
    this.onState(this.state.copy());
  }

  /** 上游 loadArticles(rssSource)：整页刷新 */
  async loadArticles(rssSource: RssSource): Promise<void> {
    this.state.isRefreshing = true;
    this.state.isLoadingMore = false;
    this.state.errorMessage = null;
    this.state.hasMore = true;
    this.emit();
    this.page = 1;
    this.order = Date.now();
    try {
      const result: RssParseResult = await this.rss.getArticles(
        this.sortName, this.sortUrl, rssSource, this.page, this.searchKey);
      this.nextPageUrl = result.nextUrl;
      const articles: RssArticle[] = result.articles;
      for (let i = 0; i < articles.length; i++) {
        articles[i].order = this.order;
        this.order -= 1;
        await this.dao.insert(articles[i]);
      }
      const nextPageRule: string | null = rssSource.ruleNextPage;
      if (nextPageRule !== null && nextPageRule.length > 0) {
        await this.dao.clearOld(rssSource.sourceUrl, this.sortName, this.order);
      }
      this.state.isRefreshing = false;
      this.state.isLoadingMore = false;
      this.state.hasMore = articles.length > 0
        && nextPageRule !== null && nextPageRule.length > 0;
      this.state.errorMessage = null;
      this.emit();
    } catch (err) {
      this.state.isRefreshing = false;
      this.state.isLoadingMore = false;
      this.state.hasMore = false;
      this.state.errorMessage = (err as Error).message;
      this.emit();
    }
  }

  /** 上游 loadMore(rssSource) */
  async loadMore(rssSource: RssSource): Promise<void> {
    if (this.state.isRefreshing || this.state.isLoadingMore || !this.state.hasMore) {
      return;
    }
    const pageUrl: string | null = this.nextPageUrl;
    if (pageUrl === null || pageUrl.length === 0) {
      return;
    }
    this.state.isLoadingMore = true;
    this.state.errorMessage = null;
    this.emit();
    this.page += 1;
    try {
      const result: RssParseResult = await this.rss.getArticles(
        this.sortName, pageUrl, rssSource, this.page, this.searchKey);
      this.nextPageUrl = result.nextUrl;
      await this.loadMoreSuccess(result.articles);
    } catch (err) {
      if (this.page > 1) {
        this.page -= 1;
      }
      this.state.isLoadingMore = false;
      this.state.errorMessage = (err as Error).message;
      this.emit();
    }
  }

  /** 上游 loadMoreSuccess(articles)：首尾都在库里说明翻到了重复页 */
  private async loadMoreSuccess(articles: RssArticle[]): Promise<void> {
    if (articles.length === 0) {
      this.state.isLoadingMore = false;
      this.state.hasMore = false;
      this.emit();
      return;
    }
    const first: RssArticle = articles[0];
    const last: RssArticle = articles[articles.length - 1];
    const dbFirst: RssArticle | null = await this.dao.getByLink(first.origin, first.link);
    const dbLast: RssArticle | null = await this.dao.getByLink(last.origin, last.link);
    const shouldStop: boolean = dbFirst !== null && dbLast !== null;
    if (shouldStop) {
      this.state.isLoadingMore = false;
      this.state.hasMore = false;
      this.emit();
      return;
    }
    for (let i = 0; i < articles.length; i++) {
      articles[i].order = this.order;
      this.order -= 1;
      await this.dao.append(articles[i]);
    }
    this.state.isLoadingMore = false;
    this.state.hasMore = this.nextPageUrl !== null && this.nextPageUrl.length > 0;
    this.state.errorMessage = null;
    this.emit();
  }
}
