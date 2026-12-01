import { AiPromptPresetDao } from '../dao/AiPromptPresetDao';
import { AiPromptPresetGateway } from '../../domain/gateway/AiPromptPresetGateway';
import { AiPromptPreset } from '../entities/AiPromptPreset';

/**
 * AI 提示词预设仓储。上游：`app/src/main/java/io/legado/app/data/repository/AiPromptPresetRepository.kt`（44 行）。
 *
 * 1:1 口径：方法名、参数名、参数顺序一致；上游 `*Sync` 方法在 Room 里是同步阻塞调用，
 * 本端 DAO 统一返回 Promise，故同名列改为 async（差异仅实现形态）。
 */
export class AiPromptPresetRepository implements AiPromptPresetGateway {
  private readonly dao: AiPromptPresetDao;

  constructor(dao: AiPromptPresetDao) {
    this.dao = dao;
  }

  /** 上游 override fun getEnabledByTaskType(taskType: String): List<AiPromptPreset> */
  async getEnabledByTaskType(taskType: string): Promise<AiPromptPreset[]> {
    return await this.dao.getEnabledByTaskType(taskType);
  }

  /** 上游 override fun countByTaskTypeSync(taskType: String): Int */
  async countByTaskTypeSync(taskType: string): Promise<number> {
    return await this.dao.countByTaskTypeSync(taskType);
  }

  /** 上游 override fun savePresetsSync(presets: List<AiPromptPreset>) */
  async savePresetsSync(presets: AiPromptPreset[]): Promise<void> {
    await this.dao.upsertAllSync(presets);
  }

  /** 上游 override fun deletePresetSync(id: String) */
  async deletePresetSync(id: string): Promise<void> {
    await this.dao.deleteSync(id);
  }

  /** 上游 override suspend fun countByTaskType(taskType: String): Int */
  async countByTaskType(taskType: string): Promise<number> {
    return await this.dao.countByTaskType(taskType);
  }

  /** 上游 override suspend fun savePreset(preset: AiPromptPreset) */
  async savePreset(preset: AiPromptPreset): Promise<void> {
    await this.dao.upsert(preset);
  }

  /** 上游 override suspend fun savePresets(presets: List<AiPromptPreset>) */
  async savePresets(presets: AiPromptPreset[]): Promise<void> {
    await this.dao.upsertAll(presets);
  }

  /** 上游 override suspend fun deletePreset(id: String) */
  async deletePreset(id: string): Promise<void> {
    await this.dao.delete(id);
  }
}
