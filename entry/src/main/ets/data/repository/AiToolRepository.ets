import { AiToolCall, AiToolDefinition, AiToolResult } from '../../domain/model/AiModels';
import { AiToolGateway } from '../../domain/gateway/AiToolGateway';
import { PrivateAccessGateway } from '../../domain/gateway/PrivateAccessGateway';
import { AiMemoryGateway } from '../../domain/gateway/AiMemoryGateway';
import { BookKnowledgeGateway } from '../../domain/gateway/BookKnowledgeGateway';
import { AiArtifactDao } from '../dao/AiArtifactDao';
import { BookChapterDao } from '../dao/BookChapterDao';
import { BookDao } from '../dao/BookDao';
import { BookmarkDao } from '../dao/BookmarkDao';
import { ReadRecordDao } from '../dao/ReadRecordDao';
import { Book } from '../entities/Book';
import { PrivateBookFacts } from '../entities/PrivateBookFacts';
import { AiArtifact } from '../entities/AiArtifact';
import { AiMemory } from '../entities/AiMemory';
import { BookChapter } from '../entities/BookChapter';
import { BookCharacterEvent } from '../entities/BookCharacterEvent';
import { BookCharacterProfile } from '../entities/BookCharacterProfile';
import { BookCharacterRelation } from '../entities/BookCharacterRelation';
import { BookKnowledgeEntry } from '../entities/BookKnowledgeEntry';
import { Bookmark } from '../entities/Bookmark';
import { BookOutlineNode } from '../entities/BookOutlineNode';
import { ReadRecord } from '../entities/ReadRecord';
import { ReadRecordDetail } from '../entities/ReadRecordDetail';
import { md5Encode } from '../../utils/MD5Utils';
import { nameUuidFromString } from '../../utils/UuidExtensions';


/**
 * AI 工具集（工具注册 / 权限 / 调度）。上游：`app/src/main/java/io/legado/app/data/repository/AiToolRepository.kt`（1247 行）。
 *
 * 本轮交付**上半**：22 个工具定义（name / description / inputSchema 逐字对齐）、
 * 需确认工具集合、私密书权限判定、execute 的 22 分支调度与统一错误串。
 * 下半（各工具的实现体 + Book/Chapter 映射 + JSON 取值扩展）下一轮补齐，本文件对应方法先抛
 * 「not ported」错误——**不是**假成功，调用即失败可见。
 *
 * 网关 PrivateAccessGateway 已落地：声明搬到 domain/gateway/PrivateAccessGateway.ets（实现见
 *   data/repository/PrivateAccessRepositoryImpl.ets），本文件改为 import，方法签名未改。
 * TODO(依赖缺口，下半要用的)：`BookHelp.getContent`、`ContentProcessor.get`、
 *   `BookChapterDao.getChapterList(bookUrl,start,end)`、`BookChapterDao.search`、
 *   `BookDao.getBook(name, author)` 的按名作者重载、`MD5Utils.md5Encode` 对应的产品方法。
 */
export class AiToolRepository implements AiToolGateway {
  static readonly TOOL_SEARCH_BOOKS: string = 'search_books';
  static readonly TOOL_GET_BOOK_DETAIL: string = 'get_book_detail';
  static readonly TOOL_LIST_BOOK_CHAPTERS: string = 'list_book_chapters';
  static readonly TOOL_GET_CHAPTER_CONTENT: string = 'get_chapter_content';
  static readonly TOOL_GET_CHAPTER_WINDOW: string = 'get_chapter_window';
  static readonly TOOL_SEARCH_CHAPTER_CONTENT: string = 'search_chapter_content';
  static readonly TOOL_SEARCH_BOOKMARKS: string = 'search_bookmarks';
  static readonly TOOL_GET_READING_STATS: string = 'get_reading_stats';
  static readonly TOOL_GET_AI_ARTIFACTS: string = 'get_ai_artifacts';
  static readonly TOOL_SEARCH_BOOK_CHARACTERS: string = 'search_book_characters';
  static readonly TOOL_GET_CHARACTER_PROFILE: string = 'get_character_profile';
  static readonly TOOL_SEARCH_BOOK_KNOWLEDGE: string = 'search_book_knowledge';
  static readonly TOOL_GET_BOOK_OUTLINE: string = 'get_book_outline';
  static readonly TOOL_SAVE_AI_ARTIFACT: string = 'save_ai_artifact';
  static readonly TOOL_SAVE_BOOK_CHARACTER_PROFILE: string = 'save_book_character_profile';
  static readonly TOOL_SAVE_BOOK_CHARACTER_EVENT: string = 'save_book_character_event';
  static readonly TOOL_SAVE_BOOK_CHARACTER_RELATION: string = 'save_book_character_relation';
  static readonly TOOL_SAVE_BOOK_KNOWLEDGE_ENTRY: string = 'save_book_knowledge_entry';
  static readonly TOOL_SAVE_BOOK_OUTLINE_NODE: string = 'save_book_outline_node';
  static readonly TOOL_SAVE_MEMORY: string = 'save_memory';
  static readonly TOOL_RECALL_MEMORY: string = 'recall_memory';
  static readonly TOOL_DELETE_MEMORY: string = 'delete_memory';

  /** 上游 confirmationRequiredTools：8 个写工具 */
  private static readonly CONFIRMATION_REQUIRED: string[] = [
    AiToolRepository.TOOL_SAVE_AI_ARTIFACT,
    AiToolRepository.TOOL_SAVE_BOOK_CHARACTER_PROFILE,
    AiToolRepository.TOOL_SAVE_BOOK_CHARACTER_EVENT,
    AiToolRepository.TOOL_SAVE_BOOK_CHARACTER_RELATION,
    AiToolRepository.TOOL_SAVE_BOOK_KNOWLEDGE_ENTRY,
    AiToolRepository.TOOL_SAVE_BOOK_OUTLINE_NODE,
    AiToolRepository.TOOL_SAVE_MEMORY,
    AiToolRepository.TOOL_DELETE_MEMORY
  ];

  private readonly bookDao: BookDao;
  private readonly bookChapterDao: BookChapterDao;
  private readonly bookmarkDao: BookmarkDao;
  private readonly readRecordDao: ReadRecordDao;
  private readonly aiArtifactDao: AiArtifactDao;
  private readonly aiMemoryGateway: AiMemoryGateway;
  private readonly bookKnowledgeGateway: BookKnowledgeGateway;
  private readonly privateAccessGateway: PrivateAccessGateway;

  constructor(bookDao: BookDao, bookChapterDao: BookChapterDao, bookmarkDao: BookmarkDao,
              readRecordDao: ReadRecordDao, aiArtifactDao: AiArtifactDao,
              aiMemoryGateway: AiMemoryGateway, bookKnowledgeGateway: BookKnowledgeGateway,
              privateAccessGateway: PrivateAccessGateway) {
    this.bookDao = bookDao;
    this.bookChapterDao = bookChapterDao;
    this.bookmarkDao = bookmarkDao;
    this.readRecordDao = readRecordDao;
    this.aiArtifactDao = aiArtifactDao;
    this.aiMemoryGateway = aiMemoryGateway;
    this.bookKnowledgeGateway = bookKnowledgeGateway;
    this.privateAccessGateway = privateAccessGateway;
  }

  /**
   * 私密书在未获准时一律当作**不存在**：书名、简介、目录、正文都不交给模型。
   * 判定复用书架/详情页同一套规则（单本标记 ∪ 所属私密分组 + 授权）；错误串刻意与「书不存在」一致。
   */
  private async isReadable(bookUrl: string): Promise<boolean> {
    const facts: PrivateBookFacts | null = await this.bookDao.privateFacts(bookUrl);
    if (facts === null) return true;
    if (!facts.isPrivate) return true;
    return this.privateAccessGateway.isGrantedNow(bookUrl, facts.groupMask);
  }

  /** 只有书名+作者时（书签、阅读统计）按名作者反查一次再判定；查不到就当与私密无关 */
  private async isReadableByName(name: string, author: string): Promise<boolean> {
    if (name.trim().length === 0 || author.trim().length === 0) return true;
    const book: Book | null = await this.bookDao.getBookByName(name, author);
    if (book === null) return true;
    return await this.isReadable(book.bookUrl);
  }

  /** 上游 override fun availableTools(): List<AiToolDefinition> */
  async availableTools(): Promise<AiToolDefinition[]> {
    return AiToolRepository.tools();
  }

  /** 上游 override fun requiresConfirmation(toolName): Boolean */
  async requiresConfirmation(toolName: string): Promise<boolean> {
    return AiToolRepository.CONFIRMATION_REQUIRED.indexOf(toolName) >= 0;
  }

