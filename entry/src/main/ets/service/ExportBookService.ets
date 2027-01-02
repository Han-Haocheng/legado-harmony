/**
 * 导出书籍服务（纯逻辑子集 + 端口注入）。上游：app/src/main/java/io/legado/app/service/ExportBookService.kt
 * （1,027 行），pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 转写面（1:1 纯逻辑）：
 *  - 导出队列编排（waitExportBooks/ExportConfig/exportProgress/exportMsg/exportBookUpdateFlow）；
 *  - 导出计划与文件名（getExportFileName / getTranslatedFileName / 集号文件名）；
 *  - txt 组装（getAllContents / getExportData 的可确定部分）、epub 组装编排（setAssets/setCover/setEpubContent/fixPic）；
 *  - CustomExporter 的 parseScope / paresNumOfEpub / 章节范围与进度 / 多 epub 分片；
 *  - 失败回滚（exportMsg 错误文案、finally 清除 exportProgress、通知刷新、继续下一本）。
 *
 * 平台边界（端口注入；未注入 fail-closed）：文件 IO、epublib 写侧、WebDAV 上传、Glide 封面、
 * BookHelp 正文/图片、ContentProcessor、MixedContentSegments、LocalBook/ReadBook、TranslationCache、
 * 设置网关与漫画导出网关全部经 ExportBookPorts 注入；本文件不伪造响应、不写假字节。
 * 四档登记与可证/失效范围见 docs/known-deviations.md「其余逻辑根批 M-5b-2」。
 */
import { AppConst } from '../constant/AppConst';
import { AppPattern } from '../constant/AppPattern';
import { EventBus } from '../constant/EventBus';
import { IntentAction } from '../constant/IntentAction';
import { NotificationId } from '../constant/NotificationId';
import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { ReplaceRule } from '../data/entities/ReplaceRule';
import { BookExportSettings } from '../help/config/settings/BookExportSettings';
import { NoStackTraceException } from '../exception/NoStackTraceException';

/** 上游 private enum class ContentSource */
export enum ContentSource {
  Original = 0,
  Translation = 1,
}

/** 上游通知文本常量（R.string 键名，值由宿主按资源解析） */
const RES_SERVICE_STARTING: string = 'service_starting';
const RES_EXPORT_WAIT: string = 'export_wait';
const RES_EXPORT_BOOK: string = 'export_book';
const RES_EXPORT_BOOK_NOTIFICATION_CONTENT: string = 'export_book_notification_content';
const RES_EXPORT_SUCCESS: string = 'export_success';
const RES_MANGA_CHECKING: string = 'feature_manga_export_checking';
const RES_MANGA_PROGRESS: string = 'feature_manga_export_progress';
const RES_AUTHOR_SHOW: string = 'author_show';
const RES_INTRO_SHOW: string = 'intro_show';
const RES_IMG_COVER: string = 'img_cover';
const RES_BOOK_INTRO: string = 'book_intro';
const RES_CANCEL: string = 'cancel';
const ICON_EXPORT: string = 'ic_export';
const ICON_STOP_BLACK: string = 'ic_stop_black_24dp';
const VISIBILITY_PUBLIC: number = 1;
const LOCK_EMOJI: string = '\uD83D\uDD12';

/** 上游 android.content.Intent 的最小面（action + String/Int extras） */
export class ExportBookServiceIntent {
  action: string = '';
  private readonly extras: Map<string, string | number> = new Map<string, string | number>();

  constructor(action: string = '') {
    this.action = action;
  }

  putStringExtra(key: string, value: string): ExportBookServiceIntent {
    this.extras.set(key, value);
    return this;
  }

  putIntExtra(key: string, value: number): ExportBookServiceIntent {
    this.extras.set(key, value);
    return this;
  }

  getStringExtra(key: string): string | null {
    if (!this.extras.has(key)) {
      return null;
    }
    const value: string | number = this.extras.get(key) as string | number;
    return typeof value === 'string' ? value as string : null;
  }

  getIntExtra(key: string, defaultValue: number): number {
    if (!this.extras.has(key)) {
      return defaultValue;
    }
    const value: string | number = this.extras.get(key) as string | number;
    return typeof value === 'number' ? value as number : defaultValue;
  }
}

/** PendingIntent 等价物（activityPendingIntent / servicePendingIntent 的返回） */
export class ExportBookPendingIntent {
  readonly kind: string;
  readonly code: string;

  constructor(kind: string, code: string) {
    this.kind = kind;
    this.code = code;
  }

  toString(): string {
    return this.kind + ':' + this.code;
  }
}

/** NotificationCompat.Builder.build() 快照 */
export class ExportBookNotificationSpec {
  channelId: string = '';
  smallIcon: string = '';
  subText: string = '';
  visibility: number = 0;
  group: string = '';
  groupSummary: boolean = false;
  contentIntent: string = '';
  contentText: string = '';
  deleteIntent: string = '';
  onlyAlertOnce: boolean = false;
  ongoing: boolean = false;
  actions: string[] = [];

  snapshot(): string {
    return 'channel=' + this.channelId +
      ';icon=' + this.smallIcon +
      ';subText=' + this.subText +
      ';visibility=' + this.visibility +
      ';group=' + this.group +
      ';groupSummary=' + this.groupSummary +
      ';contentIntent=' + this.contentIntent +
      ';contentText=' + this.contentText +
      ';deleteIntent=' + this.deleteIntent +
      ';onlyAlertOnce=' + this.onlyAlertOnce +
      ';ongoing=' + this.ongoing +
      ';actions=' + this.actions.join('|');
  }
}

/** NotificationCompat.Builder 等价物（宿主实现；字段语义与 Android Builder 同名） */
export interface ExportBookNotificationBuilder {
  setSmallIcon(icon: string): ExportBookNotificationBuilder;
  setSubText(text: string): ExportBookNotificationBuilder;
  setVisibility(visibility: number): ExportBookNotificationBuilder;
  setGroup(group: string): ExportBookNotificationBuilder;
  setGroupSummary(summary: boolean): ExportBookNotificationBuilder;
  setContentIntent(intent: ExportBookPendingIntent): ExportBookNotificationBuilder;
  setContentText(text: string): ExportBookNotificationBuilder;
  setDeleteIntent(intent: ExportBookPendingIntent): ExportBookNotificationBuilder;
  setOnlyAlertOnce(onlyAlertOnce: boolean): ExportBookNotificationBuilder;
  setOngoing(ongoing: boolean): ExportBookNotificationBuilder;
  addAction(icon: string, title: string, intent: ExportBookPendingIntent): ExportBookNotificationBuilder;
  build(): ExportBookNotificationSpec;
}

/** 平台宿主端口：资源串/通知/前台/stopSelf/PendingIntent/EventBus/AppLog/资产读取/时钟/包名 */
export interface ExportBookServiceHost {
  getString(resName: string, args: Array<string | number> | null): string;
  toastOnUi(message: string | null): void;
  newNotificationBuilder(channelId: string): ExportBookNotificationBuilder;
  notify(id: number, notification: ExportBookNotificationSpec): void;
  cancel(id: number): void;
  startForeground(id: number, notification: ExportBookNotificationSpec): void;
  stopSelf(): void;
  activityPendingIntent(code: string): ExportBookPendingIntent;
  servicePendingIntent(action: string): ExportBookPendingIntent;
  postEvent(event: string, value: string): void;
  appLog(message: string, error: Object | null): void;
  readAsset(path: string): Uint8Array;
  readAssetText(path: string): string;
  currentTimeMillis(): number;
  packageName(): string;
}

