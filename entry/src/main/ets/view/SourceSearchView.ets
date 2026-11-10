import { BookSource, SearchRule } from '../data/entities/BookSource';
import { Book } from '../data/entities/Book';
import { BookType } from '../constant/BookType';
import { AppServices } from '../service/AppServices';
import { UnsupportedRuleModeException } from '../model/analyzeRule/AnalyzeRule';
import { BookInfo, SearchBook, SourceScheduler } from '../service/source/schedule/SourceScheduler';
import { Logger } from '../utils/AppLog';
import { AppTheme, ThemeColors } from './Theme';

/**
 * 在线搜书页（规格 harmony/docs/UI-SPEC-BOOKSOURCE.md §7 S5 的鸿蒙落地）。
 *
 * 与上游 SearchScreen 的差异（都是本端能力边界，不是遗漏）：
 *  - 结果只按**书名**聚合（上游 SearchViewModel.mergeSearchResults 的键是 name+author）：
 *    同一本书在不同源的命中合成一组，组内展示去重后的源数量；首源用于取详情。
 *  - 不做按源分组布局、分页「加载更多」、内容质量检测、来源展开弹层（规格 §7 里的占位项，
 *    依赖未落地的在线搜索进度 / 抓正文链路）。
 *  - 不做「已加入书架」角标：加入书架前用 queryByUrl 挡住重复写入，避免 INSERT OR REPLACE
 *    把已有阅读进度冲掉。
 *
 * 并发：每源一个 SourceScheduler.search Promise，交给 Promise.allSettled 统一等待；
 * 单个 Promise 内部已把异常折成 SourceOutcome.failure，所以某一源出错不会影响其它源，
 * 失败源在结果区汇总成「N 个源失败」可展开看原因。
 *
 * JS 规则：现在没有 JS 引擎，命中 @js: / <js> / @webjs: 的源会抛
 * UnsupportedRuleModeException。选源列表对「搜索阶段一定会求值的规则」做静态预检并打
 * 「JS 规则」标；失败面板 / 详情弹层按异常类型给出「该源使用 JS 规则，当前版本不支持」，
 * 不退化成通用错误文案。
 */

/** 顶栏高度，与书源管理页保持一致 */
const TOP_BAR_HEIGHT: number = 52;
/** 搜索历史条数上限（仅内存，应用重启清空） */
const HISTORY_LIMIT: number = 20;
/** 详情阶段跨源重试上限：组内前 3 个源都拿不到详情就按失败处理 */
const DETAIL_SOURCE_TRIES: number = 3;
/** 单源失败原因展示长度上限 */
const MAX_ERROR_TEXT: number = 140;
/** 无封面时的色块候选，与书架一致 */
const COVER_COLORS: string[] = ['#C0633F', '#4A7C8C', '#7A6BAE', '#5C8C5C', '#B2833F', '#A3556E'];
/** 失败 / JS 规则的提示色 */
const NOTICE_COLOR: string = '#B2833F';

/** 一个书源的一次搜索结局（成功或失败）；失败原因单独存，供「N 个源失败」面板展开 */
class SourceOutcome {
  source: BookSource = new BookSource();
  sourceUrl: string = '';
  sourceName: string = '';
  books: SearchBook[] = [];
  /** 失败原因；空串表示这个源搜成功了 */
  failure: string = '';

  success(): boolean {
    return this.failure.length === 0;
  }
}

/** 组内一条命中：哪个书源 + 该书源返回的搜索项（详情 / 加架要用书源规则） */
class SearchHit {
  source: BookSource = new BookSource();
  book: SearchBook = new SearchBook();
}

/**
 * 按书名聚合后的一组。
 * 只放普通字段：组件里不依赖任何类方法，@State / @Prop 的深拷贝也不会丢原型。
 */
class SearchGroup {
  name: string = '';
  author: string = '';
  lastChapter: string = '';
  intro: string = '';
  coverUrl: string = '';
  kind: string = '';
  wordCount: string = '';
  /** 组内全部命中（第一项是详情 / 加架的主源） */
  hits: SearchHit[] = [];
}

/**
 * 搜索历史：模块级内存，页面反复进出仍保留，应用重启清空（任务要求「内存即可」）。
 * 不落库、不进 PersistentStorage。
 */
class SearchHistoryStore {
  private static items: string[] = [];

  static all(): string[] {
    return SearchHistoryStore.items.slice();
  }

  /** 置顶去重并截断，返回新数组（组件直接赋给 @State 触发刷新） */
  static push(keyword: string): string[] {
    const next: string[] = [keyword];
    for (const item of SearchHistoryStore.items) {
      if (item !== keyword && next.length < HISTORY_LIMIT) {
        next.push(item);
      }
    }
    SearchHistoryStore.items = next;
    return next.slice();
  }

  static remove(keyword: string): string[] {
    const next: string[] = [];
    for (const item of SearchHistoryStore.items) {
      if (item !== keyword) {
        next.push(item);
      }
    }
    SearchHistoryStore.items = next;
    return next.slice();
  }

  static clear(): void {
    SearchHistoryStore.items = [];
  }
}

/** 源名：空则退回 URL，再空给占位，避免出现空行 */
function sourceLabel(source: BookSource): string {
  const name: string = source.bookSourceName.trim();
  if (name.length > 0) {
    return name;
  }
  const url: string = source.bookSourceUrl.trim();
  if (url.length > 0) {
    return url;
  }
  return '未命名书源';
}

/** 源分组：上游 nullable，这里统一归一到「未分组」 */
function sourceGroupLabel(source: BookSource): string {
  const group: string = (source.bookSourceGroup ?? '').trim();
  return group.length > 0 ? group : '未分组';
}

/** 组内去重后的源名列表 */
function groupSourceNames(group: SearchGroup): string[] {
  const names: string[] = [];
  for (const hit of group.hits) {
    const label: string = sourceLabel(hit.source);
    if (names.indexOf(label) < 0) {
      names.push(label);
    }
  }
  return names;
}

