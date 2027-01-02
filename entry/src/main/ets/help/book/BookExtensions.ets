// 上游 help/book/BookExtensions.kt 的最小集（逐函数对照，方法体逐行保留）。
// Kotlin 扩展属性 book.isEpub → TS 函数 isEpub(book)；调用点与顺序不变。

import { Book } from "../../data/entities/Book";
import { BookGroup } from "../../data/entities/BookGroup";
import { TagGroupRule } from "../../data/entities/TagGroupRule";
import { BookDao } from "../../data/dao/BookDao";
import { BookGroupDao } from "../../data/dao/BookGroupDao";
import { md5Encode16 } from "../../utils/MD5Utils";
import { compileRuleRegex } from "../../utils/JavaRegexCompat";
import { hasMatch } from "../../utils/kt/KtRegex";
import { FileDoc } from "../../service/localBook/import/Models";
import { ConvertUtils } from "../../utils/ConvertExtensions";
import { BookType } from "../../constant/BookType";
import {
  distinctStrings,
  endsWithIgnoreCase,
  isBlank,
  matchesRegex,
  splitNotBlank,
  trimJava,
} from "../../service/localBook/import/Utils";

/** 上游 AppPattern.fileNameRegex = Regex("[\\\\/:*?\"<>|.]")（含点号；见 getBookFolderNameNoCache 的 TODO） */
const FILE_NAME_REGEX: RegExp = /[\\\\/:*?"<>|.]/g;

/** 上游 companion 里的两条 kind 过滤正则（Java \\s / . 已展开） */
const FILE_SIZE_PATTERN: RegExp = /^[0-9][0-9,.]*[ \t\n\u000B\f\r]*(b|kb|M|G|T)$/i;
const WORD_COUNT_PATTERN: RegExp = /^[^\n\r\u0085\u2028\u2029]*?[0-9][^\n\r\u0085\u2028\u2029]*字$/;

export function isAudio(book: Book): boolean {
  return isType(book, BookType.audio);
}

export function isImage(book: Book): boolean {
  return isType(book, BookType.image);
}

export function isLocal(book: Book): boolean {
  if (book.type === 0) {
    return book.origin === BookType.localTag || book.origin.startsWith(BookType.webDavTag);
  }
  return isType(book, BookType.local);
}

/**
 * 上游 fun Book.getRemoteUrl(): String?（BookExtensions.kt:295-300）：
 *   if (origin.startsWith(BookType.webDavTag)) origin.substring(BookType.webDavTag.length) else null
 */
export function getRemoteUrl(book: Book): string | null {
  if (book.origin.startsWith(BookType.webDavTag)) {
    return book.origin.substring(BookType.webDavTag.length);
  }
  return null;
}

export function isLocalTxt(book: Book): boolean {
  return isLocal(book) && endsWithIgnoreCase(book.originName, ".txt");
}

export function isEpub(book: Book): boolean {
  return isLocal(book) && endsWithIgnoreCase(book.originName, ".epub");
}

export function isUmd(book: Book): boolean {
  return isLocal(book) && endsWithIgnoreCase(book.originName, ".umd");
}

export function isPdf(book: Book): boolean {
  return isLocal(book) && endsWithIgnoreCase(book.originName, ".pdf");
}

/**
 * mobi/azw3/azw 的**文件名**判据（#345 抽出，条件与旧 isMobi 括号内逐字相同）。
 * 导入闸口只有选择器给的文件名、还没有 Book 实体，也要能判，故单独成函数——
 * 不再为它抄第二份后缀表（docs/facts/reuse-index.json 族 mobiImportReject）。
 */
export function isMobiFileName(fileName: string): boolean {
  return endsWithIgnoreCase(fileName, ".mobi") ||
    endsWithIgnoreCase(fileName, ".azw3") ||
    endsWithIgnoreCase(fileName, ".azw");
}

export function isMobi(book: Book): boolean {
  return isLocal(book) && isMobiFileName(book.originName);
}

/**
 * 本端新增（产品目标 #340 本地视频/音频导入；上游无此路径，登记见 docs/known-deviations.md）。
 *
 * **导入面后缀表的唯一真源**（AGENTS.md §5.1 替换即删除）：两处文件选择器
 * （service/ImportService.pickFiles、ui/book/import/ImportBookScreen.pickFiles）与
 * model/localBook/LocalBook.importFile 的类型分叉都从这里取，不得再各写一份。
 * 选择器标签、过滤串与空态提示都由左列后缀数组现算，三者不可能漂移。
 */
const BOOK_IMPORT_SUFFIXES: string[] = ['.txt', '.epub', '.umd', '.pdf', '.mobi', '.azw3', '.azw', '.zip', '.cbz'];

/** 本端新增：本地视频后缀（顺序即选择器文案顺序） */
const VIDEO_IMPORT_SUFFIXES: string[] = ['.mp4', '.mkv', '.avi', '.webm', '.m4v'];

/** 本端新增：本地音频后缀 */
const AUDIO_IMPORT_SUFFIXES: string[] = ['.mp3', '.flac', '.m4a', '.wav', '.ogg'];

/** 选择器可见的全部后缀：书籍 + 压缩包 + 视频 + 音频 */
export function importFileSuffixes(): string[] {
  const all: string[] = [];
  for (const item of BOOK_IMPORT_SUFFIXES) {
    all.push(item);
  }
  for (const item of VIDEO_IMPORT_SUFFIXES) {
    all.push(item);
  }
  for (const item of AUDIO_IMPORT_SUFFIXES) {
    all.push(item);
  }
  return all;
}

/** picker.DocumentSelectOptions.fileSuffixFilters：`标签|逗号分隔后缀`（与后缀表同源） */
export function importSuffixFilters(): string[] {
  const all: string[] = importFileSuffixes();
  let label: string = '';
  let filter: string = '';
  for (let i = 0; i < all.length; i++) {
    label += (i === 0 ? '' : ', ') + all[i];
    filter += (i === 0 ? '' : ',') + all[i];
  }
  return ['本地书籍与媒体 (' + label + ')|' + filter];
}

/** 导入屏空态那句「支持 …」：与选择器同一份后缀表 */
export function importSuffixHint(): string {
  const all: string[] = importFileSuffixes();
  let text: string = '';
  for (let i = 0; i < all.length; i++) {
    text += (i === 0 ? '' : ' / ') + all[i].substring(1);
  }
  return text;
}

/** 本端新增：本地视频文件名判据（范围与同文件的 isMobiFileName 同形） */
export function isVideoFileName(fileName: string): boolean {
  for (const suffix of VIDEO_IMPORT_SUFFIXES) {
    if (endsWithIgnoreCase(fileName, suffix)) {
      return true;
    }
  }
  return false;
}

/** 本端新增：本地音频文件名判据 */
export function isAudioFileName(fileName: string): boolean {
  for (const suffix of AUDIO_IMPORT_SUFFIXES) {
    if (endsWithIgnoreCase(fileName, suffix)) {
      return true;
    }
  }
  return false;
}

/** 本端新增：媒体书（视频/音频）文件名判据 */
export function isMediaFileName(fileName: string): boolean {
  return isVideoFileName(fileName) || isAudioFileName(fileName);
}

/**
 * 本端新增：本地导入写库用的 type 位。
 * 上游 LocalBook.kt 的 importFile 只置 `text | local`；本端按后缀把视频/音频分出来
 * （产品目标 #340）：视频 → `video | local`、音频 → `audio | local`，其余保持上游口径。
 */
export function localBookTypeFlags(fileName: string): number {
  if (isVideoFileName(fileName)) {
    return BookType.video | BookType.local;
  }
  if (isAudioFileName(fileName)) {
    return BookType.audio | BookType.local;
  }
  return BookType.text | BookType.local;
}

export function isOnLineTxt(book: Book): boolean {
  return !isLocal(book) && isType(book, BookType.text);
}

/**
 * 上游 fun Book.getFolderNameNoCache(): String（help/book/BookExtensions.kt:609）
 * = name 去掉 AppPattern.fileNameRegex 后取前 9 位 + MD5Utils.md5Encode16(bookUrl)。
 *
 * 书缓存目录名（book_cache/<这个名字>/...）的唯一出处。上游 Book.getFolderName() 只是把它缓存进
 * Book.folderName 字段（Book.kt:376），值相同；产品 Book 实体没有该字段，直接调本函数。
 *
 * TODO(缺 constant/AppPattern.fileNameRegex)：产品 constant/AppPattern.ets 没有该正则，这里按上游同名值
 *   内联（字符集 [\\\\/:*?"<>|.]，含点号）；常量入库后改引用。
 * 注：data/repository/TranslationCacheRepositoryImpl.ets 内有一份同规则的 private 副本（早于本函数），
 *   收口时应改为调用本函数，避免两处规则漂移。
 */
export function getBookFolderNameNoCache(book: Book): string {
  const safeName: string = book.name.replace(FILE_NAME_REGEX, "");
  return safeName.substring(0, Math.min(9, safeName.length)) + md5Encode16(book.bookUrl);
}

export function isWebFile(book: Book): boolean {
  return isType(book, BookType.webFile);
}

export function isArchive(book: Book): boolean {
  return isType(book, BookType.archive);
}

export function getBookTypeName(book: Book): string {
  if (isLocalTxt(book)) return "TXT";
  if (isEpub(book)) return "EPUB";
  if (isUmd(book)) return "UMD";
  if (isPdf(book)) return "PDF";
  if (isMobi(book)) return "MOBI";
  if (isAudio(book)) return "有声书";
  if (isImage(book)) return "漫画";
  if (isOnLineTxt(book)) return "小说";
  if (isWebFile(book)) return "网页文件";
  return "未知类型";
}

/** 上游 fun Book.addType(types: Int)：只用到单值，vararg 收敛为单参数 */
export function addType(book: Book, types: number): void {
  book.type = book.type | types;
}

export function isType(book: Book, bookType: number): boolean {
  return (book.type & bookType) > 0;
}

export function upKind(book: Book): void {
  let kinds: string[] = [];
  const rawKind = book.kind;
  if (rawKind !== null) {
    const parts = splitNotBlank(rawKind, [",", "\n"]);
    for (let i = 0; i < parts.length; i++) {
      const item = parts[i];
      const trimmed = trimJava(item);
      if (!isBlank(item) &&
        !matchesRegex(FILE_SIZE_PATTERN, trimmed) &&
        !matchesRegex(WORD_COUNT_PATTERN, trimmed)) {
        kinds.push(item);
      }
    }
  }

  if (isLocal(book)) {
    // 添加格式
    const typeName = getBookTypeName(book);
    if (typeName !== "未知类型" && kinds.indexOf(typeName) < 0) {
      kinds.unshift(typeName);
    }
    // 添加大小
    try {
      const size = FileDoc.fromFile(book.bookUrl).size;
      if (size > 0) {
        kinds.push(ConvertUtils.formatFileSize(size));
      }
    } catch (error) {
      // ignore
    }
  }

  // 添加字数
  const wordCount = book.wordCount;
  if (wordCount !== null) {
    if (!isBlank(wordCount)) {
      kinds.push(wordCount);
    }
  }

  book.kind = distinctStrings(kinds).join(",");
}

// ---------------------------------------------------------------- 标签分组规则
// 上游 BookExtensions.kt:143-150（标签列表）与 :431-497（applyTagGroupRules）。
// 纯本地计算：正则匹配 + 分组位或，无网络、无 AI —— 这是「按标签自动归组」的离线通道。

/** 上游 fun Book.getSourceTagList(): List<String> = kind?.splitNotBlank(",", "\n").orEmpty().distinct() */
export function getSourceTagList(book: Book): string[] {
  const rawKind: string | null = book.kind;
  if (rawKind === null) {
    return [];
  }
  return distinctStrings(splitNotBlank(rawKind, [",", "\n"]));
}

/** 上游 fun Book.getCustomTagList(): List<String> = customTag?.splitNotBlank(",", "\n").orEmpty().distinct() */
export function getCustomTagList(book: Book): string[] {
  const rawCustomTag: string | null = book.customTag;
  if (rawCustomTag === null) {
    return [];
  }
  return distinctStrings(splitNotBlank(rawCustomTag, [",", "\n"]));
}

/** 上游 fun Book.getDisplayTagList(): List<String> = (getCustomTagList() + getSourceTagList()).distinct() */
export function getDisplayTagList(book: Book): string[] {
  return distinctStrings(getCustomTagList(book).concat(getSourceTagList(book)));
}

/**
 * 上游 fun applyTagGroupRules(books, rules, groupDao, bookDao)（BookExtensions.kt:445-497）。
 *
 * 语义（别简化）：
 *  - 规则正则编译失败 → 丢弃该条规则、不报错（上游 mapNotNull + try/catch）；
 *  - 组名 → 组 id：先 getByName；没有就 getUnusedId + insert 一个只带 groupId/groupName 的新组（其余字段取默认值）；
 *  - 命中任一显示标签（kind 或 customTag 切出来的标签）→ group 按位或上该组 id：**只加不减**，手工分组保留；
 *  - group 没变的书不写库。
 *
 * 事务：上游同名 2 参重载在 appDb.runInTransaction 里调本函数；本端事务入口在 data 层，
 * 见 TagGroupRuleApplier.applyInCurrentTransaction 与调用方 AppDatabase.withTransaction。
 */
export async function applyTagGroupRules(books: Book[], rules: TagGroupRule[],
                                         groupDao: BookGroupDao, bookDao: BookDao): Promise<void> {
  if (rules.length === 0) {
    return;
  }

  const compiledRules: Array<[TagGroupRule, RegExp]> = [];
  for (const rule of rules) {
    // 上游 try { Regex(rule.pattern) } catch (_) { 丢弃 }；Java 方言编译见 utils/JavaRegexCompat
    const regex: RegExp | null = compileRuleRegex(rule.pattern);
    if (regex !== null) {
      compiledRules.push([rule, regex]);
    }
  }
  if (compiledRules.length === 0) {
    return;
  }

  // 组名 → 组 id（上游 groupDao.getByName / getUnusedId / insert）
  const groupCache: Map<string, number> = new Map<string, number>();
  for (const entry of compiledRules) {
    const groupName: string = entry[0].groupName;
    if (!groupCache.has(groupName)) {
      const existing: BookGroup | null = await groupDao.getByName(groupName);
      if (existing !== null) {
        groupCache.set(groupName, existing.groupId);
      } else {
        // 上游：val newId = getUnusedId(); groupDao.insert(BookGroup(groupId = newId, groupName = ...))
        //      —— Room 的 @PrimaryKey 会把指定 id 写进库。
        // 本端 BookGroupDaoImpl.insert 也已按上游语义显式写 group_id（见该文件 insert 的注释），
        // 正常情况返回的就是这里算出的空闲位；仍以返回值为准，能挡住「调用方与 DAO 语义再次分叉」的回归。
        const newId: number = await groupDao.getUnusedId();
        const created: BookGroup = new BookGroup();
        created.groupId = newId;
        created.groupName = groupName;
        const insertedId: number = await groupDao.insert(created);
        groupCache.set(groupName, insertedId > 0 ? insertedId : newId);
      }
    }
  }

  const updatedBooks: Book[] = [];
  for (const book of books) {
    const kinds: string[] = getDisplayTagList(book);
    let newGroupMask: number = 0;
    for (const entry of compiledRules) {
      let matched: boolean = false;
      for (const kind of kinds) {
        if (hasMatch(entry[1], kind)) {
          matched = true;
          break;
        }
      }
      if (matched) {
        const groupId: number | undefined = groupCache.get(entry[0].groupName);
        if (groupId !== undefined) {
          // TODO(C 类)：上游 group 是 Long 位掩码，本端 number 按 32 位有符号做位或
          // （与 data/repository/BookshelfAutoGroupRepository.ets 同一处平台退化）。
          newGroupMask = newGroupMask | groupId;
        }
      }
    }
    // 标签规则只加不减：手工分组保留（上游原注释）
    const currentGroup: number = book.group;
    const finalGroup: number = currentGroup | newGroupMask;
    if (currentGroup !== finalGroup) {
      const copy: Book = Book.copyOf(book);
      copy.group = finalGroup;
      updatedBooks.push(copy);
    }
  }

  if (updatedBooks.length > 0) {
    await bookDao.update(updatedBooks);
  }
}
