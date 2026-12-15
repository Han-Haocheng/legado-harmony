/**
 * 书源实体 + 7 个规则子实体。
 *
 * 上游对照（逐字段搬运，字段名 / 顺序 / 默认值一致）：
 *   .refs/source-l1a/src/io/legado/app/data/entities/BookSource.kt（33 个持久化字段）
 *   .refs/source-l1a/src/io/legado/app/data/entities/rule/*.kt（SearchRule 11 · ExploreRule 11 ·
 *   BookInfoRule 13 · TocRule 10 · ContentRule 11 · ReviewRule 10 · interface BookListRule 10）
 *
 * 与上游的三处差异，都是平台边界而非语义差异：
 *  1. 规则子实体在上游是 Room 的嵌套对象（@TypeConverters 落成 JSON 字符串列）；本端不搬 Room，
 *     直接在 book_sources 表里按 JSON 字符串列存（rule_explore / rule_search / rule_book_info /
 *     rule_toc / rule_content / rule_review）。模型与 JSON 的边界就在这里：每个规则类提供
 *     fromJson / parse / toJsonObject / toJson，BookSource 提供 fromJson / toJson / toJsonArray。
 *  2. Gson 默认不写 null 字段；本端的 toJsonObject 同样把 null 折成 undefined（JSON.stringify 会
 *     跳过该键），因此导出的 bookSource.json、写进规则列的 JSON 与 Android 端读写的字段集合一致。
 *  3. 上游的运行时辅助分两半：Parcelable 与 temporaryVariable（内存临时变量）仍未搬，留给抓取适配层；
 *     getSearchRule / getExploreRule / getBookInfoRule / getTocRule / getContentRule 的懒创建、
 *     分组方法（addGroup / removeGroup / hasGroup / removeInvalidGroups）、错误注释方法
 *     （addErrorComment / removeErrorComment）、getCheckKeyword / getInvalidGroupNames 与
 *     exploreKinds 已按上游补回 —— WebBook 与 BookSourceCheckRepository 都要经实体拿规则与分组，
 *     见类内「实例方法面」一节。
 *
 * 注意：规则 JSON 列里「字段缺失」与「字段为 null」等价（都表示该规则项没有配置）；Gson 不写
 * null 字段，所以真实备份与真实列里绝大多数字段是缺失而不是 null。
 */

import { ExploreKind } from './rule/ExploreKind';
import { FlexChildStyle } from './rule/FlexChildStyle';
import { Cache } from './Cache';
import { CacheManager } from '../../help/CacheManager';
import { Logger } from '../../utils/AppLog';
import { exploreKindsKey, extractExploreJsStr } from '../../service/jsengine/SourceScopeBindings';
import { SourceScopeEvaluator } from '../../service/jsengine/SourceScopeEvaluator';
import type { CacheDao } from '../dao/CacheDao';

/** 书源列表规则（上游 interface BookListRule）：搜索 / 发现结果的 10 个公共字段。 */
export interface BookListRule {
  bookList: string | null;
  name: string | null;
  author: string | null;
  intro: string | null;
  kind: string | null;
  lastChapter: string | null;
  updateTime: string | null;
  bookUrl: string | null;
  coverUrl: string | null;
  wordCount: string | null;
}

/** SearchRule 的 JSON 形状：键名是上游 Gson 字段名，缺字段 / 显式 null 都按「没有」处理。 */
export interface SearchRuleJson {
  checkKeyWord?: string | null;
  bookList?: string | null;
  name?: string | null;
  author?: string | null;
  intro?: string | null;
  kind?: string | null;
  lastChapter?: string | null;
  updateTime?: string | null;
  bookUrl?: string | null;
  coverUrl?: string | null;
  wordCount?: string | null;
}

/** 搜索结果处理规则（上游 SearchRule） */
export class SearchRule implements BookListRule {
  /** 校验关键字 */
  checkKeyWord: string | null = null;
  bookList: string | null = null;
  name: string | null = null;
  author: string | null = null;
  intro: string | null = null;
  kind: string | null = null;
  lastChapter: string | null = null;
  updateTime: string | null = null;
  bookUrl: string | null = null;
  coverUrl: string | null = null;
  wordCount: string | null = null;

  static fromJson(raw: SearchRuleJson): SearchRule {
    const rule = new SearchRule();
    rule.checkKeyWord = nullableTextOf(raw.checkKeyWord);
    rule.bookList = nullableTextOf(raw.bookList);
    rule.name = nullableTextOf(raw.name);
    rule.author = nullableTextOf(raw.author);
    rule.intro = nullableTextOf(raw.intro);
    rule.kind = nullableTextOf(raw.kind);
    rule.lastChapter = nullableTextOf(raw.lastChapter);
    rule.updateTime = nullableTextOf(raw.updateTime);
    rule.bookUrl = nullableTextOf(raw.bookUrl);
    rule.coverUrl = nullableTextOf(raw.coverUrl);
    rule.wordCount = nullableTextOf(raw.wordCount);
    return rule;
  }

  /** 规则 JSON 列 / 备份 JSON → 模型；null、空串、坏 JSON 都按「没有该规则」处理 */
  static parse(text: string | null): SearchRule | null {
    if (text === null || text.length === 0) {
      return null;
    }
    try {
      return SearchRule.fromJson(JSON.parse(text) as SearchRuleJson);
    } catch (err) {
      return null;
    }
  }

  static toJsonObject(rule: SearchRule): SearchRuleJson {
    const json: SearchRuleJson = {
      checkKeyWord: optionalText(rule.checkKeyWord),
      bookList: optionalText(rule.bookList),
      name: optionalText(rule.name),
      author: optionalText(rule.author),
      intro: optionalText(rule.intro),
      kind: optionalText(rule.kind),
      lastChapter: optionalText(rule.lastChapter),
      updateTime: optionalText(rule.updateTime),
      bookUrl: optionalText(rule.bookUrl),
      coverUrl: optionalText(rule.coverUrl),
      wordCount: optionalText(rule.wordCount)
    };
    return json;
  }

  static toJson(rule: SearchRule): string {
    return JSON.stringify(SearchRule.toJsonObject(rule));
  }
}

/** ExploreRule 的 JSON 形状。 */
export interface ExploreRuleJson {
  bookList?: string | null;
  name?: string | null;
  author?: string | null;
  intro?: string | null;
  kind?: string | null;
  lastChapter?: string | null;
  updateTime?: string | null;
  bookUrl?: string | null;
  coverUrl?: string | null;
  wordCount?: string | null;
  pageParam?: string | null;
}

/** 发现结果规则（上游 ExploreRule） */
export class ExploreRule implements BookListRule {
  bookList: string | null = null;
  name: string | null = null;
  author: string | null = null;
  intro: string | null = null;
  kind: string | null = null;
  lastChapter: string | null = null;
  updateTime: string | null = null;
  bookUrl: string | null = null;
  coverUrl: string | null = null;
  wordCount: string | null = null;
  /** 发现页翻页参数名，留空按 page 处理 */
  pageParam: string | null = null;

