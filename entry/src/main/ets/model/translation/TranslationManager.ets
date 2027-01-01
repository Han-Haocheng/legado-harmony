/**
 * 上游 model/translation/TranslationManager.kt（202 行）的 ArkTS 1:1 转写。
 *
 * 对齐口径（model 层 1:1）：方法名 / key 规则 / 判定顺序 / 状态迁移 / 终态移除语义逐行对齐。
 * 形态差异（平台边界，均登记在 cases/translation-manager/README.md 与 docs/known-deviations.md 第四档）：
 *   - 上游 `object TranslationManager : KoinComponent` 的 `by inject()` → 本端无 Koin，改由组合根 `install(deps)` 注入；
 *     依赖只按本文件调用面声明窄端口（TranslationCacheFileGateway / TranslateChapterExecutor /
 *     TranslationSettingsReader / BookContentReader / TranslationTaskRunner），实现由装配方提供。
 *   - `MutableStateFlow<TranslationChapterState>` → `TranslationChapterTaskFlow`（当前值 + subscribe；
 *     `.value` 与 `.update(transform)` 接口逐名对应；collect 挂起/背压语义不在模型层建模）。
 *   - `Coroutine.async { translateChapter(...) }` → `TranslationTaskRunner.async(() => Promise<void>)`；
 *     `withContext(Dispatchers.IO)` → async/Promise（上游 Result.onSuccess/onFailure → try/catch）。
 *   - `TranslationCacheGateway.getCacheFile` 返回 File → 本端返回路径字符串（与
 *     data/repository/TranslationCacheRepositoryImpl.ets#getCacheFile 同口径），存在性/读文本走 @kit.CoreFileKit。
 *   - `BookHelp.getContent(book, chapter)`（help/book/BookHelp.kt:904，本端 BookHelp.ets 尚未移植该函数）→
 *     BookContentReader 端口，语义按上游：有缓存/本地正文返回内容，否则 null。
 *   - `synchronized` / `@Synchronized` 在 ArkTS 单线程模型下省略。
 *   - 失败文案：上游 `error.message ?: "Translation failed"`；本端 Error.message 恒为 string，
 *     空串（等价上游 null message，如 Exception()）回落默认文案。
 *
 * 前置缺口登记：上游依赖 domain/gateway/TranslationCacheGateway（含 getCacheFile / deleteTranslation）；
 * 本端 domain/usecase/TranslateChapterUseCase.ets:88 的同名内联接口只有 7 个方法（缺这两项），
 * 且 gateway 层尚无 canonical 文件。本文件按调用面声明 TranslationCacheFileGateway 窄端口，
 * 待 domain 车道补齐 gateway 后替换 import（见 PR 与 case README 缺口登记）。
 */
import { fileIo as fs } from '@kit.CoreFileKit';
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import {
  TranslationChapterKey,
  TranslationChapterState,
  TranslationChapterStatus,
} from './TranslationChapterState';

/** 上游 domain/gateway/TranslationCacheGateway 在本文件调用面的窄端口（见文件头缺口登记）。 */
export interface TranslationCacheFileGateway {
  getCacheFile(book: Book, bookChapter: BookChapter, targetLanguage: string): string;

  deleteTranslation(book: Book, bookChapter: BookChapter, targetLanguage: string): Promise<void>;
}

/** 上游 TranslationSettings 在 currentTargetLanguage() 处只读 targetLanguage。 */
export interface TranslationSettingsLike {
  readonly targetLanguage: string;
}

/** 上游 domain/gateway/TranslationSettingsGateway 在本文件调用面的窄端口（currentSettings 属性）。 */
export interface TranslationSettingsReader {
  readonly currentSettings: TranslationSettingsLike;
}

/** 上游 TranslateChapterUseCase.execute 的 onProgress 入参（只用到三个字段）。 */
export interface TranslateChapterProgress {
  readonly currentChunk: number;
  readonly totalChunks: number;
  readonly mixedContent: string | null;
}

/** 上游 domain/usecase/TranslateChapterUseCase 在本文件调用面的窄端口。 */
export interface TranslateChapterExecutor {
  execute(book: Book, bookChapter: BookChapter,
    onProgress: (progress: TranslateChapterProgress) => void,
    onTranslateStarted: () => void,
    onThinkingChanged: (thinking: boolean) => void): Promise<string>;
}

/** 上游 help/book/BookHelp.getContent(book, chapter) 的最小端口（见文件头缺口登记）。 */
export interface BookContentReader {
  getContent(book: Book, bookChapter: BookChapter): string | null;
}

/** 上游 help/coroutine/Coroutine.async 的最小端口（help/coroutine 未移植，见文件头）。 */
export interface TranslationTaskRunner {
  launch(task: () => Promise<void>): void;
}