  /** 上游 override suspend fun execute(call): AiToolResult */
  async execute(call: AiToolCall): Promise<AiToolResult> {
    let content: string;
    if (call.name === AiToolRepository.TOOL_SEARCH_BOOKS) content = await this.searchBooks(call.arguments);
    else if (call.name === AiToolRepository.TOOL_GET_BOOK_DETAIL) content = await this.getBookDetail(call.arguments);
    else if (call.name === AiToolRepository.TOOL_LIST_BOOK_CHAPTERS) content = await this.listBookChapters(call.arguments);
    else if (call.name === AiToolRepository.TOOL_GET_CHAPTER_CONTENT) content = await this.getChapterContent(call.arguments);
    else if (call.name === AiToolRepository.TOOL_GET_CHAPTER_WINDOW) content = await this.getChapterWindow(call.arguments);
    else if (call.name === AiToolRepository.TOOL_SEARCH_CHAPTER_CONTENT) content = await this.searchChapterContent(call.arguments);
    else if (call.name === AiToolRepository.TOOL_SEARCH_BOOKMARKS) content = await this.searchBookmarks(call.arguments);
    else if (call.name === AiToolRepository.TOOL_GET_READING_STATS) content = await this.getReadingStats(call.arguments);
    else if (call.name === AiToolRepository.TOOL_GET_AI_ARTIFACTS) content = await this.getAiArtifacts(call.arguments);
    else if (call.name === AiToolRepository.TOOL_SEARCH_BOOK_CHARACTERS) content = await this.searchBookCharacters(call.arguments);
    else if (call.name === AiToolRepository.TOOL_GET_CHARACTER_PROFILE) content = await this.getCharacterProfile(call.arguments);
    else if (call.name === AiToolRepository.TOOL_SEARCH_BOOK_KNOWLEDGE) content = await this.searchBookKnowledge(call.arguments);
    else if (call.name === AiToolRepository.TOOL_GET_BOOK_OUTLINE) content = await this.getBookOutline(call.arguments);
    else if (call.name === AiToolRepository.TOOL_SAVE_AI_ARTIFACT) content = await this.saveAiArtifact(call.arguments);
    else if (call.name === AiToolRepository.TOOL_SAVE_BOOK_CHARACTER_PROFILE) content = await this.saveBookCharacterProfile(call.arguments);
    else if (call.name === AiToolRepository.TOOL_SAVE_BOOK_CHARACTER_EVENT) content = await this.saveBookCharacterEvent(call.arguments);
    else if (call.name === AiToolRepository.TOOL_SAVE_BOOK_CHARACTER_RELATION) content = await this.saveBookCharacterRelation(call.arguments);
    else if (call.name === AiToolRepository.TOOL_SAVE_BOOK_KNOWLEDGE_ENTRY) content = await this.saveBookKnowledgeEntry(call.arguments);
    else if (call.name === AiToolRepository.TOOL_SAVE_BOOK_OUTLINE_NODE) content = await this.saveBookOutlineNode(call.arguments);
    else if (call.name === AiToolRepository.TOOL_SAVE_MEMORY) content = await this.saveMemory(call.arguments);
    else if (call.name === AiToolRepository.TOOL_RECALL_MEMORY) content = await this.recallMemory(call.arguments);
    else if (call.name === AiToolRepository.TOOL_DELETE_MEMORY) content = await this.deleteMemory(call.arguments);
    else content = '{"error":"Unknown tool: ' + call.name + '"}';
    return new AiToolResult(call.id, call.name, content);
  }

  /** 上游 search_books(args) */
  private async searchBooks(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const query: string = (AiToolRepository.argString(args, 'query') ?? '').trim();
    const limit: number = AiToolRepository.clamp(AiToolRepository.argInt(args, 'limit', 8), 1, 20);
    const allBooks: Book[] = await this.bookDao.all();
    const readable: Book[] = [];
    for (const book of allBooks) {
      if (await this.isReadable(book.bookUrl)) readable.push(book);
    }
    const lower: string = query.toLowerCase();
    const matched: Book[] = readable.filter((book: Book) =>
      query.length === 0
      || book.name.toLowerCase().indexOf(lower) >= 0
      || book.author.toLowerCase().indexOf(lower) >= 0
      || book.originName.toLowerCase().indexOf(lower) >= 0);
    matched.sort((left: Book, right: Book) => right.durChapterTime - left.durChapterTime);
    const books: Map<string, Object>[] = [];
    for (const book of matched.slice(0, limit)) books.push(AiToolRepository.toSummaryMap(book));
    return AiToolRepository.toJson(AiToolRepository.mapOf([['books', books]]));
  }

  /** 上游 get_book_detail(args) */
  private async getBookDetail(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const book: Book | null = await this.resolveBook(args);
    if (book === null) return '{"error":"Book not found"}';
    const detail: Map<string, Object> = AiToolRepository.toSummaryMap(book);
    detail.set('bookUrl', book.bookUrl);
    // 上游 Map<String, Any?> 允许 null，GSON 默认不 serializeNulls ⇒ null 值在 JSON 里是「键缺失」。
    // 这里逐条对齐：可空字段走 putIfNotNull，不写空串。
    AiToolRepository.putIfNotNull(detail, 'kind', book.kind);
    // TODO(依赖缺口)：上游 book.getDisplayIntro()（BookExtensions）未转写，这里按 customIntro→intro→listIntro 回退
    detail.set('intro', book.customIntro ?? (book.intro ?? (book.listIntro ?? '')));
    AiToolRepository.putIfNotNull(detail, 'remark', book.remark);
    AiToolRepository.putIfNotNull(detail, 'latestChapterTitle', book.latestChapterTitle);
    detail.set('lastCheckCount', book.lastCheckCount);
    detail.set('canUpdate', book.canUpdate);
    return AiToolRepository.toJson(detail);
  }

  /** 上游 list_book_chapters(args) */
  private async listBookChapters(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const book: Book | null = await this.resolveBook(args);
    if (book === null) return '{"error":"Book not found"}';
    const query: string = (AiToolRepository.argString(args, 'query') ?? '').trim();
    const start: number = Math.max(AiToolRepository.argInt(args, 'start', 0), 0);
    const limit: number = AiToolRepository.clamp(AiToolRepository.argInt(args, 'limit', 20), 1, 80);
    let chapters: BookChapter[];
    if (query.length === 0) {
      // TODO(依赖缺口)：BookChapterDao 无 getChapterList(bookUrl, start, end)（SQL LIMIT 分页），
      // 这里取全量后内存切片——行集等价、性能不等价，等 DAO 补分页 SQL 后换掉。
      const all: BookChapter[] = await this.bookChapterDao.getChapterList(book.bookUrl);
      chapters = all.slice(start, start + limit);
    } else {
      // TODO(依赖缺口)：BookChapterDao 无 search(bookUrl, query)，按口径不用内存过滤冒充 SQL
      return '{"error":"chapter title search is not ported"}';
    }
    const chapterList: Map<string, Object>[] = [];
    for (const chapter of chapters) {
      chapterList.push(AiToolRepository.mapOf([
        ['index', chapter.index],
        ['title', chapter.title],
        ['isVolume', chapter.isVolume],
        ['wordCount', chapter.wordCount ?? ''],
        ['tag', chapter.tag ?? '']
      ]));
    }
    const payload: Map<string, Object> = AiToolRepository.mapOf([
      ['book', AiToolRepository.toIdentityMap(book)],
      ['chapters', chapterList]
    ]);
    return AiToolRepository.toJson(payload);
  }

  /** 上游 get_chapter_content(args)：唯一会吐正文的读工具之一，先过 resolveBook 的私密守卫 */
  private async getChapterContent(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const book: Book | null = await this.resolveBook(args);
    if (book === null) return '{"error":"Book not found"}';
    // TODO(依赖缺口)：BookHelp.getContent(book, chapter)（缓存正文读取）与
    // ContentProcessor.get(book.name, book.origin).getContent(...)（净化/替换）都未转写，
    // 本工具在两者落地前不返回正文，避免把未净化原文交给模型。
    return '{"error":"Chapter content is not ported (BookHelp.getContent + ContentProcessor.get)"}';
  }

  /** 上游 get_chapter_window(args) */
  private async getChapterWindow(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const book: Book | null = await this.resolveBook(args);
    if (book === null) return '{"error":"Book not found"}';
    // TODO(依赖缺口)：同上，缺 BookHelp.getContent + ContentProcessor.get
    return '{"error":"Chapter window is not ported (BookHelp.getContent + ContentProcessor.get)"}';
  }

  /** 上游 search_chapter_content(args) */
  private async searchChapterContent(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const book: Book | null = await this.resolveBook(args);
    if (book === null) return '{"error":"Book not found"}';
    const query: string = (AiToolRepository.argString(args, 'query') ?? '').trim();
    if (query.length === 0) return '{"error":"query is required"}';
    // TODO(依赖缺口)：同上，缺缓存正文读取与内容处理
    return '{"error":"Chapter text search is not ported (BookHelp.getContent + ContentProcessor.get)"}';
  }

