/*
 * methods/ReaderMethods.ets —— 阅读器 5 点（issue #537，B2 解冻前置；后端契约，Flutter 屏不在本卡）。
 *
 * 薄适配：只做「参数 -> 既有 canonical 调用 -> 信封投影」；不新写业务实现、不建第二套语义。
 *
 * ===== 契约表（上游 pin = UPSTREAM.lock `2e2c63c`，行号为 pin 树实测）=====
 *
 * | # | 方法 | 入参 | 出参 | 上游依据 | 本仓 canonical |
 * |---|---|---|---|---|---|
 * | 1 | `reader.chapters.list` | `bookUrl:string` | `{bookUrl,count:int,chapters:[{index,title,url,isVolume,tocLevel,start,end}]}` | `data/dao/BookChapterDao.kt:22 getChapterList(bookUrl)` | `AppModule.chapters.getChapterList` |
 * | 2 | `reader.chapter.content` | `bookUrl:string, index:int, processed?:boolean` | `{bookUrl,index,title,content,chapterCount,processed}` | 原文：`help/book/BookHelp.kt:904 getContent(book, bookChapter)`；解析链 `model/localBook/BaseLocalBookParse.kt:17` 端口，实现 `LocalBook.kt:184` / `EpubFile.kt:54` / `MobiFile.kt:56`。处理链（`processed=true`）：`help/book/ContentProcessor.kt:153/164 getContent`（替换规则/重分段/缩进/简繁） | 原文 `AppModule.parserOf(book).loadChapterContent`；处理链 `service/BookContentAdapter.createContentProcessor`（与朗读/书内搜索/导出同一条 canonical 管线，**不建第二处理实现**） |
 * | 3 | `reader.progress.get` | `bookUrl:string` | `{bookUrl,durChapterIndex:int,durChapterPos:int,durChapterTitle:string|null,chapterCount:int}` | 字段 `data/entities/Book.kt:105/108/111`；`data/repository/BookRepository.kt:85 getBook` / `:149 getChapterCount`；目录变更重定位 `help/book/BookHelp.kt:1085 getDurChapter(oldBook,…)` | `AppModule.books.getBook` + `AppModule.chapters.getChapterCount` |
 * | 4 | `reader.style.get` | - | `{styleSelect:int,shareLayout:boolean,name,fontSize,lineHeight,pagePadding,showChapterTitle,textColor,textColorNight,textFont,titleFont,textBold,textItalic,letterSpacing,lineSpacingExtra,paragraphSpacing,headerFontSize,footerFontSize,titleMode,pageAnim,pageAnimSpeed,theme}` | `help/config/ReadBookConfig.kt:57 var durConfig`（= `configStore.configAt(styleSelect)`）/ `:106 val styleSelect`；存储 `data/repository/ReadStyleConfigStore.kt` | `ReadBookConfig.durConfig()` / `styleSelect()` / `shareLayout()` + `AppModule.currentReadConfig` |
 * | 5 | `reader.progress.up` | `bookUrl:string, chapterIndex:int, chapterPos:int, chapterTitle?:string, chapterCurrentPage?:int, chapterTotalPages?:int, percentage?:int` | `{bookUrl,chapterIndex,chapterPos,chapterTitle,chapterCurrentPage,chapterTotalPages,percentage,persisted:true,published:boolean}` | 落库点 `ui/book/read/ReadBookViewModel.kt:2104`（`durChapterPos` 落库）；字段 `Book.kt:108/111` | `ProgressWrite.writeReadProgress`（与 `shelf.upReadProgress` **同一实现**） |
 * | 6 | `reader.style.set` | `patch:object`（部分字段信封，只传要改的字段） | 与 `reader.style.get` **同形**（全量读数，含 `styleSelect/shareLayout` 上下文） | 写入语义 = 上游 `help/config/ReadBookConfig.kt:57-60 var durConfig`（setter → `configStore.replaceConfigAt(styleSelect, value, alsoShare = shareLayout)`，存储 `data/repository/ReadStyleConfigStore.kt:56`；“只改传进来的那些字段、其余保持” = 上游 `ReadStyleConfigStore.kt:73 updateStyleAt(index, transform)` 的同构做法） | `ReadBookConfig.copyOf(durConfig())` 打补丁 → `ReadBookConfig.setDurConfig(...)`（与 `reader.style.get` **同一份数据源**，不建第二套） |
 * | 6a | 可写字段面（= 出参可变子集，**只读上下文不在此**） | `name:string` `fontSize:number` `lineHeight:number` `pagePadding:number` `showChapterTitle:boolean` `textColor:string` `textColorNight:string` `textFont:string` `titleFont:string` `textBold:number` `textItalic:boolean` `letterSpacing:number` `lineSpacingExtra:number` `paragraphSpacing:number` `headerFontSize:number` `footerFontSize:number` `titleMode:number` `pageAnim:number` `pageAnimSpeed:number` `theme:number` | — | 别名口径全部沿用既有兼容层 `help/config/ReadBookConfig.ets:400-460`（`fontSize`→`textSize`；`lineHeight`→`lineSpacingExtra = round(v*10)`；`pagePadding`→`paddingLeft/Right/Top/Bottom`；`showChapterTitle`→`titleMode`：关=2、开且原为 2 则 0），不新定义 | 同左 |
 * | 6b | 边界 | — | — | **`styleSelect` 不可写**：上游 `ReadBookConfig.kt:106 val styleSelect get() = if (ReadSessionState.isComic) comicStyleSelect else readStyleSelect` 是 **ReadSettings 字段**（切档属设置项），不是 `Config` 的字段 → 切档仍走既有 `settings.update`。**per-book 覆盖**仍走 `settings.readBookConfig`（#537 既定口径不变）。**写后不发事件**：上游 config 包内 `grep -rn "postEvent\|observeEvent" app/src/main/java/io/legado/app/help/config/ data/repository/ReadStyleConfigStore.kt` = **0 命中**，本卡不发明事件。**别名冲突显式报错**（`lineHeight` vs `lineSpacingExtra`、`showChapterTitle` vs `titleMode`），不静默取最后一个 | — |
 *
 * ===== 事件（ArkTS -> Dart，EventChannel `legado/bus/events`）=====
 *
 * | topic | 触发 | payload | 依据 |
 * |---|---|---|---|
 * | `reader.progress` | `reader.progress.up` 落库成功后 | `{topic,bookUrl,chapterIndex,chapterPos,chapterTitle,chapterCurrentPage,chapterTotalPages,percentage,source:'reader.progress.up'}` | 页变化/章节变化链路：Dart 渲染器经 `reader.progress.up` **上行**上报，本端落库后再**下行**广播给全体订阅者（含书架/统计）。字段集参照 `docs/facts/external-repo-anx-reader.md` §5 #2（anx `onRelocated`：`cfi`→本仓 `(durChapterIndex,durChapterPos)`，保留 `chapterCurrentPage/chapterTotalPages/percentage`；**不复制 cfi**，`writingMode/bookmark` 本卡不做） |
 *
 * ===== 口径边界（防第二套语义，AGENTS §5.1/§5.2）=====
 *
 * 1. **排版参数两套模型的边界**：`reader.style.get` 只出**全局**那一份（上游 `ReadBookConfig.durConfig` =
 *    `configStore.configAt(styleSelect)`，即「当前样式档位」的排版配置）。**per-book** 覆盖仍是既有
 *    `settings.readBookConfig` / `settings.updateBookConfig`（上游 `data/entities/Book.kt:132 readConfig`，
 *    本仓 `Book.readConfig`）——本卡**不**新增第二个 per-book 读写入口。
 * 2. **进度写**：`reader.progress.up` 与 `shelf.upReadProgress` 共用 `ProgressWrite.writeReadProgress`
 *    （同一落库实现 + 同一 `notifyMain` 投递）；按 §5.1 旧的内联实现已删除。
 * 3. **页内位置是派生瞬态**：`chapterCurrentPage/chapterTotalPages/percentage` 由渲染器计算，**不入库**
 *    （上游 `durChapterPos` 是首行字符索引，`Book.kt:111`），只随 `reader.progress` 事件下行。
 * 4. **正文供给**：走既有解析链 `AppModule.parserOf`，本卡不新建读取/处理实现。
 */