/** 组内去重后的源数量（同一源重复命中不重复计数） */
function groupSourceCount(group: SearchGroup): number {
  return groupSourceNames(group).length;
}

/** 结果行的源描述：单源直接给名字，多源给「A 等 N 个源」 */
function groupSourceText(group: SearchGroup): string {
  const names: string[] = groupSourceNames(group);
  if (names.length === 0) {
    return '';
  }
  if (names.length === 1) {
    return names[0];
  }
  return names[0] + ' 等 ' + names.length.toString() + ' 个源';
}

/** 详情弹层里的全量源列表（最多列 3 个，其余折叠成数量） */
function groupAllSourceText(group: SearchGroup): string {
  const names: string[] = groupSourceNames(group);
  let text: string = '';
  const limit: number = 3;
  for (let i = 0; i < names.length && i < limit; i++) {
    text = i === 0 ? names[i] : text + '、' + names[i];
  }
  if (names.length > limit) {
    text = text + ' 等 ' + names.length.toString() + ' 个源';
  }
  return text;
}

/**
 * 失败原因文案。UnsupportedRuleModeException 单独成句，不要混进通用错误：
 * 现在没有 JS 引擎，用户需要知道是「规则类型不支持」而不是「网站挂了」。
 */
function failureText(error: Error): string {
  if (error instanceof UnsupportedRuleModeException) {
    return error.mode === 'XPath'
      ? '该源使用 XPath 规则，当前版本不支持'
      : '该源使用 JS 规则，当前版本不支持';
  }
  const message: string = error.message.length > 0 ? error.message : error.name;
  return message.length > MAX_ERROR_TEXT ? message.substring(0, MAX_ERROR_TEXT) + '…' : message;
}

/** 规则里是否出现 JS 标记（保守判定：只认上游的 @js: / <js> / @webjs: 三种写法） */
function hasJsMarker(text: string): boolean {
  if (text.length === 0) {
    return false;
  }
  const lower: string = text.toLowerCase();
  return lower.indexOf('@js:') >= 0 || lower.indexOf('<js') >= 0 || lower.indexOf('@webjs:') >= 0;
}

/**
 * 预检「搜索阶段一定会求值的规则」里是否有 JS。
 * 只用来在选源列表提前打标；判定失败与否仍以运行期的 UnsupportedRuleModeException 为准。
 */
function searchUsesJsRule(source: BookSource): boolean {
  if (hasJsMarker(source.searchUrl ?? '')) {
    return true;
  }
  if (hasJsMarker(source.header ?? '')) {
    return true;
  }
  const rule: SearchRule | null = source.ruleSearch;
  if (rule === null) {
    return false;
  }
  const fields: (string | null)[] = [
    rule.bookList, rule.name, rule.author, rule.bookUrl, rule.coverUrl,
    rule.intro, rule.kind, rule.lastChapter, rule.wordCount
  ];
  for (const field of fields) {
    if (hasJsMarker(field ?? '')) {
      return true;
    }
  }
  return false;
}

/** 书源类型 → 书籍类型位（对齐上游 BookSource.getBookType） */
function bookTypeOf(sourceType: number): number {
  if (sourceType === 1) {
    return BookType.audio;
  }
  if (sourceType === 2) {
    return BookType.image;
  }
  if (sourceType === 3) {
    return BookType.text | BookType.webFile;
  }
  if (sourceType === 4) {
    return BookType.video;
  }
  return BookType.text;
}

/** 空串落库要写 NULL，避免列表里出现空标签 */
function emptyToNull(text: string): string | null {
  const trimmed: string = text.trim();
  return trimmed.length > 0 ? trimmed : null;
}

/** 无封面色块：按书名散列，保证同一本书颜色稳定 */
function coverColorOf(name: string): string {
  let hash: number = 0;
  for (let i = 0; i < name.length; i++) {
    hash = hash * 31 + name.charCodeAt(i);
  }
  return COVER_COLORS[Math.abs(hash) % COVER_COLORS.length];
}

/** 封面占位首字 */
function initialOfName(name: string): string {
  return name.length > 0 ? name.substring(0, 1) : '书';
}

/**
 * 把一条命中并进聚合结果。键是书名（trim + 忽略大小写）：任务要求按书名聚合，
 * 上游是 name+author，这里按规格收敛；组内空字段从后续命中里补齐，方便列表一次渲染。
 */
function mergeHit(groups: SearchGroup[], indexOf: Map<string, number>,
  source: BookSource, book: SearchBook): void {
  const name: string = book.name.trim();
  if (name.length === 0) {
    return;
  }
  const key: string = name.toLowerCase();
  const existing: number | undefined = indexOf.get(key);
  const hit: SearchHit = new SearchHit();
  hit.source = source;
  hit.book = book;
  if (existing !== undefined) {
    const group: SearchGroup = groups[existing];
    group.hits.push(hit);
    if (group.coverUrl.length === 0 && book.coverUrl.length > 0) {
      group.coverUrl = book.coverUrl;
    }
    if (group.author.length === 0 && book.author.trim().length > 0) {
      group.author = book.author.trim();
    }
    if (group.lastChapter.length === 0 && book.lastChapter.trim().length > 0) {
      group.lastChapter = book.lastChapter.trim();
    }
    if (group.intro.length === 0 && book.intro.length > 0) {
      group.intro = book.intro;
    }
    if (group.kind.length === 0 && book.kind.length > 0) {
      group.kind = book.kind;
    }
    if (group.wordCount.length === 0 && book.wordCount.length > 0) {
      group.wordCount = book.wordCount;
    }
    return;
  }
  const group: SearchGroup = new SearchGroup();
  group.name = name;
  group.author = book.author.trim();
  group.lastChapter = book.lastChapter.trim();
  group.intro = book.intro;
  group.coverUrl = book.coverUrl;
  group.kind = book.kind;
  group.wordCount = book.wordCount;
  group.hits.push(hit);
  indexOf.set(key, groups.length);
  groups.push(group);
}