  static fromJson(raw: ExploreRuleJson): ExploreRule {
    const rule = new ExploreRule();
    rule.bookList = nullableTextOf(raw.bookList);
    rule.name = nullableTextOf(raw.name);
    rule.author = nullableTextOf(raw.author);
    rule.intro = nullableTextOf(raw.intro);
    rule.kind = nullableTextOf(raw.kind);
    rule.lastChapter = nullableTextOf(raw.lastChapter);
    rule.updateTime = nullableTextOf(raw.updateTime);
    rule.bookUrl = nullableTextOf(raw.bookUrl);
    rule.coverUrl = nullableTextOf(raw.coverUrl);
    rule.wordCount = nullableTextOf(raw.wordCount);
    rule.pageParam = nullableTextOf(raw.pageParam);
    return rule;
  }

  static parse(text: string | null): ExploreRule | null {
    if (text === null || text.length === 0) {
      return null;
    }
    try {
      return ExploreRule.fromJson(JSON.parse(text) as ExploreRuleJson);
    } catch (err) {
      return null;
    }
  }

  static toJsonObject(rule: ExploreRule): ExploreRuleJson {
    const json: ExploreRuleJson = {
      bookList: optionalText(rule.bookList),
      name: optionalText(rule.name),
      author: optionalText(rule.author),
      intro: optionalText(rule.intro),
      kind: optionalText(rule.kind),
      lastChapter: optionalText(rule.lastChapter),
      updateTime: optionalText(rule.updateTime),
      bookUrl: optionalText(rule.bookUrl),
      coverUrl: optionalText(rule.coverUrl),
      wordCount: optionalText(rule.wordCount),
      pageParam: optionalText(rule.pageParam)
    };
    return json;
  }

  static toJson(rule: ExploreRule): string {
    return JSON.stringify(ExploreRule.toJsonObject(rule));
  }
}

/** BookInfoRule 的 JSON 形状。 */
export interface BookInfoRuleJson {
  init?: string | null;
  name?: string | null;
  author?: string | null;
  intro?: string | null;
  kind?: string | null;
  lastChapter?: string | null;
  updateTime?: string | null;
  coverUrl?: string | null;
  tocUrl?: string | null;
  wordCount?: string | null;
  canReName?: string | null;
  downloadUrls?: string | null;
  relatedBooks?: string | null;
}

/** 书籍详情页规则（上游 BookInfoRule） */
export class BookInfoRule {
  init: string | null = null;
  name: string | null = null;
  author: string | null = null;
  intro: string | null = null;
  kind: string | null = null;
  lastChapter: string | null = null;
  updateTime: string | null = null;
  coverUrl: string | null = null;
  tocUrl: string | null = null;
  wordCount: string | null = null;
  canReName: string | null = null;
  downloadUrls: string | null = null;
  relatedBooks: string | null = null;

  static fromJson(raw: BookInfoRuleJson): BookInfoRule {
    const rule = new BookInfoRule();
    rule.init = nullableTextOf(raw.init);
    rule.name = nullableTextOf(raw.name);
    rule.author = nullableTextOf(raw.author);
    rule.intro = nullableTextOf(raw.intro);
    rule.kind = nullableTextOf(raw.kind);
    rule.lastChapter = nullableTextOf(raw.lastChapter);
    rule.updateTime = nullableTextOf(raw.updateTime);
    rule.coverUrl = nullableTextOf(raw.coverUrl);
    rule.tocUrl = nullableTextOf(raw.tocUrl);
    rule.wordCount = nullableTextOf(raw.wordCount);
    rule.canReName = nullableTextOf(raw.canReName);
    rule.downloadUrls = nullableTextOf(raw.downloadUrls);
    rule.relatedBooks = nullableTextOf(raw.relatedBooks);
    return rule;
  }

  static parse(text: string | null): BookInfoRule | null {
    if (text === null || text.length === 0) {
      return null;
    }
    try {
      return BookInfoRule.fromJson(JSON.parse(text) as BookInfoRuleJson);
    } catch (err) {
      return null;
    }
  }

  static toJsonObject(rule: BookInfoRule): BookInfoRuleJson {
    const json: BookInfoRuleJson = {
      init: optionalText(rule.init),
      name: optionalText(rule.name),
      author: optionalText(rule.author),
      intro: optionalText(rule.intro),
      kind: optionalText(rule.kind),
      lastChapter: optionalText(rule.lastChapter),
      updateTime: optionalText(rule.updateTime),
      coverUrl: optionalText(rule.coverUrl),
      tocUrl: optionalText(rule.tocUrl),
      wordCount: optionalText(rule.wordCount),
      canReName: optionalText(rule.canReName),
      downloadUrls: optionalText(rule.downloadUrls),
      relatedBooks: optionalText(rule.relatedBooks)
    };
    return json;
  }

  static toJson(rule: BookInfoRule): string {
    return JSON.stringify(BookInfoRule.toJsonObject(rule));
  }
}

/** TocRule 的 JSON 形状。 */
export interface TocRuleJson {
  preUpdateJs?: string | null;
  chapterList?: string | null;
  chapterName?: string | null;
  chapterUrl?: string | null;
  formatJs?: string | null;
  isVolume?: string | null;
  isVip?: string | null;
  isPay?: string | null;
  updateTime?: string | null;
  nextTocUrl?: string | null;
}

/** 目录页规则（上游 TocRule） */
export class TocRule {
  preUpdateJs: string | null = null;
  chapterList: string | null = null;
  chapterName: string | null = null;
  chapterUrl: string | null = null;
  formatJs: string | null = null;
  isVolume: string | null = null;
  isVip: string | null = null;
  isPay: string | null = null;
  updateTime: string | null = null;
  nextTocUrl: string | null = null;

  static fromJson(raw: TocRuleJson): TocRule {
    const rule = new TocRule();
    rule.preUpdateJs = nullableTextOf(raw.preUpdateJs);
    rule.chapterList = nullableTextOf(raw.chapterList);
    rule.chapterName = nullableTextOf(raw.chapterName);
    rule.chapterUrl = nullableTextOf(raw.chapterUrl);
    rule.formatJs = nullableTextOf(raw.formatJs);
    rule.isVolume = nullableTextOf(raw.isVolume);
    rule.isVip = nullableTextOf(raw.isVip);
    rule.isPay = nullableTextOf(raw.isPay);
    rule.updateTime = nullableTextOf(raw.updateTime);
    rule.nextTocUrl = nullableTextOf(raw.nextTocUrl);
    return rule;
  }

  /**
   * 上游 TocRule.kt:24-30 jsonDeserializer（由 GSON.fromJsonObject<TocRule> 消费，BookSource.kt:316-317）：
   *   json.isJsonObject    -> GSON.fromJson(json, TocRule)
   *   json.isJsonPrimitive -> INITIAL_GSON.fromJson(json.asString, TocRule)（primitive 的内容本身是 JSON 文本）
   *   else                 -> null（JsonNull / JsonArray）
   * 本端入参是 JSON 文本而非 JsonElement，等价改写为：先解析成 JSON 值；是字符串就把内容再解析一次，
   * 是对象就按对象读；数字 / 布尔 / null / 数组按上游 else 分支返回 null。
   */
  static parse(text: string | null): TocRule | null {
    if (text === null || text.length === 0) {
      return null;
    }
    try {
      const parsed: Object = JSON.parse(text) as Object;
      if (typeof parsed === 'string') {
        return TocRule.fromJson(JSON.parse(parsed as string) as TocRuleJson);
      }
      if (parsed !== null && !Array.isArray(parsed) && typeof parsed === 'object') {
        return TocRule.fromJson(parsed as TocRuleJson);
      }
      return null;
    } catch (err) {
      return null;
    }
  }