  /** 上游 search_bookmarks(args) */
  private async searchBookmarks(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const query: string = (AiToolRepository.argString(args, 'query') ?? '').trim();
    const limit: number = AiToolRepository.clamp(AiToolRepository.argInt(args, 'limit', 10), 1, 30);
    const bookName: string = (AiToolRepository.argString(args, 'bookName') ?? '').trim();
    const bookAuthor: string = (AiToolRepository.argString(args, 'bookAuthor') ?? '').trim();
    // 上游 :272 bookmarkDao.all（全量同步投影）；本端 BookmarkDao.flowAll() 即该全量查询的 Promise 形态
    const allBookmarks: Bookmark[] = await this.bookmarkDao.flowAll();
    const lower: string = query.toLowerCase();
    const filtered: Bookmark[] = [];
    for (const bookmark of allBookmarks) {
      // 私密书未获准时连笔记与正文片段都不给
      if (!(await this.isReadableByName(bookmark.bookName, bookmark.bookAuthor))) continue;
      if (bookName.length > 0 && bookmark.bookName.toLowerCase() !== bookName.toLowerCase()) continue;
      if (bookAuthor.length > 0 && bookmark.bookAuthor.toLowerCase() !== bookAuthor.toLowerCase()) continue;
      if (query.length > 0
        && bookmark.bookName.toLowerCase().indexOf(lower) < 0
        && bookmark.bookAuthor.toLowerCase().indexOf(lower) < 0
        && bookmark.chapterName.toLowerCase().indexOf(lower) < 0
        && bookmark.content.toLowerCase().indexOf(lower) < 0
        && bookmark.bookText.toLowerCase().indexOf(lower) < 0) continue;
      filtered.push(bookmark);
    }
    filtered.sort((left: Bookmark, right: Bookmark) => {
      if (left.bookName !== right.bookName) return left.bookName < right.bookName ? -1 : 1;
      if (left.chapterIndex !== right.chapterIndex) return left.chapterIndex - right.chapterIndex;
      return left.chapterPos - right.chapterPos;
    });
    const bookmarks: Map<string, Object>[] = [];
    for (const item of filtered.slice(0, limit)) {
      bookmarks.push(AiToolRepository.mapOf([
        ['bookName', item.bookName],
        ['bookAuthor', item.bookAuthor],
        ['chapterIndex', item.chapterIndex],
        ['chapterName', item.chapterName],
        ['chapterPos', item.chapterPos],
        ['note', item.content],
        ['text', item.bookText.substring(0, 500)],
        ['time', item.time]
      ]));
    }
    return AiToolRepository.toJson(AiToolRepository.mapOf([['bookmarks', bookmarks]]));
  }

  /** 上游 get_reading_stats(args) */
  private async getReadingStats(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const query: string = (AiToolRepository.argString(args, 'query') ?? '').trim();
    const date: string = (AiToolRepository.argString(args, 'date') ?? '').trim();
    const limit: number = AiToolRepository.clamp(AiToolRepository.argInt(args, 'limit', 10), 1, 30);
    const lower: string = query.toLowerCase();
    const allRecords: ReadRecord[] = await this.readRecordDao.all();
    const recordsFiltered: ReadRecord[] = [];
    for (const record of allRecords) {
      if (!(await this.isReadableByName(record.bookName, record.bookAuthor))) continue;
      if (query.length > 0
        && record.bookName.toLowerCase().indexOf(lower) < 0
        && record.bookAuthor.toLowerCase().indexOf(lower) < 0) continue;
      recordsFiltered.push(record);
    }
    recordsFiltered.sort((left: ReadRecord, right: ReadRecord) => right.lastRead - left.lastRead);
    const records: Map<string, Object>[] = [];
    for (const record of recordsFiltered.slice(0, limit)) {
      records.push(AiToolRepository.mapOf([
        ['bookName', record.bookName],
        ['bookAuthor', record.bookAuthor],
        ['readTimeMillis', record.readTime],
        ['lastReadTime', record.lastRead]
      ]));
    }
    const allDetails: ReadRecordDetail[] = await this.readRecordDao.allDetail();
    const detailsFiltered: ReadRecordDetail[] = allDetails.filter((detail: ReadRecordDetail) =>
      (date.length === 0 || detail.date === date)
      && (query.length === 0
        || detail.bookName.toLowerCase().indexOf(lower) >= 0
        || detail.bookAuthor.toLowerCase().indexOf(lower) >= 0));
    detailsFiltered.sort((left: ReadRecordDetail, right: ReadRecordDetail) => {
      if (left.date !== right.date) return left.date < right.date ? 1 : -1;
      return right.lastReadTime - left.lastReadTime;
    });
    const dailyDetails: Map<string, Object>[] = [];
    for (const detail of detailsFiltered.slice(0, limit)) {
      dailyDetails.push(AiToolRepository.mapOf([
        ['date', detail.date],
        ['bookName', detail.bookName],
        ['bookAuthor', detail.bookAuthor],
        ['readTimeMillis', detail.readTime],
        ['readWords', detail.readWords],
        ['firstReadTime', detail.firstReadTime],
        ['lastReadTime', detail.lastReadTime]
      ]));
    }
    let totalReadTime: number = 0;
    for (const record of allRecords) totalReadTime += record.readTime;
    return AiToolRepository.toJson(AiToolRepository.mapOf([
      ['totalReadTimeMillis', totalReadTime],
      ['recentRecords', records],
      ['dailyDetails', dailyDetails]
    ]));
  }

  /** 上游 get_ai_artifacts(args) */
  private async getAiArtifacts(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const book: Book | null = await this.resolveBook(args);
    const taskType: string = (AiToolRepository.argString(args, 'taskType') ?? '').trim();
    const chapterIndexRaw: string | null = AiToolRepository.argString(args, 'chapterIndex');
    const chapterIndex: number | null = chapterIndexRaw === null ? null : AiToolRepository.toIntOrNull(chapterIndexRaw);
    const limit: number = AiToolRepository.clamp(AiToolRepository.argInt(args, 'limit', 8), 1, 30);
    // TODO(依赖缺口)：产品 AiArtifactDao.queryArtifacts 的 bookUrl/taskType/chapterIndex 都是必填非空，
    // 上游允许把三者当可选过滤条件；这里对 null 传空串/-1，**查询语义可能不等价**，等 DAO 补可选过滤面。
    const artifacts: AiArtifact[] = await this.aiArtifactDao.queryArtifacts(
      book !== null ? book.bookUrl : '',
      taskType,
      chapterIndex === null ? -1 : chapterIndex,
      limit);
    const list: Map<string, Object>[] = [];
    for (const artifact of artifacts) {
      const output: string = artifact.output ?? '';
      list.push(AiToolRepository.mapOf([
        ['id', artifact.id],
        ['bookUrl', artifact.bookUrl],
        ['chapterIndex', artifact.chapterIndex === null ? -1 : artifact.chapterIndex],
        ['taskType', artifact.taskType],
        ['status', artifact.status],
        ['modelProfileId', artifact.modelProfileId],
        ['updatedAt', artifact.updatedAt],
        ['output', output.substring(0, 4000)],
        ['errorMessage', artifact.errorMessage ?? ''],
        ['truncated', output.length > 4000]
      ]));
    }
    return AiToolRepository.toJson(AiToolRepository.mapOf([
      ['book', book !== null ? AiToolRepository.toIdentityMap(book) : null],
      ['artifacts', list]
    ]));
  }

  /** 上游 search_book_characters(args) */
  private async searchBookCharacters(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const book: Book | null = await this.resolveBook(args);
    if (book === null) return '{"error":"Book not found"}';
    const query: string = (AiToolRepository.argString(args, 'query') ?? '').trim();
    const limit: number = AiToolRepository.clamp(AiToolRepository.argInt(args, 'limit', 8), 1, 30);
    const profiles: BookCharacterProfile[] =
      await this.bookKnowledgeGateway.searchCharacterProfiles(book.bookUrl, query, limit);
    const characters: Map<string, Object>[] = [];
    for (const profile of profiles) characters.push(AiToolRepository.profileToMap(profile));
    return AiToolRepository.toJson(AiToolRepository.mapOf([
      ['book', AiToolRepository.toIdentityMap(book)],
      ['query', query],
      ['characters', characters]
    ]));
  }

