import { ReadAloudVoiceEntity } from '../../data/entities/ReadAloudVoiceEntity';
import { sha256Hex } from '../model/readaloud/SpeechHash';

/**
 * 上游 domain/usecase/SyncReadAloudVoicesUseCase.kt（103 行）的 1:1 落地。
 *
 * 语义要点（照抄上游）：
 *  - 先按 (engineType, engineId, speakerId) 去重，再按稳定 id 与库里的行比对；
 *  - 元数据没变时 revision 取 max(源 revision, 旧 revision)，变了才 +1；
 *  - 用户排除过（excluded）与 enabled 不因源重新导入而复活；
 *  - 回收阶段只处理 `managedBy in managedSources` 且命中 managedScope 的行：
 *    engineType 在 removeMissingEngineTypes 里直接删，否则置 available=false。
 *
 * TODO(接入)：
 *  1. 上游 domain/model/readaloud/TtsCatalogModels.kt 的 VoiceCatalogEntry 未移植 → 本文件内联；
 *  2. 上游 domain/gateway/ReadAloudVoiceGateway.kt 未移植 → 同名端口；产品实体用 data/entities/ReadAloudVoiceEntity
 *     （字段与上游 ReadAloudVoice 逐个对齐，可直接当行类型）；
 *  3. **稳定 id 已落地**：上游 SpeechIdentity.voiceId 用 SHA-256(`engineType\0engineId\0speakerId`).take(32)，
 *     现由 `domain/model/readaloud/SpeechHash.ets` 的 sha256Hex（纯 TS，与 Node crypto 对拍 0 差异）提供；
 *     stableId() 按其口径生成，**不用 MD5**（MD5 会写出与上游不同的 id，同一音色会重复入库）。
 */
export class VoiceCatalogEntry {
  engineType: string;
  engineId: string;
  speakerId: string;
  displayName: string;
  traitsJson: string;
  emotionCatalogJson: string;
  managedBy: string;
  sourceRevision: number;

  constructor(engineType: string, engineId: string, speakerId: string, displayName: string,
    traitsJson: string, emotionCatalogJson: string, managedBy: string, sourceRevision: number) {
    this.engineType = engineType;
    this.engineId = engineId;
    this.speakerId = speakerId;
    this.displayName = displayName;
    this.traitsJson = traitsJson;
    this.emotionCatalogJson = emotionCatalogJson;
    this.managedBy = managedBy;
    this.sourceRevision = sourceRevision;
  }
}

export class SyncReadAloudVoicesResult {
  inserted: number;
  updated: number;
  unavailable: number;

  constructor(inserted: number, updated: number, unavailable: number) {
    this.inserted = inserted;
    this.updated = updated;
    this.unavailable = unavailable;
  }
}

/** 去重后的「目录条目 + 稳定 id」配对（上游 map 后的 `entry to id` 元组） */
class IncomingVoicePair {
  entry: VoiceCatalogEntry;
  id: string;

  constructor(entry: VoiceCatalogEntry, id: string) {
    this.entry = entry;
    this.id = id;
  }
}

export interface ReadAloudVoiceGateway {
  /** 上游 `withTransaction { ... }`：整段同步在一个事务里 */
  withTransaction<T>(action: () => Promise<T>): Promise<T>;

  getVoices(): Promise<ReadAloudVoiceEntity[]>;

  upsertVoice(voice: ReadAloudVoiceEntity): Promise<void>;

  deleteVoice(voice: ReadAloudVoiceEntity): Promise<void>;
}

export class SyncReadAloudVoicesUseCase {
  private readonly voiceGateway: ReadAloudVoiceGateway;

  constructor(voiceGateway: ReadAloudVoiceGateway) {
    this.voiceGateway = voiceGateway;
  }