/** 组合根注入的依赖集合（上游由 Koin inject() 提供）。 */
export interface TranslationManagerDependencies {
  readonly translationCacheGateway: TranslationCacheFileGateway;
  readonly translateChapterUseCase: TranslateChapterExecutor;
  readonly translationSettingsGateway: TranslationSettingsReader;
  readonly bookHelp: BookContentReader;
  readonly coroutine: TranslationTaskRunner;
}

/**
 * 上游 `MutableStateFlow<TranslationChapterState>` 的本端承载：当前值 + 订阅回调。
 * 只建模 value / update 两个在本文件用到的面；StateFlow 的相等去重与收集挂起语义未建模。
 */
export class TranslationChapterTaskFlow {
  private current: TranslationChapterState;
  private listeners: ((state: TranslationChapterState) => void)[] = [];

  constructor(initial: TranslationChapterState) {
    this.current = initial;
  }

  /** 上游 `stateFlow.value` */
  get value(): TranslationChapterState {
    return this.current;
  }

  /** 上游 `stateFlow.collect { }`：订阅后续更新，返回取消订阅函数。 */
  subscribe(listener: (state: TranslationChapterState) => void): () => void {
    this.listeners.push(listener);
    return (): void => {
      const index: number = this.listeners.indexOf(listener);
      if (index >= 0) {
        this.listeners.splice(index, 1);
      }
    };
  }

  /** 上游 `MutableStateFlow.update { transform }` */
  update(transform: (current: TranslationChapterState) => TranslationChapterState): void {
    this.current = transform(this.current);
    const subscribers: ((state: TranslationChapterState) => void)[] = this.listeners.slice();
    for (const listener of subscribers) {
      listener(this.current);
    }
  }
}

/**
 * 上游 `object TranslationManager : KoinComponent`。
 * 本端为静态类（同 ReadSessionState / BookHelp 的 object → 静态成员做法），依赖经 install() 注入。
 */
export class TranslationManager {
  private static dependencies: TranslationManagerDependencies | null = null;
  private static taskStateFlows: Map<string, TranslationChapterTaskFlow> =
    new Map<string, TranslationChapterTaskFlow>();

  /** 组合根注入（上游 Koin 容器装配点的等价物）。可重复调用，后装覆盖先装。 */
  static install(dependencies: TranslationManagerDependencies): void {
    TranslationManager.dependencies = dependencies;
  }

  private static requireDependencies(): TranslationManagerDependencies {
    const dependencies: TranslationManagerDependencies | null = TranslationManager.dependencies;
    if (dependencies === null) {
      throw new Error('TranslationManager dependencies are not installed');
    }
    return dependencies;
  }

  private static keyOf(key: TranslationChapterKey): string {
    return key.bookUrl + '#' + String(key.chapterIndex);
  }

  private static getChapterKey(book: Book, chapter: BookChapter): TranslationChapterKey {
    return new TranslationChapterKey(book.bookUrl, chapter.index);
  }

  private static isActive(status: TranslationChapterStatus): boolean {
    return status === TranslationChapterStatus.Translating || status === TranslationChapterStatus.Thinking;
  }