  /** 上游 get_character_profile(args) */
  private async getCharacterProfile(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const book: Book | null = await this.resolveBook(args);
    if (book === null) return '{"error":"Book not found"}';
    const idOrName: string | null = AiToolRepository.argString(args, 'characterId')
      ?? AiToolRepository.argString(args, 'characterName');
    if (idOrName === null) return '{"error":"characterId or characterName is required"}';
    const profile: BookCharacterProfile | null =
      await this.bookKnowledgeGateway.getCharacterProfile(book.bookUrl, idOrName.trim());
    if (profile === null) return '{"error":"Character not found"}';
    const maxRaw: string | null = AiToolRepository.argString(args, 'maxChapterIndex')
      ?? AiToolRepository.argString(args, 'chapterIndex');
    const maxChapterIndex: number | null = maxRaw === null ? null : AiToolRepository.toIntOrNull(maxRaw);
    const limit: number = AiToolRepository.clamp(AiToolRepository.argInt(args, 'limit', 20), 1, 60);
    const events: BookCharacterEvent[] = await this.bookKnowledgeGateway.getCharacterEvents(
      book.bookUrl, profile.id, maxChapterIndex, limit);
    const relations: BookCharacterRelation[] = await this.bookKnowledgeGateway.getCharacterRelations(
      book.bookUrl, profile.id, limit);
    const eventMaps: Map<string, Object>[] = [];
    for (const event of events) eventMaps.push(AiToolRepository.eventToMap(event));
    const relationMaps: Map<string, Object>[] = [];
    for (const relation of relations) relationMaps.push(AiToolRepository.relationToMap(relation));
    return AiToolRepository.toJson(AiToolRepository.mapOf([
      ['book', AiToolRepository.toIdentityMap(book)],
      ['character', AiToolRepository.profileToMap(profile)],
      ['maxChapterIndex', maxChapterIndex === null ? -1 : maxChapterIndex],
      ['events', eventMaps],
      ['relations', relationMaps]
    ]));
  }

  /** 上游 search_book_knowledge(args) */
  private async searchBookKnowledge(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const book: Book | null = await this.resolveBook(args);
    if (book === null) return '{"error":"Book not found"}';
    const query: string = (AiToolRepository.argString(args, 'query') ?? '').trim();
    const typeRaw: string = (AiToolRepository.argString(args, 'type') ?? '').trim();
    const type: string | null = typeRaw.length > 0 ? typeRaw : null;
    const chapterRaw: string | null = AiToolRepository.argString(args, 'chapterIndex');
    const chapterIndex: number | null = chapterRaw === null ? null : AiToolRepository.toIntOrNull(chapterRaw);
    const limit: number = AiToolRepository.clamp(AiToolRepository.argInt(args, 'limit', 12), 1, 50);
    const entries: BookKnowledgeEntry[] = await this.bookKnowledgeGateway.searchKnowledgeEntries(
      book.bookUrl, query, type, chapterIndex, limit);
    const list: Map<string, Object>[] = [];
    for (const entry of entries) list.push(AiToolRepository.entryToMap(entry));
    return AiToolRepository.toJson(AiToolRepository.mapOf([
      ['book', AiToolRepository.toIdentityMap(book)],
      ['query', query],
      ['type', type === null ? '' : type],
      ['chapterIndex', chapterIndex === null ? -1 : chapterIndex],
      ['entries', list]
    ]));
  }

  /** 上游 get_book_outline(args) */
  private async getBookOutline(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const book: Book | null = await this.resolveBook(args);
    if (book === null) return '{"error":"Book not found"}';
    const chapterRaw: string | null = AiToolRepository.argString(args, 'chapterIndex');
    const chapterIndex: number | null = chapterRaw === null ? null : AiToolRepository.toIntOrNull(chapterRaw);
    const nodeTypeRaw: string = (AiToolRepository.argString(args, 'nodeType') ?? '').trim();
    const nodeType: string | null = nodeTypeRaw.length > 0 ? nodeTypeRaw : null;
    const limit: number = AiToolRepository.clamp(AiToolRepository.argInt(args, 'limit', 20), 1, 80);
    const nodes: BookOutlineNode[] = await this.bookKnowledgeGateway.getOutlineNodes(
      book.bookUrl, chapterIndex, nodeType, limit);
    const list: Map<string, Object>[] = [];
    for (const node of nodes) list.push(AiToolRepository.outlineToMap(node));
    return AiToolRepository.toJson(AiToolRepository.mapOf([
      ['book', AiToolRepository.toIdentityMap(book)],
      ['chapterIndex', chapterIndex === null ? -1 : chapterIndex],
      ['nodeType', nodeType === null ? '' : nodeType],
      ['outline', list]
    ]));
  }

  /** 上游 save_ai_artifact(args) */
  private async saveAiArtifact(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const book: Book | null = await this.resolveBook(args);
    if (book === null) return '{"error":"Book not found"}';
    const output: string = (AiToolRepository.argString(args, 'output') ?? '').trim();
    if (output.length === 0) return '{"error":"output is required"}';
    const taskTypeRaw: string = (AiToolRepository.argString(args, 'taskType') ?? '').trim();
    const taskType: string = taskTypeRaw.length > 0 ? taskTypeRaw : 'ai_note';
    const chapterRaw: string | null = AiToolRepository.argString(args, 'chapterIndex');
    const chapterIndex: number | null = chapterRaw === null ? null : AiToolRepository.toIntOrNull(chapterRaw);
    const now: number = Date.now();
    const contentHash: string = md5Encode(output);
    const promptHash: string = md5Encode('tool:' + AiToolRepository.TOOL_SAVE_AI_ARTIFACT + ':' + taskType);
    const artifact = new AiArtifact();
    artifact.id = 'tool_' + book.bookUrl + '_' + (chapterIndex === null ? 'book' : chapterIndex.toString())
      + '_' + taskType + '_' + contentHash;
    artifact.taskType = taskType;
    artifact.bookUrl = book.bookUrl;
    artifact.chapterIndex = chapterIndex;
    artifact.contentHash = contentHash;
    artifact.promptHash = promptHash;
    artifact.modelProfileId = 'tool';
    // 上游 AiArtifact.STATUS_SUCCESS = 2（常量未在产品实体导出，按上游值落库）
    artifact.status = 2;
    artifact.output = output;
    artifact.createdAt = now;
    artifact.updatedAt = now;
    await this.aiArtifactDao.upsert(artifact);
    return AiToolRepository.toJson(AiToolRepository.mapOf([
      ['saved', true],
      ['artifactId', artifact.id],
      ['book', AiToolRepository.toIdentityMap(book)],
      ['taskType', taskType],
      ['chapterIndex', chapterIndex === null ? -1 : chapterIndex],
      ['updatedAt', now]
    ]));
  }

  /** 上游 save_book_character_profile(args) */
  private async saveBookCharacterProfile(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const book: Book | null = await this.resolveBook(args);
    if (book === null) return '{"error":"Book not found"}';
    const name: string = (AiToolRepository.argString(args, 'name') ?? '').trim();
    if (name.length === 0) return '{"error":"name is required"}';
    const now: number = Date.now();
    const existing: BookCharacterProfile | null =
      await this.bookKnowledgeGateway.getCharacterProfile(book.bookUrl, name);
    const idArg: string = (AiToolRepository.argString(args, 'id') ?? '').trim();
    const profile = new BookCharacterProfile();
    profile.id = idArg.length > 0
      ? idArg
      : (existing !== null ? existing.id : 'character_' + md5Encode(book.bookUrl + ':' + name));
    profile.bookUrl = book.bookUrl;
    profile.name = name;
    profile.aliasesJson = AiToolRepository.argString(args, 'aliasesJson')
      ?? (existing !== null ? existing.aliasesJson : '[]');
    profile.avatarUri = AiToolRepository.argString(args, 'avatarUri')
      ?? (existing !== null ? existing.avatarUri : null);
    profile.tagsJson = AiToolRepository.argString(args, 'tagsJson')
      ?? (existing !== null ? existing.tagsJson : '[]');
    profile.role = AiToolRepository.argString(args, 'role')
      ?? (existing !== null ? existing.role : '');
    profile.voiceGender = AiToolRepository.argString(args, 'voiceGender')
      // TODO：上游 BookCharacterProfile.VOICE_GENDER_UNKNOWN 常量产品未导出，用其值 "unknown"
      ?? (existing !== null ? existing.voiceGender : 'unknown');
    profile.voiceAgeBand = AiToolRepository.argString(args, 'voiceAgeBand')
      // TODO：上游 VOICE_AGE_UNKNOWN 常量未导出，用其值 "unknown"
      ?? (existing !== null ? existing.voiceAgeBand : 'unknown');
    profile.personality = AiToolRepository.argString(args, 'personality')
      ?? (existing !== null ? existing.personality : '');
    profile.summary = AiToolRepository.argString(args, 'summary')
      ?? (existing !== null ? existing.summary : '');
    // TODO：上游 STATUS_ACTIVE 常量未导出，用默认值 1（产品实体 status 默认即 1）
    profile.status = existing !== null ? existing.status : 1;
    profile.source = AiToolRepository.argString(args, 'source') ?? 'ai'; // 上游 BookCharacterProfile.SOURCE_AI = "ai"
    profile.confidence = AiToolRepository.argFloat(args, 'confidence', existing !== null ? existing.confidence : 0.8);
    profile.createdAt = existing !== null ? existing.createdAt : now;
    profile.updatedAt = now;
    await this.bookKnowledgeGateway.upsertCharacterProfile(profile);
    return AiToolRepository.toJson(AiToolRepository.mapOf([
      ['saved', true],
      ['book', AiToolRepository.toIdentityMap(book)],
      ['character', AiToolRepository.profileToMap(profile)]
    ]));
  }

