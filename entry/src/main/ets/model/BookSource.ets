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
 *  3. 上游的运行时辅助（Parcelable、temporaryVariable、getTag / getKey、getSearchRule 等懒创建）
 *     没有搬：数据层与导入导出只用持久化字段；懒创建会写回实体，属于抓取侧语义，等抓取适配层
 *     落地时再加，避免这里先造一份没人用的可变状态。
 *
 * 注意：规则 JSON 列里「字段缺失」与「字段为 null」等价（都表示该规则项没有配置）；Gson 不写
 * null 字段，所以真实备份与真实列里绝大多数字段是缺失而不是 null。
 */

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

  static parse(text: string | null): TocRule | null {
    if (text === null || text.length === 0) {
      return null;
    }
    try {
      return TocRule.fromJson(JSON.parse(text) as TocRuleJson);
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
