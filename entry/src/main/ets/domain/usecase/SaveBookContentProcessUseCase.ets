import { util } from '@kit.ArkTS';
import { BookContentProcess } from '../../data/entities/BookContentProcess';
import { BookContentProcessGateway } from '../gateway/BookContentProcessGateway';
import { BookContentProcessEngine } from '../model/BookContentProcessEngine';
import { TextProcessAction, TextProcessAnchor } from '../model/BookContentProcessModels';
import { md5Encode } from '../../utils/MD5Utils';

/**
 * 上游 domain/usecase/SaveBookContentProcessUseCase.kt（71 行）的 1:1 落地：保存正文处理记录。
 *
 * 形态差异（B 档局部替身）：
 *  - `Result<BookContentProcess>`（runCatching）→ Promise 化：成功 resolve，失败 reject（本仓统一口径）；
 *  - `withContext(Dispatchers.IO)` → 异步方法恒等（IO 调度在系统侧，块内无同步阻塞）；
 *  - GSON.toJson(TextProcessAnchor/TextProcessAction) → 顶层 JSON.stringify + 按上游 data class 声明序写键、
 *    null 字段不写（Gson 默认 serializeNulls=false）；
 *  - `Uuid.random().toString()` → `util.generateRandomUUID(true)`（同 HighlightRule/SaveMarkingUseCase 口径）；
 *  - `BookContentProcess.KIND_AI_CLEAN` / `SOURCE_AI` / `STAGE_CONTENT` / `TARGET_SELECTION`：产品实体未导出
 *    这些常量（只留注释），按字面量 + 上游锚使用（与 domain/model/BookContentProcessEngine.ets 同口径）。
 */
const PROCESS_KIND_AI_CLEAN: string = 'ai_clean';
const PROCESS_SOURCE_AI: string = 'ai';
const PROCESS_STAGE_CONTENT: string = 'content';
const PROCESS_TARGET_SELECTION: string = 'selection';

/** anchorJson 写出形状：字段顺序 = 上游 TextProcessAnchor 声明序；null 字段不写（Gson serializeNulls=false）。 */
interface AnchorWriteShape {
  chapterIndex: number;
  chapterPosition?: number;
  selectedText: string;
  contextBefore: string;
  contextAfter: string;
  normalizedTextHash: string;
}

/** actionJson 写出形状：字段顺序 = 上游 TextProcessAction 声明序；null 字段不写。 */
interface ActionWriteShape {
  type: string;
  replacement?: string;
  text?: string;
}

export class SaveBookContentProcessUseCase {
  private readonly bookContentProcessGateway: BookContentProcessGateway;

  constructor(bookContentProcessGateway: BookContentProcessGateway) {
    this.bookContentProcessGateway = bookContentProcessGateway;
  }

  async saveReplacement(
    bookUrl: string,
    chapterIndex: number,
    chapterPosition: number,
    selectedText: string,
    contextBefore: string,
    contextAfter: string,
    replacementText: string,
    kind: string = PROCESS_KIND_AI_CLEAN,
    source: string = PROCESS_SOURCE_AI,
    aiArtifactId: string | null = null,
    sourceContentHash: string | null = null,
  ): Promise<BookContentProcess> {
    const normalizedSelectedText: string = BookContentProcessEngine.normalizeProcessText(selectedText);
    if (normalizedSelectedText.trim().length === 0) {
      throw new Error('Selected text is empty');
    }
    const normalizedReplacement: string = BookContentProcessEngine.normalizeProcessText(replacementText);
    if (normalizedSelectedText === normalizedReplacement) {
      throw new Error('Replacement did not change text');
    }

    const anchor: TextProcessAnchor = new TextProcessAnchor(
      chapterIndex,
      normalizedSelectedText,
      md5Encode(normalizedSelectedText),
      chapterPosition,
      contextBefore,
      contextAfter,
    );
    let action: TextProcessAction;
    if (normalizedReplacement.length === 0) {
      action = TextProcessAction.delete();
    } else {
      action = TextProcessAction.replace(normalizedReplacement);
    }
    const now: number = Date.now();
    const process: BookContentProcess = new BookContentProcess();
    process.id = util.generateRandomUUID(true);
    process.bookUrl = bookUrl;
    process.chapterIndex = chapterIndex;
    process.kind = kind;
    process.stage = PROCESS_STAGE_CONTENT;
    process.target = PROCESS_TARGET_SELECTION;
    process.anchorJson = SaveBookContentProcessUseCase.toAnchorJson(anchor);
    process.actionJson = SaveBookContentProcessUseCase.toActionJson(action);
    process.source = source;
    process.aiArtifactId = aiArtifactId;
    process.sourceContentHash = sourceContentHash;
    process.sortOrder = await this.bookContentProcessGateway.nextOrder(bookUrl);
    process.createdAt = now;
    process.updatedAt = now;
    await this.bookContentProcessGateway.upsert(process);
    return process;
  }

  private static toAnchorJson(anchor: TextProcessAnchor): string {
    const shaped: AnchorWriteShape = {
      chapterIndex: anchor.chapterIndex,
      selectedText: anchor.selectedText,
      contextBefore: anchor.contextBefore,
      contextAfter: anchor.contextAfter,
      normalizedTextHash: anchor.normalizedTextHash,
    };
    if (anchor.chapterPosition !== null) {
      shaped.chapterPosition = anchor.chapterPosition;
    }
    return JSON.stringify(shaped);
  }

  private static toActionJson(action: TextProcessAction): string {
    const shaped: ActionWriteShape = { type: action.type };
    if (action.replacement !== null) {
      shaped.replacement = action.replacement;
    }
    if (action.text !== null) {
      shaped.text = action.text;
    }
    return JSON.stringify(shaped);
  }
}
