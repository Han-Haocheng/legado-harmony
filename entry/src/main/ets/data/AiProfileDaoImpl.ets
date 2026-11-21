import { relationalStore } from '@kit.ArkData';
import { AiModelProfile } from './entities/AiModelProfile';
import { AiProviderProfile } from './entities/AiProviderProfile';
import { AiTaskPreset } from './entities/AiTaskPreset';
import { Logger } from '../utils/AppLog';
import { AiProfileDao } from './dao/AiProfileDao';

/**
 * AiProfileDao 的 RDB 实现（上游 data/dao/AiProfileDao.kt）。
 *
 * SQL 常量都由上游 @Query 经「Kotlin 常量内联 → 1.0 历史表列名改写 → 命名参数换 ? 」生成，
 * 不要在方法体里另写 SQL：改了上游查询就重跑 .agents 里的生成器。
 * 历史表的结果集列名是 snake_case，read() 按 LegacyColumnMap 的上游列 → 本端列取列；
 * book_sources_part 视图是 camelCase，两者都可能是 BookSourcePart 的来源，所以按双名列解析。
 */

const SQL_OBSERVE_PROVIDERS: string = "select * from ai_provider_profiles order by createdAt";

const SQL_OBSERVE_MODELS: string = "select * from ai_model_profiles order by sortNumber, createdAt";

const SQL_OBSERVE_PRESETS: string = "select * from ai_task_presets order by taskType, sortNumber, createdAt";

const SQL_GET_PROVIDER: string = "select * from ai_provider_profiles where id = ?";

const SQL_GET_MODEL: string = "select * from ai_model_profiles where id = ?";

const SQL_GET_MODELS_BY_PROVIDER: string = "select * from ai_model_profiles where providerId = ? order by sortNumber, createdAt";

const SQL_GET_PRESET: string = "select * from ai_task_presets where id = ?";

const SQL_GET_DEFAULT_PRESET: string = "select * from ai_task_presets where taskType = ? and enabled = 1 order by isDefault desc, sortNumber, createdAt limit 1";

const SQL_COUNT_PROVIDERS: string = "select count(*) from ai_provider_profiles";

const SQL_DELETE_PROVIDER: string = "DELETE FROM ai_provider_profiles WHERE id = ?";

const SQL_DELETE_MODEL: string = "DELETE FROM ai_model_profiles WHERE id = ?";

const SQL_DELETE_MODELS_BY_PROVIDER: string = "DELETE FROM ai_model_profiles WHERE providerId = ?";

