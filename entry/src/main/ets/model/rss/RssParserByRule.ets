/**
 * RSS 规则解析 —— 上游 model/rss/RssParserByRule.kt（131 行）逐行翻译。
 *
 * 列表规则（source.ruleArticles）为空时交给 RssParserDefault；否则用 AnalyzeRule 走与书源完全同源的
 * 规则引擎（CSS / 正则 / JSONPath / @ 链），不另造解析器：
 *  - 列表：analyzeRule.getElements(ruleArticles)（上游同名）；
 *  - 单项：analyzeRule.setRuleData(rssArticle) + setContent(item)，再按 ruleTitle/rulePubDate/
 *    ruleDescription/ruleImage/ruleLink 逐字段取值（splitSourceRule 预先切分，与上游同一时机）；
 *  - 下一页：ruleNextPage == "PAGE" 时回到 sortUrl，否则按规则取串再绝对化。
 *
 * 平台边界：
 *  1. 上游 AnalyzeRule(ruleData, rssSource) 的第二个参数（BaseSource，供 JS 规则读 source 对象）在本端
 *     AnalyzeRule 构造器里没有；本端构造器只收 ruleData（等价 ruleData 域）。
 *  2. setCoroutineContext(...) 是协程上下文注入，本端 AnalyzeRule 没有该 API（JS 超时由 JsRuleEval 管）。
 *  3. Debug.log 换 RssDebug.log（参数、print 过滤与上游一致）。
 */
import { RssArticle } from '../../data/entities/RssArticle';
import { RssSource } from '../../data/entities/RssSource';
import { NoStackTraceException } from '../../service/localBook/import/Models';
import { getAbsoluteURL } from '../../service/source/engine/Utils';
import { AnalyzeRule, SourceRule } from '../analyzeRule/AnalyzeRule';
import { RuleData } from '../analyzeRule/RuleData';
import { RssDebug } from './RssDebug';
import { RssParseResult } from './RssParserDefault';
import { RssParserDefault } from './RssParserDefault';

export class RssParserByRule {
  /**
   * 上游 parseXML(sortName, sortUrl, redirectUrl, body, rssSource, ruleData)。
   * body 为空时抛 NoStackTraceException（上游 appCtx.getString(R.string.error_get_web_content)）。
   */
  static parseXML(sortName: string, sortUrl: string, redirectUrl: string, body: string | null,
    rssSource: RssSource, ruleData: RuleData): RssParseResult {
    const sourceUrl: string = rssSource.sourceUrl;
    let nextUrl: string | null = null;
    if (body === null || body.trim().length === 0) {
      throw new NoStackTraceException('Failed to access website:' + rssSource.sourceUrl);
    }
    RssDebug.log(sourceUrl, '≡获取成功:' + sourceUrl);
    RssDebug.log(sourceUrl, body, true, false, true, 10);
    let ruleArticles: string | null = rssSource.ruleArticles;
    if (ruleArticles === null || ruleArticles.trim().length === 0) {
      RssDebug.log(sourceUrl, '⇒列表规则为空, 使用默认规则解析');
      return RssParserDefault.parseXML(sortName, body, sourceUrl);
    }
    const articleList: RssArticle[] = [];
    const analyzeRule = new AnalyzeRule(ruleData);
    analyzeRule.setContent(body).setBaseUrl(sortUrl);
    analyzeRule.setRedirectUrl(redirectUrl);
    let reverse: boolean = false;
    if (ruleArticles.startsWith('-')) {
      reverse = true;
      ruleArticles = ruleArticles.substring(1);
    }
    RssDebug.log(sourceUrl, '┌获取列表');
    const collections: Object[] = analyzeRule.getElements(ruleArticles);
    RssDebug.log(sourceUrl, '└列表大小:' + collections.length.toString());
    const ruleNextPage: string | null = rssSource.ruleNextPage;
    if (ruleNextPage !== null && ruleNextPage.length > 0) {
      RssDebug.log(sourceUrl, '┌获取下一页链接');
      if (ruleNextPage.toUpperCase() === 'PAGE') {
        nextUrl = sortUrl;
      } else {
        nextUrl = analyzeRule.getString(ruleNextPage);
        if (nextUrl.length > 0) {
          nextUrl = getAbsoluteURL(sortUrl, nextUrl);
        }
      }
      RssDebug.log(sourceUrl, '└' + (nextUrl === null ? 'null' : nextUrl));
    }
    const ruleTitle: SourceRule[] = analyzeRule.splitSourceRule(rssSource.ruleTitle);
    const rulePubDate: SourceRule[] = analyzeRule.splitSourceRule(rssSource.rulePubDate);
    const ruleDescription: SourceRule[] = analyzeRule.splitSourceRule(rssSource.ruleDescription);
    const ruleImage: SourceRule[] = analyzeRule.splitSourceRule(rssSource.ruleImage);
    const ruleLink: SourceRule[] = analyzeRule.splitSourceRule(rssSource.ruleLink);
    const variable: string | null = ruleData.getVariableJson();
    for (let index = 0; index < collections.length; index++) {
      const item: Object = collections[index];
      const article: RssArticle | null = RssParserByRule.getItem(
        sourceUrl, item, analyzeRule, variable, index === 0,
        ruleTitle, rulePubDate, ruleDescription, ruleImage, ruleLink);
      if (article !== null) {
        article.sort = sortName;
        article.origin = sourceUrl;
        articleList.push(article);
      }
    }
    if (reverse) {
      articleList.reverse();
    }
    const result = new RssParseResult();
    result.articles = articleList;
    result.nextUrl = nextUrl;
    return result;
  }

