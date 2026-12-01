import { CloudTtsEngineDao } from '../dao/CloudTtsEngineDao';
import { CloudTtsEngineEntity } from '../entities/CloudTtsEngineEntity';
import { CloudTtsCredentialCipher } from '../security/CloudTtsCredentialCipher';
import { CloudTtsEngine, CloudTtsProviderType } from '../../domain/model/readaloud/CloudTtsModels';
import { CloudTtsEngineGateway } from '../../domain/gateway/CloudTtsEngineGateway';

/**
 * 云端 TTS 引擎仓储（凭据加密落库）。上游：`app/src/main/java/io/legado/app/data/repository/CloudTtsEngineRepository.kt`（89 行）。
 *
 * 1:1 口径：5 个方法 + `encryptLegacyCredentials` 的历史凭据回填、`get` 里的「加密后不一致则回写」
 * 以及 entity↔domain 的 13 字段映射逐条对齐；Flow→Promise、suspend→async（cipher 也是 async）。
 * 差异：上游数据类 `encrypted != engine` 用结构相等，本端无 equals，改判两个凭据列是否变化。
 *
 * 上游 `class CloudTtsEngineRepository(...) : CloudTtsEngineGateway`；本类 implements
 * domain/gateway/CloudTtsEngineGateway.ets（5 个方法签名逐一对齐，2026-12-01 复核）。
 */
export class CloudTtsEngineRepository implements CloudTtsEngineGateway {
  private readonly dao: CloudTtsEngineDao;
  private readonly credentialCipher: CloudTtsCredentialCipher;

  constructor(dao: CloudTtsEngineDao, credentialCipher: CloudTtsCredentialCipher) {
    this.dao = dao;
    this.credentialCipher = credentialCipher;
  }

  /** 上游 override fun observeAll(): Flow<List<CloudTtsEngine>>（本端一次性快照） */
  async observeAll(): Promise<CloudTtsEngine[]> {
    const engines: CloudTtsEngineEntity[] = await this.dao.observeAll();
    await this.encryptLegacyCredentials(engines);
    const result: CloudTtsEngine[] = [];
    for (const engine of engines) {
      result.push(await this.toDomain(engine));
    }
    return result;
  }

  /** 上游 override suspend fun getAll(): List<CloudTtsEngine> */
  async getAll(): Promise<CloudTtsEngine[]> {
    const engines: CloudTtsEngineEntity[] = await this.dao.getAll();
    await this.encryptLegacyCredentials(engines);
    const result: CloudTtsEngine[] = [];
    for (const engine of engines) {
      result.push(await this.toDomain(engine));
    }
    return result;
  }

  /** 上游 override suspend fun get(id): CloudTtsEngine? */
  async get(id: string): Promise<CloudTtsEngine | null> {
    const engine: CloudTtsEngineEntity | null = await this.dao.get(id);
    if (engine === null) return null;
    const encrypted: CloudTtsEngineEntity = await this.encryptCredentials(engine);
    if (CloudTtsEngineRepository.credentialsChanged(engine, encrypted)) {
      await this.dao.upsert(encrypted);
    }
    return await this.toDomain(engine);
  }

  /** 上游 override suspend fun upsert(engine) */
  async upsert(engine: CloudTtsEngine): Promise<void> {
    await this.dao.upsert(await this.toEntity(engine));
  }

  /** 上游 override suspend fun delete(engine) */
  async delete(engine: CloudTtsEngine): Promise<void> {
    await this.dao.delete(await this.toEntity(engine));
  }

  /** 上游 private suspend fun encryptLegacyCredentials(engines) */
  private async encryptLegacyCredentials(engines: CloudTtsEngineEntity[]): Promise<void> {
    for (const engine of engines) {
      const encrypted: CloudTtsEngineEntity = await this.encryptCredentials(engine);
      if (CloudTtsEngineRepository.credentialsChanged(engine, encrypted)) {
        await this.dao.upsert(encrypted);
      }
    }
  }

  /** 上游 CloudTtsEngineEntity.encryptCredentials(cipher)：只替换两个凭据列，其余原样 */
  private async encryptCredentials(engine: CloudTtsEngineEntity): Promise<CloudTtsEngineEntity> {
    const encrypted = new CloudTtsEngineEntity();
    encrypted.id = engine.id;
    encrypted.name = engine.name;
    encrypted.provider = engine.provider;
    encrypted.baseUrl = engine.baseUrl;
    encrypted.apiKey = await this.credentialCipher.encrypt(engine.apiKey);
    encrypted.secretKey = await this.credentialCipher.encrypt(engine.secretKey);
    encrypted.region = engine.region;
    encrypted.appId = engine.appId;
    encrypted.model = engine.model;
    encrypted.optionsJson = engine.optionsJson;
    encrypted.enabled = engine.enabled;
    encrypted.createdAt = engine.createdAt;
    encrypted.updatedAt = engine.updatedAt;
    return encrypted;
  }

  /** 上游 CloudTtsEngineEntity.toDomain(cipher) */
  private async toDomain(entity: CloudTtsEngineEntity): Promise<CloudTtsEngine> {
    return new CloudTtsEngine(
      entity.id,
      entity.name,
      CloudTtsProviderType.fromStorage(entity.provider),
      entity.baseUrl,
      await this.credentialCipher.decrypt(entity.apiKey),
      await this.credentialCipher.decrypt(entity.secretKey),
      entity.region,
      entity.appId,
      entity.model,
      entity.optionsJson,
      entity.enabled,
      entity.createdAt,
      entity.updatedAt
    );
  }

  /** 上游 CloudTtsEngine.toEntity(cipher) */
  private async toEntity(engine: CloudTtsEngine): Promise<CloudTtsEngineEntity> {
    const entity = new CloudTtsEngineEntity();
    entity.id = engine.id;
    entity.name = engine.name;
    entity.provider = engine.provider;
    entity.baseUrl = engine.baseUrl;
    entity.apiKey = await this.credentialCipher.encrypt(engine.apiKey);
    entity.secretKey = await this.credentialCipher.encrypt(engine.secretKey);
    entity.region = engine.region;
    entity.appId = engine.appId;
    entity.model = engine.model;
    entity.optionsJson = engine.optionsJson;
    entity.enabled = engine.enabled;
    entity.createdAt = engine.createdAt;
    entity.updatedAt = engine.updatedAt;
    return entity;
  }

  /** 上游 `encrypted != engine`（data class 结构相等）的本端等价：只看两个凭据列 */
  private static credentialsChanged(original: CloudTtsEngineEntity, encrypted: CloudTtsEngineEntity): boolean {
    return original.apiKey !== encrypted.apiKey || original.secretKey !== encrypted.secretKey;
  }
}
