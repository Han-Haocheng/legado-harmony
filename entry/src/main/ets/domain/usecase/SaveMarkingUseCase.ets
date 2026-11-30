import { util } from '@kit.ArkTS';
import { BookMarking } from '../../data/entities/BookMarking';
import { BookMarkingDao } from '../../data/dao/BookMarkingDao';
import { md5Encode } from '../../utils/MD5Utils';

/** 上游 domain/model/BookContentProcessModels.kt 的 TextProcessAnchor。 */
export interface TextProcessAnchor {
  chapterIndex: number;
  chapterPosition: number | null;
  selectedText: string;
  contextBefore: string;
  contextAfter: string;
  normalizedTextHash: string;
}

/** 上游 domain/model/BookContentProcessModels.kt 的 TextProcessStyle。 */
export interface TextProcessStyle {
  textColor: number | null;
  bgColor: number | null;
  underlineMode: number;
  underlineColor: number | null;
  underlineWidth: number;
  underlineOffset: number;
  underlineSvgPath: string | null;
}

/** anchorJson 的写出形状：字段全可选，按上游 data class 声明序逐个赋值（键序 = 上游） */
interface AnchorJsonShape {
  chapterIndex?: number;
  chapterPosition?: number;
  selectedText?: string;
  contextBefore?: string;
  contextAfter?: string;
  normalizedTextHash?: string;
}

/** styleJson 的写出形状（同上） */
interface StyleJsonShape {
  textColor?: number;
  bgColor?: number;
  underlineMode?: number;
  underlineColor?: number;
  underlineWidth?: number;
  underlineOffset?: number;
  underlineSvgPath?: string;
}

/** anchorJson 的读入形状：老包可能缺字段，逐项兜底 */
interface AnchorReadShape {
  chapterIndex?: number;
  chapterPosition?: number | null;
  selectedText?: string;
  contextBefore?: string;
  contextAfter?: string;
  normalizedTextHash?: string;
}

/**
 * 上游 GSON.toJson / GSON.fromJsonObject 在本用例两处调用点上的等价物。
 *
 * 为什么手写序列化而不是 JSON.stringify(整个对象)：真实 Gson 默认 serializeNulls=false，
 * null 字段整条不出现；JSON.stringify 会把 null 写成 “k”: null。键序也按上游 data class 的声明序，
 * 这样默认样式写出来就是 {"underlineMode":1,"underlineWidth":1,"underlineOffset":2}，与
 * data/BookMarkingCodec.ets 的 DEFAULT_STYLE_JSON 逐字节一致（迁移来的老数据同形状）。
 */
export class MarkingJson {
  static anchorJson(anchor: TextProcessAnchor): string {
    const shaped: AnchorJsonShape = {};
    shaped.chapterIndex = anchor.chapterIndex;
    if (anchor.chapterPosition !== null) {
      shaped.chapterPosition = anchor.chapterPosition;
    }
    shaped.selectedText = anchor.selectedText;
    shaped.contextBefore = anchor.contextBefore;
    shaped.contextAfter = anchor.contextAfter;
    shaped.normalizedTextHash = anchor.normalizedTextHash;
    return JSON.stringify(shaped);
  }

  static styleJson(style: TextProcessStyle): string {
    const shaped: StyleJsonShape = {};
    if (style.textColor !== null) {
      shaped.textColor = style.textColor;
    }
    if (style.bgColor !== null) {
      shaped.bgColor = style.bgColor;
    }
    shaped.underlineMode = style.underlineMode;
    if (style.underlineColor !== null) {
      shaped.underlineColor = style.underlineColor;
    }
    shaped.underlineWidth = style.underlineWidth;
    shaped.underlineOffset = style.underlineOffset;
    if (style.underlineSvgPath !== null) {
      shaped.underlineSvgPath = style.underlineSvgPath;
    }
    return JSON.stringify(shaped);
  }