import { AppModule } from '../../di/AppModule';
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { ReadBookConfig } from '../../help/config/ReadBookConfig';
import { arktsCodeOf, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
  errorMessageOf, paramBool, paramInt, paramString } from '../BusSpec';
import { BookContent, ContentProcessor } from '../../help/book/ContentProcessor';
import { ReplaceRule } from '../../data/entities/ReplaceRule';
import { createContentProcessor } from '../../service/BookContentAdapter';
import { BusSubscriptions, READER_PROGRESS_TOPIC } from '../BusSubscriptions';
import { writeReadProgress } from '../ProgressWrite';

/** 章节行投影（字段与上游 BookChapter 同名；start/end 为上游的字符区间，缺省 null） */
function chapterRow(chapter: BookChapter): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('index', chapter.index);
  row.set('title', chapter.title);
  row.set('url', chapter.url);
  row.set('isVolume', chapter.isVolume);
  row.set('tocLevel', chapter.tocLevel);
  row.set('start', chapter.start);
  row.set('end', chapter.end);
  return row;
}

/** 1. reader.chapters.list：上游 `data/dao/BookChapterDao.kt:22` */
async function runChaptersList(params: BusMap): Promise<BusMap> {
  const bookUrl: string = paramString(params, 'bookUrl') ?? '';
  if (bookUrl === '') {
    throw new Error('reader.chapters.list 需要 bookUrl');
  }
  const chapters: BookChapter[] = await AppModule.chapters.getChapterList(bookUrl);
  const rows: Array<BusMap> = [];
  for (let i = 0; i < chapters.length; i++) {
    rows.push(chapterRow(chapters[i]));
  }
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('bookUrl', bookUrl);
  payload.set('count', chapters.length);
  payload.set('chapters', rows);
  return payload;
}

