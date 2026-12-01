import { util } from '@kit.ArkTS';

/**
 * MangaReaderSessionModels —— 上游 domain/model/manga/MangaReaderSessionModels.kt（154 行，11 个类型）逐项复刻。
 *
 * 形态差异（沿用本仓既有做法）：
 *  - value class MangaSessionId -> 带 value 字段的类；companion create() -> 静态方法（UUID 去连字符）；
 *  - sealed interface -> abstract class + 子类（同 domain/model/AiMessageParts.ets 的判别联合写法）；
 *    Kotlin 的 data object（Empty / PreviousChapter / ...）-> 无字段子类；
 *  - Long -> number；Int? -> number | null；List<T> -> T[]；
 *  - MangaSessionState 的两个方法（accepts / tokenFor）保留真实实现，不是纯数据。
 */
export class MangaSessionId {
  readonly value: string;

  constructor(value: string) {
    this.value = value;
  }

  /** 上游 companion object { fun create(): MangaSessionId = MangaSessionId(Uuid.random().toString()) } */
  static create(): MangaSessionId {
    return new MangaSessionId(util.generateRandomUUID(true));
  }
}

export class MangaBookState {
  readonly bookUrl: string;
  readonly name: string;
  readonly author: string;
  readonly coverUrl: string | null;
  readonly customCoverUrl: string | null;
  readonly sourceOrigin: string | null;
  readonly sourceName: string;
  readonly sourceType: number | null;
  readonly inBookshelf: boolean;
  readonly scrollMode: number | null;
  readonly sidePaddingDp: number | null;
  readonly isLocal: boolean;
  /** 目录标题保留下来，章节切换时在页面加载前就能显示信息 */
  readonly chapterTitles: string[];

  constructor(bookUrl: string, name: string, author: string, coverUrl: string | null,
    customCoverUrl: string | null, sourceOrigin: string | null, sourceName: string,
    sourceType: number | null, inBookshelf: boolean, scrollMode: number | null,
    sidePaddingDp: number | null, isLocal: boolean, chapterTitles: string[]) {
    this.bookUrl = bookUrl;
    this.name = name;
    this.author = author;
    this.coverUrl = coverUrl;
    this.customCoverUrl = customCoverUrl;
    this.sourceOrigin = sourceOrigin;
    this.sourceName = sourceName;
    this.sourceType = sourceType;
    this.inBookshelf = inBookshelf;
    this.scrollMode = scrollMode;
    this.sidePaddingDp = sidePaddingDp;
    this.isLocal = isLocal;
    this.chapterTitles = chapterTitles;
  }
}

export class MangaBookPresentation {
  readonly scrollMode: number | null;
  readonly sidePaddingDp: number | null;

  constructor(scrollMode: number | null, sidePaddingDp: number | null) {
    this.scrollMode = scrollMode;
    this.sidePaddingDp = sidePaddingDp;
  }
}

export class OpenedMangaBook {
  readonly book: MangaBookState;
  readonly chapterIndex: number;
  readonly pageIndex: number;
  readonly chapterCount: number;
  readonly newerProgress: MangaProgressState | null;

  constructor(book: MangaBookState, chapterIndex: number, pageIndex: number, chapterCount: number,
    newerProgress: MangaProgressState | null = null) {
    this.book = book;
    this.chapterIndex = chapterIndex;
    this.pageIndex = pageIndex;
    this.chapterCount = chapterCount;
    this.newerProgress = newerProgress;
  }
}

export class MangaLoadToken {
  readonly sessionId: MangaSessionId;
  readonly revision: number;
  readonly bookUrl: string;
  readonly chapterIndex: number;

  constructor(sessionId: MangaSessionId, revision: number, bookUrl: string, chapterIndex: number) {
    this.sessionId = sessionId;
    this.revision = revision;
    this.bookUrl = bookUrl;
    this.chapterIndex = chapterIndex;
  }
}

/** 上游 sealed interface MangaChapterState */
export abstract class MangaChapterState {
  readonly kind: string;

  constructor(kind: string) {
    this.kind = kind;
  }
}

export class MangaChapterStateEmpty extends MangaChapterState {
  constructor() {
    super('Empty');
  }
}

export class MangaChapterStateLoading extends MangaChapterState {
  readonly token: MangaLoadToken;

  constructor(token: MangaLoadToken) {
    super('Loading');
    this.token = token;
  }
}

export class MangaChapterStateReady extends MangaChapterState {
  readonly token: MangaLoadToken;
  readonly chapter: MangaChapterContent;

  constructor(token: MangaLoadToken, chapter: MangaChapterContent) {
    super('Ready');
    this.token = token;
    this.chapter = chapter;
  }
}

export class MangaChapterStateFailed extends MangaChapterState {
  readonly token: MangaLoadToken;
  readonly message: string;
  readonly retryable: boolean;