  /** 上游 GSON.fromJsonObject<TextProcessAnchor>(json).getOrNull()：解析失败 → null */
  static parseAnchor(json: string | null): TextProcessAnchor | null {
    if (json === null) {
      return null;
    }
    try {
      const raw: AnchorReadShape = JSON.parse(json) as AnchorReadShape;
      const anchor: TextProcessAnchor = {
        chapterIndex: raw.chapterIndex === undefined ? 0 : raw.chapterIndex,
        chapterPosition: raw.chapterPosition === undefined || raw.chapterPosition === null ? null : raw.chapterPosition,
        selectedText: raw.selectedText === undefined ? '' : raw.selectedText,
        contextBefore: raw.contextBefore === undefined ? '' : raw.contextBefore,
        contextAfter: raw.contextAfter === undefined ? '' : raw.contextAfter,
        normalizedTextHash: raw.normalizedTextHash === undefined ? '' : raw.normalizedTextHash
      };
      return anchor;
    } catch (err) {
      return null;
    }
  }
}

/**
 * 上游 domain/model/BookContentProcessEngine.kt 的 normalizeProcessText（本用例只消费这一个函数）：
 * 逐行 trim（code <= 0x20 或全角空格）后按 \n 拼回，再整体 trim 一次。
 */
export class BookContentProcessEngine {
  static normalizeProcessText(text: string): string {
    const lines: string[] = BookContentProcessEngine.splitLines(text);
    const trimmed: string[] = [];
    for (let i = 0; i < lines.length; i++) {
      trimmed.push(BookContentProcessEngine.trimWhere(lines[i]));
    }
    return BookContentProcessEngine.trimWhere(trimmed.join('\n'));
  }

  /** Kotlin String.lines()：按 \n、\r\n、\r 切行（尾随换行不额外产出一行） */
  private static splitLines(text: string): string[] {
    const result: string[] = [];
    let current: string = '';
    let index: number = 0;
    while (index < text.length) {
      const ch: string = text.charAt(index);
      if (ch === '\r') {
        result.push(current);
        current = '';
        index += index + 1 < text.length && text.charAt(index + 1) === '\n' ? 2 : 1;
      } else if (ch === '\n') {
        result.push(current);
        current = '';
        index += 1;
      } else {
        current += ch;
        index += 1;
      }
    }
    result.push(current);
    return result;
  }

  /** Kotlin trim { it.code <= 0x20 || it == '　' }：两端剥掉这两类字符 */
  private static trimWhere(text: string): string {
    let start: number = 0;
    let end: number = text.length;
    while (start < end && BookContentProcessEngine.isProcessTrimChar(text.charCodeAt(start))) {
      start += 1;
    }
    while (end > start && BookContentProcessEngine.isProcessTrimChar(text.charCodeAt(end - 1))) {
      end -= 1;
    }
    return text.substring(start, end);
  }

  private static isProcessTrimChar(code: number): boolean {
    return code <= 0x20 || code === 0x3000;
  }
}

/**
 * kotlinx.coroutines.sync.Mutex + withLock 的最小等价（FIFO 等待队列）。
 * 上游靠它串行化「查旧 → 更新/新增」整段，见 SaveMarkingUseCase.saveMutex。
 */
class SaveMutex {
  private locked: boolean = false;
  private waiters: (() => void)[] = [];

  async withLock<T>(block: () => Promise<T>): Promise<T> {
    await this.acquire();
    try {
      return await block();
    } finally {
      this.release();
    }
  }

  private acquire(): Promise<void> {
    if (!this.locked) {
      this.locked = true;
      return Promise.resolve();
    }
    return new Promise<void>((resolve: (value: void) => void) => {
      this.waiters.push((): void => {
        resolve();
      });
    });
  }

  private release(): void {
    const next: (() => void) | undefined = this.waiters.shift();
    if (next === undefined) {
      this.locked = false;
      return;
    }
    next();
  }
}

/**
 * 上游 domain/usecase/SaveMarkingUseCase.kt（147 行）的产品侧落地。
 *
 * 用户划线/高亮笔记的落库（book_marks 表）。与书签、AI 正文处理完全独立：
 * 划线不建书签、删书签不碰划线。认「书名+作者」跨源关联（换源后笔记仍可见），
 * bookUrl 只作源指纹。同锚点（章节 + 章节内位置 + 归一化文本）已存在时**原地更新**
 * （保留 id 与 createdAt，更新 style / note / 锚点 / 源指纹），而不是删了重建。
 *
 * 与上游的差异只有绑定关系（语义不动）：
 *  - withContext(Dispatchers.IO) → 恒等（块内无真实挂起点，与仓库其它 use case 一致）；
 *  - BookMarkingGateway → 本仓 data/dao/BookMarkingDao（前者是后者的最小投影）；
 *  - GSON / MD5Utils / kotlin.uuid.Uuid → MarkingJson / utils/MD5Utils / util.generateRandomUUID。
 */