  static toJsonObject(rule: TocRule): TocRuleJson {
    const json: TocRuleJson = {
      preUpdateJs: optionalText(rule.preUpdateJs),
      chapterList: optionalText(rule.chapterList),
      chapterName: optionalText(rule.chapterName),
      chapterUrl: optionalText(rule.chapterUrl),
      formatJs: optionalText(rule.formatJs),
      isVolume: optionalText(rule.isVolume),
      isVip: optionalText(rule.isVip),
      isPay: optionalText(rule.isPay),
      updateTime: optionalText(rule.updateTime),
      nextTocUrl: optionalText(rule.nextTocUrl)
    };
    return json;
  }

  static toJson(rule: TocRule): string {
    return JSON.stringify(TocRule.toJsonObject(rule));
  }
}

/** ContentRule 的 JSON 形状。 */
export interface ContentRuleJson {
  content?: string | null;
  subContent?: string | null;
  title?: string | null;
  nextContentUrl?: string | null;
  webJs?: string | null;
  sourceRegex?: string | null;
  replaceRegex?: string | null;
  imageStyle?: string | null;
  imageDecode?: string | null;
  payAction?: string | null;
  callBackJs?: string | null;
}

/** 正文处理规则（上游 ContentRule） */
export class ContentRule {
  content: string | null = null;
  /** 副文规则，拼接在正文后面或者获取歌词等 */
  subContent: string | null = null;
  /** 有些网站只能在正文中获取标题 */
  title: string | null = null;
  nextContentUrl: string | null = null;
  webJs: string | null = null;
  sourceRegex: string | null = null;
  /** 替换规则 */
  replaceRegex: string | null = null;
  /** 默认大小居中，FULL 最大宽度 */
  imageStyle: string | null = null;
  /** 图片 bytes 二次解密 js，返回解密后的 bytes */
  imageDecode: string | null = null;
  /** 购买操作，js 或者包含 {{js}} 的 url */
  payAction: string | null = null;
  /** 监听到事件后执行的回调 js */
  callBackJs: string | null = null;

  static fromJson(raw: ContentRuleJson): ContentRule {
    const rule = new ContentRule();
    rule.content = nullableTextOf(raw.content);
    rule.subContent = nullableTextOf(raw.subContent);
    rule.title = nullableTextOf(raw.title);
    rule.nextContentUrl = nullableTextOf(raw.nextContentUrl);
    rule.webJs = nullableTextOf(raw.webJs);
    rule.sourceRegex = nullableTextOf(raw.sourceRegex);
    rule.replaceRegex = nullableTextOf(raw.replaceRegex);
    rule.imageStyle = nullableTextOf(raw.imageStyle);
    rule.imageDecode = nullableTextOf(raw.imageDecode);
    rule.payAction = nullableTextOf(raw.payAction);
    rule.callBackJs = nullableTextOf(raw.callBackJs);
    return rule;
  }

  static parse(text: string | null): ContentRule | null {
    if (text === null || text.length === 0) {
      return null;
    }
    try {
      return ContentRule.fromJson(JSON.parse(text) as ContentRuleJson);
    } catch (err) {
      return null;
    }
  }

  static toJsonObject(rule: ContentRule): ContentRuleJson {
    const json: ContentRuleJson = {
      content: optionalText(rule.content),
      subContent: optionalText(rule.subContent),
      title: optionalText(rule.title),
      nextContentUrl: optionalText(rule.nextContentUrl),
      webJs: optionalText(rule.webJs),
      sourceRegex: optionalText(rule.sourceRegex),
      replaceRegex: optionalText(rule.replaceRegex),
      imageStyle: optionalText(rule.imageStyle),
      imageDecode: optionalText(rule.imageDecode),
      payAction: optionalText(rule.payAction),
      callBackJs: optionalText(rule.callBackJs)
    };
    return json;
  }

  static toJson(rule: ContentRule): string {
    return JSON.stringify(ContentRule.toJsonObject(rule));
  }
}

/** ReviewRule 的 JSON 形状。 */
export interface ReviewRuleJson {
  reviewUrl?: string | null;
  avatarRule?: string | null;
  contentRule?: string | null;
  postTimeRule?: string | null;
  reviewQuoteUrl?: string | null;
  voteUpUrl?: string | null;
  voteDownUrl?: string | null;
  postReviewUrl?: string | null;
  postQuoteUrl?: string | null;
  deleteUrl?: string | null;
}

/** 段评规则（上游 ReviewRule） */
export class ReviewRule {
  /** 段评 URL */
  reviewUrl: string | null = null;
  /** 段评发布者头像 */
  avatarRule: string | null = null;
  /** 段评内容 */
  contentRule: string | null = null;
  /** 段评发布时间 */
  postTimeRule: string | null = null;
  /** 获取段评回复 URL */
  reviewQuoteUrl: string | null = null;
  /** 点赞 URL */
  voteUpUrl: string | null = null;
  /** 点踩 URL */
  voteDownUrl: string | null = null;
  /** 发送回复 URL */
  postReviewUrl: string | null = null;
  /** 发送回复段评 URL */
  postQuoteUrl: string | null = null;
  /** 删除段评 URL */
  deleteUrl: string | null = null;

  static fromJson(raw: ReviewRuleJson): ReviewRule {
    const rule = new ReviewRule();
    rule.reviewUrl = nullableTextOf(raw.reviewUrl);
    rule.avatarRule = nullableTextOf(raw.avatarRule);
    rule.contentRule = nullableTextOf(raw.contentRule);
    rule.postTimeRule = nullableTextOf(raw.postTimeRule);
    rule.reviewQuoteUrl = nullableTextOf(raw.reviewQuoteUrl);
    rule.voteUpUrl = nullableTextOf(raw.voteUpUrl);
    rule.voteDownUrl = nullableTextOf(raw.voteDownUrl);
    rule.postReviewUrl = nullableTextOf(raw.postReviewUrl);
    rule.postQuoteUrl = nullableTextOf(raw.postQuoteUrl);
    rule.deleteUrl = nullableTextOf(raw.deleteUrl);
    return rule;
  }

  static parse(text: string | null): ReviewRule | null {
    if (text === null || text.length === 0) {
      return null;
    }
    try {
      return ReviewRule.fromJson(JSON.parse(text) as ReviewRuleJson);
    } catch (err) {
      return null;
    }
  }

  static toJsonObject(rule: ReviewRule): ReviewRuleJson {
    const json: ReviewRuleJson = {
      reviewUrl: optionalText(rule.reviewUrl),
      avatarRule: optionalText(rule.avatarRule),
      contentRule: optionalText(rule.contentRule),
      postTimeRule: optionalText(rule.postTimeRule),
      reviewQuoteUrl: optionalText(rule.reviewQuoteUrl),
      voteUpUrl: optionalText(rule.voteUpUrl),
      voteDownUrl: optionalText(rule.voteDownUrl),
      postReviewUrl: optionalText(rule.postReviewUrl),
      postQuoteUrl: optionalText(rule.postQuoteUrl),
      deleteUrl: optionalText(rule.deleteUrl)
    };
    return json;
  }