  private static cacheFileExists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (error) {
      return false;
    }
  }

  /** 上游 `error.message ?: "Translation failed"`：本端 Error.message 恒为 string，空串同判为缺省文案。 */
  private static errorMessage(error: Error, fallback: string): string {
    const message: string | null | undefined = error.message;
    if (message === null || message === undefined || message.length === 0) {
      return fallback;
    }
    return message;
  }

  /**
   * 上游 `getChapterTaskStateFlow(bookUrl, chapterIndex)`：
   * 有在途任务（Translating/Thinking）才返回 flow，否则 null。
   */
  static getChapterTaskStateFlow(bookUrl: string, chapterIndex: number): TranslationChapterTaskFlow | null {
    const key: TranslationChapterKey = new TranslationChapterKey(bookUrl, chapterIndex);
    const flow: TranslationChapterTaskFlow | undefined =
      TranslationManager.taskStateFlows.get(TranslationManager.keyOf(key));
    if (flow === undefined || !TranslationManager.isActive(flow.value.status)) {
      return null;
    }
    return flow;
  }

  /** 上游 `hasTranslatedCache(book, chapter)`：目标语言缓存文件是否存在。 */
  static hasTranslatedCache(book: Book, chapter: BookChapter): boolean {
    const cacheFile: string = TranslationManager.requireDependencies().translationCacheGateway
      .getCacheFile(book, chapter, TranslationManager.currentTargetLanguage());
    return TranslationManager.cacheFileExists(cacheFile);
  }

  /** 上游 `getCachedTranslation(book, chapter)`：缓存存在则读正文，否则 null。 */
  static getCachedTranslation(book: Book, chapter: BookChapter): string | null {
    const cacheFile: string = TranslationManager.requireDependencies().translationCacheGateway
      .getCacheFile(book, chapter, TranslationManager.currentTargetLanguage());
    if (!TranslationManager.cacheFileExists(cacheFile)) {
      return null;
    }
    return fs.readTextSync(cacheFile);
  }

  /**
   * 上游 `@Synchronized startTranslation(book, chapter, onTranslateStarted)`：
   * 已在途 → 复用现有 flow；缓存已存在 → null；原文不存在 → null；否则建 Translating 任务并入队后台执行。
   */
  static startTranslation(book: Book, chapter: BookChapter,
    onTranslateStarted: () => void = (): void => {}): TranslationChapterTaskFlow | null {
    const key: TranslationChapterKey = TranslationManager.getChapterKey(book, chapter);
    const mapKey: string = TranslationManager.keyOf(key);
    const existing: TranslationChapterTaskFlow | undefined = TranslationManager.taskStateFlows.get(mapKey);
    if (existing !== undefined && TranslationManager.isActive(existing.value.status)) {
      return existing;
    }
    if (TranslationManager.hasTranslatedCache(book, chapter)) {
      return null;
    }
    if (TranslationManager.requireDependencies().bookHelp.getContent(book, chapter) === null) {
      return null;
    }
    const taskFlow: TranslationChapterTaskFlow = new TranslationChapterTaskFlow(
      new TranslationChapterState(key, TranslationChapterStatus.Translating));
    TranslationManager.taskStateFlows.set(mapKey, taskFlow);
    TranslationManager.requireDependencies().coroutine.launch((): Promise<void> => {
      return TranslationManager.translateChapter(book, chapter, onTranslateStarted);
    });
    return taskFlow;
  }

  /** 上游 private suspend fun translateChapter(book, bookChapter, onTranslateStarted) */
  private static async translateChapter(book: Book, bookChapter: BookChapter,
    onTranslateStarted: () => void): Promise<void> {
    const key: TranslationChapterKey = TranslationManager.getChapterKey(book, bookChapter);
    const mapKey: string = TranslationManager.keyOf(key);
    const taskFlow: TranslationChapterTaskFlow | undefined = TranslationManager.taskStateFlows.get(mapKey);
    if (taskFlow === undefined) {
      return;
    }

    taskFlow.update((state: TranslationChapterState): TranslationChapterState => {
      return state.copy({ status: TranslationChapterStatus.Translating });
    });

    let translated: string = '';
    let failed: boolean = false;
    let failedMessage: string = '';
    try {
      translated = await TranslationManager.requireDependencies().translateChapterUseCase.execute(
        book,
        bookChapter,
        (progress: TranslateChapterProgress): void => {
          taskFlow.update((state: TranslationChapterState): TranslationChapterState => {
            return state.copy({
              currentChunk: progress.currentChunk,
              totalChunks: progress.totalChunks,
              mixedContent: progress.mixedContent,
            });
          });
        },
        onTranslateStarted,
        (thinking: boolean): void => {
          taskFlow.update((state: TranslationChapterState): TranslationChapterState => {
            if (!TranslationManager.isActive(state.status)) {
              return state;
            }
            return state.copy({
              status: thinking ? TranslationChapterStatus.Thinking : TranslationChapterStatus.Translating,
            });
          });
        },
      );
    } catch (error) {
      failed = true;
      const err: Error = error as Error;
      failedMessage = TranslationManager.errorMessage(err, 'Translation failed');
    }

    if (!failed) {
      const content: string = translated;
      taskFlow.update((state: TranslationChapterState): TranslationChapterState => {
        return state.copy({
          status: TranslationChapterStatus.Translated,
          translatedContent: content,
          mixedContent: null,
        });
      });
    } else {
      const message: string = failedMessage;
      taskFlow.update((state: TranslationChapterState): TranslationChapterState => {
        return state.copy({
          status: TranslationChapterStatus.Failed,
          errorMessage: message,
        });
      });
    }
    if (TranslationManager.taskStateFlows.get(mapKey) === taskFlow) {
      TranslationManager.taskStateFlows.delete(mapKey);
    }
  }

  /** 上游 `clearChapterState(bookUrl, chapterIndex)` */
  static clearChapterState(bookUrl: string, chapterIndex: number): void {
    const key: TranslationChapterKey = new TranslationChapterKey(bookUrl, chapterIndex);
    TranslationManager.taskStateFlows.delete(TranslationManager.keyOf(key));
  }

  /** 上游 `clearAllChapterStates()` */
  static clearAllChapterStates(): void {
    TranslationManager.taskStateFlows.clear();
  }

  /** 上游 `suspend fun deleteTranslationCache(book, bookChapter)`：删缓存 + 清状态。 */
  static async deleteTranslationCache(book: Book, bookChapter: BookChapter): Promise<void> {
    const targetLanguage: string = TranslationManager.currentTargetLanguage();
    await TranslationManager.requireDependencies().translationCacheGateway
      .deleteTranslation(book, bookChapter, targetLanguage);
    TranslationManager.clearChapterState(book.bookUrl, bookChapter.index);
  }

  private static currentTargetLanguage(): string {
    return TranslationManager.requireDependencies().translationSettingsGateway.currentSettings.targetLanguage;
  }
}