  constructor(token: MangaLoadToken, message: string, retryable: boolean = true) {
    super('Failed');
    this.token = token;
    this.message = message;
    this.retryable = retryable;
  }
}

export class MangaSessionState {
  readonly sessionId: MangaSessionId;
  readonly revision: number;
  readonly book: MangaBookState | null;
  readonly chapterIndex: number;
  readonly pageIndex: number;
  readonly chapterCount: number;
  readonly previousChapter: MangaChapterState;
  readonly currentChapter: MangaChapterState;
  readonly nextChapter: MangaChapterState;
  readonly resumed: boolean;
  readonly openError: string | null;

  constructor(sessionId: MangaSessionId, revision: number = 0, book: MangaBookState | null = null,
    chapterIndex: number = 0, pageIndex: number = 0, chapterCount: number = 0,
    previousChapter: MangaChapterState = new MangaChapterStateEmpty(),
    currentChapter: MangaChapterState = new MangaChapterStateEmpty(),
    nextChapter: MangaChapterState = new MangaChapterStateEmpty(),
    resumed: boolean = false, openError: string | null = null) {
    this.sessionId = sessionId;
    this.revision = revision;
    this.book = book;
    this.chapterIndex = chapterIndex;
    this.pageIndex = pageIndex;
    this.chapterCount = chapterCount;
    this.previousChapter = previousChapter;
    this.currentChapter = currentChapter;
    this.nextChapter = nextChapter;
    this.resumed = resumed;
    this.openError = openError;
  }

  /** 上游 fun accepts(token: MangaLoadToken): Boolean */
  accepts(token: MangaLoadToken): boolean {
    return token.sessionId.value === this.sessionId.value
      && token.revision === this.revision
      && (this.book !== null && token.bookUrl === this.book.bookUrl);
  }

  /** 上游 fun tokenFor(chapterIndex: Int): MangaLoadToken? */
  tokenFor(chapterIndex: number): MangaLoadToken | null {
    if (this.book === null) {
      return null;
    }
    return new MangaLoadToken(this.sessionId, this.revision, this.book.bookUrl, chapterIndex);
  }
}

/** 上游 sealed interface MangaSessionCommand（17 个变体） */
export abstract class MangaSessionCommand {
  readonly kind: string;

  constructor(kind: string) {
    this.kind = kind;
  }
}

export class MangaSessionCommandOpen extends MangaSessionCommand {
  readonly bookUrl: string | null;
  readonly inBookshelf: boolean;
  readonly chapterChanged: boolean;

  constructor(bookUrl: string | null, inBookshelf: boolean, chapterChanged: boolean) {
    super('Open');
    this.bookUrl = bookUrl;
    this.inBookshelf = inBookshelf;
    this.chapterChanged = chapterChanged;
  }
}

export class MangaSessionCommandOpenChapter extends MangaSessionCommand {
  readonly chapterIndex: number;
  readonly pageIndex: number;

  constructor(chapterIndex: number, pageIndex: number = 0) {
    super('OpenChapter');
    this.chapterIndex = chapterIndex;
    this.pageIndex = pageIndex;
  }
}

export class MangaSessionCommandPreviousChapter extends MangaSessionCommand {
  constructor() {
    super('PreviousChapter');
  }
}

export class MangaSessionCommandNextChapter extends MangaSessionCommand {
  constructor() {
    super('NextChapter');
  }
}

export class MangaSessionCommandPromoteVisibleChapter extends MangaSessionCommand {
  readonly chapterIndex: number;
  readonly pageIndex: number;

  constructor(chapterIndex: number, pageIndex: number) {
    super('PromoteVisibleChapter');
    this.chapterIndex = chapterIndex;
    this.pageIndex = pageIndex;
  }
}

export class MangaSessionCommandVisiblePageChanged extends MangaSessionCommand {
  readonly chapterIndex: number;
  readonly pageIndex: number;

  constructor(chapterIndex: number, pageIndex: number) {
    super('VisiblePageChanged');
    this.chapterIndex = chapterIndex;
    this.pageIndex = pageIndex;
  }
}

export class MangaSessionCommandPersistVisibleProgress extends MangaSessionCommand {
  constructor() {
    super('PersistVisibleProgress');
  }
}

export class MangaSessionCommandRetryChapter extends MangaSessionCommand {
  readonly chapterIndex: number;

  constructor(chapterIndex: number) {
    super('RetryChapter');
    this.chapterIndex = chapterIndex;
  }
}

export class MangaSessionCommandRequestAdjacentChapter extends MangaSessionCommand {
  readonly chapterIndex: number;

  constructor(chapterIndex: number) {
    super('RequestAdjacentChapter');
    this.chapterIndex = chapterIndex;
  }
}

export class MangaSessionCommandPrefetchCountChanged extends MangaSessionCommand {
  readonly nextCount: number;
  readonly prevCount: number;
  readonly autoOfflineCache: boolean;