  static toJson(rule: ReviewRule): string {
    return JSON.stringify(ReviewRule.toJsonObject(rule));
  }
}

/** BookSource 的 JSON 形状（上游 bookSource.json 的键名，Gson 不写 null 字段）。 */
export interface BookSourceJson {
  bookSourceUrl?: string | null;
  bookSourceName?: string | null;
  bookSourceGroup?: string | null;
  bookSourceType?: number | null;
  bookUrlPattern?: string | null;
  customOrder?: number | null;
  enabled?: boolean | null;
  enabledExplore?: boolean | null;
  jsLib?: string | null;
  enabledCookieJar?: boolean | null;
  concurrentRate?: string | null;
  header?: string | null;
  loginUrl?: string | null;
  loginUi?: string | null;
  loginCheckJs?: string | null;
  coverDecodeJs?: string | null;
  bookSourceComment?: string | null;
  variableComment?: string | null;
  lastUpdateTime?: number | null;
  respondTime?: number | null;
  weight?: number | null;
  exploreUrl?: string | null;
  exploreScreen?: string | null;
  ruleExplore?: ExploreRuleJson | null;
  searchUrl?: string | null;
  ruleSearch?: SearchRuleJson | null;
  ruleBookInfo?: BookInfoRuleJson | null;
  ruleToc?: TocRuleJson | null;
  ruleContent?: ContentRuleJson | null;
  ruleReview?: ReviewRuleJson | null;
  eventListener?: boolean | null;
  customButton?: boolean | null;
  homepageModules?: string | null;
}

/**
 * 书源。33 个持久化字段与上游 BookSource.kt 主构造逐项对应（名字 / 顺序 / 默认值一致）；
 * 规则子实体是可为 null 的对象，null 表示「该源没有这类规则」。
 */
export class BookSource {
  /** 地址，包括 http/https（主键） */
  bookSourceUrl: string = '';
  /** 名称 */
  bookSourceName: string = '';
  /** 分组 */
  bookSourceGroup: string | null = null;
  /** 类型，0 文本，1 音频，2 图片，3 文件，4 视频 */
  bookSourceType: number = 0;
  /** 详情页 url 正则 */
  bookUrlPattern: string | null = null;
  /** 手动排序编号 */
  customOrder: number = 0;
  /** 是否启用 */
  enabled: boolean = true;
  /** 启用发现 */
  enabledExplore: boolean = true;
  /** js 库 */
  jsLib: string | null = null;
  /** 启用 CookieJar 自动保存每次请求的 cookie */
  enabledCookieJar: boolean | null = true;
  /** 并发率 */
  concurrentRate: string | null = null;
  /** 请求头 */
  header: string | null = null;
  /** 登录地址 */
  loginUrl: string | null = null;
  /** 登录 UI */
  loginUi: string | null = null;
  /** 登录检测 js */
  loginCheckJs: string | null = null;
  /** 封面解密 js */
  coverDecodeJs: string | null = null;
  /** 注释 */
  bookSourceComment: string | null = null;
  /** 自定义变量说明 */
  variableComment: string | null = null;
  /** 最后更新时间，用于排序 */
  lastUpdateTime: number = 0;
  /** 响应时间，用于排序 */
  respondTime: number = 180000;
  /** 智能排序的权重 */
  weight: number = 0;
  /** 发现 url */
  exploreUrl: string | null = null;
  /** 发现筛选规则 */
  exploreScreen: string | null = null;
  /** 发现规则 */
  ruleExplore: ExploreRule | null = null;
  /** 搜索 url */
  searchUrl: string | null = null;
  /** 搜索规则 */
  ruleSearch: SearchRule | null = null;
  /** 书籍信息页规则 */
  ruleBookInfo: BookInfoRule | null = null;
  /** 目录页规则 */
  ruleToc: TocRule | null = null;
  /** 正文页规则 */
  ruleContent: ContentRule | null = null;
  /** 段评规则 */
  ruleReview: ReviewRule | null = null;
  /** 是否监听事件来执行回调规则 */
  eventListener: boolean = false;
  /** 由书源控制的自定义按钮 */
  customButton: boolean = false;
  /** 首页模块定义，JSON 数组 */
  homepageModules: string | null = null;

  // ---------------- 上游 data/entities/BookSource.kt 的实例方法面 ----------------
  //
  // 补齐原因：WebBook（model/webBook/WebBook.ets）与 BookSourceCheckRepository 都要经实体
  // 拿规则、分组与校验关键字；上游这些都写在 data class 内（不是扩展函数），所以落回实体。
  // 唯一的例外是 exploreKinds：上游是 help/source/BookSourceExtensions.kt 的扩展函数，
  // ArkTS 没有扩展函数，为保持调用点写法 source.exploreKinds() 一致，挂成实例方法。

  /** 上游 fun getSearchRule(): SearchRule —— 懒创建并写回实体（上游就是写回，调用方共享同一实例） */
  getSearchRule(): SearchRule {
    if (this.ruleSearch !== null) {
      return this.ruleSearch;
    }
    const rule: SearchRule = new SearchRule();
    this.ruleSearch = rule;
    return rule;
  }

  /** 上游 fun getExploreRule(): ExploreRule —— 懒创建并写回实体 */
  getExploreRule(): ExploreRule {
    if (this.ruleExplore !== null) {
      return this.ruleExplore;
    }
    const rule: ExploreRule = new ExploreRule();
    this.ruleExplore = rule;
    return rule;
  }

  /** 上游 fun getBookInfoRule(): BookInfoRule —— 懒创建并写回实体 */
  getBookInfoRule(): BookInfoRule {
    if (this.ruleBookInfo !== null) {
      return this.ruleBookInfo;
    }
    const rule: BookInfoRule = new BookInfoRule();
    this.ruleBookInfo = rule;
    return rule;
  }

  /** 上游 fun getTocRule(): TocRule —— 懒创建并写回实体 */
  getTocRule(): TocRule {
    if (this.ruleToc !== null) {
      return this.ruleToc;
    }
    const rule: TocRule = new TocRule();
    this.ruleToc = rule;
    return rule;
  }

  /** 上游 fun getContentRule(): ContentRule —— 懒创建并写回实体（WebBook.getContentAwait 靠它读 content/webJs） */
  getContentRule(): ContentRule {
    if (this.ruleContent !== null) {
      return this.ruleContent;
    }
    const rule: ContentRule = new ContentRule();
    this.ruleContent = rule;
    return rule;
  }

  /** 上游 bookSourceGroup?.splitNotBlank(splitGroupRegex)?.toHashSet() 的公共前缀；分组为 null 时返回 null */
  private groupSet(): Set<string> | null {
    if (this.bookSourceGroup === null) {
      return null;
    }
    const groups: Set<string> = new Set<string>();
    for (const group of splitGroupNames(this.bookSourceGroup)) {
      groups.add(group);
    }
    return groups;
  }

