import { AiToolCall, AiToolDefinition, AiToolResult } from '../../domain/model/AiModels';
import { AiToolGateway } from '../../domain/gateway/AiToolGateway';
import { AiMemoryGateway } from '../../domain/gateway/AiMemoryGateway';
import { BookKnowledgeGateway } from '../../domain/gateway/BookKnowledgeGateway';
import { AiArtifactDao } from '../dao/AiArtifactDao';
import { BookChapterDao } from '../dao/BookChapterDao';
import { BookDao } from '../dao/BookDao';
import { BookmarkDao } from '../dao/BookmarkDao';
import { ReadRecordDao } from '../dao/ReadRecordDao';
import { Book } from '../entities/Book';
import { PrivateBookFacts } from '../entities/PrivateBookFacts';

/**
 * AI 工具集（工具注册 / 权限 / 调度）。上游：`app/src/main/java/io/legado/app/data/repository/AiToolRepository.kt`（1247 行）。
 *
 * 本轮交付**上半**：22 个工具定义（name / description / inputSchema 逐字对齐）、
 * 需确认工具集合、私密书权限判定、execute 的 22 分支调度与统一错误串。
 * 下半（各工具的实现体 + Book/Chapter 映射 + JSON 取值扩展）下一轮补齐，本文件对应方法先抛
 * 「not ported」错误——**不是**假成功，调用即失败可见。
 *
 * TODO(依赖缺口)：网关 `domain/gateway/PrivateAccessGateway` 不存在，本文件就地声明同名接口
 *   （isGrantedNow(bookUrl, groupMask)），等 ci-impl 落文件后改 import。
 * TODO(依赖缺口，下半要用的)：`BookHelp.getContent`、`ContentProcessor.get`、
 *   `BookChapterDao.getChapterList(bookUrl,start,end)`、`BookChapterDao.search`、
 *   `BookDao.getBook(name, author)` 的按名作者重载、`MD5Utils.md5Encode` 对应的产品方法。
 */
export interface PrivateAccessGateway {
  isGrantedNow(bookUrl: string, groupMask: number): boolean;
}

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
    const book: Book | null = await this.bookDao.getBookByNameAuthor(name, author);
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

  /** 上游 search_books(args: JsonObject) —— 实现体见下半交付 */
  private async searchBooks(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: search_books');
  }

  /** 上游 get_book_detail(args: JsonObject) —— 实现体见下半交付 */
  private async getBookDetail(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: get_book_detail');
  }

  /** 上游 list_book_chapters(args: JsonObject) —— 实现体见下半交付 */
  private async listBookChapters(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: list_book_chapters');
  }

  /** 上游 get_chapter_content(args: JsonObject) —— 实现体见下半交付 */
  private async getChapterContent(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: get_chapter_content');
  }

  /** 上游 get_chapter_window(args: JsonObject) —— 实现体见下半交付 */
  private async getChapterWindow(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: get_chapter_window');
  }

  /** 上游 search_chapter_content(args: JsonObject) —— 实现体见下半交付 */
  private async searchChapterContent(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: search_chapter_content');
  }

  /** 上游 search_bookmarks(args: JsonObject) —— 实现体见下半交付 */
  private async searchBookmarks(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: search_bookmarks');
  }

  /** 上游 get_reading_stats(args: JsonObject) —— 实现体见下半交付 */
  private async getReadingStats(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: get_reading_stats');
  }

  /** 上游 get_ai_artifacts(args: JsonObject) —— 实现体见下半交付 */
  private async getAiArtifacts(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: get_ai_artifacts');
  }

  /** 上游 search_book_characters(args: JsonObject) —— 实现体见下半交付 */
  private async searchBookCharacters(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: search_book_characters');
  }

  /** 上游 get_character_profile(args: JsonObject) —— 实现体见下半交付 */
  private async getCharacterProfile(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: get_character_profile');
  }

  /** 上游 search_book_knowledge(args: JsonObject) —— 实现体见下半交付 */
  private async searchBookKnowledge(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: search_book_knowledge');
  }

  /** 上游 get_book_outline(args: JsonObject) —— 实现体见下半交付 */
  private async getBookOutline(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: get_book_outline');
  }

  /** 上游 save_ai_artifact(args: JsonObject) —— 实现体见下半交付 */
  private async saveAiArtifact(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: save_ai_artifact');
  }

  /** 上游 save_book_character_profile(args: JsonObject) —— 实现体见下半交付 */
  private async saveBookCharacterProfile(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: save_book_character_profile');
  }

  /** 上游 save_book_character_event(args: JsonObject) —— 实现体见下半交付 */
  private async saveBookCharacterEvent(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: save_book_character_event');
  }

  /** 上游 save_book_character_relation(args: JsonObject) —— 实现体见下半交付 */
  private async saveBookCharacterRelation(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: save_book_character_relation');
  }

  /** 上游 save_book_knowledge_entry(args: JsonObject) —— 实现体见下半交付 */
  private async saveBookKnowledgeEntry(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: save_book_knowledge_entry');
  }

  /** 上游 save_book_outline_node(args: JsonObject) —— 实现体见下半交付 */
  private async saveBookOutlineNode(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: save_book_outline_node');
  }

  /** 上游 save_memory(args: JsonObject) —— 实现体见下半交付 */
  private async saveMemory(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: save_memory');
  }

  /** 上游 recall_memory(args: JsonObject) —— 实现体见下半交付 */
  private async recallMemory(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: recall_memory');
  }

  /** 上游 delete_memory(args: JsonObject) —— 实现体见下半交付 */
  private async deleteMemory(argsJson: string): Promise<string> {
    // TODO(下半交付)：工具实现体
    throw new Error('AiToolRepository: tool not ported: delete_memory');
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
