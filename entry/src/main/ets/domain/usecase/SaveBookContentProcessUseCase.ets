import { util } from '@kit.ArkTS';
import { BookContentProcess } from '../../data/entities/BookContentProcess';
import { md5Encode } from '../../utils/MD5Utils';
import { BookContentProcessEngine, TextProcessAnchor } from './SaveMarkingUseCase';

/**
 * 上游 domain/usecase/SaveBookContentProcessUseCase.kt（71 行）的 1:1 落地。
 *
 * 两道前置校验照抄上游：选中文本规范化后不能为空；替换文本规范化后必须与原文本不同。
 *
 * TODO(接入) 三处：
 *  1. 上游 domain/model/BookContentProcessModels.kt 的 TextProcessAction 未移植 → 本文件内联（含 5 个 type 常量）；
 *     TextProcessAnchor / BookContentProcessEngine 已存在，从 SaveMarkingUseCase.ets 复用。
 *  2. 上游 domain/gateway/BookContentProcessGateway.kt 未移植 → 端口 `nextOrder` 上游是同步方法；
 *     产品 DAO 是 Promise，实现侧自己 await 后再返回 number。
 *  3. 上游用 GSON.toJson，产品无 GSON 封装 → 用 JSON.stringify（null 键与转义策略可能与 GSON 不同，待统一序列化层）。
 */
export class TextProcessAction {
  static readonly TYPE_REPLACE: string = 'replace';
  static readonly TYPE_DELETE: string = 'delete';
  static readonly TYPE_INSERT_BEFORE: string = 'insert_before';
  static readonly TYPE_INSERT_AFTER: string = 'insert_after';
  /** 用户划线/高亮：不改文本，样式由 styleJson 承载，文本仅供锚点定位。 */
  static readonly TYPE_MARK: string = 'mark';

  type: string;
  replacement: string | null;
  text: string | null;

  constructor(type: string, replacement: string | null = null, text: string | null = null) {
    this.type = type;
    this.replacement = replacement;
    this.text = text;
  }

  static replace(replacement: string): TextProcessAction {
    return new TextProcessAction(TextProcessAction.TYPE_REPLACE, replacement);
  }

  static delete(): TextProcessAction {
    return new TextProcessAction(TextProcessAction.TYPE_DELETE);
  }
}

export interface BookContentProcessGateway {
  nextOrder(bookUrl: string): number;

  upsert(process: BookContentProcess): Promise<void>;
}

export class SaveBookContentProcessUseCase {
  /** 上游 BookContentProcess.KIND_AI_CLEAN / SOURCE_AI：产品实体没有这两个常量，先按上游字面值声明。 */
  static readonly KIND_AI_CLEAN: string = 'ai_clean';
  static readonly SOURCE_AI: string = 'ai';
  static readonly STAGE_CONTENT: string = 'content';
  static readonly TARGET_SELECTION: string = 'selection';

  private readonly bookContentProcessGateway: BookContentProcessGateway;

  constructor(bookContentProcessGateway: BookContentProcessGateway) {
    this.bookContentProcessGateway = bookContentProcessGateway;
  }

  /**
   * 上游返回 `Result<BookContentProcess>`：ArkTS 无 Result，失败改为抛错（校验失败/写库失败都抛）。
   */
  async saveReplacement(bookUrl: string, chapterIndex: number, chapterPosition: number,
    selectedText: string, contextBefore: string, contextAfter: string, replacementText: string,
    kind: string = SaveBookContentProcessUseCase.KIND_AI_CLEAN,
    source: string = SaveBookContentProcessUseCase.SOURCE_AI,
    aiArtifactId: string | null = null,
    sourceContentHash: string | null = null): Promise<BookContentProcess> {
    const normalizedSelectedText: string = BookContentProcessEngine.normalizeProcessText(selectedText);
    if (normalizedSelectedText.trim().length === 0) {
      throw new Error('Selected text is empty');
    }
    const normalizedReplacement: string = BookContentProcessEngine.normalizeProcessText(replacementText);
    if (normalizedSelectedText === normalizedReplacement) {
      throw new Error('Replacement did not change text');
    }

    const anchor: TextProcessAnchor = {
      chapterIndex: chapterIndex,
      chapterPosition: chapterPosition,
      selectedText: normalizedSelectedText,
      contextBefore: contextBefore,
      contextAfter: contextAfter,
      normalizedTextHash: md5Encode(normalizedSelectedText),
    };
    const action: TextProcessAction = normalizedReplacement.length === 0
      ? TextProcessAction.delete()
      : TextProcessAction.replace(normalizedReplacement);
    const now: number = Date.now();
    const process: BookContentProcess = new BookContentProcess();
    process.id = util.generateRandomUUID(true);
    process.bookUrl = bookUrl;
    process.chapterIndex = chapterIndex;
    process.kind = kind;
    process.stage = SaveBookContentProcessUseCase.STAGE_CONTENT;
    process.target = SaveBookContentProcessUseCase.TARGET_SELECTION;
    process.anchorJson = JSON.stringify(anchor);
    process.actionJson = JSON.stringify(action);
    process.source = source;
    process.aiArtifactId = aiArtifactId;
    process.sourceContentHash = sourceContentHash;
    process.sortOrder = this.bookContentProcessGateway.nextOrder(bookUrl);
    process.createdAt = now;
    process.updatedAt = now;
    await this.bookContentProcessGateway.upsert(process);
    return process;
  }
}