  /** 上游 save_book_character_event(args) */
  private async saveBookCharacterEvent(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const book: Book | null = await this.resolveBook(args);
    if (book === null) return '{"error":"Book not found"}';
    const character: BookCharacterProfile | null = await this.resolveCharacterForKnowledgeTool(book, args);
    if (character === null) return '{"error":"Character not found"}';
    const content: string = (AiToolRepository.argString(args, 'content') ?? '').trim();
    if (content.length === 0) return '{"error":"content is required"}';
    const now: number = Date.now();
    const idArg: string = (AiToolRepository.argString(args, 'id') ?? '').trim();
    const event = new BookCharacterEvent();
    // 上游 Uuid.random().toString()；本端用名称哈希承载随机种子（形状一致，非 v4）
    event.id = idArg.length > 0 ? idArg : AiToolRepository.randomId();
    event.bookUrl = book.bookUrl;
    event.characterId = character.id;
    event.chapterIndex = AiToolRepository.toIntOrNullArg(args, 'chapterIndex');
    event.chapterTitle = AiToolRepository.argString(args, 'chapterTitle') ?? '';
    event.eventTimeText = AiToolRepository.argString(args, 'eventTimeText') ?? '';
    event.content = content;
    event.importance = AiToolRepository.argInt(args, 'importance', 0);
    event.sourceTextHash = AiToolRepository.argString(args, 'sourceTextHash');
    event.evidenceJson = AiToolRepository.argString(args, 'evidenceJson') ?? '[]';
    event.source = AiToolRepository.argString(args, 'source') ?? 'ai'; // 上游 BookCharacterProfile.SOURCE_AI = "ai"
    event.confidence = AiToolRepository.argFloat(args, 'confidence', 0.8);
    event.createdAt = now;
    event.updatedAt = now;
    await this.bookKnowledgeGateway.upsertCharacterEvent(event);
    return AiToolRepository.toJson(AiToolRepository.mapOf([
      ['saved', true],
      ['book', AiToolRepository.toIdentityMap(book)],
      ['event', AiToolRepository.eventToMap(event)]
    ]));
  }

  /** 上游 save_book_character_relation(args) */
  private async saveBookCharacterRelation(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const book: Book | null = await this.resolveBook(args);
    if (book === null) return '{"error":"Book not found"}';
    const fromId: string | null = AiToolRepository.argString(args, 'fromCharacterId');
    let from: BookCharacterProfile | null = null;
    if (fromId !== null) from = await this.bookKnowledgeGateway.getCharacterProfile(book.bookUrl, fromId);
    if (from === null) {
      const fromName: string | null = AiToolRepository.argString(args, 'fromCharacterName');
      if (fromName !== null) from = await this.bookKnowledgeGateway.getCharacterProfile(book.bookUrl, fromName);
    }
    if (from === null) return '{"error":"fromCharacterId or fromCharacterName is required"}';
    const toId: string | null = AiToolRepository.argString(args, 'toCharacterId');
    let to: BookCharacterProfile | null = null;
    if (toId !== null) to = await this.bookKnowledgeGateway.getCharacterProfile(book.bookUrl, toId);
    if (to === null) {
      const name: string | null = AiToolRepository.argString(args, 'toCharacterName');
      if (name !== null) to = await this.bookKnowledgeGateway.getCharacterProfile(book.bookUrl, name);
    }
    if (to === null) return '{"error":"toCharacterId or toCharacterName is required"}';
    const relationType: string = (AiToolRepository.argString(args, 'relationType') ?? '').trim();
    if (relationType.length === 0) return '{"error":"relationType is required"}';
    const now: number = Date.now();
    const idArg: string = (AiToolRepository.argString(args, 'id') ?? '').trim();
    const relation = new BookCharacterRelation();
    relation.id = idArg.length > 0
      ? idArg : 'relation_' + md5Encode(book.bookUrl + ':' + from.id + ':' + to.id);
    relation.bookUrl = book.bookUrl;
    relation.fromCharacterId = from.id;
    relation.toCharacterId = to.id;
    relation.relationType = relationType;
    relation.summary = AiToolRepository.argString(args, 'summary') ?? '';
    relation.attitude = AiToolRepository.argString(args, 'attitude') ?? '';
    relation.evidenceJson = AiToolRepository.argString(args, 'evidenceJson') ?? '[]';
    relation.chapterIndex = AiToolRepository.toIntOrNullArg(args, 'chapterIndex');
    relation.status = AiToolRepository.argInt(args, 'status', 1);
    relation.source = AiToolRepository.argString(args, 'source') ?? 'ai'; // 上游 BookCharacterProfile.SOURCE_AI = "ai"
    relation.confidence = AiToolRepository.argFloat(args, 'confidence', 0.8);
    relation.createdAt = now;
    relation.updatedAt = now;
    await this.bookKnowledgeGateway.upsertCharacterRelation(relation);
    return AiToolRepository.toJson(AiToolRepository.mapOf([
      ['saved', true],
      ['book', AiToolRepository.toIdentityMap(book)],
      ['relation', AiToolRepository.relationToMap(relation)]
    ]));
  }

  /** 上游 save_book_knowledge_entry(args) */
  private async saveBookKnowledgeEntry(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const book: Book | null = await this.resolveBook(args);
    if (book === null) return '{"error":"Book not found"}';
    const type: string = (AiToolRepository.argString(args, 'type') ?? '').trim();
    const title: string = (AiToolRepository.argString(args, 'title') ?? '').trim();
    const content: string = (AiToolRepository.argString(args, 'content') ?? '').trim();
    if (type.length === 0) return '{"error":"type is required"}';
    if (title.length === 0) return '{"error":"title is required"}';
    if (content.length === 0) return '{"error":"content is required"}';
    const now: number = Date.now();
    const idArg: string = (AiToolRepository.argString(args, 'id') ?? '').trim();
    const entry = new BookKnowledgeEntry();
    entry.id = idArg.length > 0 ? idArg : AiToolRepository.randomId();
    entry.bookUrl = book.bookUrl;
    entry.type = type;
    entry.title = title;
    entry.keywordsJson = AiToolRepository.argString(args, 'keywordsJson') ?? '[]';
    entry.content = content;
    entry.scopeStartChapter = AiToolRepository.toIntOrNullArg(args, 'scopeStartChapter');
    entry.scopeEndChapter = AiToolRepository.toIntOrNullArg(args, 'scopeEndChapter');
    entry.priority = AiToolRepository.argInt(args, 'priority', 0);
    entry.source = AiToolRepository.argString(args, 'source') ?? 'ai'; // 上游 BookCharacterProfile.SOURCE_AI = "ai"
    entry.confidence = AiToolRepository.argFloat(args, 'confidence', 0.8);
    entry.evidenceJson = AiToolRepository.argString(args, 'evidenceJson') ?? '[]';
    entry.createdAt = now;
    entry.updatedAt = now;
    await this.bookKnowledgeGateway.upsertKnowledgeEntry(entry);
    return AiToolRepository.toJson(AiToolRepository.mapOf([
      ['saved', true],
      ['book', AiToolRepository.toIdentityMap(book)],
      ['entry', AiToolRepository.entryToMap(entry)]
    ]));
  }