export class AiProfileDaoImpl implements AiProfileDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async observeProviders(): Promise<AiProviderProfile[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_OBSERVE_PROVIDERS, []);
    try {
      const list: AiProviderProfile[] = [];
      while (rs.goToNextRow()) {
        list.push(AiProfileDaoImpl.read("AiProviderProfile", rs) as AiProviderProfile);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async observeModels(): Promise<AiModelProfile[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_OBSERVE_MODELS, []);
    try {
      const list: AiModelProfile[] = [];
      while (rs.goToNextRow()) {
        list.push(AiProfileDaoImpl.read("AiModelProfile", rs) as AiModelProfile);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async observePresets(): Promise<AiTaskPreset[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_OBSERVE_PRESETS, []);
    try {
      const list: AiTaskPreset[] = [];
      while (rs.goToNextRow()) {
        list.push(AiProfileDaoImpl.read("AiTaskPreset", rs) as AiTaskPreset);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getProvider(id: string): Promise<AiProviderProfile | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_PROVIDER, [id]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return AiProfileDaoImpl.read("AiProviderProfile", rs) as AiProviderProfile;
    } finally {
      rs.close();
    }
  }

  async getModel(id: string): Promise<AiModelProfile | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_MODEL, [id]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return AiProfileDaoImpl.read("AiModelProfile", rs) as AiModelProfile;
    } finally {
      rs.close();
    }
  }

  async getModelsByProvider(providerId: string): Promise<AiModelProfile[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_MODELS_BY_PROVIDER, [providerId]);
    try {
      const list: AiModelProfile[] = [];
      while (rs.goToNextRow()) {
        list.push(AiProfileDaoImpl.read("AiModelProfile", rs) as AiModelProfile);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getPreset(id: string): Promise<AiTaskPreset | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_PRESET, [id]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return AiProfileDaoImpl.read("AiTaskPreset", rs) as AiTaskPreset;
    } finally {
      rs.close();
    }
  }

  async getDefaultPreset(taskType: string): Promise<AiTaskPreset | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_DEFAULT_PRESET, [taskType]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return AiProfileDaoImpl.read("AiTaskPreset", rs) as AiTaskPreset;
    } finally {
      rs.close();
    }
  }

  async countProviders(): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_COUNT_PROVIDERS, []);
    try {
      if (!rs.goToNextRow()) {
        return 0;
      }
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  async insertProvider(provider: AiProviderProfile): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO ai_provider_profiles(id, name, protocol, baseUrl, modelsUrl, apiKey, authType, secretRef, headersJson, chatPath, responsesPath, messagesPath, modelsPath, customHeadersJson, enabled, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)", AiProfileDaoImpl.valuesAiProviderProfile(provider));
  }

  async insertModel(model: AiModelProfile): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO ai_model_profiles(id, providerId, displayName, modelId, contextWindow, maxOutputTokens, capabilities, defaultParamsJson, enabled, sortNumber, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?,?,?,?)", AiProfileDaoImpl.valuesAiModelProfile(model));
  }

  async insertPreset(preset: AiTaskPreset): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO ai_task_presets(id, taskType, name, modelProfileId, promptTemplate, paramsJson, chunkPolicyJson, enabled, isDefault, sortNumber, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?,?,?,?)", AiProfileDaoImpl.valuesAiTaskPreset(preset));
  }

  async updateProvider(provider: AiProviderProfile): Promise<void> {
    await this.store.executeSql("UPDATE ai_provider_profiles SET name = ?, protocol = ?, baseUrl = ?, modelsUrl = ?, apiKey = ?, authType = ?, secretRef = ?, headersJson = ?, chatPath = ?, responsesPath = ?, messagesPath = ?, modelsPath = ?, customHeadersJson = ?, enabled = ?, createdAt = ?, updatedAt = ? WHERE id = ?", AiProfileDaoImpl.setValuesAiProviderProfile(provider));
  }

  async updateModel(model: AiModelProfile): Promise<void> {
    await this.store.executeSql("UPDATE ai_model_profiles SET providerId = ?, displayName = ?, modelId = ?, contextWindow = ?, maxOutputTokens = ?, capabilities = ?, defaultParamsJson = ?, enabled = ?, sortNumber = ?, createdAt = ?, updatedAt = ? WHERE id = ?", AiProfileDaoImpl.setValuesAiModelProfile(model));
  }

  async updatePreset(preset: AiTaskPreset): Promise<void> {
    await this.store.executeSql("UPDATE ai_task_presets SET taskType = ?, name = ?, modelProfileId = ?, promptTemplate = ?, paramsJson = ?, chunkPolicyJson = ?, enabled = ?, isDefault = ?, sortNumber = ?, createdAt = ?, updatedAt = ? WHERE id = ?", AiProfileDaoImpl.setValuesAiTaskPreset(preset));
  }

  async deleteProvider(providerId: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE_PROVIDER, [providerId]);
  }

  async deleteModel(modelId: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE_MODEL, [modelId]);
  }

  async deleteModelsByProvider(providerId: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE_MODELS_BY_PROVIDER, [providerId]);
  }

  // ---------------- 手工补写：@Transaction / 有 Kotlin 函数体的方法（生成器无法机械推出）

  /** 上游 @Transaction：provider / model / preset 三条 upsert 必须同成同败。 */
  async upsertProfile(provider: AiProviderProfile, model: AiModelProfile, preset: AiTaskPreset): Promise<void> {
    this.store.beginTransaction();
    try {
      await this.insertProvider(provider);
      await this.insertModel(model);
      await this.insertPreset(preset);
      this.store.commit();
    } catch (err) {
      this.rollbackQuietly();
      throw err as Error;
    }
  }

  /** 行 → 实体 / 投影；只读结果集里真实存在的列（显式列表查询可能缺列，缺列保留默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): AiModelProfile | AiProviderProfile | AiTaskPreset {
    if (entity === "AiModelProfile") {
      const m: AiModelProfile = new AiModelProfile();
      const i0: number = AiProfileDaoImpl.idx(rs, "id");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.id = rs.getString(i0);
      }
      const i1: number = AiProfileDaoImpl.idx(rs, "providerId");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.providerId = rs.getString(i1);
      }
      const i2: number = AiProfileDaoImpl.idx(rs, "displayName");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.displayName = rs.getString(i2);
      }
      const i3: number = AiProfileDaoImpl.idx(rs, "modelId");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.modelId = rs.getString(i3);
      }
      const i4: number = AiProfileDaoImpl.idx(rs, "contextWindow");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.contextWindow = rs.getLong(i4);
      }
      const i5: number = AiProfileDaoImpl.idx(rs, "maxOutputTokens");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.maxOutputTokens = rs.getLong(i5);
      }
      const i6: number = AiProfileDaoImpl.idx(rs, "capabilities");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.capabilities = rs.getString(i6);
      }
      const i7: number = AiProfileDaoImpl.idx(rs, "defaultParamsJson");
      if (i7 >= 0 && !rs.isColumnNull(i7)) {
        m.defaultParamsJson = rs.getString(i7);
      }
      const i8: number = AiProfileDaoImpl.idx(rs, "enabled");
      if (i8 >= 0 && !rs.isColumnNull(i8)) {
        m.enabled = rs.getLong(i8) !== 0;
      }
      const i9: number = AiProfileDaoImpl.idx(rs, "sortNumber");
      if (i9 >= 0 && !rs.isColumnNull(i9)) {
        m.sortNumber = rs.getLong(i9);
      }
      const i10: number = AiProfileDaoImpl.idx(rs, "createdAt");
      if (i10 >= 0 && !rs.isColumnNull(i10)) {
        m.createdAt = rs.getLong(i10);
      }
      const i11: number = AiProfileDaoImpl.idx(rs, "updatedAt");
      if (i11 >= 0 && !rs.isColumnNull(i11)) {
        m.updatedAt = rs.getLong(i11);
      }
      return m;
    }
    if (entity === "AiProviderProfile") {
      const m: AiProviderProfile = new AiProviderProfile();
      const i0: number = AiProfileDaoImpl.idx(rs, "id");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.id = rs.getString(i0);
      }
      const i1: number = AiProfileDaoImpl.idx(rs, "name");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.name = rs.getString(i1);
      }
      const i2: number = AiProfileDaoImpl.idx(rs, "protocol");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.protocol = rs.getString(i2);
      }
      const i3: number = AiProfileDaoImpl.idx(rs, "baseUrl");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.baseUrl = rs.getString(i3);
      }
      const i4: number = AiProfileDaoImpl.idx(rs, "modelsUrl");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.modelsUrl = rs.getString(i4);
      }
      const i5: number = AiProfileDaoImpl.idx(rs, "apiKey");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.apiKey = rs.getString(i5);
      }
      const i6: number = AiProfileDaoImpl.idx(rs, "authType");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.authType = rs.getString(i6);
      }
      const i7: number = AiProfileDaoImpl.idx(rs, "secretRef");
      if (i7 >= 0 && !rs.isColumnNull(i7)) {
        m.secretRef = rs.getString(i7);
      }
      const i8: number = AiProfileDaoImpl.idx(rs, "headersJson");
      if (i8 >= 0 && !rs.isColumnNull(i8)) {
        m.headersJson = rs.getString(i8);
      }
      const i9: number = AiProfileDaoImpl.idx(rs, "chatPath");
      if (i9 >= 0 && !rs.isColumnNull(i9)) {
        m.chatPath = rs.getString(i9);
      }
      const i10: number = AiProfileDaoImpl.idx(rs, "responsesPath");
      if (i10 >= 0 && !rs.isColumnNull(i10)) {
        m.responsesPath = rs.getString(i10);
      }
      const i11: number = AiProfileDaoImpl.idx(rs, "messagesPath");
      if (i11 >= 0 && !rs.isColumnNull(i11)) {
        m.messagesPath = rs.getString(i11);
      }
      const i12: number = AiProfileDaoImpl.idx(rs, "modelsPath");
      if (i12 >= 0 && !rs.isColumnNull(i12)) {
        m.modelsPath = rs.getString(i12);
      }
      const i13: number = AiProfileDaoImpl.idx(rs, "customHeadersJson");
      if (i13 >= 0 && !rs.isColumnNull(i13)) {
        m.customHeadersJson = rs.getString(i13);
      }
      const i14: number = AiProfileDaoImpl.idx(rs, "enabled");
      if (i14 >= 0 && !rs.isColumnNull(i14)) {
        m.enabled = rs.getLong(i14) !== 0;
      }
      const i15: number = AiProfileDaoImpl.idx(rs, "createdAt");
      if (i15 >= 0 && !rs.isColumnNull(i15)) {
        m.createdAt = rs.getLong(i15);
      }
      const i16: number = AiProfileDaoImpl.idx(rs, "updatedAt");
      if (i16 >= 0 && !rs.isColumnNull(i16)) {
        m.updatedAt = rs.getLong(i16);
      }
      return m;
    }
    if (entity === "AiTaskPreset") {
      const m: AiTaskPreset = new AiTaskPreset();
      const i0: number = AiProfileDaoImpl.idx(rs, "id");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.id = rs.getString(i0);
      }
      const i1: number = AiProfileDaoImpl.idx(rs, "taskType");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.taskType = rs.getString(i1);
      }
      const i2: number = AiProfileDaoImpl.idx(rs, "name");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.name = rs.getString(i2);
      }
      const i3: number = AiProfileDaoImpl.idx(rs, "modelProfileId");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.modelProfileId = rs.getString(i3);
      }
      const i4: number = AiProfileDaoImpl.idx(rs, "promptTemplate");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.promptTemplate = rs.getString(i4);
      }
      const i5: number = AiProfileDaoImpl.idx(rs, "paramsJson");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.paramsJson = rs.getString(i5);
      }
      const i6: number = AiProfileDaoImpl.idx(rs, "chunkPolicyJson");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.chunkPolicyJson = rs.getString(i6);
      }
      const i7: number = AiProfileDaoImpl.idx(rs, "enabled");
      if (i7 >= 0 && !rs.isColumnNull(i7)) {
        m.enabled = rs.getLong(i7) !== 0;
      }
      const i8: number = AiProfileDaoImpl.idx(rs, "isDefault");
      if (i8 >= 0 && !rs.isColumnNull(i8)) {
        m.isDefault = rs.getLong(i8) !== 0;
      }
      const i9: number = AiProfileDaoImpl.idx(rs, "sortNumber");
      if (i9 >= 0 && !rs.isColumnNull(i9)) {
        m.sortNumber = rs.getLong(i9);
      }
      const i10: number = AiProfileDaoImpl.idx(rs, "createdAt");
      if (i10 >= 0 && !rs.isColumnNull(i10)) {
        m.createdAt = rs.getLong(i10);
      }
      const i11: number = AiProfileDaoImpl.idx(rs, "updatedAt");
      if (i11 >= 0 && !rs.isColumnNull(i11)) {
        m.updatedAt = rs.getLong(i11);
      }
      return m;
    }
    throw new Error("未知实体: " + entity);
  }

  private static idx(rs: relationalStore.ResultSet, column: string): number {
    try {
      return rs.getColumnIndex(column);
    } catch (err) {
      return -1;
    }
  }

  /** 先按历史表列名（snake_case）找，找不到再按上游列名（视图 / 别名）找 */
  private static idxAny(rs: relationalStore.ResultSet, primary: string, fallback: string): number {
    const primaryIndex: number = AiProfileDaoImpl.idx(rs, primary);
    return primaryIndex >= 0 ? primaryIndex : AiProfileDaoImpl.idx(rs, fallback);
  }

  /** AiProviderProfile → 全列绑定值（boolean 落 1/0） */
  private static valuesAiProviderProfile(m: AiProviderProfile): relationalStore.ValueType[] {
    return [m.id, m.name, m.protocol, m.baseUrl, m.modelsUrl, m.apiKey, m.authType, m.secretRef, m.headersJson, m.chatPath, m.responsesPath, m.messagesPath, m.modelsPath, m.customHeadersJson, m.enabled ? 1 : 0, m.createdAt, m.updatedAt];
  }

  /** AiProviderProfile → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValuesAiProviderProfile(m: AiProviderProfile): relationalStore.ValueType[] {
    return [m.name, m.protocol, m.baseUrl, m.modelsUrl, m.apiKey, m.authType, m.secretRef, m.headersJson, m.chatPath, m.responsesPath, m.messagesPath, m.modelsPath, m.customHeadersJson, m.enabled ? 1 : 0, m.createdAt, m.updatedAt, m.id];
  }

  /** AiProviderProfile → DELETE 的主键绑定值 */
  private static pkValuesAiProviderProfile(m: AiProviderProfile): relationalStore.ValueType[] {
    return [m.id];
  }

  /** AiModelProfile → 全列绑定值（boolean 落 1/0） */
  private static valuesAiModelProfile(m: AiModelProfile): relationalStore.ValueType[] {
    return [m.id, m.providerId, m.displayName, m.modelId, m.contextWindow, m.maxOutputTokens, m.capabilities, m.defaultParamsJson, m.enabled ? 1 : 0, m.sortNumber, m.createdAt, m.updatedAt];
  }

  /** AiModelProfile → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValuesAiModelProfile(m: AiModelProfile): relationalStore.ValueType[] {
    return [m.providerId, m.displayName, m.modelId, m.contextWindow, m.maxOutputTokens, m.capabilities, m.defaultParamsJson, m.enabled ? 1 : 0, m.sortNumber, m.createdAt, m.updatedAt, m.id];
  }

  /** AiModelProfile → DELETE 的主键绑定值 */
  private static pkValuesAiModelProfile(m: AiModelProfile): relationalStore.ValueType[] {
    return [m.id];
  }

  /** AiTaskPreset → 全列绑定值（boolean 落 1/0） */
  private static valuesAiTaskPreset(m: AiTaskPreset): relationalStore.ValueType[] {
    return [m.id, m.taskType, m.name, m.modelProfileId, m.promptTemplate, m.paramsJson, m.chunkPolicyJson, m.enabled ? 1 : 0, m.isDefault ? 1 : 0, m.sortNumber, m.createdAt, m.updatedAt];
  }

  /** AiTaskPreset → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValuesAiTaskPreset(m: AiTaskPreset): relationalStore.ValueType[] {
    return [m.taskType, m.name, m.modelProfileId, m.promptTemplate, m.paramsJson, m.chunkPolicyJson, m.enabled ? 1 : 0, m.isDefault ? 1 : 0, m.sortNumber, m.createdAt, m.updatedAt, m.id];
  }

  /** AiTaskPreset → DELETE 的主键绑定值 */
  private static pkValuesAiTaskPreset(m: AiTaskPreset): relationalStore.ValueType[] {
    return [m.id];
  }

  /** 事务失败后的回滚：回滚本身再失败时只记日志，不掩盖原始异常 */
  private rollbackQuietly(): void {
    try {
      this.store.rollBack();
    } catch (rollbackErr) {
      Logger.error('AiProfileDaoImpl rollback failed: ' + (rollbackErr as Error).message);
    }
  }
}