  /** 上游 getItem(...)：一条列表项的五个字段 + 标题为空的丢弃规则 */
  private static getItem(sourceUrl: string, item: Object, analyzeRule: AnalyzeRule,
    variable: string | null, log: boolean, ruleTitle: SourceRule[], rulePubDate: SourceRule[],
    ruleDescription: SourceRule[], ruleImage: SourceRule[], ruleLink: SourceRule[]): RssArticle | null {
    const rssArticle = new RssArticle();
    rssArticle.setVariableJson(variable);
    analyzeRule.setRuleData(rssArticle);
    analyzeRule.setContent(item);
    RssDebug.log(sourceUrl, '┌获取标题', log);
    rssArticle.title = analyzeRule.getStringOf(ruleTitle);
    RssDebug.log(sourceUrl, '└' + rssArticle.title, log);
    RssDebug.log(sourceUrl, '┌获取时间', log);
    rssArticle.pubDate = analyzeRule.getStringOf(rulePubDate);
    RssDebug.log(sourceUrl, '└' + (rssArticle.pubDate === null ? 'null' : rssArticle.pubDate), log);
    RssDebug.log(sourceUrl, '┌获取描述', log);
    if (ruleDescription.length === 0) {
      rssArticle.description = null;
      RssDebug.log(sourceUrl, '└描述规则为空，将会解析内容页', log);
    } else {
      rssArticle.description = analyzeRule.getStringOf(ruleDescription);
      RssDebug.log(sourceUrl, '└' + (rssArticle.description === null ? 'null' : rssArticle.description), log);
    }
    RssDebug.log(sourceUrl, '┌获取图片url', log);
    rssArticle.image = analyzeRule.getStringOf(ruleImage, null, true);
    RssDebug.log(sourceUrl, '└' + (rssArticle.image === null ? 'null' : rssArticle.image), log);
    RssDebug.log(sourceUrl, '┌获取文章链接', log);
    rssArticle.link = getAbsoluteURL(sourceUrl, analyzeRule.getStringOf(ruleLink));
    RssDebug.log(sourceUrl, '└' + rssArticle.link, log);
    if (rssArticle.title.trim().length === 0) {
      return null;
    }
    return rssArticle;
  }
}
