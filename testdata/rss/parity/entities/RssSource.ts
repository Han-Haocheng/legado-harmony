/**
 * RssSource — 上游 data/entities/RssSource.kt（214 行）逐字段复刻（字段名、顺序、默认值 + 辅助方法）。
 * Room 表 rssSources；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 *
 * 平台边界：
 *  1. Room 注解（@Entity/@PrimaryKey/@ColumnInfo）与 Parcelable 不搬：建表语句在 AppDatabaseSchema.ets，
 *     实体只承载字段；@ColumnInfo(defaultValue=...) 直接落成字段初值。
 *  2. 上游 BaseSource 接口的 Rhino 入口（JS 里可写 source 对象）不搬；平台边界在 service/jsengine。
 *  3. TextUtils.join 换成 Array.join（都与上游一样按逗号连接去重后的分组集合）。
 *  4. sourceGroup 的切分正则照抄上游 AppPattern.splitGroupRegex = "[\s,;，；]+"
 *     （constant/AppPattern.ets 目前只抽了 imgPattern，分组口径与 BookSourceRepositoryImpl 一样在本文件内联）。
 */

/** 上游 AppPattern.splitGroupRegex 的等价物 */
const SPLIT_GROUP_REGEX: RegExp = /[\s,;，；]+/;

/**
 * 下游 RSS 与页面共用的「按空白/逗号/分号切分并丢弃空项」：上游 utils.splitNotBlank。
 * 本文件内联一份，避免为一个两行函数新建依赖（与 BookSourceRepositoryImpl 的分组口径一致）。
 */
function splitNotBlank(text: string, pattern: RegExp): string[] {
  const parts: string[] = text.split(pattern);
  const out: string[] = [];
  for (let i = 0; i < parts.length; i++) {
    const item: string = parts[i].trim();
    if (item.length > 0) {
      out.push(item);
    }
  }
  return out;
}

export class RssSource {
  /** 地址，包括 http/https（主键） */
  sourceUrl: string = '';
  /** 名称 */
  sourceName: string = '';
  /** 图标 */
  sourceIcon: string = '';
  /** 分组 */
  sourceGroup: string | null = null;
  /** 注释 */
  sourceComment: string | null = null;
  /** 是否启用 */
  enabled: boolean = true;
  /** 自定义变量说明 */
  variableComment: string | null = null;
  /** js 库 */
  jsLib: string | null = null;
  /** 启用 okhttp CookieJar 自动保存每次请求的 cookie */
  enabledCookieJar: boolean | null = true;
  /** 并发率 */
  concurrentRate: string | null = null;
  /** 请求头 */
  header: string | null = null;
  /** 登录地址 */
  loginUrl: string | null = null;
  /** 登录 Ui */
  loginUi: string | null = null;
  /** 登录检测 js */
  loginCheckJs: string | null = null;
  /** 封面解密 js */
  coverDecodeJs: string | null = null;
  /** 分类 Url */
  sortUrl: string | null = null;
  /** 是否单 url 源 */
  singleUrl: boolean = false;
  /** 列表样式，0,1,2（0 列表 / 1 大卡片 / 2 网格 / 3 瀑布流由 UI 侧解释） */
  articleStyle: number = 0;
  /** 列表规则 */
  ruleArticles: string | null = null;
  /** 下一页规则 */
  ruleNextPage: string | null = null;
  /** 标题规则 */
  ruleTitle: string | null = null;
  /** 发布日期规则 */
  rulePubDate: string | null = null;
  /** 描述规则 */
  ruleDescription: string | null = null;
  /** 图片规则 */
  ruleImage: string | null = null;
  /** 链接规则 */
  ruleLink: string | null = null;
  /** 正文规则 */
  ruleContent: string | null = null;
  /** 正文 url 白名单 */
  contentWhitelist: string | null = null;
  /** 正文 url 黑名单 */
  contentBlacklist: string | null = null;
  /**
   * 跳转 url 拦截:
   * js, 返回 true 拦截, js 变量 url, 可以通过 js 打开 url, 比如调用阅读搜索, 添加书架等,
   * 简化规则写法, 不用 webView js 注入
   */
  shouldOverrideUrlLoading: string | null = null;
  /** webView 样式 */
  style: string | null = null;
  /** 是否启用 js */
  enableJs: boolean = true;
  /** 是否带 baseUrl 加载 */
  loadWithBaseUrl: boolean = true;
  /** 注入 js */
  injectJs: string | null = null;
  /** 提前预注入 js */
  preloadJs: string | null = null;
  /** web 形式起始页 */
  startHtml: string | null = null;
  startStyle: string | null = null;
  startJs: string | null = null;
  /** 是否输出 web 网页日志 */
  showWebLog: boolean = false;
  /** 最后更新时间，用于排序 */
  lastUpdateTime: number = 0;
  /** 手动排序编号 */
  customOrder: number = 0;
  /** 类型 0 网页，1 图片，2 视频 */
  type: number = 0;
  /** 是否启用预加载 */
  preload: boolean = false;
  /** 是否优先加载缓存 */
  cacheFirst: boolean = false;
  /** 搜索 url */
  searchUrl: string | null = null;
  /** 用户控制的重定向 */
  redirectPolicy: string = 'ASK_CROSS_ORIGIN';

  /** 上游 BaseSource.getTag()：调试/日志标签用源名 */
  getTag(): string {
    return this.sourceName;
  }