/** 排序优先级：书名/作者全等 → 分类命中 → 书名/作者包含 → 其它；同档按源数量降序 */
function groupRank(group: SearchGroup, keyword: string): number {
  const key: string = keyword.toLowerCase();
  const name: string = group.name.toLowerCase();
  const author: string = group.author.toLowerCase();
  if ((name.length > 0 && name === key) || (author.length > 0 && author === key)) {
    return 0;
  }
  if (group.kind.toLowerCase().indexOf(key) >= 0) {
    return 1;
  }
  if ((name.length > 0 && name.indexOf(key) >= 0) || (author.length > 0 && author.indexOf(key) >= 0)) {
    return 2;
  }
  return 3;
}

function sortGroups(groups: SearchGroup[], keyword: string): void {
  groups.sort((left: SearchGroup, right: SearchGroup) => {
    const rankDiff: number = groupRank(left, keyword) - groupRank(right, keyword);
    if (rankDiff !== 0) {
      return rankDiff;
    }
    return groupSourceCount(right) - groupSourceCount(left);
  });
}

/**
 * 搜书页（全屏）。数据全部由本组件通过 AppServices + SourceScheduler 取，
 * 宿主只传主题与两个回调（返回 / 加入书架成功），避免 @Prop 深拷贝带来的原型问题。
 */
@Component
export struct SourceSearchView {
  /** 跟随应用阅读主题 */
  @Prop theme: number;
  onBack: () => void = () => {};
  /** 加入书架成功：宿主负责回书架、刷新并 toast */
  onAdded: (bookName: string) => void = () => {};

  @State keyword: string = '';
  /** 已提交的关键字（结果区标题 / 搜索中提示用，输入框后续编辑不影响它） */
  @State committedKeyword: string = '';
  @State enabledSources: BookSource[] = [];
  /** 已选源 URL；空数组 = 全部启用的书源（默认范围） */
  @State selectedUrls: string[] = [];
  @State scopeSheetVisible: boolean = false;
  @State scopeFilter: string = '';
  /** 选源弹层的草稿，点「确定」才写回 selectedUrls */
  @State draftUrls: string[] = [];
  @State searching: boolean = false;
  /** 提交过搜索（区分「空状态」与「无结果」） */
  @State searched: boolean = false;
  @State processedSources: number = 0;
  @State totalSources: number = 0;
  @State succeededSources: number = 0;
  @State groups: SearchGroup[] = [];
  @State failures: SourceOutcome[] = [];
  @State failExpanded: boolean = false;
  @State history: string[] = [];
  /** 加载失败的封面 URL：失败后改渲染色块占位，避免反复请求 */
  @State failedCovers: string[] = [];

  @State detailVisible: boolean = false;
  @State detailLoading: boolean = false;
  @State detailError: string = '';
  @State detailName: string = '';
  @State detailAuthor: string = '';
  @State detailIntro: string = '';
  @State detailCover: string = '';
  @State detailKind: string = '';
  @State detailWordCount: string = '';
  @State detailLastChapter: string = '';
  @State detailSourceName: string = '';
  @State detailSourceList: string = '';
  @State detailCoverFailed: boolean = false;
  @State adding: boolean = false;

  /** 一个页面一个 scheduler：HttpFetcher 的 4 并发槽在实例内共享 */
  private scheduler: SourceScheduler = new SourceScheduler();
  /** 搜索批次号：新搜索 / 离开页面都会 +1，旧批次回来直接丢弃 */
  private searchToken: number = 0;
  /** 详情批次号：换一组结果后，上一组还在飞的 bookInfo 不许回写 */
  private detailToken: number = 0;
  private leaving: boolean = false;
  /** 详情弹层当前的源与地址（加架时写 books 表用） */
  private detailSourceUrl: string = '';
  private detailBookUrl: string = '';
  private detailTocUrl: string = '';
  private detailSourceType: number = 0;
  private detailSourceOrder: number = 0;

  aboutToAppear(): void {
    this.history = SearchHistoryStore.all();
    this.loadSources();
  }

