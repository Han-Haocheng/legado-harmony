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

/** 4. reader.style.get：全局那一份排版（上游 `ReadBookConfig.kt:57 durConfig` / `:106 styleSelect`） */
function runStyleGet(): BusMap {
  const config: ReadBookConfig = ReadBookConfig.durConfig();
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
    { name: 'reader.progress.up', params: 'bookUrl:string, chapterIndex:int, chapterPos:int, chapterTitle?:string, chapterCurrentPage?:int, chapterTotalPages?:int, percentage?:int', returns: 'object(bookUrl,chapterIndex,chapterPos,chapterTitle,chapterCurrentPage,chapterTotalPages,percentage,persisted,published)', handler: new ProgressUpHandler() }
  ];
}