/**
 * `processed=true` 的 canonical 处理链（与 `service/audio/ReadAloudWiring.ets:88-99` 阅读/朗读侧同源）：
 * 同一 `createContentProcessor` + 同一 `AppModule.currentReadConfig.paragraphIndent`，
 * 段落以 `\n` 连接（与 `service/bookexport/BookExportService.ets:172` 的 `join('\n')` 同口径）；
 * `includeTitle=false` = 标题单独返回（标题不拼进正文冒充）。
 */
async function loadProcessedContent(book: Book, chapter: BookChapter, raw: string): Promise<string> {
  const rules: ReplaceRule[] = await AppModule.replaceRules.getAll();
  const readConfig: ReadBookConfig = AppModule.currentReadConfig;
  const processor: ContentProcessor = createContentProcessor(
    book, chapter, rules, readConfig.paragraphIndent, null);
  const bookContent: BookContent = processor.getContent(raw, false);
  return bookContent.contents.join('\n');
}

/** 2. reader.chapter.content：上游 `help/book/BookHelp.kt:904` + localBook 解析链 */
async function runChapterContent(params: BusMap): Promise<BusMap> {
  const bookUrl: string = paramString(params, 'bookUrl') ?? '';
  const index: number = paramInt(params, 'index') ?? -1;
  if (bookUrl === '' || index < 0) {
    throw new Error('reader.chapter.content 需要 bookUrl 与非负 index');
  }
  const book: Book | null = await AppModule.books.getBook(bookUrl);
  if (book === null) {
    throw new Error('reader.chapter.content 找不到书：' + bookUrl);
  }
  const chapter: BookChapter | null = await AppModule.chapters.getChapter(bookUrl, index);
  if (chapter === null) {
    throw new Error('reader.chapter.content 找不到章：' + bookUrl + '#' + index);
  }
  const processed: boolean = paramBool(params, 'processed') ?? false;
  const raw: string = await AppModule.parserOf(book).loadChapterContent(book, chapter);
  let content: string = raw;
  if (processed) {
    // 处理链只对可读章节成立（上游 BookChapter.isVolume 是卷名，无正文）——卷直接报错，不给空串假成功
    if (chapter.isVolume) {
      throw new Error('reader.chapter.content(processed=true) 不适用于卷：' + bookUrl + '#' + index);
    }
    content = await loadProcessedContent(book, chapter, raw);
  }
  const chapterCount: number = await AppModule.chapters.getChapterCount(bookUrl);
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('bookUrl', bookUrl);
  payload.set('index', index);
  payload.set('title', chapter.title);
  payload.set('content', content);
  payload.set('chapterCount', chapterCount);
  payload.set('processed', processed);
  return payload;
}

/** 3. reader.progress.get：上游 `Book.kt:105/108/111` + `BookRepository.kt:85/:149` */
async function runProgressGet(params: BusMap): Promise<BusMap> {
  const bookUrl: string = paramString(params, 'bookUrl') ?? '';
  if (bookUrl === '') {
    throw new Error('reader.progress.get 需要 bookUrl');
  }
  const book: Book | null = await AppModule.books.getBook(bookUrl);
  if (book === null) {
    throw new Error('reader.progress.get 找不到书：' + bookUrl);
  }
  const chapterCount: number = await AppModule.chapters.getChapterCount(bookUrl);
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('bookUrl', bookUrl);
  payload.set('durChapterIndex', book.durChapterIndex);
  payload.set('durChapterPos', book.durChapterPos);
  payload.set('durChapterTitle', book.durChapterTitle);
  payload.set('chapterCount', chapterCount);
  return payload;
}