  aboutToDisappear(): void {
    this.leaving = true;
    this.searchToken = this.searchToken + 1;
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private async loadSources(): Promise<void> {
    try {
      const list: BookSource[] = await AppServices.bookSources.queryEnabled();
      this.enabledSources = list;
      // 已选源可能被停用 / 删除：剔除失效项，避免「已选 N 个」但实际一个都没搜
      if (this.selectedUrls.length > 0) {
        const valid: string[] = [];
        for (const url of this.selectedUrls) {
          for (const source of list) {
            if (source.bookSourceUrl === url) {
              valid.push(url);
              break;
            }
          }
        }
        this.selectedUrls = valid;
      }
    } catch (err) {
      Logger.error('load enabled book sources failed: ' + (err as Error).message);
      this.toast('书源加载失败');
    }
  }

  /** 本次搜索实际参与的书源：未选 = 全部启用的源 */
  private scopeSources(): BookSource[] {
    if (this.selectedUrls.length === 0) {
      return this.enabledSources;
    }
    const chosen: Set<string> = new Set<string>();
    for (const url of this.selectedUrls) {
      chosen.add(url);
    }
    const result: BookSource[] = [];
    for (const source of this.enabledSources) {
      if (chosen.has(source.bookSourceUrl)) {
        result.push(source);
      }
    }
    return result;
  }

  private scopeLabel(): string {
    if (this.selectedUrls.length === 0) {
      return '全部启用的书源（' + this.enabledSources.length.toString() + ' 个）';
    }
    return '已选 ' + this.selectedUrls.length.toString() + ' 个书源';
  }

  private openScope(): void {
    if (this.enabledSources.length === 0) {
      this.toast('还没有启用的书源');
      return;
    }
    this.draftUrls = this.selectedUrls.slice();
    this.scopeFilter = '';
    this.scopeSheetVisible = true;
  }

  private confirmScope(): void {
    this.selectedUrls = this.draftUrls.slice();
    this.scopeSheetVisible = false;
  }

  private isDraftSelected(url: string): boolean {
    return this.draftUrls.indexOf(url) >= 0;
  }

  private toggleDraft(url: string): void {
    const next: string[] = [];
    let removed: boolean = false;
    for (const item of this.draftUrls) {
      if (item === url) {
        removed = true;
      } else {
        next.push(item);
      }
    }
    if (!removed) {
      next.push(url);
    }
    this.draftUrls = next;
  }

  private filteredScopeSources(): BookSource[] {
    const filter: string = this.scopeFilter.trim().toLowerCase();
    if (filter.length === 0) {
      return this.enabledSources;
    }
    const result: BookSource[] = [];
    for (const source of this.enabledSources) {
      const name: string = sourceLabel(source).toLowerCase();
      const group: string = sourceGroupLabel(source).toLowerCase();
      const url: string = source.bookSourceUrl.toLowerCase();
      if (name.indexOf(filter) >= 0 || group.indexOf(filter) >= 0 || url.indexOf(filter) >= 0) {
        result.push(source);
      }
    }
    return result;
  }

  private pushHistory(keyword: string): void {
    this.history = SearchHistoryStore.push(keyword);
  }

  private removeHistory(keyword: string): void {
    this.history = SearchHistoryStore.remove(keyword);
  }

  private confirmClearHistory(): void {
    const params: AlertDialogParamWithButtons = {
      title: '清空搜索历史',
      message: '只会清掉本机内存里的搜索历史，不影响书源与书架。',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '清空',
        fontColor: '#D33A3A',
        action: () => {
          SearchHistoryStore.clear();
          this.history = [];
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  /** 搜索按钮 / 键盘搜索键共用的入口 */
  private submitSearch(): void {
    if (this.searching) {
      return;
    }
    const key: string = this.keyword.trim();
    if (key.length === 0) {
      this.toast('请输入搜索关键字');
      return;
    }
    this.pushHistory(key);
    this.startSearch(key);
  }

  /**
   * 并发搜索：每源一个 Promise，Promise.allSettled 统一等待；
   * 单源失败已折成 SourceOutcome.failure，不会中断其它源。
   */
  private async startSearch(keyword: string): Promise<void> {
    const sources: BookSource[] = this.scopeSources();
    if (sources.length === 0) {
      this.toast('没有可用的书源，请先在书源管理里启用');
      return;
    }
    this.searchToken = this.searchToken + 1;
    const token: number = this.searchToken;
    this.committedKeyword = keyword;
    this.searched = true;
    this.searching = true;
    this.groups = [];
    this.failures = [];
    this.failExpanded = false;
    this.failedCovers = [];
    this.processedSources = 0;
    this.succeededSources = 0;
    this.totalSources = sources.length;
    try {
      const tasks: Promise<SourceOutcome>[] = [];
      for (const source of sources) {
        tasks.push(this.searchOne(source, keyword, token));
      }
      const settled = await Promise.allSettled(tasks);
      if (this.leaving || token !== this.searchToken) {
        return;
      }
      const groups: SearchGroup[] = [];
      const indexOf: Map<string, number> = new Map<string, number>();
      const failures: SourceOutcome[] = [];
      let succeeded: number = 0;
      for (let i = 0; i < settled.length; i++) {
        const item = settled[i];
        if (item.status === 'fulfilled') {
          const outcome: SourceOutcome = item.value;
          if (!outcome.success()) {
            failures.push(outcome);
            continue;
          }
          succeeded = succeeded + 1;
          for (const book of outcome.books) {
            mergeHit(groups, indexOf, outcome.source, book);
          }
        } else {
          // searchOne 自己兜住了全部异常，这里只是框架级兜底（不会读到 reject 原因）
          const source: BookSource = sources[i];
          const outcome: SourceOutcome = new SourceOutcome();
          outcome.source = source;
          outcome.sourceUrl = source.bookSourceUrl;
          outcome.sourceName = sourceLabel(source);
          outcome.failure = '搜索请求异常终止';
          failures.push(outcome);
        }
      }
      sortGroups(groups, keyword);
      this.groups = groups;
      this.failures = failures;
      this.succeededSources = succeeded;
      this.failExpanded = failures.length > 0 && groups.length === 0;
    } catch (err) {
      Logger.error('online search failed: ' + (err as Error).message);
      this.toast('搜索失败');
    } finally {
      if (!this.leaving && token === this.searchToken) {
        this.searching = false;
      }
    }
  }

  /** 单源搜索：所有异常折成 failure，保证 allSettled 里不会出现 reject */
  private async searchOne(source: BookSource, keyword: string, token: number): Promise<SourceOutcome> {
    const outcome: SourceOutcome = new SourceOutcome();
    outcome.source = source;
    outcome.sourceUrl = source.bookSourceUrl;
    outcome.sourceName = sourceLabel(source);
    try {
      outcome.books = await this.scheduler.search(source, keyword, 1);
    } catch (err) {
      const error: Error = err instanceof Error ? err : new Error('未知错误');
      outcome.failure = failureText(error);
      Logger.warn('source search failed [' + outcome.sourceName + ']: ' + error.message);
    }
    if (!this.leaving && token === this.searchToken) {
      this.processedSources = this.processedSources + 1;
    }
    return outcome;
  }

  private resultCount(): number {
    let total: number = 0;
    for (const group of this.groups) {
      total = total + group.hits.length;
    }
    return total;
  }

  private coverFailed(url: string): boolean {
    return url.length > 0 && this.failedCovers.indexOf(url) >= 0;
  }

  private markCoverFailed(url: string): void {
    if (url.length === 0 || this.coverFailed(url)) {
      return;
    }
    const next: string[] = this.failedCovers.slice();
    next.push(url);
    this.failedCovers = next;
  }

  /** 点结果：先用首源取详情；首源失败（含 JS 规则源）时按组内顺序最多再试 3 个源 */
  private openDetail(group: SearchGroup): void {
    if (group.hits.length === 0) {
      return;
    }
    const first: SearchHit = group.hits[0];
    this.detailName = group.name;
    this.detailAuthor = group.author;
    this.detailIntro = group.intro;
    this.detailCover = group.coverUrl;
    this.detailKind = group.kind;
    this.detailWordCount = group.wordCount;
    this.detailLastChapter = group.lastChapter;
    this.detailSourceName = sourceLabel(first.source);
    this.detailSourceList = groupAllSourceText(group);
    this.detailSourceUrl = first.source.bookSourceUrl;
    this.detailSourceType = first.source.bookSourceType;
    this.detailSourceOrder = first.source.customOrder;
    this.detailBookUrl = first.book.bookUrl;
    this.detailTocUrl = '';
    this.detailError = '';
    this.detailCoverFailed = false;
    this.detailLoading = true;
    this.detailVisible = true;
    this.detailToken = this.detailToken + 1;
    this.loadDetail(group, this.detailToken);
  }

  private async loadDetail(group: SearchGroup, token: number): Promise<void> {
    const tries: number = group.hits.length < DETAIL_SOURCE_TRIES ? group.hits.length : DETAIL_SOURCE_TRIES;
    let info: BookInfo | null = null;
    let chosen: SearchHit | null = null;
    let lastError: Error | null = null;
    for (let i = 0; i < tries; i++) {
      const hit: SearchHit = group.hits[i];
      try {
        const loaded: BookInfo = await this.scheduler.bookInfo(hit.source, hit.book);
        info = loaded;
        chosen = hit;
        break;
      } catch (err) {
        lastError = err instanceof Error ? err : new Error('未知错误');
        Logger.warn('book info failed [' + sourceLabel(hit.source) + ']: ' + lastError.message);
      }
    }
    if (this.leaving || !this.detailVisible || token !== this.detailToken) {
      return;
    }
    this.detailLoading = false;
    if (info === null || chosen === null) {
      this.detailError = lastError === null ? '详情加载失败' : failureText(lastError);
      return;
    }
    this.detailSourceName = sourceLabel(chosen.source);
    this.detailSourceUrl = chosen.source.bookSourceUrl;
    this.detailSourceType = chosen.source.bookSourceType;
    this.detailSourceOrder = chosen.source.customOrder;
    this.detailBookUrl = info.bookUrl.length > 0 ? info.bookUrl : chosen.book.bookUrl;
    this.detailTocUrl = info.tocUrl;
    if (info.name.trim().length > 0) {
      this.detailName = info.name.trim();
    }
    if (info.author.trim().length > 0) {
      this.detailAuthor = info.author.trim();
    }
    if (info.intro.length > 0) {
      this.detailIntro = info.intro;
    }
    if (info.kind.length > 0) {
      this.detailKind = info.kind;
    }
    if (info.wordCount.length > 0) {
      this.detailWordCount = info.wordCount;
    }
    if (info.lastChapter.length > 0) {
      this.detailLastChapter = info.lastChapter;
    }
    if (info.coverUrl.length > 0) {
      this.detailCover = info.coverUrl;
      this.detailCoverFailed = false;
    }
  }

  /**
   * 加入书架：books 表写入在线书（origin = 书源主键，不是 loc_book）。
   * 先按 bookUrl 查重 —— INSERT OR REPLACE 是整行覆盖，重复加入会冲掉已有阅读进度。
   */
  private async addToShelf(): Promise<void> {
    if (this.adding) {
      return;
    }
    if (this.detailError.length > 0) {
      this.toast('详情没加载成功，暂时不能加入书架');
      return;
    }
    const bookUrl: string = this.detailBookUrl.trim();
    if (bookUrl.length === 0) {
      this.toast('书籍地址为空，无法加入书架');
      return;
    }
    this.adding = true;
    try {
      const existing: Book | null = await AppServices.books.queryByUrl(bookUrl);
      if (existing !== null) {
        this.toast('《' + this.detailName + '》已在书架');
        return;
      }
      // 目录地址：bookInfo.tocUrl 优先，空则回落详情页地址（与 SourceScheduler.toc 的回落一致）
      const tocUrl: string = this.detailTocUrl.trim().length > 0 ? this.detailTocUrl.trim() : bookUrl;
      const book: Book = new Book();
      book.bookUrl = bookUrl;
      book.tocUrl = tocUrl;
      // 在线书的 origin 必须是书源主键（loc_book 只给本地书）
      book.origin = this.detailSourceUrl;
      book.originName = this.detailSourceName;
      book.name = this.detailName.trim().length > 0 ? this.detailName.trim() : '未命名书籍';
      book.author = this.detailAuthor.trim();
      book.kind = emptyToNull(this.detailKind);
      book.intro = emptyToNull(this.detailIntro);
      book.listIntro = book.intro;
      book.coverUrl = emptyToNull(this.detailCover);
      book.wordCount = emptyToNull(this.detailWordCount);
      book.latestChapterTitle = emptyToNull(this.detailLastChapter);
      book.originOrder = this.detailSourceOrder;
      book.type = bookTypeOf(this.detailSourceType);
      book.canUpdate = true;
      book.addTime = Date.now();
      book.lastCheckTime = Date.now();
      book.group = 0;
      await AppServices.books.insert(book);
      Logger.info('add online book to shelf: ' + book.bookUrl + ' <- ' + book.origin);
      this.detailVisible = false;
      this.onAdded(book.name);
    } catch (err) {
      Logger.error('add online book to shelf failed: ' + (err as Error).message);
      this.toast('加入书架失败');
    } finally {
      this.adding = false;
    }
  }

  // ---------------------------------------------------------------- 组件

  @Builder
  topBar() {
    Row() {
      Text('返回')
        .width(56)
        .textAlign(TextAlign.Center)
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ top: 10, bottom: 10 })
        .accessibilityText('返回书架')
        .onClick(() => {
          this.onBack();
        })

      Text('搜书')
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
        .accessibilityText('搜书')

      Text('书源')
        .width(56)
        .textAlign(TextAlign.Center)
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ top: 10, bottom: 10 })
        .accessibilityText('选择搜索书源，当前' + this.scopeLabel())
        .onClick(() => {
          this.openScope();
        })
    }
    .width('100%')
    .height(TOP_BAR_HEIGHT)
    .padding({ left: 12, right: 12 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  searchBar() {
    Row({ space: 8 }) {
      TextInput({ placeholder: '搜索关键字', text: this.keyword })
        .layoutWeight(1)
        .height(40)
        .fontSize(15)
        .backgroundColor('#F0EDE8')
        .borderRadius(20)
        .enterKeyType(EnterKeyType.Search)
        .accessibilityText('搜索关键字输入框')
        .onChange((value: string) => {
          this.keyword = value;
        })
        .onSubmit((enterKey: EnterKeyType) => {
          this.submitSearch();
        })

      Button(this.searching ? '搜索中' : '搜索')
        .height(40)
        .fontSize(14)
        .enabled(!this.searching)
        .backgroundColor(this.searching ? '#D8D2C8' : this.colors().accent)
        .fontColor('#FFFFFF')
        .accessibilityText(this.searching ? '正在搜索' : '开始搜索')
        .onClick(() => {
          this.submitSearch();
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 6 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  scopeBar() {
    Row({ space: 6 }) {
      Text('范围')
        .fontSize(12)
        .fontColor(this.colors().subText)

      Text(this.scopeLabel())
        .layoutWeight(1)
        .fontSize(12)
        .fontColor(this.colors().accent)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Text('更改')
        .fontSize(12)
        .fontColor(this.colors().subText)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 2, bottom: 8 })
    .backgroundColor(this.colors().surface)
    .accessibilityText('搜索范围：' + this.scopeLabel() + '，点击更改')
    .onClick(() => {
      this.openScope();
    })
  }

  @Builder
  historyChip(item: string) {
    Row() {
      Text(item)
        .fontSize(12)
        .fontColor(this.colors().text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 180 })
        .accessibilityText('搜索历史 ' + item + '，点击填入搜索框')
        .onClick(() => {
          this.keyword = item;
        })

      Text('×')
        .fontSize(14)
        .fontColor(this.colors().subText)
        .padding({ left: 6, right: 2 })
        .accessibilityText('删除搜索历史 ' + item)
        .onClick(() => {
          this.removeHistory(item);
        })
    }
    .padding({ left: 12, right: 6, top: 6, bottom: 6 })
    .margin({ right: 8, bottom: 8 })
    .borderRadius(14)
    .backgroundColor(this.colors().background)
  }

  @Builder
  idleState() {
    Column({ space: 10 }) {
      if (this.enabledSources.length === 0) {
        Text('没有启用的书源')
          .fontSize(15)
          .fontColor(this.colors().text)
        Text('先到「书源管理」启用至少一个书源，再回来搜书')
          .fontSize(12)
          .fontColor(this.colors().subText)
          .textAlign(TextAlign.Center)
      } else {
        Text('在 ' + this.enabledSources.length.toString() + ' 个已启用书源中搜索')
          .fontSize(13)
          .fontColor(this.colors().subText)
          .width('100%')

        if (this.history.length > 0) {
          Row() {
            Text('搜索历史')
              .fontSize(13)
              .fontColor(this.colors().text)
              .layoutWeight(1)
            Text('清空')
              .fontSize(12)
              .fontColor(this.colors().subText)
              .padding({ left: 8, right: 4, top: 4, bottom: 4 })
              .accessibilityText('清空搜索历史')
              .onClick(() => {
                this.confirmClearHistory();
              })
          }
          .width('100%')
          .margin({ top: 8 })

          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.history, (item: string) => {
              this.historyChip(item)
            }, (item: string) => 'history-' + item)
          }
          .width('100%')
          .margin({ top: 4 })
        } else {
          Text('暂无搜索历史，输入关键字后回车或点「搜索」')
            .fontSize(12)
            .fontColor(this.colors().subText)
            .width('100%')
            .margin({ top: 8 })
        }
      }
    }
    .width('100%')
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 16, right: 16, top: 18 })
  }

  @Builder
  searchingState() {
    Column({ space: 12 }) {
      LoadingProgress()
        .width(36)
        .height(36)
        .color(this.colors().accent)
      Text('正在搜索「' + this.committedKeyword + '」')
        .fontSize(14)
        .fontColor(this.colors().text)
      Text('已处理 ' + this.processedSources.toString() + ' / ' + this.totalSources.toString() + ' 个源')
        .fontSize(12)
        .fontColor(this.colors().subText)
        .accessibilityText('搜索进度，已处理 ' + this.processedSources.toString()
          + ' 个源，共 ' + this.totalSources.toString() + ' 个')
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  /** N 个源失败：折叠标题 + 展开后的逐源原因（调用点只在 failures 非空时渲染） */
  @Builder
  failurePanel() {
    Column({ space: 4 }) {
      if (this.failures.length > 0) {
        Row() {
          Text(this.failures.length.toString() + ' 个源失败')
            .fontSize(13)
            .fontColor(NOTICE_COLOR)
            .layoutWeight(1)
          Text(this.failExpanded ? '收起' : '展开原因')
            .fontSize(12)
            .fontColor(this.colors().subText)
        }
        .width('100%')
        .padding({ top: 2, bottom: 2 })
        .accessibilityText(this.failures.length.toString() + ' 个源失败，'
          + (this.failExpanded ? '点击收起原因' : '点击展开原因'))
        .onClick(() => {
          this.failExpanded = !this.failExpanded;
        })

        if (this.failExpanded) {
          ForEach(this.failures, (failure: SourceOutcome) => {
            Column({ space: 2 }) {
              Text(failure.sourceName)
                .fontSize(12)
                .fontColor(this.colors().text)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(failure.failure)
                .fontSize(11)
                .fontColor(this.colors().subText)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding({ top: 4, bottom: 4 })
          }, (failure: SourceOutcome) => 'failure-' + failure.sourceUrl)
        }
      }
    }
    .width('100%')
    .padding(10)
    .borderRadius(8)
    .backgroundColor('#1FB2833F')
  }

  @Builder
  noResultState() {
    Column({ space: 10 }) {
      Text(this.succeededSources === 0 && this.failures.length > 0
        ? '所有书源都没能返回结果'
        : '没有找到「' + this.committedKeyword + '」')
        .fontSize(15)
        .fontColor(this.colors().text)
        .textAlign(TextAlign.Center)
      Text(this.succeededSources === 0 && this.failures.length > 0
        ? '展开下面的失败原因，或换一个书源范围'
        : '换个关键字，或点右上角「书源」扩大搜索范围')
        .fontSize(12)
        .fontColor(this.colors().subText)
        .textAlign(TextAlign.Center)
      if (this.failures.length > 0) {
        this.failurePanel()
      }
    }
    .width('100%')
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 8, right: 8, top: 24 })
  }

  @Builder
  groupRow(group: SearchGroup) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Text(initialOfName(group.name))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
        if (group.coverUrl.length > 0 && !this.coverFailed(group.coverUrl)) {
          Image(group.coverUrl)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
            .onError(() => {
              this.markCoverFailed(group.coverUrl);
            })
        }
      }
      .width(56)
      .height(76)
      .borderRadius(6)
      .backgroundColor(coverColorOf(group.name))
      .clip(true)

      Column({ space: 3 }) {
        Row({ space: 6 }) {
          Text(group.name)
            .layoutWeight(1)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.colors().text)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(groupSourceCount(group).toString() + ' 个源')
            .fontSize(10)
            .fontColor(this.colors().accent)
            .backgroundColor('#1AC0633F')
            .borderRadius(4)
            .padding({ left: 5, right: 5, top: 1, bottom: 1 })
        }
        .width('100%')

        Text(group.author.length > 0 ? group.author : '佚名')
          .width('100%')
          .fontSize(12)
          .fontColor(this.colors().subText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        if (group.lastChapter.length > 0) {
          Text('最新：' + group.lastChapter)
            .width('100%')
            .fontSize(12)
            .fontColor(this.colors().subText)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }

        Text('来源：' + groupSourceText(group))
          .width('100%')
          .fontSize(11)
          .fontColor(this.colors().subText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(10)
    .borderRadius(10)
    .backgroundColor(this.colors().surface)
    .alignItems(VerticalAlign.Top)
    .accessibilityText(group.name + '，' + (group.author.length > 0 ? group.author : '佚名')
      + '，' + groupSourceCount(group).toString() + ' 个源，点击查看详情')
    .onClick(() => {
      this.openDetail(group);
    })
  }

  @Builder
  resultArea() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Text('共 ' + this.resultCount().toString() + ' 条结果')
          .fontSize(13)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        Text(this.succeededSources.toString() + '/' + this.totalSources.toString() + ' 个源成功')
          .fontSize(11)
          .fontColor(this.colors().subText)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 6 })