/** 数据端口：appDb.bookDao/bookChapterDao、LocalBook.getChapterList、ReadBook.onChapterListUpdated */
export interface ExportBookDataPort {
  getBook(bookUrl: string): Promise<Book | null>;
  getChapterList(bookUrl: string): Promise<BookChapter[]>;
  getChapterCount(bookUrl: string): Promise<number>;
  delByBook(bookUrl: string): Promise<void>;
  insertChapters(chapters: BookChapter[]): Promise<void>;
  updateBook(book: Book): Promise<void>;
  localBookGetChapterList(book: Book): Promise<BookChapter[]>;
  onChapterListUpdated(book: Book): void;
}

/** 设置网关端口（上游五个 *SettingsGateway.currentSettings 快照） */
export interface ExportBookSettingsPort {
  bookExportSettings(): BookExportSettings;
  targetLanguage(): string;
  replaceEnableDefault(): boolean;
  chineseConverterType(): number;
}

/** TranslationCacheGateway（导出只用到两项） */
export interface ExportTranslationCachePort {
  getCacheFileExists(book: Book, chapter: BookChapter, targetLanguage: string): boolean;
  readTranslation(book: Book, chapter: BookChapter, targetLanguage: string): Promise<string | null>;
}

/** ContentProcessor 实例端口 */
export interface ExportContentProcessorPort {
  getContent(book: Book, chapter: BookChapter, content: string, includeTitle: boolean,
    useReplace: boolean, chineseConvert: boolean, reSegment: boolean): string;
  getTitleReplaceRules(): ReplaceRule[];
}

/** BookHelp.getImage 返回的文件引用（exists / parent / 读取字节） */
export interface ExportImageFileRef {
  readonly path: string;
  readonly parentDir: string;
  exists(): boolean;
  bytes(): Uint8Array;
}

/** 内容端口：BookHelp / ContentProcessor / MixedContentSegments / 纯工具函数 */
export interface ExportBookContentPort {
  bookGetContent(book: Book, chapter: BookChapter): Promise<string | null>;
  createContentProcessor(bookName: string, bookOrigin: string): ExportContentProcessorPort;
  toPlainText(content: string): string;
  htmlFormat(html: string | null): string;
  getAbsoluteUrl(baseUrl: string | null, relativePath: string): string;
  getImage(book: Book, chapter: BookChapter, src: string): ExportImageFileRef;
  getImageSuffix(src: string): string;
  md5Encode16(text: string): string;
  evalEpisodeExportFileName(book: Book, epubIndex: number, jsStr: string): string;
  normalizeFileName(name: string): string;
  cnCompare(a: string, b: string): number;
  nameExcludeExtension(path: string): string;
}

/** 文件输出流端口（txt 走 bufferedWriter；epub 写侧经 epub 端口消费，二进制走 writeBytes） */
export interface ExportOutputStream {
  bufferedWriter(charset: string): ExportTextWriter;
  /** 上游 java.io.OutputStream.write(byte[])：epub 打包字节直写（zip 二进制，不经文本 writer） */
  writeBytes(bytes: Uint8Array): void;
  close(): void;
}

export interface ExportTextWriter {
  write(text: string): void;
  close(): void;
}

/** FileDoc 目录面端口 */
export interface ExportFileDoc {
  readonly name: string;
  readonly isDir: boolean;
  readonly uri: string;
  find(name: string): ExportFileDoc | null;
  delete(): void;
  createFileIfNotExist(name: string, subDirs: string[] | null): ExportFileDoc;
  openOutputStream(): ExportOutputStream;
  writeFile(source: ExportImageFileRef): void;
  readText(): string;
  readBytes(): Uint8Array;
  list(): ExportFileDoc[] | null;
}

export interface ExportBookFilePort {
  fromDir(path: string): ExportFileDoc;
}

/** epub 组装元数据（Me.ag2s.epublib Metadata 的端口数据形） */
export class ExportEpubMetadata {
  titles: string[] = [];
  authors: string[] = [];
  language: string = '';
  dates: string[] = [];
  publishers: string[] = [];
  descriptions: string[] = [];
}

/** epub 写侧句柄（不透明） */
export interface ExportEpubBook {
  readonly bookId: string;
}

export interface ExportEpubResource {
  readonly href: string;
}

export interface ExportEpubSection {
  readonly href: string;
}

/** epublib 写侧端口（EpubBook/Metadata/Resource/ResourceUtil/LazyResource/EpubWriter） */
export interface ExportEpubPort {
  createBook(): ExportEpubBook;
  setVersion(book: ExportEpubBook, version: string): void;
  newDate(): string;
  setMetadata(book: ExportEpubBook, metadata: ExportEpubMetadata): void;
  setCoverImage(book: ExportEpubBook, sourcePath: string, href: string): void;
  addResourceBytes(book: ExportEpubBook, bytes: Uint8Array, href: string): void;
  createPublicResource(name: string, author: string, intro: string | null, kind: string | null,
    wordCount: string | null, text: string, href: string): ExportEpubResource;
  createChapterResource(title: string, content: string, contentModel: string, href: string): ExportEpubResource;
  createLazyImageResource(parentDir: string, href: string, originalHref: string): ExportEpubResource;
  addSection(book: ExportEpubBook, title: string, resource: ExportEpubResource): ExportEpubSection;
  addSectionUnder(book: ExportEpubBook, parent: ExportEpubSection, title: string,
    resource: ExportEpubResource): ExportEpubSection;
  addAllResources(book: ExportEpubBook, resources: ExportEpubResource[]): void;
  write(book: ExportEpubBook, out: ExportOutputStream,
    progress: ((total: number, progress: number) => void) | null): Promise<void>;
}

/** Glide 封面端口 */
export interface ExportBookCoverPort {
  getCoverFile(book: Book): string;
}

/** AppWebDav.exportWebDav 端口 */
export interface ExportWebDavPort {
  exportWebDav(uri: string, fileName: string): Promise<void>;
}

/** MangaExportGateway 端口 */
export interface ExportMangaPort {
  export(bookUrl: string, destination: string, format: string, fileNameTemplate: string | null,
    onProgress: (completed: number, total: number) => void): Promise<string>;
}

/** 全部注入端口（未注入 fail-closed） */
export interface ExportBookPorts {
  host: ExportBookServiceHost;
  data: ExportBookDataPort;
  settings: ExportBookSettingsPort;
  translation: ExportTranslationCachePort;
  content: ExportBookContentPort;
  files: ExportBookFilePort;
  epub: ExportEpubPort;
  cover: ExportBookCoverPort;
  webdav: ExportWebDavPort | null;
  manga: ExportMangaPort | null;
}

