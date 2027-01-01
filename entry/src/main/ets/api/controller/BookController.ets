/**
 * 上游 api/controller/BookController.kt（355 行）B 档转写：#679 D1（卡 #682）。
 *
 * 逐方法对齐上游 13 个入口（getBookshelf / getCover / getImg / refreshToc / getChapterList /
 * getBookContent / saveBook / deleteBook / saveBookProgress / addLocalBook / saveWebReadConfig /
 * getWebReadConfig）；平台缺口按窄端口注入，四档登记见 docs/known-deviations.md（data 层批 D1 节）：
 *  - appDb.bookDao/chapterDao/bookSourceDao → AppModule.book / chapters / bookSourceDao（Room 同步→Promise）；
 *  - Koin BookshelfSettingsGateway → data/repository/BookshelfSettingsRepository（同 getter 语义）；
 *  - Glide ImageLoader / BookCover.defaultDrawable → BookCoverPort（未注入 → 'getCover error'）；
 *  - BookHelp.getContent 缓存 → BookContentCachePort（未注入 → 直接走 WebBook 抓取）；
 *  - LocalBook.getChapterList / saveBookFile / importFile → BookLocalBookPort（未注入 → 对应错误文案）；
 *  - ReadBook.book / webBookProgress → BookReadStatePort（未注入 → 跳过同步态回写）；
 *  - CastAssignmentStore.labelsForChapter → BookCastLabelsPort（未注入 → 空 labels）；
 *  - AndroidReaderHtmlSemanticTextResolver → feature/reader/core/source/ReaderHtmlText.ets#htmlToReaderText；
 *  - ContentProcessor.get(book) / captureSettings → service/BookContentAdapter#createContentProcessor + 本地设置读；
 *  - Book.save()/delete() → BookDao.has/insert/update/delete 内联；Book.save 的 tag 规则应用未在本文件重复执行；
 *  - AppWebDav.uploadBookProgress 的 onSuccess 回调 → 以 Promise<boolean> 返回值判断后写 syncTime；
 *  - GSON.fromJsonObject<Book/BookProgress> → JSON.parse + 字段逐项读取；
 *  - utils.cnCompare → utils/StringExtensions.ets#cnCompare；
 *  - CacheManager → help/CacheManager.ets 同名静态方法；stackTraceStr → utils/ThrowableExtensions.ets。
 * 本文件为 B 档替身面，未进入 golden（见卡 #682 / cases/data-d1-api/README.md 的 B 档缺口段）。
 */
import { ReturnData } from '../ReturnData';
import { ReaderWebChapter } from '../ReaderWebChapter';
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookSource } from '../../data/entities/BookSource';
import { BookProgress } from '../../data/entities/BookProgress';
import { BookshelfSettingsRepository } from '../../data/repository/BookshelfSettingsRepository';
import { AppModule } from '../../di/AppModule';
import { ImageProvider } from '../../model/ImageProvider';
import { WebBook } from '../../model/webBook/WebBook';
import { AppWebDav } from '../../help/AppWebDav';
import { CacheManager } from '../../help/CacheManager';
import {
  ReaderChapterSource,
  ReaderChapterSourceParser,
} from '../../feature/reader/core/source/ReaderChapterSource';
import { htmlToReaderText } from '../../feature/reader/core/source/ReaderHtmlText';
import { createContentProcessor, filterTitleRules } from '../../service/BookContentAdapter';
import { cnCompare } from '../../utils/StringExtensions';
import { stackTraceStr } from '../../utils/ThrowableExtensions';

/** 上游 BookController.getCover 的图片解码面（Glide/BookCover 未移植） */
export interface BookCoverPort {
  loadCoverBitmap(path: string | null): Promise<Object | null>;
}

/** 上游 BookHelp.getContent(book, chapter) 的正文缓存面 */
export interface BookContentCachePort {
  getContent(book: Book, chapter: BookChapter): Promise<string | null>;
}

/** 上游 LocalBook.getChapterList / saveBookFile / importFile 的本地书面 */
export interface BookLocalBookPort {
  getChapterList(book: Book): Promise<BookChapter[]>;
  saveBookFile(fileDataPath: string, fileName: string): Promise<string>;
  importFile(uri: string): Promise<void>;
}