      if (this.failures.length > 0) {
        Column() {
          this.failurePanel()
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }

      List({ space: 8 }) {
        ForEach(this.groups, (group: SearchGroup) => {
          ListItem() {
            this.groupRow(group)
          }
        }, (group: SearchGroup) => 'group-' + group.name)
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 12 })
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  checkDot(selected: boolean) {
    Stack({ alignContent: Alignment.Center }) {
      if (selected) {
        Text('✓')
          .fontSize(11)
          .fontColor('#FFFFFF')
      }
    }
    .width(18)
    .height(18)
    .borderRadius(9)
    .backgroundColor(selected ? this.colors().accent : '#00000000')
    .border({ width: 1, color: selected ? this.colors().accent : this.colors().subText })
  }

  @Builder
  scopeAllRow() {
    Row({ space: 10 }) {
      this.checkDot(this.draftUrls.length === 0)
      Column({ space: 2 }) {
        Text('全部启用的书源')
          .fontSize(14)
          .fontColor(this.colors().text)
        Text(this.enabledSources.length.toString() + ' 个')
          .fontSize(11)
          .fontColor(this.colors().subText)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ left: 4, right: 4, top: 10, bottom: 10 })
    .accessibilityText('全部启用的书源，' + this.enabledSources.length.toString() + ' 个，'
      + (this.draftUrls.length === 0 ? '已选中' : '未选中'))
    .onClick(() => {
      this.draftUrls = [];
    })
  }

