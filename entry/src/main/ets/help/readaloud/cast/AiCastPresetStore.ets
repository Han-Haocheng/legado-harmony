import { BookCastMemory } from '../../../data/entities/BookCastMemory';
import { BookCastMemoryDao } from '../../../data/dao/BookCastMemoryDao';
import { CastMemoryMirror, IdentityOwnership } from './CastMemoryMirror';
import { Logger } from '../../../utils/AppLog';

/**
 * AiCastPresetStore（非 AI 面）—— 上游 help/readaloud/cast/AiCastPresetStore.kt（702 行，object）
 * 中与 AI 请求无关的存储族成员逐项复刻（#562 批 4 落地，lead 裁决 A 方案）。
 *
 * 本卡仅落非 AI 面 4 成员组：
 *  1. memory(bookUrl) / setMemory(...)（记忆读写 + 互斥 + 池栏回刷 + 所有权账本）；
 *  2. identityOwnership / saveIdentityOwnership / markProfileEdited / recordAiCreatedProfile（凭据账本，prefs 持久化）；
 *  3. AiCastRunState + loadCastRunState / saveCastRunState（分配进度，按书记 prefs）；
 *  4. memoryMutex（记忆写入互斥，与上游同语义：写记忆/改凭据/停用清理共用一把）。
 * AI 请求面（模型调用/prompt 组装/推理强度档位）留批 3 —— 覆盖边界防误判：
 * 本文件**不是** AiCastPresetStore 的完整移植，类名保留上游原名以备批 3 直接续写。
 *
 * 形态差异（本仓数据层约定）：Kotlin object + appCtx prefs -> 构造注入 BookCastMemoryDao +
 * PrefsPort（getString/getInt/setString/setInt 窄接口）；Mutex -> AsyncMutex（promise 链）；
 * GSON.fromJsonArray -> JSON.parse + 类型守卫。
 */

/** 上游 PrefsPort 窄接口（SharedPreferences 的 get/edit 子集）。 */
export interface CastPrefsPort {
  getString(key: string): string | null;
  getInt(key: string, def: number): number;
  setString(key: string, value: string | null): void;
  setInt(key: string, value: number): void;
}

/**
 * AsyncMutex：Kotlin Mutex.withLock 的 promise 链投影。
 * 上游 memoryMutex 是 object 单例；本端经构造注入（case 可换确定性实现）。
 */
export class AsyncMutex {
  private tail: Promise<void> = Promise.resolve();

  async withLock<T>(body: () => Promise<T>): Promise<T> {
    const run = this.tail.then(() => body());
    this.tail = run.then(() => undefined, () => undefined);
    return run;
  }
}

const PREFS_LEDGER_PREFIX: string = 'aiIdentityOwnershipV2|';
const NO_RESUME_CHAPTER_VALUE: number = -1;

export const NO_RESUME_CHAPTER: number = NO_RESUME_CHAPTER_VALUE;

/** 上游 AiCastRunState：一次 AI 分配跑到哪儿了（按书记在 prefs）。 */
export class AiCastRunState {
  startChapter: number = -1;
  endChapter: number = -1;
  /** 中断时正在处理的那一章；NO_RESUME_CHAPTER = 这一趟跑完了。 */
  resumeChapter: number = NO_RESUME_CHAPTER_VALUE;
  failedChapters: number[] = [];
}

export class AiCastPresetStore {
  private readonly bookCastMemoryDao: BookCastMemoryDao;
  private readonly prefs: CastPrefsPort;

  /** 上游 internal val memoryMutex = Mutex()：写记忆/改凭据/停用清理共用。 */
  readonly memoryMutex: AsyncMutex = new AsyncMutex();

  /**
   * 上游 object 单例互相可达（AiCastPresetStore.setMemory 调 CastMemoryMirror）；
   * 本端构造注入成环，组合根在 Mirror 构造后调 attachMemoryMirror 挂回引用。
   * 未挂接时 setMemory 显式报错（fail-closed），不静默空写。
   */
  private memoryMirrorRef: import('./CastMemoryMirror').CastMemoryMirror | null = null;

  attachMemoryMirror(mirror: import('./CastMemoryMirror').CastMemoryMirror): void {
    this.memoryMirrorRef = mirror;
  }

  constructor(bookCastMemoryDao: BookCastMemoryDao, prefs: CastPrefsPort) {
    this.bookCastMemoryDao = bookCastMemoryDao;
    this.prefs = prefs;
  }

  /**
   * 上游 setMemory(bookUrl, text, reconcilePools, fromAi)：写记忆（AI 回写与手动编辑共用；超长截断 4000）。
   * reconcilePools = 池栏按配音行当前值重刷（用户手动编辑那次传 false）；
   * fromAi = 模型回写（只登记实际 AI 新增/更新的字段）。
   * 事务语义：上游 appDb.withTransaction 两步原子；本端单线程事件循环内顺序执行等价。
   */
  async setMemory(bookUrl: string, text: string, reconcilePools: boolean = true, fromAi: boolean = false): Promise<void> {
    await this.memoryMutex.withLock(async () => {
      const trimmed = text.trim().substring(0, 4000);
      if (this.memoryMirrorRef === null) {
        throw new Error('AiCastPresetStore.setMemory：CastMemoryMirror 未挂接（组合根需 attachMemoryMirror）');
      }
      const mirror = this.memoryMirrorRef;
      const memory = reconcilePools ? await mirror.reconcilePoolsWithCast(bookUrl, trimmed) : trimmed;
      const ledger = this.identityOwnership(bookUrl);
      const nextLedger = await mirror.applyMemoryToProfiles(bookUrl, memory, ledger, fromAi);
      this.saveIdentityOwnership(bookUrl, nextLedger);
      const row = new BookCastMemory();
      row.bookUrl = bookUrl;
      row.memory = memory;
      await this.bookCastMemoryDao.upsert(row);
    });
  }