export class SaveMarkingUseCase {
  /** 默认样式：上游 MarkingEffect.SOLID（单实线），与 BookMarkingCodec.DEFAULT_STYLE_JSON 同口径 */
  static readonly DEFAULT_STYLE: TextProcessStyle = {
    textColor: null,
    bgColor: null,
    underlineMode: 1,
    underlineColor: null,
    underlineWidth: 1,
    underlineOffset: 2,
    underlineSvgPath: null
  };

  private readonly bookMarkingDao: BookMarkingDao;
  private readonly saveMutex: SaveMutex = new SaveMutex();

  constructor(bookMarkingDao: BookMarkingDao) {
    this.bookMarkingDao = bookMarkingDao;
  }

  async save(
    bookName: string,
    bookAuthor: string,
    bookUrl: string,
    chapterIndex: number,
    chapterPosition: number,
    selectedText: string,
    style: TextProcessStyle,
    chapterName: string = '',
    note: string = '',
    contextBefore: string = '',
    contextAfter: string = ''
  ): Promise<BookMarking> {
    return this.saveMutex.withLock<BookMarking>(async (): Promise<BookMarking> => {
      const normalized: string = BookContentProcessEngine.normalizeProcessText(selectedText);
      if (normalized.trim().length === 0) {
        throw new Error('Selected text is empty');
      }
      const existing: BookMarking | null =
        await this.find(bookName, bookAuthor, chapterIndex, chapterPosition, normalized);
      const anchor: TextProcessAnchor = {
        chapterIndex: chapterIndex,
        chapterPosition: chapterPosition,
        selectedText: normalized,
        contextBefore: contextBefore,
        contextAfter: contextAfter,
        normalizedTextHash: md5Encode(normalized)
      };
      const now: number = Date.now();
      if (existing !== null) {
        existing.bookUrl = bookUrl;
        existing.anchorJson = MarkingJson.anchorJson(anchor);
        existing.styleJson = MarkingJson.styleJson(style);
        existing.note = note;
        if (chapterName.trim().length > 0) {
          existing.chapterName = chapterName;
        }
        existing.enabled = true;
        existing.updatedAt = now;
        await this.bookMarkingDao.upsert(existing);
        return existing;
      }
      const mark: BookMarking = new BookMarking();
      mark.id = util.generateRandomUUID(true);
      mark.bookUrl = bookUrl;
      mark.bookName = bookName;
      mark.bookAuthor = bookAuthor;
      mark.chapterIndex = chapterIndex;
      mark.anchorJson = MarkingJson.anchorJson(anchor);
      mark.styleJson = MarkingJson.styleJson(style);
      mark.note = note;
      mark.chapterName = chapterName;
      mark.enabled = true;
      mark.createdAt = now;
      mark.updatedAt = now;
      await this.bookMarkingDao.upsert(mark);
      return mark;
    });
  }

  /** 按锚点查找已有标记（划线 Sheet 打开时预填样式与备注用） */
  async find(
    bookName: string,
    bookAuthor: string,
    chapterIndex: number,
    chapterPosition: number,
    selectedText: string
  ): Promise<BookMarking | null> {
    const normalized: string = BookContentProcessEngine.normalizeProcessText(selectedText);
    const candidates: BookMarking[] = await this.bookMarkingDao.getByBook(bookName, bookAuthor, chapterIndex);
    for (let i = 0; i < candidates.length; i++) {
      const anchor: TextProcessAnchor | null = this.anchor(candidates[i]);
      if (anchor !== null && anchor.chapterPosition === chapterPosition && anchor.selectedText === normalized) {
        return candidates[i];
      }
    }
    return null;
  }

  /** 按 id 取一条标记（编辑模式：从目录 Sheet 进入时用） */
  async findById(id: string): Promise<BookMarking | null> {
    return this.bookMarkingDao.getById(id);
  }

  async delete(id: string): Promise<void> {
    await this.bookMarkingDao.delete(id);
  }

  private anchor(mark: BookMarking): TextProcessAnchor | null {
    return MarkingJson.parseAnchor(mark.anchorJson);
  }
}