  constructor(nextCount: number, prevCount: number, autoOfflineCache: boolean = true) {
    super('PrefetchCountChanged');
    this.nextCount = nextCount;
    this.prevCount = prevCount;
    this.autoOfflineCache = autoOfflineCache;
  }
}

export class MangaSessionCommandBookPresentationObserved extends MangaSessionCommand {
  readonly bookUrl: string;
  readonly presentation: MangaBookPresentation;

  constructor(bookUrl: string, presentation: MangaBookPresentation) {
    super('BookPresentationObserved');
    this.bookUrl = bookUrl;
    this.presentation = presentation;
  }
}

export class MangaSessionCommandApplyProgress extends MangaSessionCommand {
  readonly progress: MangaProgressState;

  constructor(progress: MangaProgressState) {
    super('ApplyProgress');
    this.progress = progress;
  }
}

/**
 * 上游 ChapterLoaded(token, result: Result<MangaChapterContent>)。
 * 本端没有 Kotlin Result：成功/失败两态直接展开成 content / errorMessage 两个字段，
 * 由执行侧按「content !== null」判定（语义等价，且不引入新的包装类型）。
 */
export class MangaSessionCommandChapterLoaded extends MangaSessionCommand {
  readonly token: MangaLoadToken;
  readonly content: MangaChapterContent | null;
  readonly errorMessage: string | null;

  constructor(token: MangaLoadToken, content: MangaChapterContent | null,
    errorMessage: string | null = null) {
    super('ChapterLoaded');
    this.token = token;
    this.content = content;
    this.errorMessage = errorMessage;
  }
}

export class MangaSessionCommandResume extends MangaSessionCommand {
  constructor() {
    super('Resume');
  }
}

export class MangaSessionCommandPause extends MangaSessionCommand {
  constructor() {
    super('Pause');
  }
}

export class MangaSessionCommandNetworkAvailable extends MangaSessionCommand {
  constructor() {
    super('NetworkAvailable');
  }
}

export class MangaSessionCommandClose extends MangaSessionCommand {
  constructor() {
    super('Close');
  }
}

/** 上游 sealed interface MangaSessionEvent（3 个变体） */
export abstract class MangaSessionEvent {
  readonly kind: string;

  constructor(kind: string) {
    this.kind = kind;
  }
}

export class MangaSessionEventConfirmProgress extends MangaSessionEvent {
  readonly progress: MangaProgressState;

  constructor(progress: MangaProgressState) {
    super('ConfirmProgress');
    this.progress = progress;
  }
}

export class MangaSessionEventMessage extends MangaSessionEvent {
  readonly message: string;

  constructor(message: string) {
    super('Message');
    this.message = message;
  }
}

export class MangaSessionEventOpenPaymentUrl extends MangaSessionEvent {
  readonly url: string;
  readonly sourceOrigin: string | null;
  readonly sourceName: string | null;
  readonly sourceType: number | null;

  constructor(url: string, sourceOrigin: string | null, sourceName: string | null,
    sourceType: number | null) {
    super('OpenPaymentUrl');
    this.url = url;
    this.sourceOrigin = sourceOrigin;
    this.sourceName = sourceName;
    this.sourceType = sourceType;
  }
}

export class MangaProgressState {
  readonly bookName: string;
  readonly bookAuthor: string;
  readonly chapterIndex: number;
  readonly pageIndex: number;
  readonly chapterTitle: string | null;
  readonly updatedAt: number;

  constructor(bookName: string, bookAuthor: string, chapterIndex: number, pageIndex: number,
    chapterTitle: string | null, updatedAt: number) {
    this.bookName = bookName;
    this.bookAuthor = bookAuthor;
    this.chapterIndex = chapterIndex;
    this.pageIndex = pageIndex;
    this.chapterTitle = chapterTitle;
    this.updatedAt = updatedAt;
  }
}

export class MangaChapterContent {
  readonly chapterIndex: number;
  readonly chapterTitle: string;
  readonly chapterUrl: string | null;
  readonly pages: MangaPageContent[];
  readonly isVolume: boolean;
  /** 章节主体（上游 BookChapter.getFileName() 去后缀）；在线原图据此落到 book_cache/<书>/<主体>/images */
  readonly chapterSubject: string;

  constructor(chapterIndex: number, chapterTitle: string, chapterUrl: string | null,
    pages: MangaPageContent[], isVolume: boolean, chapterSubject: string) {
    this.chapterIndex = chapterIndex;
    this.chapterTitle = chapterTitle;
    this.chapterUrl = chapterUrl;
    this.pages = pages;
    this.isVolume = isVolume;
    this.chapterSubject = chapterSubject;
  }
}

export class MangaPageContent {
  readonly imageUrl: string;
  readonly pageIndex: number;
  readonly pageCount: number;

  constructor(imageUrl: string, pageIndex: number, pageCount: number) {
    this.imageUrl = imageUrl;
    this.pageIndex = pageIndex;
    this.pageCount = pageCount;
  }
}
