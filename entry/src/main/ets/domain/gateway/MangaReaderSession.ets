import {
  MangaSessionCommand, MangaSessionEvent, MangaSessionState
} from '../model/manga/MangaReaderSessionModels';

/**
 * MangaReaderSession —— 上游 domain/gateway/MangaReaderSession.kt（14 行，3 个成员）逐项复刻。
 *
 * 形态差异（本端没有 Flow / AutoCloseable，语义按快照与回调投影，均写在注释里）：
 *  - val state: StateFlow<MangaSessionState> -> getState() 取当前快照；
 *    订阅语义（StateFlow 的持续推送）本端暂不提供，实现落地时若需要再加监听接口。
 *  - val events: Flow<MangaSessionEvent> -> events() 取当前未消费的事件快照；
 *    上游是一次性事件流，消费方按批取走，行为差异只在「推 vs 拉」。
 *  - 继承 AutoCloseable -> 直接声明 close()，ArkTS 没有 AutoCloseable 约定。
 */
export interface MangaReaderSession {
  /** 上游 val state: StateFlow<MangaSessionState>（本端快照读取） */
  getState(): MangaSessionState;

  /** 上游 val events: Flow<MangaSessionEvent>（本端按批拉取，不保留推送语义） */
  events(): MangaSessionEvent[];

  /** 上游 suspend fun execute(command: MangaSessionCommand) */
  execute(command: MangaSessionCommand): Promise<void>;

  /** 上游 AutoCloseable.close() */
  close(): void;
}