/** 上游 data class ExportConfig */
export class ExportConfig {
  readonly path: string;
  readonly type: string;
  readonly epubSize: number;
  readonly epubScope: string | null;
  readonly settings: BookExportSettings;
  readonly targetLanguage: string;
  readonly defaultReplaceEnabled: boolean;
  readonly chineseConverterType: number;

  constructor(path: string, type: string, epubSize: number, epubScope: string | null,
    settings: BookExportSettings, targetLanguage: string, defaultReplaceEnabled: boolean,
    chineseConverterType: number) {
    this.path = path;
    this.type = type;
    this.epubSize = epubSize;
    this.epubScope = epubScope;
    this.settings = settings;
    this.targetLanguage = targetLanguage;
    this.defaultReplaceEnabled = defaultReplaceEnabled;
    this.chineseConverterType = chineseConverterType;
  }
}

/** 上游 private data class SrcData */
export class ExportSrcData {
  readonly chapter: BookChapter;
  readonly index: number;
  readonly src: string;

  constructor(chapter: BookChapter, index: number, src: string) {
    this.chapter = chapter;
    this.index = index;
    this.src = src;
  }
}

/** 上游 data class ExportChapter */
export class ExportChapter {
  readonly title: string;
  readonly chapterResource: ExportEpubResource;
  readonly resources: ExportEpubResource[];
  readonly chapter: BookChapter;

  constructor(title: string, chapterResource: ExportEpubResource, resources: ExportEpubResource[],
    chapter: BookChapter) {
    this.title = title;
    this.chapterResource = chapterResource;
    this.resources = resources;
    this.chapter = chapter;
  }
}

class ExportData {
  text: string = '';
  srcList: ExportSrcData[] | null = null;
}

class FixPicResult {
  text: string = '';
  resources: ExportEpubResource[] = [];

  constructor(text: string, resources: ExportEpubResource[]) {
    this.text = text;
    this.resources = resources;
  }
}

class EpisodeFileEntry {
  readonly fileName: string;
  readonly epubBook: ExportEpubBook;

  constructor(fileName: string, epubBook: ExportEpubBook) {
    this.fileName = fileName;
    this.epubBook = epubBook;
  }
}

class EpisodeCreateResult {
  readonly contentModel: string;
  readonly list: EpisodeFileEntry[];

  constructor(contentModel: string, list: EpisodeFileEntry[]) {
    this.contentModel = contentModel;
    this.list = list;
  }
}

/** 上游 exportBookUpdateFlow（SharedFlow<String> 的订阅面） */
export class ExportBookUpdateFlow {
  private listeners: Array<(bookUrl: string) => void> = [];

  subscribe(listener: (bookUrl: string) => void): () => void {
    this.listeners.push(listener);
    const self: ExportBookUpdateFlow = this;
    return (): void => {
      const index: number = self.listeners.indexOf(listener);
      if (index >= 0) {
        self.listeners.splice(index, 1);
      }
    };
  }

  tryEmit(bookUrl: string): void {
    const snapshot: Array<(bookUrl: string) => void> = this.listeners.slice();
    for (const listener of snapshot) {
      listener(bookUrl);
    }
  }
}

/** 上游 BookExtensions.kt:635 getExportFileName(suffix, template)（纯逻辑 1:1 转写） */
export function getExportFileName(book: Book, suffix: string, template: string | null): string {
  if (template === null || template.trim().length === 0) {
    return book.name + ' 作者：' + book.getRealAuthor() + '.' + suffix;
  }
  try {
    const regex: RegExp = new RegExp('\\{([^}]*)\\}', 'g');
    let result: string = '';
    let lastEnd: number = 0;
    let match: RegExpExecArray | null = regex.exec(template);
    while (match !== null) {
      result += template.substring(lastEnd, match.index);
      const inside: string = match[1];
      const lower: string = inside.toLowerCase();
      let field: string | null = null;
      if (lower === 'name') {
        field = book.name;
      } else if (lower === 'author') {
        field = book.getRealAuthor();
      } else if (lower === 'group') {
        field = String(book.group);
      } else if (lower === 'source') {
        field = book.originName;
      } else if (lower === 'remark') {
        const remarkValue: string | null = book.remark;
        field = remarkValue === null ? null : remarkValue;
      }
      if (field !== null) {
        result += field;
      } else {
        result += inside;
      }
      lastEnd = match.index + match[0].length;
      match = regex.exec(template);
    }
    if (lastEnd < template.length) {
      result += template.substring(lastEnd);
    }
    return result + '.' + suffix;
  } catch (e) {
    return book.name + ' 作者：' + book.getRealAuthor() + '.' + suffix;
  }
}

function errorMessage(error: Object): string {
  if (error instanceof Error) {
    const message: string = error.message;
    return message.length > 0 ? message : 'ERROR';
  }
  return 'ERROR';
}

function toIntStrict(text: string): number {
  if (!new RegExp('^[+-]?[0-9]+$').test(text)) {
    throw new Error('For input string: "' + text + '"');
  }
  return Number(text);
}

function imageSources(text: string): string[] {
  const regex: RegExp = new RegExp(AppPattern.imgPattern.source, 'g');
  const result: string[] = [];
  let match: RegExpExecArray | null = regex.exec(text);
  while (match !== null) {
    result.push(match[1]);
    match = regex.exec(text);
  }
  return result;
}

/** 导出书籍服务（上游 ExportBookService） */
export class ExportBookService {
  /** 上游 companion object：exportProgress / exportMsg / _exportBookUpdateFlow */
  static readonly exportProgress: Map<string, number> = new Map<string, number>();
  static readonly exportMsg: Map<string, string> = new Map<string, string>();
  static readonly exportBookUpdateFlow: ExportBookUpdateFlow = new ExportBookUpdateFlow();

  private ports: ExportBookPorts | null = null;
  private foreground: boolean = false;
  private groupKey: string = '';
  private readonly waitExportBooks: Map<string, ExportConfig> = new Map<string, ExportConfig>();
  private exportJobActive: boolean = false;
  /** 上游 inner class CustomExporter 需读取当前导出配置；ArkTS 无 inner class，同文件顶层类共享公开（同 #766 口径） */
  currentExportSettings: BookExportSettings = new BookExportSettings();
  private currentTargetLanguage: string = 'zh';
  currentDefaultReplaceEnabled: boolean = true;
  currentChineseConverterType: number = 0;
  private notificationContentText: string = '';

  constructor(ports: ExportBookPorts | null = null) {
    this.ports = ports;
    if (ports !== null) {
      this.groupKey = ports.host.packageName() + '.exportBook';
      this.notificationContentText = ports.host.getString(RES_SERVICE_STARTING, null);
    }
  }

  /** fail-closed：任何未注入端口的使用都抛错 */
  requirePorts(): ExportBookPorts {
    const ports: ExportBookPorts | null = this.ports;
    if (ports === null) {
      throw new Error('ExportBookService 端口未注入');
    }
    return ports;
  }

  requireWebDavPublic(): ExportWebDavPort {
    return this.requireWebDav();
  }

  private requireWebDav(): ExportWebDavPort {
    const webdav: ExportWebDavPort | null = this.requirePorts().webdav;
    if (webdav === null) {
      throw new Error('ExportBookService WebDAV 端口未注入');
    }
    return webdav;
  }

