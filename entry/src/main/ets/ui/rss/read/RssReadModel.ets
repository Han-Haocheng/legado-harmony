/**
 * RSS 阅读页取数/收藏逻辑 —— 上游 ui/rss/read/ReadRssViewModel.kt（392 行）的核心方法对应。
 *
 * 初始化顺序照抄上游 initData(args)：
 *  1. 读源；2. startPage → 直接渲染 startHtml（不做请求）；3. 有 link → 先查收藏，再查文章表；
 *     文章有 description 就直出，否则走 ruleContent 取正文，源没配 ruleContent 就按 URL 打开；
 *  4. 只有 openUrl → 打开该 URL；5. 都没有 → 源没配 ruleContent 就打开 sourceUrl，配了就当作一条
 *     虚拟文章按 ruleContent 取正文。
 *
 * 平台边界（显式）：
 *  - 上游「打开 URL」是 AnalyzeUrl + 内置 WebView（可执行 @js:/@webjs:、cookie、shouldOverrideUrlLoading）；
 *    本端阅读页用 RichText 渲染 HTML，因此这里直接把 URL 抓成 HTML 字符串交给页面（HttpFetcher），
 *    不执行页面内 JS，也不拦截跳转。
 *  - preloadJs / startJs / injectJs 是 WebView 注入，RichText 不支持 → clHtml() 只拼 style（文档见方法注释）。
 *  - TTS 朗读（上游 readAloud/stopReadAloud/TTS）不在本波次。
 *  - 收藏依赖 RssStarDao；W4 的 RssStarDao 落地前为 null → 收藏按钮置灰，不静默失败。
 */
import { RssArticle } from '../../../data/entities/RssArticle';
import { RssSource } from '../../../data/entities/RssSource';
import { RssStar } from '../../../data/entities/RssStar';
import { RssSourceDao } from '../../../data/dao/RssSourceDao';
import { RssArticleDao } from '../../../data/dao/RssArticleDao';
import { Rss } from '../../../model/rss/Rss';
import { HttpFetcher, HttpResult } from '../../../help/http/HttpFetcher';
import { RssStarDao } from '../../../data/dao/RssStarDao';

/** 上游 data class ReadRssArgs */
export class RssReadArgs {
  title: string | null = null;
  origin: string = '';
  link: string | null = null;
  openUrl: string | null = null;
  startPage: boolean = false;
}

/** 上游 shouldPreserveRssArticleOnRefresh(ruleDescription, ruleContent) */
export function shouldPreserveRssArticleOnRefresh(ruleDescription: string | null,
  ruleContent: string | null): boolean {
  const contentBlank: boolean = ruleContent === null || ruleContent.trim().length === 0;
  const descPresent: boolean = ruleDescription !== null && ruleDescription.trim().length > 0;
  return contentBlank || descPresent;
}

export class RssReadModel {
  private readonly sources: RssSourceDao;
  private readonly articles: RssArticleDao;
  private readonly rss: Rss;
  private readonly stars: RssStarDao | null;
  private readonly fetcher: HttpFetcher;
  private onContent: (content: string) => void;
  private onStar: (star: RssStar | null) => void;

  rssSource: RssSource | null = null;
  rssArticle: RssArticle | null = null;
  star: RssStar | null = null;
  private isStartPage: boolean = false;

  constructor(sources: RssSourceDao, articles: RssArticleDao, rss: Rss, stars: RssStarDao | null,
    onContent: (content: string) => void, onStar: (star: RssStar | null) => void) {
    this.sources = sources;
    this.articles = articles;
    this.rss = rss;
    this.stars = stars;
    this.fetcher = new HttpFetcher();
    this.onContent = onContent;
    this.onStar = onStar;
  }

  /** 上游 initData(args) */
  async init(args: RssReadArgs): Promise<void> {
    this.rssSource = await this.sources.getByKey(args.origin);
    this.isStartPage = args.startPage;
    if (this.isStartPage) {
      this.onContent(this.resolveStartHtml());
      return;
    }
    const link: string | null = args.link;
    if (link !== null && link.trim().length > 0) {
      const store: RssStarDao | null = this.stars;
      if (store !== null) {
        this.star = await store.get(args.origin, link);
        this.onStar(this.star);
      }
      this.rssArticle = this.star !== null ? this.star.toRssArticle()
        : await this.articles.getByLink(args.origin, link);
      const article: RssArticle | null = this.rssArticle;
      if (article === null) {
        return;
      }
      if (article.description !== null && article.description.trim().length > 0) {
        this.onContent(article.description);
        return;
      }
      const source: RssSource | null = this.rssSource;
      if (source !== null) {
        const ruleContent: string | null = source.ruleContent;
        if (ruleContent !== null && ruleContent.trim().length > 0) {
          await this.loadContent(article, ruleContent);
        } else {
          await this.loadUrl(article.link);
        }
      } else {
        await this.loadUrl(article.link);
      }
      return;
    }
    const openUrl: string | null = args.openUrl;
    if (openUrl !== null && openUrl.trim().length > 0) {
      await this.loadUrl(openUrl);
      return;
    }
    const source: RssSource | null = this.rssSource;
    const ruleContent: string | null = source === null ? null : source.ruleContent;
    if (ruleContent === null || ruleContent.trim().length === 0) {
      await this.loadUrl(args.origin);
    } else if (source !== null) {
      const article = new RssArticle();
      article.origin = args.origin;
      article.link = args.origin;
      article.title = source.sourceName;
      this.rssArticle = article;
      await this.loadContent(article, ruleContent);
    }
  }