/** 样式读数投影：`reader.style.get` 与 `reader.style.set` 出参**同一份**（防止两套投影漂移） */
function stylePayload(config: ReadBookConfig): BusMap {
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('styleSelect', ReadBookConfig.styleSelect());
  payload.set('shareLayout', ReadBookConfig.shareLayout());
  payload.set('name', config.name);
  payload.set('fontSize', config.fontSize);
  payload.set('lineHeight', config.lineHeight);
  payload.set('pagePadding', config.pagePadding);
  payload.set('showChapterTitle', config.showChapterTitle);
  payload.set('textColor', config.textColor);
  payload.set('textColorNight', config.textColorNight);
  payload.set('textFont', config.textFont);
  payload.set('titleFont', config.titleFont);
  payload.set('textBold', config.textBold);
  payload.set('textItalic', config.textItalic);
  payload.set('letterSpacing', config.letterSpacing);
  payload.set('lineSpacingExtra', config.lineSpacingExtra);
  payload.set('paragraphSpacing', config.paragraphSpacing);
  payload.set('headerFontSize', config.headerFontSize);
  payload.set('footerFontSize', config.footerFontSize);
  payload.set('titleMode', config.titleMode);
  payload.set('pageAnim', config.pageAnim);
  payload.set('pageAnimSpeed', config.pageAnimSpeed);
  payload.set('theme', config.theme);
  return payload;
}

/** 4. reader.style.get：全局那一份排版（上游 `ReadBookConfig.kt:57 durConfig` / `:106 styleSelect`） */
function runStyleGet(): BusMap {
  return stylePayload(ReadBookConfig.durConfig());
}

/**
 * 6. reader.style.set：部分字段信封 -> 写「当前样式档」（上游 `ReadBookConfig.kt:57-60 var durConfig`）。
 *
 * 形状（上游同构）：取当前档 -> `copyOf` 打补丁 -> `setDurConfig`（= `configStore.replaceConfigAt(styleSelect,
 * value, alsoShare = shareLayout)`，`ReadStyleConfigStore.kt:56`）。只读上下文（`styleSelect` / `shareLayout`）
 * 不进可写面：`styleSelect` 上游是 ReadSettings 字段（`:106`），切档走 `settings.update`。
 */
const STYLE_WRITABLE: string[] = ['name', 'fontSize', 'lineHeight', 'pagePadding', 'showChapterTitle',
  'textColor', 'textColorNight', 'textFont', 'titleFont', 'textBold', 'textItalic', 'letterSpacing',
  'lineSpacingExtra', 'paragraphSpacing', 'headerFontSize', 'footerFontSize', 'titleMode', 'pageAnim',
  'pageAnimSpeed', 'theme'];

/** number 型取值：存在但类型不对/非有限数则记入 invalid（fail-closed，不静默忽略） */
function takeDouble(params: BusMap, key: string, invalid: string[]): number | null {
  if (!params.has(key)) {
    return null;
  }
  const raw: Object | null | undefined = params.get(key);
  if (typeof raw !== 'number' || !Number.isFinite(raw)) {
    invalid.push(key);
    return null;
  }
  return raw;
}

function takeBool(params: BusMap, key: string, invalid: string[]): boolean | null {
  if (!params.has(key)) {
    return null;
  }
  const value: boolean | null = paramBool(params, key);
  if (value === null) {
    invalid.push(key);
  }
  return value;
}

function takeString(params: BusMap, key: string, invalid: string[]): string | null {
  if (!params.has(key)) {
    return null;
  }
  const value: string | null = paramString(params, key);
  if (value === null) {
    invalid.push(key);
  }
  return value;
}