  /** 上游 BaseService 生命周期三行（D-2 不移植）的等价面 */
  baseOnCreate(): void {
    this.startForegroundNotification();
    this.foreground = true;
  }

  baseOnStartCommand(intent: ExportBookServiceIntent | null, flags: number, startId: number): number {
    if (!this.foreground) {
      this.startForegroundNotification();
      this.foreground = true;
    }
    return 1;
  }

  baseOnDestroy(): void {
    this.foreground = false;
  }

  /** 旧适配器/测试用：对应上游 export() 内 currentX 赋值四行 */
  configureCurrent(settings: BookExportSettings, targetLanguage: string, defaultReplaceEnabled: boolean,
    chineseConverterType: number): void {
    this.currentExportSettings = settings;
    this.currentTargetLanguage = targetLanguage;
    this.currentDefaultReplaceEnabled = defaultReplaceEnabled;
    this.currentChineseConverterType = chineseConverterType;
  }

  async onStartCommand(intent: ExportBookServiceIntent | null, flags: number, startId: number): Promise<number> {
    const ports: ExportBookPorts = this.requirePorts();
    const action: string | null = intent === null ? null : intent.action;
    if (action === IntentAction.start) {
      try {
        const intentValue: ExportBookServiceIntent = intent as ExportBookServiceIntent;
        const bookUrlValue: string | null = intentValue.getStringExtra('bookUrl');
        if (bookUrlValue === null) {
          throw new Error('bookUrl');
        }
        const bookUrl: string = bookUrlValue;
        if (!ExportBookService.exportProgress.has(bookUrl)) {
          const pathValue: string | null = intentValue.getStringExtra('exportPath');
          const typeValue: string | null = intentValue.getStringExtra('exportType');
          if (pathValue === null) {
            throw new Error('exportPath');
          }
          if (typeValue === null) {
            throw new Error('exportType');
          }
          const exportConfig: ExportConfig = new ExportConfig(
            pathValue,
            typeValue,
            intentValue.getIntExtra('epubSize', 1),
            intentValue.getStringExtra('epubScope'),
            ports.settings.bookExportSettings(),
            ports.settings.targetLanguage(),
            ports.settings.replaceEnableDefault(),
            ports.settings.chineseConverterType(),
          );
          this.waitExportBooks.set(bookUrl, exportConfig);
          ExportBookService.exportMsg.set(bookUrl, ports.host.getString(RES_EXPORT_WAIT, null));
          this.notifyExportBookChanged(bookUrl);
          await this.export();
        }
      } catch (e) {
        ports.host.toastOnUi(errorMessage(e as Object));
      }
    } else if (action === IntentAction.stop) {
      ports.host.cancel(NotificationId.ExportBook);
      ports.host.stopSelf();
    }
    return this.baseOnStartCommand(intent, flags, startId);
  }

  onDestroy(): void {
    this.baseOnDestroy();
    ExportBookService.exportProgress.clear();
    ExportBookService.exportMsg.clear();
    this.waitExportBooks.forEach((value: ExportConfig, key: string): void => {
      this.notifyExportBookChanged(key);
    });
  }

  /** 上游 startForegroundNotification */
  startForegroundNotification(): void {
    const ports: ExportBookPorts = this.requirePorts();
    const notification: ExportBookNotificationSpec = ports.host
      .newNotificationBuilder(AppConst.channelIdDownload)
      .setSmallIcon(ICON_EXPORT)
      .setSubText(ports.host.getString(RES_EXPORT_BOOK, null))
      .setVisibility(VISIBILITY_PUBLIC)
      .setGroup(this.groupKey)
      .setGroupSummary(true)
      .build();
    ports.host.startForeground(NotificationId.ExportBookService, notification);
  }

  /** 上游 upExportNotification */
  private upExportNotification(finish: boolean = false): void {
    const ports: ExportBookPorts = this.requirePorts();
    const builder: ExportBookNotificationBuilder = ports.host
      .newNotificationBuilder(AppConst.channelIdDownload)
      .setSmallIcon(ICON_EXPORT)
      .setSubText(ports.host.getString(RES_EXPORT_BOOK, null))
      .setContentIntent(ports.host.activityPendingIntent('cacheActivity'))
      .setVisibility(VISIBILITY_PUBLIC)
      .setContentText(this.notificationContentText)
      .setDeleteIntent(ports.host.servicePendingIntent(IntentAction.stop))
      .setGroup(this.groupKey)
      .setOnlyAlertOnce(true);
    if (!finish) {
      builder.setOngoing(true);
      builder.addAction(ICON_STOP_BLACK, ports.host.getString(RES_CANCEL, null),
        ports.host.servicePendingIntent(IntentAction.stop));
    }
    ports.host.notify(NotificationId.ExportBook, builder.build());
  }

  /** 上游 export()：导出队列主循环 */
  private async export(): Promise<void> {
    if (this.exportJobActive) {
      return;
    }
    this.exportJobActive = true;
    try {
      while (true) {
        let firstUrl: string = '';
        let found: boolean = false;
        this.waitExportBooks.forEach((value: ExportConfig, key: string): void => {
          if (!found) {
            found = true;
            firstUrl = key;
          }
        });
        if (!found) {
          this.notificationContentText = '导出完成';
          this.upExportNotification(true);
          this.requirePorts().host.stopSelf();
          return;
        }
        const exportConfig: ExportConfig = this.waitExportBooks.get(firstUrl) as ExportConfig;
        ExportBookService.exportProgress.set(firstUrl, 0);
        this.waitExportBooks.delete(firstUrl);
        this.currentExportSettings = exportConfig.settings;
        this.currentTargetLanguage = exportConfig.targetLanguage;
        this.currentDefaultReplaceEnabled = exportConfig.defaultReplaceEnabled;
        this.currentChineseConverterType = exportConfig.chineseConverterType;
        const ports: ExportBookPorts = this.requirePorts();
        const book: Book | null = await ports.data.getBook(firstUrl);
        try {
          if (book === null) {
            throw new NoStackTraceException('获取' + firstUrl + '书籍出错');
          }
          const bk: Book = book;
          if (!Book.isImage(bk)) {
            await this.refreshChapterList(bk);
          }
          this.notificationContentText = ports.host.getString(RES_EXPORT_BOOK_NOTIFICATION_CONTENT,
            [bk.name, this.waitExportBooks.size]);
          this.upExportNotification();
          if (Book.isImage(bk)) {
            ExportBookService.exportMsg.set(firstUrl, ports.host.getString(RES_MANGA_CHECKING, null));
            this.notifyExportBookChanged(firstUrl);
            const manga: ExportMangaPort | null = ports.manga;
            if (manga === null) {
              throw new Error('ExportBookService 漫画导出端口未注入');
            }
            await manga.export(firstUrl, exportConfig.path, exportConfig.settings.mangaExportFormat,
              exportConfig.settings.bookExportFileName,
              (completed: number, total: number): void => {
                ExportBookService.exportProgress.set(firstUrl, completed);
                ExportBookService.exportMsg.set(firstUrl,
                  ports.host.getString(RES_MANGA_PROGRESS, [completed, total]));
                this.notifyExportBookChanged(firstUrl);
              });
          } else if (exportConfig.type === 'epub') {
            const scope: string | null = exportConfig.epubScope;
            if (scope === null || scope.trim().length === 0) {
              await this.exportEpubPath(bk, exportConfig.path);
              if (await this.hasAnyTranslatedChapter(bk, exportConfig.targetLanguage)) {
                await this.exportEpubPathSource(bk, exportConfig.path, ContentSource.Translation);
              }
            } else {
              const custom: CustomExporter = new CustomExporter(this, scope, exportConfig.epubSize);
              await custom.export(exportConfig.path, bk);
            }
          } else {
            await this.exportTxtPath(bk, exportConfig.path);
            if (await this.hasAnyTranslatedChapter(bk, exportConfig.targetLanguage)) {
              const fileDoc: ExportFileDoc = ports.files.fromDir(exportConfig.path);
              await this.exportTxtDoc(fileDoc, bk, ContentSource.Translation);
            }
          }
          ExportBookService.exportMsg.set(bk.bookUrl, ports.host.getString(RES_EXPORT_SUCCESS, null));
        } catch (e) {
          const err: Object = e as Object;
          ExportBookService.exportMsg.set(firstUrl, errorMessage(err));
          const bookName: string = book !== null ? book.name : firstUrl;
          ports.host.appLog('导出书籍<' + bookName + '>出错', err);
        } finally {
          ExportBookService.exportProgress.delete(firstUrl);
          this.notifyExportBookChanged(firstUrl);
        }
      }
    } finally {
      this.exportJobActive = false;
    }
  }

