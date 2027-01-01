

import {
  SyncReadAloudVoicesResult,
  SyncReadAloudVoicesUseCase
} from './SyncReadAloudVoicesUseCase';
import { ReadAloudVoiceEntity } from '../../data/entities/ReadAloudVoiceEntity';
import { ReadAloudVoice, VoiceCatalogEntry } from '../model/readaloud/ReadAloudSpeechModels';
import { HttpTtsCatalogDraft } from '../model/readaloud/HttpTtsCatalogDraft';


/**
 * SyncHttpTtsCatalogUseCase —— 上游 domain/usecase/SyncHttpTtsCatalogUseCase.kt（63 行）逐行转写。
 *
 * 把 httpTTS 源自带的发言人 / 情绪目录同步进 `read_aloud_voices`。
 * 目录的权威副本是表里那些行，不是源 JSON：导入之后改引擎、删引擎都只动表，源 JSON 不回写。
 * 音色 id 由 engineType + engineId + speakerId 推出（稳定 id 见 SpeechIdentity），同一条源重复导入不会翻倍。
 *
 * 回收范围限定在 engineId 这一个引擎上——SyncReadAloudVoicesUseCase 默认按 managedBy 全局回收，
 * 直接用的话导入 B 引擎会把 A 引擎的目录行当成「本次没出现」删掉。
 *
 * 形态差异（唯一允许）：operator invoke → invoke 方法；GSON.toJson → JSON.stringify。
 */
export class SyncHttpTtsCatalogUseCase {
  private readonly syncReadAloudVoices: SyncReadAloudVoicesUseCase;

  constructor(syncReadAloudVoices: SyncReadAloudVoicesUseCase) {
    this.syncReadAloudVoices = syncReadAloudVoices;
  }

  /**
   * 源没带目录时什么都不做。
   *
   * 不能顺势清空：旧备份及不带目录的源更新没有 speakersJson 字段，
   * 恢复时会把每个源都当成「新版去掉了目录」，把用户已有的目录整批删掉。
   * 标准备份通过独立音色快照恢复用户状态；引擎删除由数据层事务统一清理。
   */
  async invoke(engineId: string, draft: HttpTtsCatalogDraft, sourceRevision: number = 0): Promise<SyncReadAloudVoicesResult> {
    if (draft.speakers.length === 0) return new SyncReadAloudVoicesResult(0, 0, 0);
    const entries: VoiceCatalogEntry[] = [];
    for (const speaker of draft.speakers) {
      entries.push(new VoiceCatalogEntry(
        ReadAloudVoice.ENGINE_HTTP,
        engineId,
        speaker.toneID,
        speaker.speakerName,
        JSON.stringify(speaker.tags),
        // 情绪在源里是引擎级的，整份挂到每个音色上：播放时按音色取，不用再回落引擎行
        JSON.stringify(draft.emotions),
        sourceRevision,
        ReadAloudVoice.MANAGED_BY_HTTP_SOURCE_CATALOG,
      ));
    }
    return this.sync(engineId, entries);
  }

  /** 引擎被删除时清掉它上一次导入留下的行，否则这些目录行会变成孤儿。 */
  async clear(engineId: string): Promise<SyncReadAloudVoicesResult> {
    return this.sync(engineId, []);
  }

  private sync(engineId: string, entries: VoiceCatalogEntry[]): Promise<SyncReadAloudVoicesResult> {
    return this.syncReadAloudVoices.invoke(
      entries,
      new Set<string>([ReadAloudVoice.MANAGED_BY_HTTP_SOURCE_CATALOG]),
      new Set<string>([ReadAloudVoice.ENGINE_HTTP]),
      (voice: ReadAloudVoiceEntity): boolean => voice.engineId === engineId,
    );
  }
}
