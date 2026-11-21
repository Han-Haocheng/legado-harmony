/**
 * RSS 默认解析器 —— 上游 model/rss/RssParserDefault.kt（149 行）逐行翻译。
 *
 * 解析器选择：列表规则为空时（RssParserByRule 里 ruleArticles.isNullOrBlank()）才走这里，
 * 按 RSS 2.0 的 <item> 结构直接取值，不经过规则引擎。
 *
 * 平台边界：上游用 org.xmlpull.v1.XmlPullParser（Android 的 KXmlParser），本端用
 * model/rss/RssXmlPull.ets 的同步拉取器（事件语义对齐 KXmlParser，见该文件头）；
 * Debug.log 换成 RssDebug.log，参数与位置不变。
 */
import { RssArticle } from '../entities/RssArticle.ts';
import { RssDebug } from './RssDebug.ts';
import { RssXmlPull, XML_END_DOCUMENT, XML_END_TAG, XML_START_TAG, XML_TEXT } from './RssXmlPull.ts';

const RSS_ITEM: string = 'item';
const RSS_ITEM_TITLE: string = 'title';
const RSS_ITEM_LINK: string = 'link';
const RSS_ITEM_THUMBNAIL: string = 'media:thumbnail';
const RSS_ITEM_ENCLOSURE: string = 'enclosure';
const RSS_ITEM_DESCRIPTION: string = 'description';
const RSS_ITEM_CONTENT: string = 'content:encoded';
const RSS_ITEM_PUB_DATE: string = 'pubDate';
const RSS_ITEM_TIME: string = 'time';
const RSS_ITEM_URL: string = 'url';
const RSS_ITEM_TYPE: string = 'type';

/** 解析结果：文章列表 + 下一页地址（默认解析器恒为 null） */
export class RssParseResult {
  articles: RssArticle[] = [];
  nextUrl: string | null = null;
}