  /** 上游 refreshChapterList */
  private async refreshChapterList(book: Book): Promise<void> {
    if (!book.isLocalModified()) {
      return;
    }
    const ports: ExportBookPorts = this.requirePorts();
    let chapters: BookChapter[] = [];
    try {
      chapters = await ports.data.localBookGetChapterList(book);
    } catch (e) {
      return;
    }
    await ports.data.delByBook(book.bookUrl);
    await ports.data.insertChapters(chapters);
    await ports.data.updateBook(book);
    ports.data.onChapterListUpdated(book);
  }

  /** 上游 exportTxt(path, book) */
  private async exportTxtPath(book: Book, path: string): Promise<void> {
    const ports: ExportBookPorts = this.requirePorts();
    ExportBookService.exportMsg.delete(book.bookUrl);
    this.notifyExportBookChanged(book.bookUrl);
    const fileDoc: ExportFileDoc = ports.files.fromDir(path);
    await this.exportTxtDoc(fileDoc, book, ContentSource.Original);
  }

  /** 上游 exportTxt(fileDoc, book, source) */
  async exportTxtDoc(fileDoc: ExportFileDoc, book: Book, source: ContentSource): Promise<void> {
    const ports: ExportBookPorts = this.requirePorts();
    const targetLanguage: string = this.currentTargetLanguage;
    const originalName: string = getExportFileName(book, 'txt',
      this.currentExportSettings.bookExportFileName);
    const filename: string = source === ContentSource.Original
      ? originalName
      : this.getTranslatedFileName(originalName, targetLanguage);
    const existing: ExportFileDoc | null = fileDoc.find(filename);
    if (existing !== null) {
      existing.delete();
    }
    const bookDoc: ExportFileDoc = fileDoc.createFileIfNotExist(filename, null);
    const charset: string = this.currentExportSettings.exportCharset;
    const out: ExportOutputStream = bookDoc.openOutputStream();
    const bw: ExportTextWriter = out.bufferedWriter(charset);
    try {
      await this.getAllContents(book, source, (text: string, srcList: ExportSrcData[] | null): void => {
        bw.write(text);
        if (source === ContentSource.Original && srcList !== null) {
          for (const item of srcList) {
            const vFile: ExportImageFileRef = ports.content.getImage(book, item.chapter, item.src);
            if (vFile.exists()) {
              const target: ExportFileDoc = fileDoc.createFileIfNotExist(
                item.index + '-' + ports.content.md5Encode16(item.src) + '.jpg',
                [book.name + '_' + book.author, 'images', item.chapter.title]);
              target.writeFile(vFile);
            }
          }
        }
      });
    } finally {
      bw.close();
    }
    if (this.currentExportSettings.exportToWebDav) {
      await this.requireWebDav().exportWebDav(bookDoc.uri, filename);
    }
  }

  /** 上游 getTranslatedFileName */
  private getTranslatedFileName(originalName: string, targetLanguage: string): string {
    const lastDot: number = originalName.lastIndexOf('.');
    if (lastDot > 0) {
      return originalName.substring(0, lastDot) + '.' + targetLanguage + originalName.substring(lastDot);
    }
    return originalName + '.' + targetLanguage;
  }

  /** 上游 hasAnyTranslatedChapter */
  private async hasAnyTranslatedChapter(book: Book, targetLanguage: string): Promise<boolean> {
    const ports: ExportBookPorts = this.requirePorts();
    const chapters: BookChapter[] = await ports.data.getChapterList(book.bookUrl);
    for (const chapter of chapters) {
      if (ports.translation.getCacheFileExists(book, chapter, targetLanguage)) {
        return true;
      }
    }
    return false;
  }

  /** 上游 getAllContents */
  private async getAllContents(book: Book, source: ContentSource,
    append: (text: string, srcList: ExportSrcData[] | null) => void): Promise<void> {
    const ports: ExportBookPorts = this.requirePorts();
    const useReplace: boolean = this.currentExportSettings.exportUseReplace &&
      book.getUseReplaceRule(this.currentDefaultReplaceEnabled);
    const contentProcessor: ExportContentProcessorPort =
      ports.content.createContentProcessor(book.name, book.origin);
    const authorText: string = ports.host.getString(RES_AUTHOR_SHOW, [book.getRealAuthor()]);
    const introValue: string | null = book.getDisplayIntro();
    const introText: string = ports.host.getString(RES_INTRO_SHOW,
      ['\n' + ports.content.htmlFormat(introValue)]);
    const qy: string = book.name + '\n' + authorText + '\n' + introText;
    append(qy, null);
    const chapters: BookChapter[] = await ports.data.getChapterList(book.bookUrl);
    let index: number = 0;
    for (const chapter of chapters) {
      const result: ExportData = await this.getExportData(book, chapter, contentProcessor, useReplace, source);
      this.notifyExportBookChanged(book.bookUrl);
      ExportBookService.exportProgress.set(book.bookUrl, index);
      append(result.text, result.srcList);
      index++;
    }
  }

  /** 上游 notifyExportBookChanged */
  private notifyExportBookChanged(bookUrl: string): void {
    const ports: ExportBookPorts = this.requirePorts();
    ports.host.postEvent(EventBus.EXPORT_BOOK, bookUrl);
    ExportBookService.exportBookUpdateFlow.tryEmit(bookUrl);
  }