  @Builder
  scopeSourceRow(source: BookSource) {
    Row({ space: 10 }) {
      this.checkDot(this.isDraftSelected(source.bookSourceUrl))
      Column({ space: 2 }) {
        Text(sourceLabel(source))
          .width('100%')
          .fontSize(14)
          .fontColor(this.colors().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(sourceGroupLabel(source))
          .width('100%')
          .fontSize(11)
          .fontColor(this.colors().subText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (searchUsesJsRule(source)) {
        Text('JS 规则')
          .fontSize(10)
          .fontColor(NOTICE_COLOR)
          .backgroundColor('#1FB2833F')
          .borderRadius(4)
          .padding({ left: 5, right: 5, top: 1, bottom: 1 })
      }
    }
    .width('100%')
    .padding({ left: 4, right: 4, top: 10, bottom: 10 })
    .accessibilityText(sourceLabel(source) + '，' + sourceGroupLabel(source)
      + (searchUsesJsRule(source) ? '，使用 JS 规则，当前版本搜索会失败' : '')
      + (this.isDraftSelected(source.bookSourceUrl) ? '，已选中' : '，未选中'))
    .onClick(() => {
      this.toggleDraft(source.bookSourceUrl);
    })
  }

  @Builder
  scopeSheet() {
    Column({ space: 6 }) {
      Row() {
        Text('选择搜索源')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#333333')
          .layoutWeight(1)
        Text('确定')
          .fontSize(15)
          .fontColor(this.colors().accent)
          .padding({ left: 12, right: 4, top: 6, bottom: 6 })
          .accessibilityText('确定搜索源')
          .onClick(() => {
            this.confirmScope();
          })
      }
      .width('100%')

      Text('标「JS 规则」的源使用了当前版本不支持的 JS 规则，搜索会失败。')
        .width('100%')
        .fontSize(11)
        .fontColor('#999999')

      this.scopeAllRow()

      TextInput({ placeholder: '筛选书源', text: this.scopeFilter })
        .height(38)
        .fontSize(13)
        .backgroundColor('#F0EDE8')
        .borderRadius(19)
        .accessibilityText('筛选书源输入框')
        .onChange((value: string) => {
          this.scopeFilter = value;
        })

      List({ space: 2 }) {
        ForEach(this.filteredScopeSources(), (source: BookSource) => {
          ListItem() {
            this.scopeSourceRow(source)
          }
        }, (source: BookSource) => 'scope-' + source.bookSourceUrl)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)

      if (this.filteredScopeSources().length === 0) {
        Text('没有匹配的书源')
          .fontSize(12)
          .fontColor('#999999')
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 8, bottom: 8 })
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 14, bottom: 20 })
  }

  @Builder
  detailCoverBlock() {
    Stack({ alignContent: Alignment.Center }) {
      Text(initialOfName(this.detailName))
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
      if (this.detailCover.length > 0 && !this.detailCoverFailed) {
        Image(this.detailCover)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .onError(() => {
            this.detailCoverFailed = true;
          })
      }
    }
    .width(72)
    .height(98)
    .borderRadius(6)
    .backgroundColor(coverColorOf(this.detailName))
    .clip(true)
  }

  @Builder
  detailSheet() {
    Column({ space: 10 }) {
      Row() {
        Text(this.detailName.length > 0 ? this.detailName : '书籍详情')
          .layoutWeight(1)
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#333333')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text('关闭')
          .fontSize(14)
          .fontColor(this.colors().accent)
          .padding({ left: 12, right: 4, top: 6, bottom: 6 })
          .accessibilityText('关闭详情')
          .onClick(() => {
            this.detailVisible = false;
          })
      }
      .width('100%')

      Row({ space: 12 }) {
        this.detailCoverBlock()

        Column({ space: 4 }) {
          Text(this.detailAuthor.length > 0 ? this.detailAuthor : '佚名')
            .width('100%')
            .fontSize(13)
            .fontColor('#333333')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text('来源：' + this.detailSourceName)
            .width('100%')
            .fontSize(12)
            .fontColor('#666666')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.detailKind.length > 0) {
            Text('分类：' + this.detailKind)
              .width('100%')
              .fontSize(12)
              .fontColor('#666666')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          if (this.detailWordCount.length > 0) {
            Text('字数：' + this.detailWordCount)
              .width('100%')
              .fontSize(12)
              .fontColor('#666666')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          if (this.detailLastChapter.length > 0) {
            Text('最新：' + this.detailLastChapter)
              .width('100%')
              .fontSize(12)
              .fontColor('#666666')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      if (this.detailSourceList.length > 0) {
        Text('组内源：' + this.detailSourceList)
          .width('100%')
          .fontSize(11)
          .fontColor('#999999')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }

      if (this.detailLoading) {
        Row({ space: 8 }) {
          LoadingProgress()
            .width(16)
            .height(16)
            .color(this.colors().accent)
          Text('正在加载详情…')
            .fontSize(12)
            .fontColor('#999999')
        }
        .width('100%')
      }

      if (this.detailError.length > 0) {
        Text(this.detailError)
          .width('100%')
          .fontSize(12)
          .fontColor('#D33A3A')
        Text('详情没取到时不写入书架，避免加进一本打不开的书。')
          .width('100%')
          .fontSize(11)
          .fontColor('#999999')
      }

      Text(this.detailIntro.length > 0 ? this.detailIntro : '暂无简介')
        .width('100%')
        .layoutWeight(1)
        .fontSize(13)
        .fontColor('#444444')
        .maxLines(8)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Row({ space: 12 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .backgroundColor('#F0EDE8')
          .fontColor('#333333')
          .accessibilityText('取消，关闭详情')
          .onClick(() => {
            this.detailVisible = false;
          })

        Button(this.adding ? '加入中…' : '加入书架')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(this.colors().accent)
          .fontColor('#FFFFFF')
          .enabled(!this.adding && !this.detailLoading && this.detailError.length === 0)
          .opacity(this.detailLoading || this.detailError.length > 0 ? 0.5 : 1)
          .accessibilityText('加入书架')
          .onClick(() => {
            this.addToShelf();
          })
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 14, bottom: 24 })
  }

  /** 两个弹层共用一个 bindSheet（同一节点挂多个 bindSheet 行为不稳），按高度区分 */
  private sheetHeight(): number {
    return this.detailVisible ? 460 : 520;
  }

  /**
   * 弹层内容：选源 / 详情二选一。
   * 外层 Column 只负责撑满，避免 @Builder 根节点直接是 if。
   */
  @Builder
  overlaySheet() {
    Column() {
      if (this.scopeSheetVisible) {
        this.scopeSheet()
      } else {
        this.detailSheet()
      }
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Column() {
      this.topBar()
      this.searchBar()
      this.scopeBar()

      if (this.searching) {
        this.searchingState()
      } else if (!this.searched) {
        this.idleState()
      } else if (this.groups.length === 0) {
        this.noResultState()
      } else {
        this.resultArea()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
    .bindSheet(this.scopeSheetVisible || this.detailVisible, this.overlaySheet(), {
      height: this.sheetHeight(),
      dragBar: true,
      showClose: false,
      onDisappear: () => {
        this.scopeSheetVisible = false;
        this.detailVisible = false;
      }
    })
  }
}