  /**
   * 上游 fun addGroup(groups: String): BookSource。
   * 语义：现有分组按 [,;，；] 切开去重，并入新分组后以 ',' 写回；原分组为 null/空白时直接取 groups 原文。
   */
  addGroup(groups: string): BookSource {
    const current: Set<string> | null = this.groupSet();
    if (current !== null) {
      for (const group of splitGroupNames(groups)) {
        current.add(group);
      }
      this.bookSourceGroup = joinGroupSet(current);
    }
    if (this.bookSourceGroup === null || this.bookSourceGroup.trim().length === 0) {
      this.bookSourceGroup = groups;
    }
    return this;
  }

  /** 上游 fun removeGroup(groups: String): BookSource —— 只删不补；删空后写回空串（上游同样不回填 null） */
  removeGroup(groups: string): BookSource {
    const current: Set<string> | null = this.groupSet();
    if (current !== null) {
      for (const group of splitGroupNames(groups)) {
        current.delete(group);
      }
      this.bookSourceGroup = joinGroupSet(current);
    }
    return this;
  }

  /** 上游 fun hasGroup(group: String): Boolean */
  hasGroup(group: string): boolean {
    const current: Set<string> | null = this.groupSet();
    return current !== null && current.has(group);
  }

  /** 上游 BookSource.kt:116-118 getKey()：源变量等缓存键的宿主键 = bookSourceUrl */
  getKey(): string {
    return this.bookSourceUrl;
  }

  /** 上游 BookSource.kt:246-252 getDisplayVariableComment(otherComment)：变量说明为空时退回 otherComment */
  getDisplayVariableComment(otherComment: string): string {
    if (this.variableComment === null || this.variableComment.trim().length === 0) {
      return otherComment;
    }
    return this.variableComment + '\n' + otherComment;
  }

  // ---------------- 源变量读写（上游 BaseSource.kt:232-271 的 CacheManager 面） ----------------
  //
  // 上游 setVariable/getVariable 走 CacheManager（内存 LruCache + caches 表）。本端 CacheDao 是 Promise 面，
  // 而 getVariable 被 VM（详情页变量 Sheet）同步调用——与 help/http/MemoryCache.ets 同款处境。
  // 做法：进程内读缓存（Map）即写即读（上游内存层语义），落库走 CacheDao 后台写（上游磁盘层语义）。
  // C 类替身：可证范围 = 同一进程内写后读、删后读一致；失效范围 = 进程重启后缓存丢失
  // （上游靠 caches 表恢复；本端 caches 表仍有写入，读侧恢复面待 CacheManager 同步化后接回）。

  /** 进程内源变量读缓存：key = sourceVariable_<getKey()> */
  private static readonly sourceVariableMemory: Map<string, string> = new Map<string, string>();

  /**
   * CacheDao 注入槽（组合根装配；与 Models.FileDoc.fromUriProbe 的 setProbes 同款静态注入）。
   * 实体不 import di/AppModule（保持实体→上层零依赖，防循环）；不注入时内存层照常工作，磁盘层静默跳过。
   */
  private static cacheDao: CacheDao | null = null;

  /** 组合根（di/AppModule.init）调用：注入后磁盘层生效 */
  static setCacheDao(dao: CacheDao | null): void {
    BookSource.cacheDao = dao;
  }

  /** 上游 BaseSource.kt:240-246 setVariable(variable)：null 删键，非 null 写键 */
  setVariable(variable: string | null): void {
    const key: string = 'sourceVariable_' + this.getKey();
    if (variable === null) {
      BookSource.sourceVariableMemory.delete(key);
    } else {
      BookSource.sourceVariableMemory.set(key, variable);
    }
    const dao: CacheDao | null = BookSource.cacheDao;
    if (dao !== null) {
      void dao.delete(key).catch((): void => {});
      if (variable !== null) {
        const cache: Cache = new Cache();
        cache.key = key;
        cache.value = variable;
        cache.deadline = 0;
        void dao.insert(cache).catch((): void => {});
      }
    }
  }

  /** 上游 BaseSource.kt:265-271 getVariable()：临时变量优先，再回落缓存，都没有返回空串 */
  getVariable(): string {
    const temporary: string | null = this.getTemporaryVariable();
    if (temporary !== null) {
      return temporary;
    }
    const memory: string | undefined = BookSource.sourceVariableMemory.get('sourceVariable_' + this.getKey());
    return memory === undefined ? '' : memory;
  }

  /** 上游 BaseSource.setVariable 同实现的历史重载（BaseSource.ets:79 TODO 的收敛点）：与 setVariable 一致 */
  putVariable(variable: string | null): void {
    this.setVariable(variable);
  }

  /** 上游 BaseSource.kt:273-275 setTemporaryVariable：基类默认空方法（BookSource 未覆写） */
  setTemporaryVariable(variable: string | null): void {
  }

  /** 上游 BaseSource.kt:277-278 getTemporaryVariable：基类默认 null（BookSource 未覆写） */
  getTemporaryVariable(): string | null {
    return null;
  }

  /** 上游 fun removeInvalidGroups()：把「失效」与「校验超时」分组从书源上摘掉 */
  removeInvalidGroups(): void {
    this.removeGroup(this.getInvalidGroupNames());
  }

  /**
   * 上游 fun removeErrorComment()：按 "\n\n" 分段，丢掉以 "// Error: " 开头的段。
   * 注意上游用 joinToString("\n") 重组（不是 "\n\n"），段间空行因此消失 —— 上游就这样，
   * 照抄不修（否则与上游写出的注释文本对不上）。
   */
  removeErrorComment(): void {
    if (this.bookSourceComment === null) {
      return;
    }
    const segments: string[] = this.bookSourceComment.split('\n\n');
    const kept: string[] = [];
    for (const segment of segments) {
      if (!segment.startsWith('// Error: ')) {
        kept.push(segment);
      }
    }
    this.bookSourceComment = kept.join('\n');
  }

  /**
   * 上游 fun addErrorComment(e: Throwable)：把 "// Error: <localizedMessage>" 顶到注释最前，已有注释空一行。
   * 平台差异：上游用 Throwable.localizedMessage（可为 null，会写出 "...: null"）；本端收 Error，
   * 用 message（string，可能为空串），空串时写出 "...: "。
   */
  addErrorComment(e: Error): void {
    const prefix: string = '// Error: ' + e.message;
    if (this.bookSourceComment === null || this.bookSourceComment.trim().length === 0) {
      this.bookSourceComment = prefix;
    } else {
      this.bookSourceComment = prefix + '\n\n' + this.bookSourceComment;
    }
  }

  /**
   * 上游 fun getCheckKeyword(default: String)：搜索校验用关键字。
   * ruleSearch.checkKeyWord 非空白、且不像 URL / JS / 规则片段（不含 http、::、++、--）时用它，
   * 否则用调用方给的默认词。参数名 default 是 Kotlin 标识符、TS 里是保留字，改叫 defaultKeyword（内部名）。
   */
  getCheckKeyword(defaultKeyword: string): string {
    const rule: SearchRule | null = this.ruleSearch;
    if (rule !== null && rule.checkKeyWord !== null) {
      const keyword: string = rule.checkKeyWord;
      if (keyword.trim().length > 0
        && keyword.indexOf('http') < 0
        && keyword.indexOf('::') < 0
        && keyword.indexOf('++') < 0
        && keyword.indexOf('--') < 0) {
        return keyword;
      }
    }
    return defaultKeyword;
  }