  /** 上游 getExportData */
  private async getExportData(book: Book, chapter: BookChapter,
    contentProcessor: ExportContentProcessorPort, useReplace: boolean,
    source: ContentSource): Promise<ExportData> {
    const ports: ExportBookPorts = this.requirePorts();
    const targetLanguage: string = this.currentTargetLanguage;
    const content: string | null = source === ContentSource.Original
      ? await ports.content.bookGetContent(book, chapter)
      : await ports.translation.readTranslation(book, chapter, targetLanguage);
    chapter.isVip = false;
    const processedContent: string = ports.content.toPlainText(contentProcessor.getContent(book, chapter,
      content === null ? (chapter.isVolume ? '' : 'null') : content,
      !this.currentExportSettings.exportNoChapterName, useReplace, false, false));
    const result: ExportData = new ExportData();
    if (this.currentExportSettings.exportPictureFile && source === ContentSource.Original) {
      const srcList: ExportSrcData[] = [];
      const plain: string = content === null ? '' : content;
      const lines: string[] = ports.content.toPlainText(plain).split('\n');
      for (let lineIndex: number = 0; lineIndex < lines.length; lineIndex++) {
        const matches: string[] = imageSources(lines[lineIndex]);
        for (const rawSrc of matches) {
          if (rawSrc.length > 0) {
            const src: string = ports.content.getAbsoluteUrl(chapter.url, rawSrc);
            srcList.push(new ExportSrcData(chapter, lineIndex, src));
          }
        }
      }
      result.text = '\n\n' + processedContent;
      result.srcList = srcList;
    } else {
      result.text = '\n\n' + processedContent;
      result.srcList = null;
    }
    return result;
  }

  /** 上游 exportEpub(path, book) */
  private async exportEpubPath(book: Book, path: string): Promise<void> {
    const ports: ExportBookPorts = this.requirePorts();
    ExportBookService.exportMsg.delete(book.bookUrl);
    ports.host.postEvent(EventBus.EXPORT_BOOK, book.bookUrl);
    const fileDoc: ExportFileDoc = ports.files.fromDir(path);
    await this.exportEpubFileDoc(fileDoc, book, ContentSource.Original);
  }

  /** 上游 exportEpub(path, book, source) */
  private async exportEpubPathSource(book: Book, path: string, source: ContentSource): Promise<void> {
    const ports: ExportBookPorts = this.requirePorts();
    ExportBookService.exportMsg.delete(book.bookUrl);
    ports.host.postEvent(EventBus.EXPORT_BOOK, book.bookUrl);
    const fileDoc: ExportFileDoc = ports.files.fromDir(path);
    await this.exportEpubFileDoc(fileDoc, book, source);
  }

  /** 上游 exportEpub(fileDoc, book, source) */
  async exportEpubFileDoc(fileDoc: ExportFileDoc, book: Book, source: ContentSource): Promise<void> {
    const ports: ExportBookPorts = this.requirePorts();
    const targetLanguage: string = this.currentTargetLanguage;
    const originalName: string = getExportFileName(book, 'epub',
      this.currentExportSettings.bookExportFileName);
    const filename: string = source === ContentSource.Original
      ? originalName
      : this.getTranslatedFileName(originalName, targetLanguage);
    const existing: ExportFileDoc | null = fileDoc.find(filename);
    if (existing !== null) {
      existing.delete();
    }
    const epubBook: ExportEpubBook = ports.epub.createBook();
    ports.epub.setVersion(epubBook, '2.0');
    this.setEpubMetadata(book, epubBook);
    this.setCover(book, epubBook);
    const contentModel: string = this.setAssetsBook(fileDoc, book, epubBook);
    await this.setEpubContent(contentModel, book, epubBook, source);
    const bookDoc: ExportFileDoc = fileDoc.createFileIfNotExist(filename, null);
    const out: ExportOutputStream = bookDoc.openOutputStream();
    try {
      await ports.epub.write(epubBook, out, null);
    } finally {
      out.close();
    }
    if (this.currentExportSettings.exportToWebDav) {
      await this.requireWebDav().exportWebDav(bookDoc.uri, filename);
    }
  }

  /** 上游 setAssets(doc, book, epubBook)（CustomExporter 也调用） */
  setAssetsBook(doc: ExportFileDoc, book: Book, epubBook: ExportEpubBook): string {
    const customPath: ExportFileDoc | null = doc.find('Asset');
    if (customPath === null) {
      return this.setAssetsBuiltin(book, epubBook);
    }
    return this.setAssetsExternal(customPath, book, epubBook);
  }

  /** 上游 setAssetsExternal */
  private setAssetsExternal(doc: ExportFileDoc, book: Book, epubBook: ExportEpubBook): string {
    const ports: ExportBookPorts = this.requirePorts();
    let contentModel: string = '';
    const folders: ExportFileDoc[] | null = doc.list();
    if (folders === null) {
      throw new Error('list() 返回 null');
    }
    for (const folder of folders) {
      if (folder.isDir && folder.name === 'Text') {
        const filesValue: ExportFileDoc[] | null = folder.list();
        if (filesValue === null) {
          throw new Error('list() 返回 null');
        }
        const files: ExportFileDoc[] = filesValue.slice();
        files.sort((o1: ExportFileDoc, o2: ExportFileDoc): number =>
          ports.content.cnCompare(o1.name, o2.name));
        for (const file of files) {
          if (file.isDir) {
            continue;
          }
          const lowerName: string = file.name.toLowerCase();
          if (lowerName === 'chapter.html' || lowerName === 'chapter.xhtml') {
            contentModel = file.readText();
          } else if (lowerName.endsWith('html')) {
            const resource: ExportEpubResource = ports.epub.createPublicResource(book.name,
              book.getRealAuthor(), book.getDisplayIntro(), book.kind, book.wordCount,
              file.readText(), folder.name + '/' + file.name);
            ports.epub.addSection(epubBook, ports.content.nameExcludeExtension(file.name), resource);
          } else {
            ports.epub.addResourceBytes(epubBook, file.readBytes(), folder.name + '/' + file.name);
          }
        }
      } else if (folder.isDir) {
        const filesValue: ExportFileDoc[] | null = folder.list();
        if (filesValue === null) {
          throw new Error('list() 返回 null');
        }
        for (const file of filesValue) {
          if (file.isDir) {
            continue;
          }
          ports.epub.addResourceBytes(epubBook, file.readBytes(), folder.name + '/' + file.name);
        }
      } else {
        ports.epub.addResourceBytes(epubBook, folder.readBytes(), folder.name);
      }
    }
    return contentModel;
  }

  /** 上游 setAssets(book, epubBook)（内置模板） */
  private setAssetsBuiltin(book: Book, epubBook: ExportEpubBook): string {
    const ports: ExportBookPorts = this.requirePorts();
    ports.epub.addResourceBytes(epubBook, ports.host.readAsset('epub/fonts.css'), 'Styles/fonts.css');
    ports.epub.addResourceBytes(epubBook, ports.host.readAsset('epub/main.css'), 'Styles/main.css');
    ports.epub.addResourceBytes(epubBook, ports.host.readAsset('epub/logo.png'), 'Images/logo.png');
    const coverResource: ExportEpubResource = ports.epub.createPublicResource(book.name,
      book.getRealAuthor(), book.getDisplayIntro(), book.kind, book.wordCount,
      ports.host.readAssetText('epub/cover.html'), 'Text/cover.html');
    ports.epub.addSection(epubBook, ports.host.getString(RES_IMG_COVER, null), coverResource);
    const introResource: ExportEpubResource = ports.epub.createPublicResource(book.name,
      book.getRealAuthor(), book.getDisplayIntro(), book.kind, book.wordCount,
      ports.host.readAssetText('epub/intro.html'), 'Text/intro.html');
    ports.epub.addSection(epubBook, ports.host.getString(RES_BOOK_INTRO, null), introResource);
    return ports.host.readAssetText('epub/chapter.html');
  }