/** 上游 ReadBook.book / ReadBook.webBookProgress 的同步态面 */
export interface BookReadStatePort {
  isCurrentBook(bookUrl: string): boolean;
  clearCurrentBook(): void;
  onWebBookProgress(bookUrl: string, progress: BookProgress): void;
}

/** 上游 CastAssignmentStore.labelsForChapter 的朗读角色标记面 */
export interface BookCastLabelsPort {
  labelsForChapter(bookUrl: string, chapterIndex: number): Promise<Map<number, string>>;
}

type JsonRecord = Record<string, Object>;

function isRecord(value: Object | null | undefined): boolean {
  if (value === null || value === undefined) return false;
  if (typeof value !== 'object') return false;
  return !Array.isArray(value);
}

function textField(raw: JsonRecord, key: string, fallback: string): string {
  const value: Object | undefined = raw[key];
  return value === undefined || value === null ? fallback : String(value);
}

function nullableTextField(raw: JsonRecord, key: string, fallback: string | null): string | null {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null) return fallback;
  return String(value);
}

function numberField(raw: JsonRecord, key: string, fallback: number): number {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null) return fallback;
  const parsed: number = Number(value);
  return Number.isFinite(parsed) ? parsed : fallback;
}

function booleanField(raw: JsonRecord, key: string, fallback: boolean): boolean {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null) return fallback;
  if (typeof value === 'boolean') return value as boolean;
  return String(value) === 'true';
}

function parseJsonRecord(postData: string | null): JsonRecord | null {
  if (postData === null) return null;
  let parsed: Object | null = null;
  try {
    parsed = JSON.parse(postData) as Object | null;
  } catch (err) {
    return null;
  }
  if (!isRecord(parsed)) return null;
  return parsed as JsonRecord;
}

/** 上游 GSON.fromJsonObject<Book>(postData).getOrNull()：覆盖 BookController 用到的 Book 字段 */
function parseBookJson(postData: string | null): Book | null {
  const raw: JsonRecord | null = parseJsonRecord(postData);
  if (raw === null) return null;
  const book: Book = new Book();
  book.bookUrl = textField(raw, 'bookUrl', book.bookUrl);
  book.tocUrl = textField(raw, 'tocUrl', book.tocUrl);
  book.origin = textField(raw, 'origin', book.origin);
  book.originName = textField(raw, 'originName', book.originName);
  book.name = textField(raw, 'name', book.name);
  book.author = textField(raw, 'author', book.author);
  book.kind = nullableTextField(raw, 'kind', book.kind);
  book.customTag = nullableTextField(raw, 'customTag', book.customTag);
  book.coverUrl = nullableTextField(raw, 'coverUrl', book.coverUrl);
  book.customCoverUrl = nullableTextField(raw, 'customCoverUrl', book.customCoverUrl);
  book.intro = nullableTextField(raw, 'intro', book.intro);
  book.customIntro = nullableTextField(raw, 'customIntro', book.customIntro);
  book.remark = nullableTextField(raw, 'remark', book.remark);
  book.charset = nullableTextField(raw, 'charset', book.charset);
  book.type = numberField(raw, 'type', book.type);
  book.group = numberField(raw, 'group', book.group);
  book.isPrivate = booleanField(raw, 'isPrivate', book.isPrivate);
  book.latestChapterTitle = nullableTextField(raw, 'latestChapterTitle', book.latestChapterTitle);
  book.latestChapterTime = numberField(raw, 'latestChapterTime', book.latestChapterTime);
  book.lastCheckTime = numberField(raw, 'lastCheckTime', book.lastCheckTime);
  book.lastCheckCount = numberField(raw, 'lastCheckCount', book.lastCheckCount);
  book.totalChapterNum = numberField(raw, 'totalChapterNum', book.totalChapterNum);
  book.durChapterTitle = nullableTextField(raw, 'durChapterTitle', book.durChapterTitle);
  book.durChapterIndex = numberField(raw, 'durChapterIndex', book.durChapterIndex);
  book.durChapterPos = numberField(raw, 'durChapterPos', book.durChapterPos);
  book.durChapterTime = numberField(raw, 'durChapterTime', book.durChapterTime);
  book.wordCount = nullableTextField(raw, 'wordCount', book.wordCount);
  book.canUpdate = booleanField(raw, 'canUpdate', book.canUpdate);
  book.disableReadRecord = booleanField(raw, 'disableReadRecord', book.disableReadRecord);
  book.order = numberField(raw, 'order', book.order);
  book.originOrder = numberField(raw, 'originOrder', book.originOrder);
  book.variable = nullableTextField(raw, 'variable', book.variable);
  book.syncTime = numberField(raw, 'syncTime', book.syncTime);
  book.listIntro = nullableTextField(raw, 'listIntro', book.listIntro);
  book.addTime = numberField(raw, 'addTime', book.addTime);
  book.readTime = numberField(raw, 'readTime', book.readTime);
  return book;
}