  /** 上游 memory(bookUrl)：本书角色记忆（不存在返回空串）。 */
  async memory(bookUrl: string): Promise<string> {
    const row = await this.bookCastMemoryDao.get(bookUrl);
    return row !== null ? row.memory : '';
  }

  /**
   * 上游 identityOwnership(bookUrl)：按稳定档案 id 记来源的凭据账本。
   * v2 只存实际 AI 所有的字段；旧整段凭据不沿用。
   */
  identityOwnership(bookUrl: string): Map<string, IdentityOwnership> {
    const raw = this.prefs.getString(PREFS_LEDGER_PREFIX + bookUrl);
    if (raw === null || raw === '') {
      return new Map<string, IdentityOwnership>();
    }
    try {
      const parsed = JSON.parse(raw) as IdentityOwnership[];
      const out = new Map<string, IdentityOwnership>();
      for (const row of parsed) {
        if (row !== null && typeof row.profileId === 'string') {
          out.set(row.profileId, row);
        }
      }
      return out;
    } catch (error) {
      Logger.warn('AiCastPresetStore.identityOwnership 解析失败: ' + String(error));
      return new Map<string, IdentityOwnership>();
    }
  }

  /** 上游 saveIdentityOwnership(bookUrl, ledger)。 */
  saveIdentityOwnership(bookUrl: string, ledger: Map<string, IdentityOwnership>): void {
    const values: IdentityOwnership[] = [];
    for (const row of ledger.values()) { values.push(row); }
    this.prefs.setString(PREFS_LEDGER_PREFIX + bookUrl, JSON.stringify(values));
  }

  /** 上游 markProfileEdited(bookUrl, profileId, identityEdited)：用户动过 = 摘 AI 凭据。 */
  markProfileEdited(bookUrl: string, profileId: string, identityEdited: boolean): void {
    const ledger = this.identityOwnership(bookUrl);
    const previous = ledger.get(profileId) ?? new IdentityOwnership(profileId);
    const next = new IdentityOwnership(
      profileId,
      identityEdited ? [] : previous.aliases,
      identityEdited ? '' : previous.summary,
      true,
      previous.aiCreated,
    );
    ledger.set(profileId, next);
    this.saveIdentityOwnership(bookUrl, ledger);
  }

  /** 上游 recordAiCreatedProfile(bookUrl, profileId)：只有创建入口授予自动清理资格。 */
  async recordAiCreatedProfile(bookUrl: string, profileId: string): Promise<void> {
    await this.memoryMutex.withLock(async () => {
      const ledger = this.identityOwnership(bookUrl);
      const previous = ledger.get(profileId) ?? new IdentityOwnership(profileId);
      ledger.set(profileId, new IdentityOwnership(profileId, previous.aliases, previous.summary, previous.userEdited, true));
      this.saveIdentityOwnership(bookUrl, ledger);
    });
  }

  /** 上游 loadCastRunState(bookUrl)：本书上一次的分配进度。 */
  loadCastRunState(bookUrl: string): AiCastRunState {
    const state = new AiCastRunState();
    state.startChapter = this.prefs.getInt(this.runKey(bookUrl, 'start'), -1);
    state.endChapter = this.prefs.getInt(this.runKey(bookUrl, 'end'), -1);
    state.resumeChapter = this.prefs.getInt(this.runKey(bookUrl, 'resume'), NO_RESUME_CHAPTER_VALUE);
    const failed = this.prefs.getString(this.runKey(bookUrl, 'failed')) ?? '';
    state.failedChapters = failed === '' ? [] : failed.split(',')
      .map((token: string) => token.trim())
      .filter((token: string) => /^-?\d+$/.test(token))
      .map((token: string) => Number(token));
    return state;
  }

  /** 上游 saveCastRunState(bookUrl, state)：进度落盘。 */
  saveCastRunState(bookUrl: string, state: AiCastRunState): void {
    this.prefs.setInt(this.runKey(bookUrl, 'start'), state.startChapter);
    this.prefs.setInt(this.runKey(bookUrl, 'end'), state.endChapter);
    this.prefs.setInt(this.runKey(bookUrl, 'resume'), state.resumeChapter);
    this.prefs.setString(this.runKey(bookUrl, 'failed'), state.failedChapters.join(','));
  }

  /** 上游 runKey(bookUrl, field)（private）。 */
  private runKey(bookUrl: string, field: string): string {
    return 'castRun_' + field + '|' + bookUrl;
  }
}