  /**
   * 上游 fun getInvalidGroupNames(): String —— 含「失效」的分组、或正好「校验超时」的分组，
   * 以 ", " 拼回（上游 joinToString() 默认分隔符）。
   */
  getInvalidGroupNames(): string {
    if (this.bookSourceGroup === null) {
      return '';
    }
    const invalid: string[] = [];
    for (const group of splitGroupNames(this.bookSourceGroup)) {
      const isInvalid: boolean = group.indexOf('失效') >= 0 || group === '校验超时';
      if (isInvalid && invalid.indexOf(group) < 0) {
        invalid.push(group);
      }
    }
    return invalid.join(', ');
  }

  /**
   * 上游 help/source/BookSourceExtensions.kt:52 suspend fun BookSource.exploreKinds(): List<ExploreKind>。
   *
   * 已落地：exploreUrl 为空 → 空列表；JSON 数组 → ExploreKind 列表；A::B 与换行分隔的文本 → 逐段构造；
   * JSON 解析失败 → 上游的 ExploreKind("ERROR:…", 堆栈) 兜底项。
   * 未落地（见 TODO）：
   *  - exploreKindsMap / ACache / Mutex 三级缓存：本端没有 utils/ACache。不缓存只影响重复解析开销，
   *    不影响返回内容（缓存键是 md5(bookSourceUrl + exploreUrl)，没有内容差异）。
   *  - <js> / @js: 形态的发现规则：要 JsBridge 的 evalJS + infoMap 绑定，缺则显式抛错。
   */
  /** 上游 exploreKindsMap（ConcurrentHashMap）的等价内存缓存；键 = SourceScopeBindings.exploreKindsKey。 */
  private static exploreKindsMemory: Map<string, ExploreKind[]> = new Map<string, ExploreKind[]>();

  /** 上游文本分支的逐段构造（A::B && C::D / 换行分隔）；JS 分支与文本分支共用，避免两份解析体。 */
  private static parseTextRuleKinds(ruleStr: string): ExploreKind[] {
    const kinds: ExploreKind[] = [];
    const rawSegments: string[] = ruleStr.split(/(?:&&|\n)+/);
    // Java/Kotlin 的 split(limit = 0) 丢尾部空串，JS 的 split 保留；按 Kotlin 口径截掉尾部空段。
    let end: number = rawSegments.length;
    while (end > 0 && rawSegments[end - 1].length === 0) {
      end--;
    }
    for (let i = 0; i < end; i++) {
      const kindCfg: string[] = rawSegments[i].split('::');
      const kind: ExploreKind = new ExploreKind();
      kind.title = kindCfg.length > 0 ? kindCfg[0] : '';
      kind.url = kindCfg.length > 1 ? kindCfg[1] : null;
      kinds.push(kind);
    }
    return kinds;
  }

  async exploreKinds(): Promise<ExploreKind[]> {
    const exploreUrl: string | null = this.exploreUrl;
    if (exploreUrl === null || exploreUrl.trim().length === 0) {
      return [];
    }
    if (isJsRuleText(exploreUrl)) {
      // A2-A3 接线（Goal #183）：上游 BookSourceExtensions L70-96 —— exploreKindsMap 内存缓存 →
      // aCache 等价（CacheManager 文件段）读取 → miss 时 evalJS(jsStr){put("infoMap", …)} 取 ruleStr
      // 并回写缓存；失败 → ExploreKind("ERROR:…", 堆栈) 兜底（上游不抛）。
      const cacheKey: string = exploreKindsKey(this.bookSourceUrl, exploreUrl);
      const memoryHit: ExploreKind[] | undefined = BookSource.exploreKindsMemory.get(cacheKey);
      if (memoryHit !== undefined) {
        return memoryHit;
      }
      const cached: string | null = CacheManager.getFile(cacheKey);
      let ruleStr: string = cached === null ? '' : cached;
      if (ruleStr.length === 0) {
        // 上游 infoMap = getExploreInfoMap(bookSourceUrl)（InfoMap(sourceUrl): MutableMap）；
        // 本端 JSON 对象形态——put/get 方法面缺口见 cases/js-host-source-scope-a3/README §3。
        const infoMapJson: string = '{"sourceUrl":' + JSON.stringify(this.bookSourceUrl) + '}';
        const jsStr: string = extractExploreJsStr(exploreUrl);
        try {
          const evaluated: Object | null = SourceScopeEvaluator.evalSourceJs(this.jsLib, this.bookSourceUrl, infoMapJson, jsStr);
          ruleStr = evaluated === null ? '' : String(evaluated).trim();
        } catch (err) {
          const errorKind = new ExploreKind();
          errorKind.title = 'ERROR:' + (err instanceof Error ? err.message : String(err));
          errorKind.url = err instanceof Error && err.stack !== undefined ? err.stack : String(err);
          return [errorKind];
        }
        CacheManager.putFile(cacheKey, ruleStr, 0);
      }
      const jsKinds: ExploreKind[] = isJsonArrayText(ruleStr)
        ? parseExploreKindsJson(ruleStr)
        : BookSource.parseTextRuleKinds(ruleStr);
      BookSource.exploreKindsMemory.set(cacheKey, jsKinds);
      return jsKinds;
    }
    if (isJsonArrayText(exploreUrl)) {
      try {
        return parseExploreKindsJson(exploreUrl);
      } catch (err) {
        // P2（Goal #183）：坏 JSON 发现规则——按源名归因记日志（不打印整段原文，jscrash 证据：
        // hcap2 21:06:53 Invalid URL format 时整段 JSON 进日志），回落上游 ERROR 项语义。
        const msg: string = err instanceof Error ? err.message : String(err);
        Logger.error('exploreKinds JSON 解析失败 [' + this.bookSourceName + ']: ' + msg.substring(0, 120));
        const errorKind = new ExploreKind();
        errorKind.title = 'ERROR:' + msg.substring(0, 120);
        return [errorKind];
      }
    }
    const kinds: ExploreKind[] = [];
    const rawSegments: string[] = exploreUrl.split(/(?:&&|\n)+/);
    // Java/Kotlin 的 split(limit = 0) 丢尾部空串，JS 的 split 保留；按 Kotlin 口径截掉尾部空段。
    let end: number = rawSegments.length;
    while (end > 0 && rawSegments[end - 1].length === 0) {
      end--;
    }
    for (let i = 0; i < end; i++) {
      const kindCfg: string[] = rawSegments[i].split('::');
      const kind: ExploreKind = new ExploreKind();
      kind.title = kindCfg.length > 0 ? kindCfg[0] : '';
      kind.url = kindCfg.length > 1 ? kindCfg[1] : null;
      kinds.push(kind);
    }
    return kinds;
  }

  /** 上游 BookSourceExtensions clearExploreKindsCache：aCache 等价（CacheManager 文件段）+ 内存缓存清除。 */
  clearExploreKindsCache(): void {
    CacheManager.delete(exploreKindsKey(this.bookSourceUrl, this.exploreUrl ?? ''));
    BookSource.exploreKindsMemory.clear();
  }