function parseBookProgressJson(postData: string | null): BookProgress | null {
  const raw: JsonRecord | null = parseJsonRecord(postData);
  if (raw === null) return null;
  const progress: BookProgress = new BookProgress();
  progress.name = textField(raw, 'name', progress.name);
  progress.author = textField(raw, 'author', progress.author);
  progress.durChapterIndex = numberField(raw, 'durChapterIndex', progress.durChapterIndex);
  progress.durChapterPos = numberField(raw, 'durChapterPos', progress.durChapterPos);
  progress.durChapterTime = numberField(raw, 'durChapterTime', progress.durChapterTime);
  progress.durChapterTitle = nullableTextField(raw, 'durChapterTitle', progress.durChapterTitle);
  return progress;
}

function progressUrlOf(postData: string | null): string | null {
  const raw: JsonRecord | null = parseJsonRecord(postData);
  if (raw === null) return null;
  const url: Object | undefined = raw['url'];
  if (url === undefined || url === null) return null;
  return String(url);
}

function delay(ms: number): Promise<void> {
  return new Promise<void>((resolve: () => void): void => {
    setTimeout((): void => {
      resolve();
    }, ms);
  });
}

export class BookController {
  private static coverPort: BookCoverPort | null = null;
  private static contentCachePort: BookContentCachePort | null = null;
  private static localBookPort: BookLocalBookPort | null = null;
  private static readStatePort: BookReadStatePort | null = null;
  private static castLabelsPort: BookCastLabelsPort | null = null;
  private static readonly bookshelfRepository: BookshelfSettingsRepository = new BookshelfSettingsRepository();
  private static book: Book | null = null;
  private static bookSource: BookSource | null = null;
  private static bookUrl: string = '';

  static setCoverPort(port: BookCoverPort | null): void { BookController.coverPort = port; }
  static setContentCachePort(port: BookContentCachePort | null): void { BookController.contentCachePort = port; }
  static setLocalBookPort(port: BookLocalBookPort | null): void { BookController.localBookPort = port; }
  static setReadStatePort(port: BookReadStatePort | null): void { BookController.readStatePort = port; }
  static setCastLabelsPort(port: BookCastLabelsPort | null): void { BookController.castLabelsPort = port; }

  /** 书架所有书籍 */
  static async getBookshelf(parameters: Map<string, string[]>): Promise<ReturnData> {
    const allBooks: Book[] = await AppModule.book.getAll();
    let books: Book[];
    const sourceList: string[] | undefined = parameters.get('source');
    const source: string | null = sourceList !== undefined && sourceList.length > 0 ? sourceList[0] : null;
    if (source === 'legado-reader') {
      const sorted: Book[] = allBooks.slice();
      sorted.sort((a: Book, b: Book): number => b.durChapterTime - a.durChapterTime);
      books = [];
      const seen: Set<string> = new Set<string>();
      for (let i: number = 0; i < sorted.length; i++) {
        const key: string = sorted[i].author + '#' + sorted[i].name;
        if (!seen.has(key)) {
          seen.add(key);
          books.push(sorted[i]);
        }
      }
    } else {
      books = allBooks;
    }
    const returnData: ReturnData = new ReturnData();
    if (books.length === 0) {
      return returnData.setErrorMsg('还没有添加小说');
    }
    const bookshelfSort: number = BookController.bookshelfRepository.currentSettings.bookshelfSort;
    let data: Book[];
    if (bookshelfSort === 1) {
      data = books.slice();
      data.sort((a: Book, b: Book): number => b.latestChapterTime - a.latestChapterTime);
    } else if (bookshelfSort === 2) {
      data = books.slice();
      data.sort((a: Book, b: Book): number => cnCompare(a.name, b.name));
    } else if (bookshelfSort === 3) {
      data = books.slice();
      data.sort((a: Book, b: Book): number => a.order - b.order);
    } else {
      data = books.slice();
      data.sort((a: Book, b: Book): number => b.durChapterTime - a.durChapterTime);
    }
    return returnData.setData(data);
  }