  /** 上游 loadUrl：本端改为抓 HTML 交给 RichText（见文件头） */
  private async loadUrl(url: string): Promise<void> {
    try {
      const result: HttpResult = await this.fetcher.get(url);
      this.onContent(result.body);
    } catch (err) {
      this.onContent('加载网页失败\n' + (err as Error).message);
    }
  }

  /** 上游 resolveStartHtml：@js:/<js> 形式需要 JS 引擎；本端显式只支持纯 HTML */
  private resolveStartHtml(): string {
    const source: RssSource | null = this.rssSource;
    if (source === null) {
      return '';
    }
    const startHtml: string | null = source.startHtml;
    if (startHtml === null) {
      return '';
    }
    if (startHtml.startsWith('@js:') || startHtml.startsWith('<js>')) {
      return '起始页使用了 @js:/<js> 规则，本端 JS 宿主未接入（平台边界，见 RssReadModel 文件头）';
    }
    return startHtml;
  }

  /** 上游 loadContent：取正文 → 回写文章表 → 回写收藏 → 渲染 */
  private async loadContent(article: RssArticle, ruleContent: string): Promise<void> {
    const source: RssSource | null = this.rssSource;
    if (source === null) {
      return;
    }
    try {
      const body: string = await this.rss.getContent(article, ruleContent, source);
      article.description = body;
      await this.articles.insert(article);
      const star: RssStar | null = this.star;
      if (star !== null) {
        star.description = body;
        const store: RssStarDao | null = this.stars;
        if (store !== null) {
          await store.update(star);
        }
      }
      this.onContent(body);
    } catch (err) {
      this.onContent('加载正文失败\n' + (err as Error).message);
    }
  }

  /** 上游 refresh(finish)：单 URL 源不刷新；正文规则为空且描述规则也空时不动 */
  async refresh(): Promise<void> {
    const source: RssSource | null = this.rssSource;
    if (source === null) {
      return;
    }
    if (source.singleUrl) {
      return;
    }
    const article: RssArticle | null = this.rssArticle;
    if (article === null) {
      return;
    }
    const ruleContent: string | null = source.ruleContent;
    if (shouldPreserveRssArticleOnRefresh(source.ruleDescription, ruleContent)) {
      if (ruleContent !== null && ruleContent.trim().length > 0) {
        await this.loadContent(article, ruleContent);
      }
    }
  }

  /** 上游 addFavorite：已收藏则不动；否则 article.toStar() 入库 */
  async addFavorite(): Promise<void> {
    if (this.star !== null) {
      return;
    }
    const article: RssArticle | null = this.rssArticle;
    const store: RssStarDao | null = this.stars;
    if (article === null || store === null) {
      return;
    }
    const star: RssStar = article.toStar();
    await store.insert(star);
    this.star = star;
    this.onStar(star);
  }

  /** 上游 updateFavorite(title, group)：改标题/分组后整行更新 */
  async updateFavorite(title: string | null, group: string | null): Promise<void> {
    const article: RssArticle | null = this.rssArticle;
    if (article === null) {
      return;
    }
    if (title !== null && title.trim().length > 0) {
      article.title = title;
    }
    if (group !== null) {
      article.group = group;
    }
    const store: RssStarDao | null = this.stars;
    if (store === null) {
      return;
    }
    const star: RssStar = article.toStar();
    await store.update(star);
    this.star = star;
    this.onStar(star);
  }

  /** 上游 delFavorite */
  async delFavorite(): Promise<void> {
    const star: RssStar | null = this.star;
    const store: RssStarDao | null = this.stars;
    if (star === null || store === null) {
      return;
    }
    await store.delete(star.origin, star.link);
    this.star = null;
    this.onStar(null);
  }

  /**
   * 上游 clHtml(content)：给正文套 WebView 样式。
   * 本端 RichText 只吃 HTML，所以只保留 <style> 包裹与「无 style 时的默认样式」两步；
   * preloadJs/startJs 的 <script> 注入与 WebJsExtensions.JS_URL 不拼接（RichText 不执行 JS）。
   */
  clHtml(content: string): string {
    const source: RssSource | null = this.rssSource;
    let style: string | null = null;
    if (this.isStartPage) {
      style = source === null ? null : (source.startStyle === null ? source.style : source.startStyle);
    } else {
      style = source === null ? null : source.style;
    }
    if (style !== null && style.length > 0) {
      return '<style>\n' + style + '\n</style>\n' + content;
    }
    if (content.indexOf('<style>') >= 0) {
      return content;
    }
    const defaultStyle: string = 'img{max-width:100% !important; width:auto; height:auto;}'
      + 'video{object-fit:fill; max-width:100% !important; width:auto; height:auto;}'
      + 'body{word-wrap:break-word; height:auto;max-width: 100%; width:auto;}';
    return '<style>\n' + defaultStyle + '\n</style>\n' + content;
  }
}