  /** 上游 save_book_outline_node(args) */
  private async saveBookOutlineNode(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const book: Book | null = await this.resolveBook(args);
    if (book === null) return '{"error":"Book not found"}';
    const nodeType: string = (AiToolRepository.argString(args, 'nodeType') ?? '').trim();
    const title: string = (AiToolRepository.argString(args, 'title') ?? '').trim();
    const summary: string = (AiToolRepository.argString(args, 'summary') ?? '').trim();
    if (nodeType.length === 0) return '{"error":"nodeType is required"}';
    if (title.length === 0) return '{"error":"title is required"}';
    if (summary.length === 0) return '{"error":"summary is required"}';
    const now: number = Date.now();
    const idArg: string = (AiToolRepository.argString(args, 'id') ?? '').trim();
    const parentArg: string = (AiToolRepository.argString(args, 'parentId') ?? '').trim();
    const node = new BookOutlineNode();
    node.id = idArg.length > 0 ? idArg : AiToolRepository.randomId();
    node.bookUrl = book.bookUrl;
    node.parentId = parentArg.length > 0 ? parentArg : null;
    node.nodeType = nodeType;
    node.title = title;
    node.summary = summary;
    node.startChapterIndex = AiToolRepository.toIntOrNullArg(args, 'startChapterIndex');
    node.endChapterIndex = AiToolRepository.toIntOrNullArg(args, 'endChapterIndex');
    node.order = AiToolRepository.argInt(args, 'order', 0);
    node.source = AiToolRepository.argString(args, 'source') ?? 'ai'; // 上游 BookCharacterProfile.SOURCE_AI = "ai"
    node.confidence = AiToolRepository.argFloat(args, 'confidence', 0.8);
    node.createdAt = now;
    node.updatedAt = now;
    await this.bookKnowledgeGateway.upsertOutlineNode(node);
    return AiToolRepository.toJson(AiToolRepository.mapOf([
      ['saved', true],
      ['book', AiToolRepository.toIdentityMap(book)],
      ['outlineNode', AiToolRepository.outlineToMap(node)]
    ]));
  }

  /** 上游 save_memory(args) */
  private async saveMemory(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const key: string = (AiToolRepository.argString(args, 'key') ?? '').trim();
    if (key.length === 0) return '{"error":"key is required"}';
    const value: string = (AiToolRepository.argString(args, 'value') ?? '').trim();
    if (value.length === 0) return '{"error":"value is required"}';
    const conversationId: string = (AiToolRepository.argString(args, 'conversationId') ?? '').trim();
    const memory = new AiMemory();
    memory.conversationId = conversationId;
    memory.key = key;
    memory.value = value;
    await this.aiMemoryGateway.upsert(memory);
    return AiToolRepository.toJson(AiToolRepository.mapOf([
      ['saved', true], ['key', key],
      ['scope', conversationId.length === 0 ? 'global' : 'conversation']
    ]));
  }

  /** 上游 recall_memory(args) */
  private async recallMemory(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const conversationId: string = (AiToolRepository.argString(args, 'conversationId') ?? '').trim();
    const memories: AiMemory[] = await this.aiMemoryGateway.getForPrompt(conversationId);
    const list: Map<string, Object>[] = [];
    for (const memory of memories) {
      list.push(AiToolRepository.mapOf([
        ['key', memory.key], ['value', memory.value],
        ['scope', memory.conversationId.length === 0 ? 'global' : 'conversation']
      ]));
    }
    return AiToolRepository.toJson(AiToolRepository.mapOf([['memories', list]]));
  }

  /** 上游 delete_memory(args) */
  private async deleteMemory(argsJson: string): Promise<string> {
    const args: Record<string, Object> = AiToolRepository.parseArgs(argsJson);
    const key: string = (AiToolRepository.argString(args, 'key') ?? '').trim();
    if (key.length === 0) return '{"error":"key is required"}';
    const conversationId: string = (AiToolRepository.argString(args, 'conversationId') ?? '').trim();
    await this.aiMemoryGateway.delete(conversationId, key);
    return AiToolRepository.toJson(AiToolRepository.mapOf([['deleted', true], ['key', key]]));
  }

  /**
   * 唯一能吐正文的入口：解析出来的书必须仍然可读，否则一律按"找不到"处理。
   * 这道守卫必须在解析处而不是各工具里——工具十来处，漏一个就漏一次正文。
   */
  private async resolveBook(args: Record<string, Object>): Promise<Book | null> {
    const book: Book | null = await this.resolveBookIgnoringPrivacy(args);
    if (book === null) return null;
    return (await this.isReadable(book.bookUrl)) ? book : null;
  }

  private async resolveBookIgnoringPrivacy(args: Record<string, Object>): Promise<Book | null> {
    const url: string = (AiToolRepository.argString(args, 'bookUrl') ?? '').trim();
    if (url.length > 0) {
      const byUrl: Book | null = await this.bookDao.getBook(url);
      if (byUrl !== null) return byUrl;
    }
    const name: string = (AiToolRepository.argString(args, 'bookName') ?? '').trim();
    const author: string = (AiToolRepository.argString(args, 'bookAuthor') ?? '').trim();
    if (name.length > 0 && author.length > 0) {
      // TODO(依赖缺口)：BookDao 无 getBook(name, author) 重载；就地用 findByName(names[]) 反查后按作者过滤
      const candidates: Book[] = await this.bookDao.findByName([name]);
      for (const candidate of candidates) {
        if (candidate.author === author) return candidate;
      }
    }
    if (name.length > 0) {
      // TODO(依赖缺口)：BookDao.findByName 上游返回 List 并按最近阅读排序，本端无排序契约，取首个匹配
      const candidates: Book[] = await this.bookDao.findByName([name]);
      if (candidates.length > 0) return candidates[0];
    }
    return await this.bookDao.lastReadBook();
  }

  /** 上游 resolveCharacterForKnowledgeTool */
  private async resolveCharacterForKnowledgeTool(book: Book,
                                                 args: Record<string, Object>): Promise<BookCharacterProfile | null> {
    const id: string = (AiToolRepository.argString(args, 'characterId') ?? '').trim();
    if (id.length > 0) {
      const profile: BookCharacterProfile | null =
        await this.bookKnowledgeGateway.getCharacterProfile(book.bookUrl, id);
      if (profile !== null) return profile;
    }
    const name: string = (AiToolRepository.argString(args, 'characterName') ?? '').trim();
    if (name.length > 0) {
      return await this.bookKnowledgeGateway.getCharacterProfile(book.bookUrl, name);
    }
    return null;
  }

  private static toIdentityMap(book: Book): Map<string, Object> {
    return AiToolRepository.mapOf([
      ['bookUrl', book.bookUrl], ['name', book.name], ['author', book.author]
    ]);
  }

  private static toSummaryMap(book: Book): Map<string, Object> {
    const map: Map<string, Object> = AiToolRepository.toIdentityMap(book);
    map.set('originName', book.originName);
    map.set('currentChapterIndex', book.durChapterIndex);
    AiToolRepository.putIfNotNull(map, 'currentChapterTitle', book.durChapterTitle);
    map.set('totalChapterNum', book.totalChapterNum);
    AiToolRepository.putIfNotNull(map, 'wordCount', book.wordCount);
    map.set('lastReadTime', book.durChapterTime);
    return map;
  }

  private static profileToMap(profile: BookCharacterProfile): Map<string, Object> {
    return AiToolRepository.mapOf([
      ['id', profile.id], ['bookUrl', profile.bookUrl], ['name', profile.name],
      ['aliasesJson', profile.aliasesJson], ['avatarUri', profile.avatarUri ?? ''],
      ['tagsJson', profile.tagsJson], ['role', profile.role],
      ['voiceGender', profile.voiceGender], ['voiceAgeBand', profile.voiceAgeBand],
      ['personality', profile.personality], ['summary', profile.summary],
      ['status', profile.status], ['source', profile.source],
      ['confidence', profile.confidence], ['updatedAt', profile.updatedAt]
    ]);
  }

  private static eventToMap(event: BookCharacterEvent): Map<string, Object> {
    return AiToolRepository.mapOf([
      ['id', event.id], ['characterId', event.characterId],
      ['chapterIndex', event.chapterIndex === null ? -1 : event.chapterIndex],
      ['chapterTitle', event.chapterTitle], ['eventTimeText', event.eventTimeText],
      ['content', event.content], ['importance', event.importance],
      ['sourceTextHash', event.sourceTextHash ?? ''], ['evidenceJson', event.evidenceJson],
      ['source', event.source], ['confidence', event.confidence], ['updatedAt', event.updatedAt]
    ]);
  }

  private static relationToMap(relation: BookCharacterRelation): Map<string, Object> {
    return AiToolRepository.mapOf([
      ['id', relation.id], ['fromCharacterId', relation.fromCharacterId],
      ['toCharacterId', relation.toCharacterId], ['relationType', relation.relationType],
      ['summary', relation.summary], ['attitude', relation.attitude],
      ['evidenceJson', relation.evidenceJson],
      ['chapterIndex', relation.chapterIndex === null ? -1 : relation.chapterIndex],
      ['status', relation.status], ['source', relation.source],
      ['confidence', relation.confidence], ['updatedAt', relation.updatedAt]
    ]);
  }

  private static entryToMap(entry: BookKnowledgeEntry): Map<string, Object> {
    return AiToolRepository.mapOf([
      ['id', entry.id], ['type', entry.type], ['title', entry.title],
      ['keywordsJson', entry.keywordsJson], ['content', entry.content],
      ['scopeStartChapter', entry.scopeStartChapter === null ? -1 : entry.scopeStartChapter],
      ['scopeEndChapter', entry.scopeEndChapter === null ? -1 : entry.scopeEndChapter],
      ['priority', entry.priority], ['source', entry.source],
      ['confidence', entry.confidence], ['evidenceJson', entry.evidenceJson],
      ['updatedAt', entry.updatedAt]
    ]);
  }