  /** 获取封面 */
  static async getCover(parameters: Map<string, string[]>): Promise<ReturnData> {
    const returnData: ReturnData = new ReturnData();
    const pathList: string[] | undefined = parameters.get('path');
    const coverPath: string | null = pathList !== undefined && pathList.length > 0 ? pathList[0] : null;
    if (BookController.coverPort === null) {
      return returnData.setErrorMsg('getCover error');
    }
    try {
      const bitmap: Object | null = await BookController.coverPort.loadCoverBitmap(coverPath);
      if (bitmap === null) {
        return returnData.setErrorMsg('getCover error');
      }
      return returnData.setData(bitmap);
    } catch (err) {
      return returnData.setErrorMsg((err as Error).message.length > 0 ? (err as Error).message : 'getCover error');
    }
  }

  /** 获取正文图片 */
  static async getImg(parameters: Map<string, string[]>): Promise<ReturnData> {
    const returnData: ReturnData = new ReturnData();
    const urlList: string[] | undefined = parameters.get('url');
    const bookUrl: string | null = urlList !== undefined && urlList.length > 0 ? urlList[0] : null;
    if (bookUrl === null) {
      return returnData.setErrorMsg('bookUrl为空');
    }
    const pathList: string[] | undefined = parameters.get('path');
    const src: string | null = pathList !== undefined && pathList.length > 0 ? pathList[0] : null;
    if (src === null) {
      return returnData.setErrorMsg('图片链接为空');
    }
    const widthList: string[] | undefined = parameters.get('width');
    const width: number = widthList !== undefined && widthList.length > 0 ? Number(widthList[0]) : 640;
    if (BookController.bookUrl !== bookUrl) {
      const loadedBook: Book | null = await AppModule.book.getBook(bookUrl);
      if (loadedBook === null) {
        return returnData.setErrorMsg('bookUrl不对');
      }
      BookController.book = loadedBook;
      BookController.bookSource = await AppModule.bookSourceDao.getBookSource(loadedBook.origin);
    }
    BookController.bookUrl = bookUrl;
    const currentBook: Book | null = BookController.book;
    if (currentBook === null) {
      return returnData.setErrorMsg('bookUrl不对');
    }
    await ImageProvider.cacheImage(currentBook, src, BookController.bookSource);
    const bitmap = ImageProvider.getImage(currentBook, src, width);
    return returnData.setData(bitmap);
  }

  /** 更新目录 */
  static async refreshToc(parameters: Map<string, string[]>): Promise<ReturnData> {
    const returnData: ReturnData = new ReturnData();
    try {
      const urlList: string[] | undefined = parameters.get('url');
      const bookUrl: string | null = urlList !== undefined && urlList.length > 0 ? urlList[0] : null;
      if (bookUrl === null || bookUrl.length === 0) {
        return returnData.setErrorMsg('参数url不能为空，请指定书籍地址');
      }
      const book: Book | null = await AppModule.book.getBook(bookUrl);
      if (book === null) {
        return returnData.setErrorMsg('未在数据库找到对应书籍，请先添加');
      }
      if (Book.isLocal(book)) {
        if (BookController.localBookPort === null) {
          throw new Error('LocalBook 端口未接入');
        }
        const toc: BookChapter[] = await BookController.localBookPort.getChapterList(book);
        await AppModule.chapters.delByBook(book.bookUrl);
        await AppModule.chapters.insert(book.bookUrl, toc);
        await AppModule.book.update([book]);
        return returnData.setData(toc);
      }
      const bookSource: BookSource | null = await AppModule.bookSourceDao.getBookSource(book.origin);
      if (bookSource === null) {
        return returnData.setErrorMsg('未找到对应书源,请换源');
      }
      if (book.tocUrl.length === 0) {
        await WebBook.getBookInfoAwait(bookSource, book);
      }
      const toc: BookChapter[] = await WebBook.getChapterListAwait(bookSource, book);
      await AppModule.chapters.delByBook(book.bookUrl);
      await AppModule.chapters.insert(book.bookUrl, toc);
      await AppModule.book.update([book]);
      return returnData.setData(toc);
    } catch (err) {
      const message: string = (err as Error).message;
      return returnData.setErrorMsg(message.length > 0 ? message : 'refresh toc error');
    }
  }