  /** 上游 SearchRule 等实体的默认值语义：URL 与名称是书源可用的最小条件 */
  isValid(): boolean {
    return this.bookSourceUrl.length > 0 && this.bookSourceName.length > 0;
  }

  /** 备份 JSON / 网络书源 JSON 的一行 → 模型；缺字段一律回落上游实体默认值 */
  static fromJson(raw: BookSourceJson): BookSource {
    const source = new BookSource();
    source.bookSourceUrl = textOf(raw.bookSourceUrl);
    source.bookSourceName = textOf(raw.bookSourceName);
    source.bookSourceGroup = nullableTextOf(raw.bookSourceGroup);
    source.bookSourceType = numberOr(raw.bookSourceType, 0);
    source.bookUrlPattern = nullableTextOf(raw.bookUrlPattern);
    source.customOrder = numberOr(raw.customOrder, 0);
    source.enabled = booleanOr(raw.enabled, true);
    source.enabledExplore = booleanOr(raw.enabledExplore, true);
    source.jsLib = nullableTextOf(raw.jsLib);
    // 上游是 Boolean?（默认 true）：缺字段 = 默认开；显式 null = 不启用
    source.enabledCookieJar = raw.enabledCookieJar === undefined ? true : raw.enabledCookieJar;
    source.concurrentRate = nullableTextOf(raw.concurrentRate);
    source.header = nullableTextOf(raw.header);
    source.loginUrl = nullableTextOf(raw.loginUrl);
    source.loginUi = nullableTextOf(raw.loginUi);
    source.loginCheckJs = nullableTextOf(raw.loginCheckJs);
    source.coverDecodeJs = nullableTextOf(raw.coverDecodeJs);
    source.bookSourceComment = nullableTextOf(raw.bookSourceComment);
    source.variableComment = nullableTextOf(raw.variableComment);
    source.lastUpdateTime = numberOr(raw.lastUpdateTime, 0);
    source.respondTime = numberOr(raw.respondTime, 180000);
    source.weight = numberOr(raw.weight, 0);
    source.exploreUrl = nullableTextOf(raw.exploreUrl);
    source.exploreScreen = nullableTextOf(raw.exploreScreen);
    if (raw.ruleExplore !== undefined && raw.ruleExplore !== null) {
      source.ruleExplore = ExploreRule.fromJson(raw.ruleExplore);
    }
    source.searchUrl = nullableTextOf(raw.searchUrl);
    if (raw.ruleSearch !== undefined && raw.ruleSearch !== null) {
      source.ruleSearch = SearchRule.fromJson(raw.ruleSearch);
    }
    if (raw.ruleBookInfo !== undefined && raw.ruleBookInfo !== null) {
      source.ruleBookInfo = BookInfoRule.fromJson(raw.ruleBookInfo);
    }
    if (raw.ruleToc !== undefined && raw.ruleToc !== null) {
      source.ruleToc = TocRule.fromJson(raw.ruleToc);
    }
    if (raw.ruleContent !== undefined && raw.ruleContent !== null) {
      source.ruleContent = ContentRule.fromJson(raw.ruleContent);
    }
    if (raw.ruleReview !== undefined && raw.ruleReview !== null) {
      source.ruleReview = ReviewRule.fromJson(raw.ruleReview);
    }
    source.eventListener = booleanOr(raw.eventListener, false);
    source.customButton = booleanOr(raw.customButton, false);
    source.homepageModules = nullableTextOf(raw.homepageModules);
    return source;
  }

  /**
   * bookSource.json 文本 → 模型数组。数组里的 null 元素跳过（别的实现可能写出来），
   * 其余行一律归一化；「URL / 名称为空」这类有效性判断留给调用方（见 isValid）。
   */
  static fromJsonArray(text: string): BookSource[] {
    const raw: (BookSourceJson | null)[] = JSON.parse(text) as (BookSourceJson | null)[];
    const list: BookSource[] = [];
    for (const item of raw) {
      if (item === undefined || item === null) {
        continue;
      }
      list.push(BookSource.fromJson(item));
    }
    return list;
  }

  /** 模型 → 上游 bookSource.json 的一行；字段顺序与 BookSource.kt 主构造一致 */
  static toJsonObject(source: BookSource): BookSourceJson {
    const json: BookSourceJson = {
      bookSourceUrl: source.bookSourceUrl,
      bookSourceName: source.bookSourceName,
      bookSourceGroup: optionalText(source.bookSourceGroup),
      bookSourceType: source.bookSourceType,
      bookUrlPattern: optionalText(source.bookUrlPattern),
      customOrder: source.customOrder,
      enabled: source.enabled,
      enabledExplore: source.enabledExplore,
      jsLib: optionalText(source.jsLib),
      enabledCookieJar: optionalTextBoolean(source.enabledCookieJar),
      concurrentRate: optionalText(source.concurrentRate),
      header: optionalText(source.header),
      loginUrl: optionalText(source.loginUrl),
      loginUi: optionalText(source.loginUi),
      loginCheckJs: optionalText(source.loginCheckJs),
      coverDecodeJs: optionalText(source.coverDecodeJs),
      bookSourceComment: optionalText(source.bookSourceComment),
      variableComment: optionalText(source.variableComment),
      lastUpdateTime: source.lastUpdateTime,
      respondTime: source.respondTime,
      weight: source.weight,
      exploreUrl: optionalText(source.exploreUrl),
      exploreScreen: optionalText(source.exploreScreen),
      ruleExplore: source.ruleExplore === null ? undefined : ExploreRule.toJsonObject(source.ruleExplore),
      searchUrl: optionalText(source.searchUrl),
      ruleSearch: source.ruleSearch === null ? undefined : SearchRule.toJsonObject(source.ruleSearch),
      ruleBookInfo: source.ruleBookInfo === null ? undefined : BookInfoRule.toJsonObject(source.ruleBookInfo),
      ruleToc: source.ruleToc === null ? undefined : TocRule.toJsonObject(source.ruleToc),
      ruleContent: source.ruleContent === null ? undefined : ContentRule.toJsonObject(source.ruleContent),
      ruleReview: source.ruleReview === null ? undefined : ReviewRule.toJsonObject(source.ruleReview),
      eventListener: source.eventListener,
      customButton: source.customButton,
      homepageModules: optionalText(source.homepageModules)
    };
    return json;
  }

  /** 模型 → 备份 / 导出的 JSON 文本（Gson 口径：null 字段不写） */
  static toJson(source: BookSource): string {
    return JSON.stringify(BookSource.toJsonObject(source));
  }

  /** 模型数组 → 备份 bookSource.json 文本；空数组输出 '[]'（导出侧据此跳过空文件） */
  static toJsonArray(list: BookSource[]): string {
    const items: BookSourceJson[] = [];
    for (const source of list) {
      items.push(BookSource.toJsonObject(source));
    }
    return JSON.stringify(items);
  }
}

/** 缺字段 / null → 空串（上游 String 非空默认值） */
function textOf(value: string | null | undefined): string {
  return value === undefined || value === null ? '' : value;
}

/** 缺字段 / null → null（上游 String? 默认值） */
function nullableTextOf(value: string | null | undefined): string | null {
  return value === undefined ? null : value;
}