  /** 上游 BaseSource.getKey()：唯一键用地址 */
  getKey(): string {
    return this.sourceUrl;
  }

  /** 上游 equals(other: Any?)：仅按 sourceUrl 判定（Room 主键语义） */
  equals(other: RssSource | null): boolean {
    if (other === null || other === undefined) {
      return false;
    }
    return other.sourceUrl === this.sourceUrl;
  }

  /** 上游 hashCode() = sourceUrl.hashCode() */
  hashCode(): number {
    let hash: number = 0;
    for (let i = 0; i < this.sourceUrl.length; i++) {
      hash = (hash * 31 + this.sourceUrl.charCodeAt(i)) | 0;
    }
    return hash;
  }

  /** 上游 equal(source)：导入比对用，字段逐个比较；null 与空串等价 */
  equal(source: RssSource): boolean {
    return RssSource.equalText(this.sourceUrl, source.sourceUrl)
      && RssSource.equalText(this.sourceName, source.sourceName)
      && RssSource.equalText(this.sourceIcon, source.sourceIcon)
      && this.enabled === source.enabled
      && RssSource.equalText(this.sourceGroup, source.sourceGroup)
      && this.enabledCookieJar === source.enabledCookieJar
      && RssSource.equalText(this.sourceComment, source.sourceComment)
      && RssSource.equalText(this.concurrentRate, source.concurrentRate)
      && RssSource.equalText(this.header, source.header)
      && RssSource.equalText(this.loginUrl, source.loginUrl)
      && RssSource.equalText(this.loginUi, source.loginUi)
      && RssSource.equalText(this.loginCheckJs, source.loginCheckJs)
      && RssSource.equalText(this.coverDecodeJs, source.coverDecodeJs)
      && RssSource.equalText(this.sortUrl, source.sortUrl)
      && this.singleUrl === source.singleUrl
      && this.articleStyle === source.articleStyle
      && RssSource.equalText(this.ruleArticles, source.ruleArticles)
      && RssSource.equalText(this.ruleNextPage, source.ruleNextPage)
      && RssSource.equalText(this.ruleTitle, source.ruleTitle)
      && RssSource.equalText(this.rulePubDate, source.rulePubDate)
      && RssSource.equalText(this.ruleDescription, source.ruleDescription)
      && RssSource.equalText(this.ruleLink, source.ruleLink)
      && RssSource.equalText(this.ruleContent, source.ruleContent)
      && this.enableJs === source.enableJs
      && this.loadWithBaseUrl === source.loadWithBaseUrl
      && RssSource.equalText(this.variableComment, source.variableComment)
      && RssSource.equalText(this.style, source.style)
      && RssSource.equalText(this.injectJs, source.injectJs)
      && RssSource.equalText(this.preloadJs, source.preloadJs)
      && RssSource.equalText(this.startHtml, source.startHtml)
      && RssSource.equalText(this.startStyle, source.startStyle)
      && RssSource.equalText(this.startJs, source.startJs)
      && this.showWebLog === source.showWebLog
      && this.type === source.type
      && this.preload === source.preload
      && this.cacheFirst === source.cacheFirst
      && RssSource.equalText(this.searchUrl, source.searchUrl);
  }

  /** 上游 private fun equal(a: String?, b: String?)：a==b 或两者都为空 */
  private static equalText(a: string | null, b: string | null): boolean {
    if (a === b) {
      return true;
    }
    return (a === null || a.length === 0) && (b === null || b.length === 0);
  }

  /** 上游 getDisplayNameGroup()：有分组时拼成 "名称 (分组)" */
  getDisplayNameGroup(): string {
    if (this.sourceGroup === null || this.sourceGroup.trim().length === 0) {
      return this.sourceName;
    }
    return this.sourceName + ' (' + this.sourceGroup + ')';
  }

  /** 上游 addGroup()：把 groups 合并进 sourceGroup（去重后按逗号连接） */
  addGroup(groups: string): RssSource {
    const current: string | null = this.sourceGroup;
    if (current !== null && !current.startsWith(' ')) {
      const set: Set<string> = new Set<string>(splitNotBlank(current, SPLIT_GROUP_REGEX));
      const added: string[] = splitNotBlank(groups, SPLIT_GROUP_REGEX);
      for (let i = 0; i < added.length; i++) {
        set.add(added[i]);
      }
      this.sourceGroup = Array.from(set).join(',');
    }
    if (this.sourceGroup === null || this.sourceGroup.trim().length === 0) {
      this.sourceGroup = groups;
    }
    return this;
  }

  /** 上游 removeGroup()：从 sourceGroup 里移除 groups */
  removeGroup(groups: string): RssSource {
    const current: string | null = this.sourceGroup;
    if (current !== null && !current.startsWith(' ')) {
      const set: Set<string> = new Set<string>(splitNotBlank(current, SPLIT_GROUP_REGEX));
      const removed: string[] = splitNotBlank(groups, SPLIT_GROUP_REGEX);
      for (let i = 0; i < removed.length; i++) {
        set.delete(removed[i]);
      }
      this.sourceGroup = Array.from(set).join(',');
    }
    return this;
  }

  /** 上游 getDisplayVariableComment(otherComment)：变量说明为空时退回 otherComment */
  getDisplayVariableComment(otherComment: string): string {
    if (this.variableComment === null || this.variableComment.trim().length === 0) {
      return otherComment;
    }
    return this.variableComment + '\n' + otherComment;
  }
}