function applyStylePatch(config: ReadBookConfig, params: BusMap): string[] {
  const unknown: string[] = [];
  params.forEach((_value: Object | null, key: string): void => {
    if (STYLE_WRITABLE.indexOf(key) < 0) {
      unknown.push(key);
    }
  });
  if (unknown.length > 0) {
    throw new Error('reader.style.set 未知或只读字段：' + unknown.join(',')
      + '；可写字段：' + STYLE_WRITABLE.join(','));
  }
  if (params.has('lineHeight') && params.has('lineSpacingExtra')) {
    throw new Error('reader.style.set lineHeight 与 lineSpacingExtra 是同一字段的两种写法，不可同时给');
  }
  if (params.has('showChapterTitle') && params.has('titleMode')) {
    throw new Error('reader.style.set showChapterTitle 与 titleMode 是同一字段的两种写法，不可同时给');
  }
  const invalid: string[] = [];
  const applied: string[] = [];
  const name: string | null = takeString(params, 'name', invalid);
  if (name !== null) { config.name = name; applied.push('name'); }
  const fontSize: number | null = takeDouble(params, 'fontSize', invalid);
  if (fontSize !== null) { config.fontSize = fontSize; applied.push('fontSize'); }
  const lineHeight: number | null = takeDouble(params, 'lineHeight', invalid);
  if (lineHeight !== null) { config.lineHeight = lineHeight; applied.push('lineHeight'); }
  const pagePadding: number | null = takeDouble(params, 'pagePadding', invalid);
  if (pagePadding !== null) { config.pagePadding = pagePadding; applied.push('pagePadding'); }
  const showChapterTitle: boolean | null = takeBool(params, 'showChapterTitle', invalid);
  if (showChapterTitle !== null) { config.showChapterTitle = showChapterTitle; applied.push('showChapterTitle'); }
  const textColor: string | null = takeString(params, 'textColor', invalid);
  if (textColor !== null) { config.textColor = textColor; applied.push('textColor'); }
  const textColorNight: string | null = takeString(params, 'textColorNight', invalid);
  if (textColorNight !== null) { config.textColorNight = textColorNight; applied.push('textColorNight'); }
  const textFont: string | null = takeString(params, 'textFont', invalid);
  if (textFont !== null) { config.textFont = textFont; applied.push('textFont'); }
  const titleFont: string | null = takeString(params, 'titleFont', invalid);
  if (titleFont !== null) { config.titleFont = titleFont; applied.push('titleFont'); }
  const textBold: number | null = takeDouble(params, 'textBold', invalid);
  if (textBold !== null) { config.textBold = textBold; applied.push('textBold'); }
  const textItalic: boolean | null = takeBool(params, 'textItalic', invalid);
  if (textItalic !== null) { config.textItalic = textItalic; applied.push('textItalic'); }
  const letterSpacing: number | null = takeDouble(params, 'letterSpacing', invalid);
  if (letterSpacing !== null) { config.letterSpacing = letterSpacing; applied.push('letterSpacing'); }
  const lineSpacingExtra: number | null = takeDouble(params, 'lineSpacingExtra', invalid);
  if (lineSpacingExtra !== null) { config.lineSpacingExtra = lineSpacingExtra; applied.push('lineSpacingExtra'); }
  const paragraphSpacing: number | null = takeDouble(params, 'paragraphSpacing', invalid);
  if (paragraphSpacing !== null) { config.paragraphSpacing = paragraphSpacing; applied.push('paragraphSpacing'); }
  const headerFontSize: number | null = takeDouble(params, 'headerFontSize', invalid);
  if (headerFontSize !== null) { config.headerFontSize = headerFontSize; applied.push('headerFontSize'); }
  const footerFontSize: number | null = takeDouble(params, 'footerFontSize', invalid);
  if (footerFontSize !== null) { config.footerFontSize = footerFontSize; applied.push('footerFontSize'); }
  const titleMode: number | null = takeDouble(params, 'titleMode', invalid);
  if (titleMode !== null) { config.titleMode = titleMode; applied.push('titleMode'); }
  const pageAnim: number | null = takeDouble(params, 'pageAnim', invalid);
  if (pageAnim !== null) { config.pageAnim = pageAnim; applied.push('pageAnim'); }
  const pageAnimSpeed: number | null = takeDouble(params, 'pageAnimSpeed', invalid);
  if (pageAnimSpeed !== null) { config.pageAnimSpeed = pageAnimSpeed; applied.push('pageAnimSpeed'); }
  const theme: number | null = takeDouble(params, 'theme', invalid);
  if (theme !== null) { config.theme = theme; applied.push('theme'); }
  if (invalid.length > 0) {
    throw new Error('reader.style.set 字段类型不对（期望 number/boolean/string）：' + invalid.join(','));
  }
  if (applied.length === 0) {
    throw new Error('reader.style.set 需要至少一个可写字段（可写：' + STYLE_WRITABLE.join(',') + '）');
  }
  return applied;
}