  private static outlineToMap(node: BookOutlineNode): Map<string, Object> {
    return AiToolRepository.mapOf([
      ['id', node.id], ['parentId', node.parentId ?? ''],
      ['nodeType', node.nodeType], ['title', node.title], ['summary', node.summary],
      ['startChapterIndex', node.startChapterIndex === null ? -1 : node.startChapterIndex],
      ['endChapterIndex', node.endChapterIndex === null ? -1 : node.endChapterIndex],
      ['order', node.order], ['source', node.source],
      ['confidence', node.confidence], ['updatedAt', node.updatedAt]
    ]);
  }

  /**
   * 上游 mapOf(...)（值类型是 Any?）：GSON 默认不 serializeNulls，null 值在输出 JSON 里表现为「键缺失」，
   * 所以这里接受可空值并在写入时跳过 null——与上游序列化结果一致，不是把 null 洗成空串。
   */
  private static mapOf(entries: Array<[string, Object | null]>): Map<string, Object> {
    const map: Map<string, Object> = new Map<string, Object>();
    for (const entry of entries) {
      const value: Object | null = entry[1];
      if (value !== null) map.set(entry[0], value);
    }
    return map;
  }

  /** Map.set 的可空值入口（同 GSON 不 serializeNulls 的语义：null 不写键） */
  private static putIfNotNull(target: Map<string, Object>, key: string, value: Object | null): void {
    if (value !== null) {
      target.set(key, value);
    }
  }

  private static parseArgs(argsJson: string): Record<string, Object> {
    try {
      return JSON.parse(argsJson) as Record<string, Object>;
    } catch (error) {
      return {};
    }
  }

  private static argString(args: Record<string, Object>, name: string): string | null {
    const value: Object | undefined = args[name];
    if (value === undefined || value === null) return null;
    return typeof value === 'string' ? value : null;
  }

  private static argInt(args: Record<string, Object>, name: string, defaultValue: number): number {
    const value: Object | undefined = args[name];
    if (typeof value === 'number') return Math.trunc(value);
    if (typeof value === 'string') {
      const parsed: number = parseInt(value, 10);
      return isNaN(parsed) ? defaultValue : parsed;
    }
    return defaultValue;
  }

  private static argFloat(args: Record<string, Object>, name: string, defaultValue: number): number {
    const value: Object | undefined = args[name];
    if (typeof value === 'number') return value;
    if (typeof value === 'string') {
      const parsed: number = parseFloat(value);
      return isNaN(parsed) ? defaultValue : parsed;
    }
    return defaultValue;
  }

  private static toIntOrNull(text: string): number | null {
    const parsed: number = parseInt(text, 10);
    return isNaN(parsed) ? null : parsed;
  }

  private static toIntOrNullArg(args: Record<string, Object>, name: string): number | null {
    const text: string | null = AiToolRepository.argString(args, name);
    if (text === null) {
      const value: Object | undefined = args[name];
      return typeof value === 'number' ? Math.trunc(value) : null;
    }
    return AiToolRepository.toIntOrNull(text);
  }

  private static clamp(value: number, min: number, max: number): number {
    if (value < min) return min;
    if (value > max) return max;
    return value;
  }

  /** 上游 Uuid.random().toString() 的本端承载（形状一致，随机种子走名称哈希） */
  private static randomId(): string {
    return nameUuidFromString(Date.now().toString() + ':' + Math.random().toString());
  }

  /** GSON.toJson(Map) 的等价：先把 Map 递归转普通对象再 stringify（可空入参与 GSON 一致，null → "null"） */
  private static toJson(value: Object | null): string {
    if (value === null) {
      return 'null';
    }
    return JSON.stringify(AiToolRepository.toPlain(value));
  }

  private static toPlain(value: Object): Object {
    if (value instanceof Map) {
      const record: Record<string, Object> = {};
      (value as Map<string, Object>).forEach((item: Object, key: string) => {
        record[key] = AiToolRepository.toPlain(item);
      });
      return record;
    }
    if (Array.isArray(value)) {
      const list: Object[] = [];
      for (const item of value as Object[]) list.push(AiToolRepository.toPlain(item));
      return list;
    }
    return value;
  }