  /** 获取目录 */
  static async getChapterList(parameters: Map<string, string[]>): Promise<ReturnData> {
    const urlList: string[] | undefined = parameters.get('url');
    const bookUrl: string | null = urlList !== undefined && urlList.length > 0 ? urlList[0] : null;
    const returnData: ReturnData = new ReturnData();
    if (bookUrl === null || bookUrl.length === 0) {
      return returnData.setErrorMsg('参数url不能为空，请指定书籍地址');
    }
    const chapterList: BookChapter[] = await AppModule.chapters.getChapterList(bookUrl);
    if (chapterList.length === 0) {
      return BookController.refreshToc(parameters);
    }
    return returnData.setData(chapterList);
  }

  /** 获取正文 */
  static async getBookContent(parameters: Map<string, string[]>): Promise<ReturnData> {
    const urlList: string[] | undefined = parameters.get('url');
    const bookUrl: string | null = urlList !== undefined && urlList.length > 0 ? urlList[0] : null;
    const indexList: string[] | undefined = parameters.get('index');
    const index: number = indexList !== undefined && indexList.length > 0 ? Number(indexList[0]) : NaN;
    const returnData: ReturnData = new ReturnData();
    if (bookUrl === null || bookUrl.length === 0) {
      return returnData.setErrorMsg('参数url不能为空，请指定书籍地址');
    }
    if (indexList === undefined || indexList.length === 0 || Number.isNaN(index)) {
      return returnData.setErrorMsg('参数index不能为空, 请指定目录序号');
    }
    const book: Book | null = await AppModule.book.getBook(bookUrl);
    let chapter: BookChapter | null = await AppModule.chapters.getChapter(bookUrl, index);
    let wait: number = 0;
    while (chapter === null && wait < 30) {
      await delay(1000);
      chapter = await AppModule.chapters.getChapter(bookUrl, index);
      wait++;
    }
    if (book === null || chapter === null) {
      return returnData.setErrorMsg('未找到');
    }
    const targetBook: Book = book;
    const targetChapter: BookChapter = chapter;
    const formatList: string[] | undefined = parameters.get('format');
    const format: string = formatList !== undefined && formatList.length > 0 ? formatList[0] : '';
    const response = async (raw: string): Promise<ReturnData> => {
      const rules = await AppModule.replaceRules.getAll();
      const processor = createContentProcessor(targetBook, targetChapter, rules, null, null);
      const processed = processor.getContent(raw, false, true, true, true, null);
      if (format !== 'semantic') {
        return returnData.setData(processed.contents.join('\n'));
      }
      let labels: Map<number, string> = new Map<number, string>();
      if (AppModule.readAloudSettingsRepository.currentSettings.multiRoleCast) {
        if (BookController.castLabelsPort !== null) {
          labels = await BookController.castLabelsPort.labelsForChapter(targetBook.bookUrl, targetChapter.index);
        }
      }
      const title: string = targetChapter.getDisplayTitle(
        filterTitleRules(rules, targetBook),
        targetBook.getUseReplaceRule(true),
        true,
        AppModule.currentReadConfig.chineseConverterType,
      );
      const source: ReaderChapterSource = ReaderChapterSourceParser.parse(
        targetChapter.index,
        title,
        processed.contents,
        false,
        AppModule.currentReadConfig.adaptSpecialStyle,
        htmlToReaderText,
        labels,
      );
      return returnData.setData(ReaderWebChapter.fromSource(source));
    };
    let content: string | null = null;
    if (BookController.contentCachePort !== null) {
      content = await BookController.contentCachePort.getContent(targetBook, targetChapter);
    }
    if (content !== null) {
      return await response(content);
    }
    const bookSource: BookSource | null = await AppModule.bookSourceDao.getBookSource(targetBook.origin);
    if (bookSource === null) {
      return returnData.setErrorMsg('未找到书源');
    }
    try {
      content = await WebBook.getContentAwait(bookSource, targetBook, targetChapter);
      return await response(content);
    } catch (err) {
      returnData.setErrorMsg(stackTraceStr(err as Error));
    }
    return returnData;
  }