export class RssParserDefault {
  /**
   * 上游 parseXML(sortName, xml, sourceUrl)。
   * 抛错条件与上游一致：XML 语法坏 / nextText() 前面不是 TEXT 或后面不是 END_TAG。
   */
  static parseXML(sortName: string, xml: string, sourceUrl: string): RssParseResult {
    const articleList: RssArticle[] = [];
    let currentArticle: RssArticle = new RssArticle();
    const xmlPullParser = new RssXmlPull(xml);

    // 是否在 <item> 内（上游 insideItem）
    let insideItem: boolean = false;

    let eventType: number = xmlPullParser.getEventType();

    // 开始解析
    while (eventType !== XML_END_DOCUMENT) {
      if (eventType === XML_START_TAG) {
        const name: string | null = xmlPullParser.getName();
        if (RssParserDefault.nameEquals(name, RSS_ITEM)) {
          insideItem = true;
        } else if (RssParserDefault.nameEquals(name, RSS_ITEM_TITLE)) {
          if (insideItem) {
            currentArticle.title = xmlPullParser.nextText().trim();
          }
        } else if (RssParserDefault.nameEquals(name, RSS_ITEM_LINK)) {
          if (insideItem) {
            currentArticle.link = xmlPullParser.nextText().trim();
          }
        } else if (RssParserDefault.nameEquals(name, RSS_ITEM_THUMBNAIL)) {
          if (insideItem) {
            currentArticle.image = xmlPullParser.getAttributeValue(null, RSS_ITEM_URL);
          }
        } else if (RssParserDefault.nameEquals(name, RSS_ITEM_ENCLOSURE)) {
          if (insideItem) {
            const type: string | null = xmlPullParser.getAttributeValue(null, RSS_ITEM_TYPE);
            if (type !== null && type.indexOf('image/') >= 0) {
              currentArticle.image = xmlPullParser.getAttributeValue(null, RSS_ITEM_URL);
            }
          }
        } else if (RssParserDefault.nameEquals(name, RSS_ITEM_DESCRIPTION)) {
          if (insideItem) {
            const description: string = xmlPullParser.nextText();
            currentArticle.description = description.trim();
            if (currentArticle.image === null) {
              currentArticle.image = RssParserDefault.getImageUrl(description);
            }
          }
        } else if (RssParserDefault.nameEquals(name, RSS_ITEM_CONTENT)) {
          if (insideItem) {
            const content: string = xmlPullParser.nextText().trim();
            currentArticle.content = content;
            if (currentArticle.image === null) {
              currentArticle.image = RssParserDefault.getImageUrl(content);
            }
          }
        } else if (RssParserDefault.nameEquals(name, RSS_ITEM_PUB_DATE)) {
          if (insideItem) {
            const nextTokenType: number = xmlPullParser.next();
            if (nextTokenType === XML_TEXT) {
              const text: string | null = xmlPullParser.getText();
              currentArticle.pubDate = text === null ? '' : text.trim();
            }
            // 跳过，以便在 'tag' 标签内找到日期（上游 continue@loop：不刷新 eventType）
            continue;
          }
        } else if (RssParserDefault.nameEquals(name, RSS_ITEM_TIME)) {
          if (insideItem) {
            currentArticle.pubDate = xmlPullParser.nextText();
          }
        }
      } else if (eventType === XML_END_TAG) {
        if (RssParserDefault.nameEquals(xmlPullParser.getName(), RSS_ITEM)) {
          // item 解析完成
          insideItem = false;
          currentArticle.origin = sourceUrl;
          currentArticle.sort = sortName;
          articleList.push(currentArticle);
          currentArticle = new RssArticle();
        }
      }
      eventType = xmlPullParser.next();
    }

    if (articleList.length > 0) {
      const first: RssArticle = articleList[0];
      RssDebug.log(sourceUrl, '┌获取标题');
      RssDebug.log(sourceUrl, '└' + first.title);
      RssDebug.log(sourceUrl, '┌获取时间');
      RssDebug.log(sourceUrl, '└' + (first.pubDate === null ? 'null' : first.pubDate));
      RssDebug.log(sourceUrl, '┌获取描述');
      RssDebug.log(sourceUrl, '└' + (first.description === null ? 'null' : first.description));
      RssDebug.log(sourceUrl, '┌获取图片url');
      RssDebug.log(sourceUrl, '└' + (first.image === null ? 'null' : first.image));
      RssDebug.log(sourceUrl, '┌获取文章链接');
      RssDebug.log(sourceUrl, '└' + first.link);
    }
    const result = new RssParseResult();
    result.articles = articleList;
    result.nextUrl = null;
    return result;
  }

  /**
   * Kotlin 的 `name.equals(constName, ignoreCase = true)`：Kotlin 里是 String? 的扩展函数，
   * name 为 null 时返回 false（不抛 NPE）。RssXmlPull 在 TEXT 事件上 getName() 返回 null，
   * 上游正是靠这一点走出 pubDate 的 continue@loop 分支。
   */
  private static nameEquals(name: string | null, constName: string): boolean {
    if (name === null || name === undefined) {
      return false;
    }
    return name.toLowerCase() === constName.toLowerCase();
  }

  /**
   * 找到第一个 img 标签并取 src 作封面图（上游 getImageUrl 逐行）。
   * 正则字面量照抄：<img [^>]*> 与 src\s*=\s*"([^"]+)"（注意只认双引号）。
   */
  private static getImageUrl(input: string): string | null {
    let url: string | null = null;
    const regexImg: RegExp = /<img [^>]*>/;
    const matchImg: RegExpExecArray | null = regexImg.exec(input);
    if (matchImg !== null) {
      const imgTag: string = matchImg[0];
      const regexLink: RegExp = /src\s*=\s*"([^"]+)"/;
      const matchLink: RegExpExecArray | null = regexLink.exec(imgTag);
      if (matchLink !== null) {
        url = matchLink[1].trim();
      }
    }
    return url;
  }
}