  /** 上游 setCover */
  setCover(book: Book, epubBook: ExportEpubBook): void {
    const ports: ExportBookPorts = this.requirePorts();
    try {
      const file: string = ports.cover.getCoverFile(book);
      ports.epub.setCoverImage(epubBook, file, 'Images/cover.jpg');
    } catch (e) {
      ports.host.appLog('获取书籍封面出错\n' + errorMessage(e as Object), e as Object);
    }
  }

  /** 上游 setEpubContent(contentModel, book, epubBook, source) */
  private async setEpubContent(contentModel: string, book: Book, epubBook: ExportEpubBook,
    source: ContentSource): Promise<void> {
    const ports: ExportBookPorts = this.requirePorts();
    const useReplace: boolean = this.currentExportSettings.exportUseReplace &&
      book.getUseReplaceRule(this.currentDefaultReplaceEnabled);
    const contentProcessor: ExportContentProcessorPort =
      ports.content.createContentProcessor(book.name, book.origin);
    const targetLanguage: string = this.currentTargetLanguage;
    let parentSection: ExportEpubSection | null = null;
    const chapters: BookChapter[] = await ports.data.getChapterList(book.bookUrl);
    let index: number = 0;
    for (const chapter of chapters) {
      const content: string | null = source === ContentSource.Original
        ? await ports.content.bookGetContent(book, chapter)
        : await ports.translation.readTranslation(book, chapter, targetLanguage);
      const fallback: string = content === null ? (chapter.isVolume ? '' : 'null') : content;
      let contentFix: string = fallback;
      let resources: ExportEpubResource[] = [];
      if (source !== ContentSource.Translation) {
        const fixed: FixPicResult = this.fixPic(book, fallback, chapter);
        contentFix = fixed.text;
        resources = fixed.resources;
      }
      chapter.isVip = false;
      const content1: string = contentProcessor.getContent(book, chapter, contentFix, false,
        useReplace, false, false);
      const title: string = this.getDisplayTitle(chapter, contentProcessor.getTitleReplaceRules(),
        useReplace, true, this.currentChineseConverterType);
      const chapterResource: ExportEpubResource = ports.epub.createChapterResource(
        title.split(LOCK_EMOJI).join(''), content1, contentModel, 'Text/chapter_' + index + '.html');
      const exportChapter: ExportChapter = new ExportChapter(title, chapterResource, resources, chapter);
      ports.host.postEvent(EventBus.EXPORT_BOOK, book.bookUrl);
      ExportBookService.exportProgress.set(book.bookUrl, index);
      ports.epub.addAllResources(epubBook, exportChapter.resources);
      if (chapter.isVolume) {
        parentSection = ports.epub.addSection(epubBook, exportChapter.title, exportChapter.chapterResource);
      } else if (parentSection === null) {
        ports.epub.addSection(epubBook, exportChapter.title, exportChapter.chapterResource);
      } else {
        ports.epub.addSectionUnder(epubBook, parentSection, exportChapter.title,
          exportChapter.chapterResource);
      }
      index++;
    }
  }

  /** 上游 chapter.getDisplayTitle(..., useReplace, chineseConvert = true, chineseConverterType) */
  private getDisplayTitle(chapter: BookChapter, rules: ReplaceRule[], useReplace: boolean,
    chineseConvert: boolean, chineseConverterType: number): string {
    return chapter.getDisplayTitle(rules, useReplace, chineseConvert, chineseConverterType);
  }

  /** 上游 fixPic */
  fixPic(book: Book, content: string, chapter: BookChapter): FixPicResult {
    const ports: ExportBookPorts = this.requirePorts();
    let data: string = '';
    const resources: ExportEpubResource[] = [];
    const lines: string[] = content.split('\n');
    for (const text of lines) {
      let text1: string = text;
      const matches: string[] = imageSources(text);
      for (const rawSrc of matches) {
        if (rawSrc.length === 0) {
          continue;
        }
        const src: string = ports.content.getAbsoluteUrl(chapter.url, rawSrc);
        const md5: string = ports.content.md5Encode16(src);
        const suffix: string = ports.content.getImageSuffix(src);
        const originalHref: string = md5 + '.' + suffix;
        const href: string = 'Images/' + md5 + '.' + suffix;
        const vFile: ExportImageFileRef = ports.content.getImage(book, chapter, src);
        if (vFile.exists()) {
          const resource: ExportEpubResource = ports.epub.createLazyImageResource(
            vFile.parentDir, href, originalHref);
          resources.push(resource);
        }
        text1 = text1.split(rawSrc).join('../' + href);
      }
      data += text1 + '\n';
    }
    return new FixPicResult(data, resources);
  }

  /** 上游 setEpubMetadata */
  setEpubMetadata(book: Book, epubBook: ExportEpubBook): void {
    const ports: ExportBookPorts = this.requirePorts();
    const metadata: ExportEpubMetadata = new ExportEpubMetadata();
    metadata.titles.push(book.name);
    metadata.authors.push(book.getRealAuthor());
    metadata.language = 'zh';
    metadata.dates.push(ports.epub.newDate());
    metadata.publishers.push('Legado');
    const intro: string | null = book.getDisplayIntro();
    metadata.descriptions.push(intro === null ? '' : intro);
    ports.epub.setMetadata(epubBook, metadata);
  }

  /** 上游 getExportFileName(suffix, epubIndex, jsStr)：集号文件名（JS 求值经端口） */
  getEpisodeExportFileName(book: Book, suffix: string, epubIndex: number, jsStr: string | null): string {
    const ports: ExportBookPorts = this.requirePorts();
    const defaultName: string = book.name + ' 作者：' + book.getRealAuthor() + ' [' + epubIndex + '].' + suffix;
    if (jsStr === null || jsStr.trim().length === 0) {
      return defaultName;
    }
    try {
      const evaluated: string = ports.content.evalEpisodeExportFileName(book, epubIndex, jsStr);
      return ports.content.normalizeFileName(evaluated + '.' + suffix);
    } catch (e) {
      ports.host.appLog('导出书名规则错误,使用默认规则\n' + errorMessage(e as Object), e as Object);
      return defaultName;
    }
  }
}

/** 上游 inner class CustomExporter */
export class CustomExporter {
  private service: ExportBookService;
  private size: number;
  private scope: Set<number> = new Set<number>();

  constructor(service: ExportBookService, scopeStr: string, size: number) {
    this.service = service;
    this.size = size;
    this.scope = this.parseScope(scopeStr);
  }