/** 缺字段 / null → 默认值（上游 Int / Long 默认值） */
function numberOr(value: number | null | undefined, fallback: number): number {
  return value === undefined || value === null ? fallback : value;
}

/** 缺字段 / null → 默认值（上游 Boolean 默认值） */
function booleanOr(value: boolean | null | undefined, fallback: boolean): boolean {
  return value === undefined || value === null ? fallback : value;
}

/** null → undefined：交给 JSON.stringify 跳过该键，得到 Gson 的「不写 null」口径 */
function optionalText(value: string | null): string | undefined {
  return value === null ? undefined : value;
}

/** 同上，用于上游可空 Boolean 字段（enabledCookieJar） */
function optionalTextBoolean(value: boolean | null): boolean | undefined {
  return value === null ? undefined : value;
}

// ---------------- 分组 / 发现分类的模块级辅助（上游 help 与 utils 的对应物） ----------------

/**
 * 上游 constant/AppPattern.kt:39 val splitGroupRegex = Regex("[,;，；]")。
 * TODO(依赖缺失): 产品 constant/AppPattern.ets 目前只有 nameRegex / authorRegex / bookFileRegex /
 * archiveFileRegex（该文件不在本批写域），没有 splitGroupRegex；等补齐后删掉本常量、改 import。
 */
const SPLIT_GROUP_REGEX: RegExp = /[,;，；]/;

/** 上游 utils/StringExtensions.kt 的 String.splitNotBlank(regex)：先 split，再 trim，再丢空串 */
function splitGroupNames(text: string): string[] {
  const parts: string[] = text.split(SPLIT_GROUP_REGEX);
  const names: string[] = [];
  for (const part of parts) {
    const trimmed: string = part.trim();
    if (trimmed.length > 0) {
      names.push(trimmed);
    }
  }
  return names;
}

/** 上游 TextUtils.join(",", set)：Kotlin toHashSet() 是 LinkedHashSet，迭代顺序 = 插入顺序，本端 Set 一致 */
function joinGroupSet(groups: Set<string>): string {
  const names: string[] = [];
  groups.forEach((group: string) => {
    names.push(group);
  });
  return names.join(',');
}

/** 上游 utils/StringExtensions.kt:63 String?.isJsonArray()：trim 后以 [ 开头、] 结尾 */
function isJsonArrayText(text: string): boolean {
  const trimmed: string = text.trim();
  return trimmed.startsWith('[') && trimmed.endsWith(']');
}

/** 上游 help/source/BookSourceExtensions.kt:57 的 startsWith("<js>", true) || startsWith("@js:", true) */
function isJsRuleText(text: string): boolean {
  const lower: string = text.toLowerCase();
  return lower.startsWith('<js>') || lower.startsWith('@js:');
}

/** 取 JSON 对象里的字符串字段；缺失 / null → null（Gson 对缺失字段也是 null） */
function textField(raw: Record<string, Object>, key: string): string | null {
  const value: Object | undefined = raw[key];
  return value === undefined || value === null ? null : String(value);
}

/** 取 JSON 对象里的数字字段；缺失 / 非数字 → fallback */
function numberField(raw: Record<string, Object>, key: string, fallback: number): number {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  const parsed: number = Number(value);
  return Number.isNaN(parsed) ? fallback : parsed;
}

/**
 * 上游 exploreKinds 的 JSON 分支：GSON.fromJsonArray of ExploreKind。
 * 失败时按上游口径返回一个 ERROR 分类（title = "ERROR:" + 失败信息，url = 堆栈文本），不抛错 ——
 * 上游就是 runCatching 失败后把 ExploreKind("ERROR:" + localizedMessage, stackTraceToString()) 加进列表。
 */
function parseExploreKindsJson(text: string): ExploreKind[] {
  try {
    const rawList: Object[] = JSON.parse(text) as Object[];
    if (!Array.isArray(rawList)) {
      throw new Error('不是 JSON 数组');
    }
    const kinds: ExploreKind[] = [];
    for (const item of rawList) {
      if (item === null || item === undefined) {
        continue;
      }
      kinds.push(exploreKindFromJson(item as Record<string, Object>));
    }
    return kinds;
  } catch (err) {
    const detail: string = err instanceof Error ? err.message : String(err);
    const stackText: string = err instanceof Error && err.stack !== undefined ? err.stack : '';
    const fallback: ExploreKind = new ExploreKind();
    fallback.title = 'ERROR:' + detail;
    fallback.url = stackText;
    return [fallback];
  }
}

/**
 * 上游 ExploreKind 的 Gson 反序列化（字段名与 ExploreKind.kt 一致）。
 * 已知形态差异：ExploreKind.type 在本端是非空 string（上游 Gson 对缺失字段会给 null），
 * 这里回落 ExploreKindType.url（= Kotlin 默认值），不把 null 塞进非空字段。
 */
function exploreKindFromJson(raw: Record<string, Object>): ExploreKind {
  const kind: ExploreKind = new ExploreKind();
  const title: string | null = textField(raw, 'title');
  kind.title = title === null ? '' : title;
  const url: string | null = textField(raw, 'url');
  if (url !== null) {
    kind.url = url;
  }
  const type: string | null = textField(raw, 'type');
  if (type !== null) {
    kind.type = type;
  }
  const action: string | null = textField(raw, 'action');
  if (action !== null) {
    kind.action = action;
  }
  const defaultText: string | null = textField(raw, 'default');
  if (defaultText !== null) {
    kind.default = defaultText;
  }
  const viewName: string | null = textField(raw, 'viewName');
  if (viewName !== null) {
    kind.viewName = viewName;
  }
  const charsValue: Object | undefined = raw['chars'];
  if (charsValue !== undefined && charsValue !== null && Array.isArray(charsValue)) {
    const chars: Array<string | null> = [];
    for (const item of charsValue as Object[]) {
      chars.push(item === null || item === undefined ? null : String(item));
    }
    kind.chars = chars;
  }
  const styleValue: Object | undefined = raw['style'];
  if (styleValue !== undefined && styleValue !== null) {
    kind.style = flexChildStyleFromJson(styleValue as Record<string, Object>);
  }
  return kind;
}

/** 上游 FlexChildStyle 的 Gson 反序列化（6 个字段，字段名就是 Gson 键名） */
function flexChildStyleFromJson(raw: Record<string, Object>): FlexChildStyle {
  const style: FlexChildStyle = new FlexChildStyle();
  style.layout_flexGrow = numberField(raw, 'layout_flexGrow', style.layout_flexGrow);
  style.layout_flexShrink = numberField(raw, 'layout_flexShrink', style.layout_flexShrink);
  const alignSelf: string | null = textField(raw, 'layout_alignSelf');
  if (alignSelf !== null) {
    style.layout_alignSelf = alignSelf;
  }
  style.layout_flexBasisPercent = numberField(raw, 'layout_flexBasisPercent', style.layout_flexBasisPercent);
  const wrapBefore: Object | undefined = raw['layout_wrapBefore'];
  if (wrapBefore === true || wrapBefore === false) {
    style.layout_wrapBefore = wrapBefore as boolean;
  }
  const justifySelf: string | null = textField(raw, 'layout_justifySelf');
  if (justifySelf !== null) {
    style.layout_justifySelf = justifySelf;
  }
  return style;
}