function runStyleSet(params: BusMap): BusMap {
  const current: ReadBookConfig = ReadBookConfig.durConfig();
  const patched: ReadBookConfig = ReadBookConfig.copyOf(current);
  applyStylePatch(patched, params);
  ReadBookConfig.setDurConfig(patched);
  return stylePayload(ReadBookConfig.durConfig());
}

/** 5. reader.progress.up：落库（唯一实现）+ 下行 `reader.progress` 事件 */
async function runProgressUp(params: BusMap): Promise<BusMap> {
  const bookUrl: string = paramString(params, 'bookUrl') ?? '';
  const chapterIndex: number = paramInt(params, 'chapterIndex') ?? -1;
  const chapterPos: number = paramInt(params, 'chapterPos') ?? -1;
  if (bookUrl === '' || chapterIndex < 0 || chapterPos < 0) {
    throw new Error('reader.progress.up 需要 bookUrl / 非负 chapterIndex / 非负 chapterPos');
  }
  const chapterTitle: string | null = paramString(params, 'chapterTitle');
  const currentPage: number | null = paramInt(params, 'chapterCurrentPage');
  const totalPages: number | null = paramInt(params, 'chapterTotalPages');
  const percentage: number | null = paramInt(params, 'percentage');
  await writeReadProgress(bookUrl, chapterIndex, chapterPos, chapterTitle);
  const event: BusMap = new Map<string, Object | null>();
  event.set('topic', READER_PROGRESS_TOPIC);
  event.set('bookUrl', bookUrl);
  event.set('chapterIndex', chapterIndex);
  event.set('chapterPos', chapterPos);
  event.set('chapterTitle', chapterTitle);
  event.set('chapterCurrentPage', currentPage);
  event.set('chapterTotalPages', totalPages);
  event.set('percentage', percentage);
  event.set('source', 'reader.progress.up');
  const published: boolean = BusSubscriptions.publishTopic(READER_PROGRESS_TOPIC, event);
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('bookUrl', bookUrl);
  payload.set('chapterIndex', chapterIndex);
  payload.set('chapterPos', chapterPos);
  payload.set('chapterTitle', chapterTitle);
  payload.set('chapterCurrentPage', currentPage);
  payload.set('chapterTotalPages', totalPages);
  payload.set('percentage', percentage);
  payload.set('persisted', true);
  payload.set('published', published);
  return payload;
}

class ChaptersListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runChaptersList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ChapterContentHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runChapterContent(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ProgressGetHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runProgressGet(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class StyleGetHandler implements BusHandler {
  invoke(_params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    try {
      ok(runStyleGet());
    } catch (error) {
      err(arktsCodeOf(error as Object), errorMessageOf(error as Object), null);
    }
  }
}

class StyleSetHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    try {
      ok(runStyleSet(params));
    } catch (error) {
      err(arktsCodeOf(error as Object), errorMessageOf(error as Object), null);
    }
  }
}

class ProgressUpHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runProgressUp(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

/** 注册表字面量（唯一真源；生成器 scripts/gen-flutter-bus.mjs 解析本数组） */
export function readerMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'reader.chapters.list', params: 'bookUrl:string', returns: 'object(bookUrl,count,chapters:Chapter[])', handler: new ChaptersListHandler() },
    { name: 'reader.chapter.content', params: 'bookUrl:string, index:int, processed?:boolean', returns: 'object(bookUrl,index,title,content,chapterCount,processed)', handler: new ChapterContentHandler() },
    { name: 'reader.progress.get', params: 'bookUrl:string', returns: 'object(bookUrl,durChapterIndex,durChapterPos,durChapterTitle,chapterCount)', handler: new ProgressGetHandler() },
    { name: 'reader.style.get', params: '', returns: 'object(styleSelect,shareLayout,...typography)', handler: new StyleGetHandler() },
    { name: 'reader.style.set', params: 'patch:object', returns: 'object(styleSelect,shareLayout,...typography)', handler: new StyleSetHandler() },
    { name: 'reader.progress.up', params: 'bookUrl:string, chapterIndex:int, chapterPos:int, chapterTitle?:string, chapterCurrentPage?:int, chapterTotalPages?:int, percentage?:int', returns: 'object(bookUrl,chapterIndex,chapterPos,chapterTitle,chapterCurrentPage,chapterTotalPages,percentage,persisted,published)', handler: new ProgressUpHandler() }
  ];
}