  /** 上游 CustomExporter.export */
  async export(path: string, book: Book): Promise<void> {
    const ports: ExportBookPorts = this.service.requirePorts();
    ExportBookService.exportProgress.set(book.bookUrl, 0);
    ExportBookService.exportMsg.delete(book.bookUrl);
    ports.host.postEvent(EventBus.EXPORT_BOOK, book.bookUrl);
    const currentTimeMillis: number = ports.host.currentTimeMillis();
    const count: number = await ports.data.getChapterCount(book.bookUrl);
    const filtered: Set<number> = new Set<number>();
    this.scope.forEach((value: number): void => {
      if (value < count) {
        filtered.add(value);
      }
    });
    this.scope = filtered;
    const fileDoc: ExportFileDoc = ports.files.fromDir(path);
    const created: EpisodeCreateResult = await this.createEpubs(book, fileDoc);
    let progressBar: number = 0.0;
    for (let index: number = 0; index < created.list.length; index++) {
      const ep: EpisodeFileEntry = created.list[index];
      await this.setEpubContent(created.contentModel, book, ep.epubBook, index,
        (chapterList: BookChapter[], chapterIndex: number): void => {
          ports.host.postEvent(EventBus.EXPORT_BOOK, book.bookUrl);
          progressBar += book.totalChapterNum / this.scope.size / 2;
          ExportBookService.exportProgress.set(book.bookUrl, Math.trunc(progressBar));
        });
      await this.save2Drive(ep.fileName, ep.epubBook, fileDoc,
        (total: number, progress: number): void => {
          progressBar += book.totalChapterNum / created.list.length / total / 2;
          ports.host.postEvent(EventBus.EXPORT_BOOK, book.bookUrl);
          ExportBookService.exportProgress.set(book.bookUrl, Math.trunc(progressBar));
        });
    }
    const elapsed: number = ports.host.currentTimeMillis() - currentTimeMillis;
    ports.host.appLog('分割导出书籍 ' + book.name + ' 一共耗时 ' + elapsed, null);
  }

  /** 上游 CustomExporter.setEpubContent */
  private async setEpubContent(contentModel: string, book: Book, epubBook: ExportEpubBook,
    epubBookIndex: number,
    updateProgress: (chapterList: BookChapter[], index: number) => void): Promise<void> {
    const ports: ExportBookPorts = this.service.requirePorts();
    const useReplace: boolean = this.service.currentExportSettings.exportUseReplace &&
      book.getUseReplaceRule(this.service.currentDefaultReplaceEnabled);
    const contentProcessor: ExportContentProcessorPort =
      ports.content.createContentProcessor(book.name, book.origin);
    const allChapters: BookChapter[] = await ports.data.getChapterList(book.bookUrl);
    let chapterList: BookChapter[] = [];
    for (let i: number = 0; i < allChapters.length; i++) {
      const chapter: BookChapter = allChapters[i];
      if (this.scope.has(i)) {
        chapterList.push(chapter);
      }
      if (this.scope.size === chapterList.length) {
        break;
      }
    }
    if (chapterList.length === 0) {
      throw new Error('书籍<' + book.name + '>(' + (epubBookIndex + 1) + ')未找到章节信息');
    }
    const from: number = epubBookIndex * this.size;
    const to: number = Math.min(this.scope.size, (epubBookIndex + 1) * this.size);
    chapterList = chapterList.slice(from, to);
    for (let index: number = 0; index < chapterList.length; index++) {
      const chapter: BookChapter = chapterList[index];
      updateProgress(chapterList, index);
      const content: string | null = await ports.content.bookGetContent(book, chapter);
      const fixed: FixPicResult = this.service.fixPic(book,
        content === null ? (chapter.isVolume ? '' : 'null') : content, chapter);
      ports.epub.addAllResources(epubBook, fixed.resources);
      const content1: string = contentProcessor.getContent(book, chapter, fixed.text, false,
        useReplace, false, false);
      chapter.isVip = false;
      const title: string = chapter.getDisplayTitle(contentProcessor.getTitleReplaceRules(),
        useReplace, true, this.service.currentChineseConverterType);
      const chapterResource: ExportEpubResource = ports.epub.createChapterResource(
        title.split(LOCK_EMOJI).join(''), content1, contentModel, 'Text/chapter_' + index + '.html');
      ports.epub.addSection(epubBook, title, chapterResource);
    }
  }

  /** 上游 CustomExporter.createEpubs */
  private async createEpubs(book: Book, fileDoc: ExportFileDoc): Promise<EpisodeCreateResult> {
    const ports: ExportBookPorts = this.service.requirePorts();
    const paresNumOfEpub: number = this.paresNumOfEpub(this.scope.size, this.size);
    const list: EpisodeFileEntry[] = [];
    let contentModel: string = '';
    for (let i: number = 1; i <= paresNumOfEpub; i++) {
      const filename: string = this.service.getEpisodeExportFileName(book, 'epub', i,
        this.service.currentExportSettings.episodeExportFileName);
      const existing: ExportFileDoc | null = fileDoc.find(filename);
      if (existing !== null) {
        existing.delete();
      }
      const epubBook: ExportEpubBook = ports.epub.createBook();
      ports.epub.setVersion(epubBook, '2.0');
      this.service.setEpubMetadata(book, epubBook);
      this.service.setCover(book, epubBook);
      contentModel = this.service.setAssetsBook(fileDoc, book, epubBook);
      list.push(new EpisodeFileEntry(filename, epubBook));
    }
    return new EpisodeCreateResult(contentModel, list);
  }

  /** 上游 CustomExporter.save2Drive */
  private async save2Drive(filename: string, epubBook: ExportEpubBook, fileDoc: ExportFileDoc,
    callback: (total: number, progress: number) => void): Promise<void> {
    const ports: ExportBookPorts = this.service.requirePorts();
    const bookDoc: ExportFileDoc = fileDoc.createFileIfNotExist(filename, null);
    const out: ExportOutputStream = bookDoc.openOutputStream();
    try {
      await ports.epub.write(epubBook, out, callback);
    } finally {
      out.close();
    }
    if (this.service.currentExportSettings.exportToWebDav) {
      await this.service.requireWebDavPublic().exportWebDav(bookDoc.uri, filename);
    }
  }

  /** 上游 CustomExporter.paresNumOfEpub */
  paresNumOfEpub(total: number, size: number): number {
    const i: number = total % size;
    let result: number = Math.floor(total / size);
    if (i > 0) {
      result++;
    }
    return result;
  }

  /** 上游 CustomExporter.parseScope */
  private parseScope(scopeStr: string): Set<number> {
    const split: string[] = scopeStr.split(',');
    const result: Set<number> = new Set<number>();
    for (const s of split) {
      const v: string[] = s.split('-');
      if (v.length !== 2) {
        result.add(toIntStrict(s) - 1);
        continue;
      }
      const left: number = toIntStrict(v[0]);
      const right: number = toIntStrict(v[1]);
      if (left > right) {
        this.service.requirePorts().host.appLog('Error expression : ' + s + '; left > right', null);
        continue;
      }
      for (let i: number = left; i <= right; i++) {
        result.add(i - 1);
      }
    }
    return result;
  }
}