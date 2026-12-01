import { HttpTtsCatalogDraft } from '../../model/audio/ReadAloudTypes';
import { ReadAloudVoiceEntity } from '../../data/entities/ReadAloudVoiceEntity';
import { SyncReadAloudVoicesResult, SyncReadAloudVoicesUseCase, VoiceCatalogEntry } from './SyncReadAloudVoicesUseCase';

/**
 * 上游 domain/usecase/SyncHttpTtsCatalogUseCase.kt（66 行）的 1:1 落地。
 *
 * 目录权威副本是表里的行，不是源 JSON；音色 id 由引擎三元组推出，重复导入不翻倍。
 * 回收范围限定在单个引擎上（否则导入 B 引擎会把 A 引擎的行当「本次没出现」删掉）。
 *
 * TODO(接入)：
 *  1. 上游 domain/model/readaloud/ReadAloudVoice.kt 的两个常量（ENGINE_HTTP、MANAGED_BY_HTTP_SOURCE_CATALOG）
 *     在产品实体里没有 → 这里先按上游字面值声明，实体补常量后删掉；
 *  2. 上游 GSON.toJson → JSON.stringify（序列化差异待统一）；
 *  3. 依赖的 SyncReadAloudVoicesUseCase 已在同目录落地（含一个 SHA-256 缺口，见该文件 TODO）。
 */
export class SyncHttpTtsCatalogUseCase {
  static readonly ENGINE_HTTP: string = 'http';
  static readonly MANAGED_BY_HTTP_SOURCE_CATALOG: string = 'http_source_catalog';

  private readonly syncReadAloudVoices: SyncReadAloudVoicesUseCase;

  constructor(syncReadAloudVoices: SyncReadAloudVoicesUseCase) {
    this.syncReadAloudVoices = syncReadAloudVoices;
  }

  /**
   * 源没带目录时什么都不做。不能顺势清空：旧备份/不带目录的源更新没有 speakersJson，
   * 恢复时会把每个源都当成「新版去掉了目录」，把用户已有目录整批删掉。
   */
  async invoke(engineId: string, draft: HttpTtsCatalogDraft, sourceRevision: number = 0): Promise<SyncReadAloudVoicesResult> {
    if (draft.speakers.length === 0) {
      return new SyncReadAloudVoicesResult(0, 0, 0);
    }
    const entries: VoiceCatalogEntry[] = [];
    for (const speaker of draft.speakers) {
      entries.push(new VoiceCatalogEntry(
        SyncHttpTtsCatalogUseCase.ENGINE_HTTP,
        engineId,
        speaker.toneID,
        speaker.speakerName,
        JSON.stringify(speaker.tags),
        // 情绪在源里是引擎级的，整份挂到每个音色上：播放时按音色取，不用再回落引擎行
        JSON.stringify(draft.emotions),
        SyncHttpTtsCatalogUseCase.MANAGED_BY_HTTP_SOURCE_CATALOG,
        sourceRevision,
      ));
    }
    return this.sync(engineId, entries);
  }

  /** 引擎被删除时清掉它上一次导入留下的行，否则这些目录行会变成孤儿。 */
  async clear(engineId: string): Promise<SyncReadAloudVoicesResult> {
    return this.sync(engineId, []);
  }

  private async sync(engineId: string, entries: VoiceCatalogEntry[]): Promise<SyncReadAloudVoicesResult> {
    const managedSources: Set<string> = new Set<string>();
    managedSources.add(SyncHttpTtsCatalogUseCase.MANAGED_BY_HTTP_SOURCE_CATALOG);
    const removeMissingEngineTypes: Set<string> = new Set<string>();
    removeMissingEngineTypes.add(SyncHttpTtsCatalogUseCase.ENGINE_HTTP);
    return this.syncReadAloudVoices.invoke(entries, managedSources, removeMissingEngineTypes,
      (voice: ReadAloudVoiceEntity): boolean => voice.engineId === engineId);
  }
}