  /** 上游 AiToolDefinition 列表：22 个工具，顺序与上游一致 */
  private static tools(): AiToolDefinition[] {
    return [
    new AiToolDefinition(AiToolRepository.TOOL_SEARCH_BOOKS,
      "Search the local bookshelf by book title, author, or source name.",
      AiToolRepository.objectSchema([
      ['query', AiToolRepository.stringSchema("")],
      ['limit', AiToolRepository.intSchema("Maximum number of books to return.")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_GET_BOOK_DETAIL,
      "Get metadata and reading progress for one book. If no identifier is given, use the last read book.",
      AiToolRepository.objectSchema([
      ['bookUrl', AiToolRepository.stringSchema("")],
      ['bookName', AiToolRepository.stringSchema("")],
      ['bookAuthor', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_LIST_BOOK_CHAPTERS,
      "List chapter metadata for a local bookshelf book.",
      AiToolRepository.objectSchema([
      ['bookUrl', AiToolRepository.stringSchema("")],
      ['bookName', AiToolRepository.stringSchema("")],
      ['bookAuthor', AiToolRepository.stringSchema("")],
      ['query', AiToolRepository.stringSchema("")],
      ['start', AiToolRepository.stringSchema("")],
      ['limit', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_GET_CHAPTER_CONTENT,
      "Read cached text content for a chapter. This never downloads network content.",
      AiToolRepository.objectSchema([
      ['bookUrl', AiToolRepository.stringSchema("")],
      ['bookName', AiToolRepository.stringSchema("")],
      ['bookAuthor', AiToolRepository.stringSchema("")],
      ['chapterIndex', AiToolRepository.stringSchema("")],
      ['maxChars', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_GET_CHAPTER_WINDOW,
      "Read cached text for a chapter and its neighboring chapters in one call. Useful for continuity checks before rewriting or summarizing. This never downloads network content.",
      AiToolRepository.objectSchema([
      ['bookUrl', AiToolRepository.stringSchema("")],
      ['bookName', AiToolRepository.stringSchema("")],
      ['bookAuthor', AiToolRepository.stringSchema("")],
      ['chapterIndex', AiToolRepository.stringSchema("")],
      ['before', AiToolRepository.stringSchema("")],
      ['after', AiToolRepository.stringSchema("")],
      ['maxCharsPerChapter', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_SEARCH_CHAPTER_CONTENT,
      "Search cached chapter text in a local bookshelf book by character name, plot keyword, place, or phrase. This never downloads network content.",
      AiToolRepository.objectSchema([
      ['bookUrl', AiToolRepository.stringSchema("")],
      ['bookName', AiToolRepository.stringSchema("")],
      ['bookAuthor', AiToolRepository.stringSchema("")],
      ['query', AiToolRepository.stringSchema("")],
      ['aroundChapterIndex', AiToolRepository.stringSchema("")],
      ['limit', AiToolRepository.stringSchema("")],
      ['maxChars', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_SEARCH_BOOKMARKS,
      "Search local bookmarks and notes across the bookshelf or within one book.",
      AiToolRepository.objectSchema([
      ['query', AiToolRepository.stringSchema("")],
      ['bookName', AiToolRepository.stringSchema("")],
      ['bookAuthor', AiToolRepository.stringSchema("")],
      ['limit', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_GET_READING_STATS,
      "Get local reading statistics, recent read books, and daily read records.",
      AiToolRepository.objectSchema([
      ['query', AiToolRepository.stringSchema("")],
      ['date', AiToolRepository.stringSchema("")],
      ['limit', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_GET_AI_ARTIFACTS,
      "Read existing AI artifacts such as chapter summaries for a book or chapter.",
      AiToolRepository.objectSchema([
      ['bookUrl', AiToolRepository.stringSchema("")],
      ['bookName', AiToolRepository.stringSchema("")],
      ['bookAuthor', AiToolRepository.stringSchema("")],
      ['chapterIndex', AiToolRepository.stringSchema("")],
      ['taskType', AiToolRepository.stringSchema("")],
      ['limit', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_SEARCH_BOOK_CHARACTERS,
      "Search saved character profiles for a local book. Use this to find character names, aliases, personality, and profile ids.",
      AiToolRepository.objectSchema([
      ['bookUrl', AiToolRepository.stringSchema("")],
      ['bookName', AiToolRepository.stringSchema("")],
      ['bookAuthor', AiToolRepository.stringSchema("")],
      ['query', AiToolRepository.stringSchema("")],
      ['limit', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_GET_CHARACTER_PROFILE,
      "Get one saved character profile with events and relationship notes. Events can be limited to chapters up to a specified index to avoid future spoilers.",
      AiToolRepository.objectSchema([
      ['bookUrl', AiToolRepository.stringSchema("")],
      ['bookName', AiToolRepository.stringSchema("")],
      ['bookAuthor', AiToolRepository.stringSchema("")],
      ['characterId', AiToolRepository.stringSchema("")],
      ['characterName', AiToolRepository.stringSchema("")],
      ['maxChapterIndex', AiToolRepository.stringSchema("")],
      ['chapterIndex', AiToolRepository.stringSchema("")],
      ['limit', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_SEARCH_BOOK_KNOWLEDGE,
      "Search saved world-book knowledge entries such as world rules, locations, factions, objects, terminology, timeline, style, or theme.",
      AiToolRepository.objectSchema([
      ['bookUrl', AiToolRepository.stringSchema("")],
      ['bookName', AiToolRepository.stringSchema("")],
      ['bookAuthor', AiToolRepository.stringSchema("")],
      ['query', AiToolRepository.stringSchema("")],
      ['type', AiToolRepository.stringSchema("")],
      ['chapterIndex', AiToolRepository.stringSchema("")],
      ['limit', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_GET_BOOK_OUTLINE,
      "Read saved outline nodes for a book, volume, arc, chapter, or scene. Can be scoped to the current chapter.",
      AiToolRepository.objectSchema([
      ['bookUrl', AiToolRepository.stringSchema("")],
      ['bookName', AiToolRepository.stringSchema("")],
      ['bookAuthor', AiToolRepository.stringSchema("")],
      ['chapterIndex', AiToolRepository.stringSchema("")],
      ['nodeType', AiToolRepository.stringSchema("")],
      ['limit', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_SAVE_AI_ARTIFACT,
      "Save a user-approved AI note or summary into local AI artifacts. Use only when the user explicitly asks to save content.",
      AiToolRepository.objectSchema([
      ['bookUrl', AiToolRepository.stringSchema("")],
      ['bookName', AiToolRepository.stringSchema("")],
      ['bookAuthor', AiToolRepository.stringSchema("")],
      ['chapterIndex', AiToolRepository.stringSchema("")],
      ['taskType', AiToolRepository.stringSchema("")],
      ['output', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_SAVE_BOOK_CHARACTER_PROFILE,
      "Save or update a user-approved character profile for a local book. Requires user confirmation.",
      AiToolRepository.objectSchema([
      ['bookUrl', AiToolRepository.stringSchema("")],
      ['bookName', AiToolRepository.stringSchema("")],
      ['bookAuthor', AiToolRepository.stringSchema("")],
      ['id', AiToolRepository.stringSchema("")],
      ['name', AiToolRepository.stringSchema("")],
      ['aliasesJson', AiToolRepository.stringSchema("")],
      ['avatarUri', AiToolRepository.stringSchema("")],
      ['tagsJson', AiToolRepository.stringSchema("")],
      ['role', AiToolRepository.stringSchema(" one of \"male_lead\", \"female_lead\", \"male_supporting\", \"female_supporting\", or empty.")],
      ['personality', AiToolRepository.stringSchema("")],
      ['summary', AiToolRepository.stringSchema("")],
      ['confidence', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_SAVE_BOOK_CHARACTER_EVENT,
      "Save a user-approved character event or timeline item for a local book. Requires user confirmation.",
      AiToolRepository.objectSchema([
      ['bookUrl', AiToolRepository.stringSchema("")],
      ['bookName', AiToolRepository.stringSchema("")],
      ['bookAuthor', AiToolRepository.stringSchema("")],
      ['characterId', AiToolRepository.stringSchema("")],
      ['characterName', AiToolRepository.stringSchema("")],
      ['chapterIndex', AiToolRepository.stringSchema("")],
      ['chapterTitle', AiToolRepository.stringSchema("")],
      ['eventTimeText', AiToolRepository.stringSchema("")],
      ['content', AiToolRepository.stringSchema("")],
      ['importance', AiToolRepository.stringSchema("")],
      ['sourceTextHash', AiToolRepository.stringSchema("")],
      ['evidenceJson', AiToolRepository.stringSchema("")],
      ['confidence', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_SAVE_BOOK_CHARACTER_RELATION,
      "Save a user-approved directed relation between two character profiles. Requires user confirmation.",
      AiToolRepository.objectSchema([
      ['bookUrl', AiToolRepository.stringSchema("")],
      ['bookName', AiToolRepository.stringSchema("")],
      ['bookAuthor', AiToolRepository.stringSchema("")],
      ['fromCharacterId', AiToolRepository.stringSchema("")],
      ['fromCharacterName', AiToolRepository.stringSchema("")],
      ['toCharacterId', AiToolRepository.stringSchema("")],
      ['toCharacterName', AiToolRepository.stringSchema("")],
      ['relationType', AiToolRepository.stringSchema("")],
      ['summary', AiToolRepository.stringSchema("")],
      ['attitude', AiToolRepository.stringSchema("")],
      ['chapterIndex', AiToolRepository.stringSchema("")],
      ['evidenceJson', AiToolRepository.stringSchema("")],
      ['confidence', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_SAVE_BOOK_KNOWLEDGE_ENTRY,
      "Save a user-approved world-book knowledge entry for a local book. Requires user confirmation.",
      AiToolRepository.objectSchema([
      ['bookUrl', AiToolRepository.stringSchema("")],
      ['bookName', AiToolRepository.stringSchema("")],
      ['bookAuthor', AiToolRepository.stringSchema("")],
      ['type', AiToolRepository.stringSchema("")],
      ['title', AiToolRepository.stringSchema("")],
      ['keywordsJson', AiToolRepository.stringSchema("")],
      ['content', AiToolRepository.stringSchema("")],
      ['scopeStartChapter', AiToolRepository.stringSchema("")],
      ['scopeEndChapter', AiToolRepository.stringSchema("")],
      ['priority', AiToolRepository.stringSchema("")],
      ['evidenceJson', AiToolRepository.stringSchema("")],
      ['confidence', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_SAVE_BOOK_OUTLINE_NODE,
      "Save a user-approved outline node for a book, volume, arc, chapter, or scene. Requires user confirmation.",
      AiToolRepository.objectSchema([
      ['bookUrl', AiToolRepository.stringSchema("")],
      ['bookName', AiToolRepository.stringSchema("")],
      ['bookAuthor', AiToolRepository.stringSchema("")],
      ['id', AiToolRepository.stringSchema("")],
      ['parentId', AiToolRepository.stringSchema("")],
      ['nodeType', AiToolRepository.stringSchema("")],
      ['title', AiToolRepository.stringSchema("")],
      ['summary', AiToolRepository.stringSchema("")],
      ['startChapterIndex', AiToolRepository.stringSchema("")],
      ['endChapterIndex', AiToolRepository.stringSchema("")],
      ['order', AiToolRepository.stringSchema("")],
      ['confidence', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_SAVE_MEMORY,
      "Save a fact or preference about the user to long-term memory. Use when the user shares a preference, fact, or instruction you should remember for future conversations.",
      AiToolRepository.objectSchema([
      ['key', AiToolRepository.stringSchema("")],
      ['value', AiToolRepository.stringSchema("")],
      ['conversationId', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_RECALL_MEMORY,
      "Recall saved memories about the user.",
      AiToolRepository.objectSchema([
      ['conversationId', AiToolRepository.stringSchema("")]
      ])),
    new AiToolDefinition(AiToolRepository.TOOL_DELETE_MEMORY,
      "Delete a saved memory entry.",
      AiToolRepository.objectSchema([
      ['key', AiToolRepository.stringSchema("")],
      ['conversationId', AiToolRepository.stringSchema("")]
      ]))
    ];
  }

  /** 上游 objectSchema(vararg properties) */
  private static objectSchema(properties: Array<[string, Map<string, Object>]>): Map<string, Object> {
    const props: Map<string, Object> = new Map<string, Object>();
    for (const entry of properties) {
      props.set(entry[0], entry[1]);
    }
    const schema: Map<string, Object> = new Map<string, Object>();
    schema.set('type', 'object');
    schema.set('properties', props);
    schema.set('additionalProperties', false);
    return schema;
  }

  /** 上游 stringSchema(description) */
  private static stringSchema(description: string): Map<string, Object> {
    const schema: Map<string, Object> = new Map<string, Object>();
    schema.set('type', 'string');
    schema.set('description', description);
    return schema;
  }

  /** 上游 intSchema(description) */
  private static intSchema(description: string): Map<string, Object> {
    const schema: Map<string, Object> = new Map<string, Object>();
    schema.set('type', 'integer');
    schema.set('description', description);
    return schema;
  }
}