  /** 保存书籍 */
  static async saveBook(postData: string | null): Promise<ReturnData> {
    const returnData: ReturnData = new ReturnData();
    const book: Book | null = parseBookJson(postData);
    if (book !== null) {
      await AppWebDav.of(AppModule.backupSettingsRepository).uploadBookProgress(BookProgress.fromBook(book));
      if (await AppModule.book.has(book.bookUrl)) {
        await AppModule.book.update([book]);
      } else {
        await AppModule.book.insert([book]);
      }
      return returnData.setData('');
    }
    return returnData.setErrorMsg('格式不对');
  }

  /** 删除书籍 */
  static async deleteBook(postData: string | null): Promise<ReturnData> {
    const returnData: ReturnData = new ReturnData();
    const book: Book | null = parseBookJson(postData);
    if (book !== null) {
      if (BookController.readStatePort !== null && BookController.readStatePort.isCurrentBook(book.bookUrl)) {
        BookController.readStatePort.clearCurrentBook();
      }
      await AppModule.chapters.delByBook(book.bookUrl);
      await AppModule.book.delete([book]);
      return returnData.setData('');
    }
    return returnData.setErrorMsg('格式不对');
  }

  /** 保存进度 */
  static async saveBookProgress(postData: string | null): Promise<ReturnData> {
    const returnData: ReturnData = new ReturnData();
    const bookProgress: BookProgress | null = parseBookProgressJson(postData);
    if (bookProgress !== null) {
      const url: string | null = progressUrlOf(postData);
      const targetBook: Book | null = url === null || url.length === 0
        ? await AppModule.book.getBookByName(bookProgress.name, bookProgress.author)
        : await AppModule.book.getBook(url);
      if (targetBook !== null && targetBook.name === bookProgress.name && targetBook.author === bookProgress.author) {
        targetBook.durChapterIndex = bookProgress.durChapterIndex;
        targetBook.durChapterPos = bookProgress.durChapterPos;
        targetBook.durChapterTitle = bookProgress.durChapterTitle;
        targetBook.durChapterTime = bookProgress.durChapterTime;
        const uploaded: boolean = await AppWebDav.of(AppModule.backupSettingsRepository)
          .uploadBookProgress(bookProgress);
        if (uploaded) {
          targetBook.syncTime = Date.now();
        }
        await AppModule.book.update([targetBook]);
        if (BookController.readStatePort !== null && BookController.readStatePort.isCurrentBook(targetBook.bookUrl)) {
          BookController.readStatePort.onWebBookProgress(targetBook.bookUrl, bookProgress);
        }
        return returnData.setData('');
      }
    }
    return returnData.setErrorMsg('格式不对');
  }

  /** 添加本地书籍 */
  static async addLocalBook(parameters: Map<string, string[]>, files: Map<string, string>): Promise<ReturnData> {
    const returnData: ReturnData = new ReturnData();
    const nameList: string[] | undefined = parameters.get('fileName');
    const fileName: string | null = nameList !== undefined && nameList.length > 0 ? nameList[0] : null;
    if (fileName === null) {
      return returnData.setErrorMsg('fileName 不能为空');
    }
    const fileData: string | undefined = files.get('fileData');
    if (fileData === undefined) {
      return returnData.setErrorMsg('fileData 不能为空');
    }
    if (BookController.localBookPort === null) {
      return returnData.setErrorMsg('保存书籍错误\nLocalBook 端口未接入');
    }
    try {
      const uri: string = await BookController.localBookPort.saveBookFile(fileData, fileName);
      await BookController.localBookPort.importFile(uri);
    } catch (err) {
      const e: Error = err as Error;
      if (e.name === 'SecurityException') {
        return returnData.setErrorMsg('需重新设置书籍保存位置!');
      }
      return returnData.setErrorMsg('保存书籍错误\n' + e.message);
    }
    return returnData.setData(true);
  }

  /** 保存 web 阅读界面配置 */
  static async saveWebReadConfig(postData: string | null): Promise<ReturnData> {
    const returnData: ReturnData = new ReturnData();
    if (postData !== null) {
      CacheManager.put('webReadConfig', postData);
    } else {
      CacheManager.delete('webReadConfig');
    }
    return returnData.setData('');
  }

  /** 获取 web 阅读界面配置 */
  static async getWebReadConfig(): Promise<ReturnData> {
    const returnData: ReturnData = new ReturnData();
    const data: string | null = CacheManager.get('webReadConfig');
    if (data === null) {
      return returnData.setErrorMsg('没有配置');
    }
    return returnData.setData(data);
  }
}