  /**
   * @param managedScope 回收阶段的额外范围限定；按单个引擎同步目录时必须传，
   *   否则同步 A 引擎会把 B 引擎的目录行判定为「本次没出现」而误删。
   */
  async invoke(entries: VoiceCatalogEntry[], managedSources: Set<string>,
    removeMissingEngineTypes: Set<string> = new Set<string>(),
    managedScope: (voice: ReadAloudVoiceEntity) => boolean = (voice: ReadAloudVoiceEntity): boolean => true,
    now: number = Date.now()): Promise<SyncReadAloudVoicesResult> {
    return this.voiceGateway.withTransaction(async (): Promise<SyncReadAloudVoicesResult> => {
      const existing: ReadAloudVoiceEntity[] = await this.voiceGateway.getVoices();
      const existingById: Map<string, ReadAloudVoiceEntity> = new Map<string, ReadAloudVoiceEntity>();
      for (const voice of existing) {
        existingById.set(voice.id, voice);
      }

      const seen: Set<string> = new Set<string>();
      const incoming: IncomingVoicePair[] = [];
      for (const entry of entries) {
        const key: string = entry.engineType + '\u0000' + entry.engineId + '\u0000' + entry.speakerId;
        if (seen.has(key)) {
          continue;
        }
        seen.add(key);
        incoming.push(new IncomingVoicePair(entry, this.stableId(entry)));
      }
      const incomingIds: Set<string> = new Set<string>();
      for (const pair of incoming) {
        incomingIds.add(pair.id);
      }

      let inserted: number = 0;
      let updated: number = 0;
      for (const pair of incoming) {
        const entry: VoiceCatalogEntry = pair.entry;
        const id: string = pair.id;
        const old: ReadAloudVoiceEntity | undefined = existingById.get(id);
        const metadataChanged: boolean = old === undefined ||
          old.engineType !== entry.engineType ||
          old.engineId !== entry.engineId ||
          old.speakerId !== entry.speakerId ||
          old.displayName !== entry.displayName ||
          old.traitsJson !== entry.traitsJson ||
          old.emotionCatalogJson !== entry.emotionCatalogJson ||
          old.managedBy !== entry.managedBy;
        let revision: number;
        if (old === undefined) {
          revision = entry.sourceRevision;
        } else if (metadataChanged) {
          revision = Math.max(entry.sourceRevision, old.revision + 1);
        } else {
          revision = Math.max(entry.sourceRevision, old.revision);
        }
        const voice: ReadAloudVoiceEntity = new ReadAloudVoiceEntity();
        voice.id = id;
        voice.engineType = entry.engineType;
        voice.engineId = entry.engineId;
        voice.speakerId = entry.speakerId;
        voice.displayName = entry.displayName;
        voice.traitsJson = entry.traitsJson;
        voice.emotionCatalogJson = entry.emotionCatalogJson;
        voice.managedBy = entry.managedBy;
        voice.enabled = old === undefined ? true : old.enabled;
        voice.available = true;
        // 用户排除过的音色不能因为源重新导入而复活
        voice.excluded = old === undefined ? false : old.excluded;
        voice.revision = revision;
        voice.createdAt = old === undefined ? now : old.createdAt;
        voice.updatedAt = (old === undefined || metadataChanged || !old.available || revision !== old.revision)
          ? now : old.updatedAt;
        if (old === undefined) {
          inserted++;
          await this.voiceGateway.upsertVoice(voice);
        } else if (!SyncReadAloudVoicesUseCase.sameVoice(voice, old)) {
          updated++;
          await this.voiceGateway.upsertVoice(voice);
        }
      }

      let unavailable: number = 0;
      for (const voice of existing) {
        if (!managedSources.has(voice.managedBy)) {
          continue;
        }
        if (!managedScope(voice)) {
          continue;
        }
        if (incomingIds.has(voice.id)) {
          continue;
        }
        if (removeMissingEngineTypes.has(voice.engineType)) {
          unavailable++;
          await this.voiceGateway.deleteVoice(voice);
        } else if (voice.available) {
          unavailable++;
          const stale: ReadAloudVoiceEntity = SyncReadAloudVoicesUseCase.copyVoice(voice);
          stale.available = false;
          stale.updatedAt = now;
          await this.voiceGateway.upsertVoice(stale);
        }
      }
      return new SyncReadAloudVoicesResult(inserted, updated, unavailable);
    });
  }

  /**
   * 上游 SpeechIdentity.voiceId = `voice:${sha256(engineType\0engineId\0speakerId).take(32)}`：
   * 三段以 \0 连接、取 SHA-256 小写 hex 的前 32 位，再加 `voice:` 前缀。
   */
  private stableId(entry: VoiceCatalogEntry): string {
    const digest: string = sha256Hex(entry.engineType + '\u0000' + entry.engineId + '\u0000' + entry.speakerId);
    return 'voice:' + digest.substring(0, 32);
  }

  /** 上游 data class 的 `voice != old`（结构化不等）。 */
  private static sameVoice(left: ReadAloudVoiceEntity, right: ReadAloudVoiceEntity): boolean {
    return left.id === right.id && left.engineType === right.engineType && left.engineId === right.engineId &&
      left.speakerId === right.speakerId && left.displayName === right.displayName &&
      left.traitsJson === right.traitsJson && left.emotionCatalogJson === right.emotionCatalogJson &&
      left.managedBy === right.managedBy && left.enabled === right.enabled &&
      left.available === right.available && left.excluded === right.excluded &&
      left.revision === right.revision && left.createdAt === right.createdAt &&
      left.updatedAt === right.updatedAt;
  }

  /** 上游 data class 的 `copy(available = false, updatedAt = now)` */
  private static copyVoice(voice: ReadAloudVoiceEntity): ReadAloudVoiceEntity {
    const copy: ReadAloudVoiceEntity = new ReadAloudVoiceEntity();
    copy.id = voice.id;
    copy.engineType = voice.engineType;
    copy.engineId = voice.engineId;
    copy.speakerId = voice.speakerId;
    copy.displayName = voice.displayName;
    copy.traitsJson = voice.traitsJson;
    copy.emotionCatalogJson = voice.emotionCatalogJson;
    copy.managedBy = voice.managedBy;
    copy.enabled = voice.enabled;
    copy.available = voice.available;
    copy.excluded = voice.excluded;
    copy.revision = voice.revision;
    copy.createdAt = voice.createdAt;
    copy.updatedAt = voice.updatedAt;
    return copy;
  }
}
