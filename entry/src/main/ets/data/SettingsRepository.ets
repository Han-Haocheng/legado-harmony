import { ConfigPrefStore, ConfigValue } from '../help/config/ConfigPrefs';

/**
 * 设置写入端口。上游：app/src/main/java/io/legado/app/data/repository/SettingsRepository.kt（写入口部分）。
 *
 * 上游这个类是 datastore + 迁移实现（平台面），本端按 M1 数据层口径只保留写入口，
 * 由 ConfigPrefSettingsRepository 落到既有 ConfigPrefStore（HarmonyOS Preferences）。
 */
export interface SettingsRepository {
  putString(key: string, value: string): Promise<void>;
  putStrings(values: Map<string, string>): Promise<void>;
  putInt(key: string, value: number): Promise<void>;
  putBoolean(key: string, value: boolean): Promise<void>;
  putFloat(key: string, value: number): Promise<void>;
}

/** ConfigPrefStore 上的写入实现：一次 persist 落一个键（Map 键空间与上游 Preferences.Key 同口径） */
export class ConfigPrefSettingsRepository implements SettingsRepository {
  private readonly store: ConfigPrefStore;

  constructor(store: ConfigPrefStore) {
    this.store = store;
  }

  async putString(key: string, value: string): Promise<void> {
    await this.writeOne(key, value);
  }

  async putStrings(values: Map<string, string>): Promise<void> {
    const batch: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.forEach((value: string, key: string) => {
      batch.set(key, value);
    });
    await this.store.persist(batch);
  }

  async putInt(key: string, value: number): Promise<void> {
    await this.writeOne(key, value);
  }

  async putBoolean(key: string, value: boolean): Promise<void> {
    await this.writeOne(key, value);
  }

  async putFloat(key: string, value: number): Promise<void> {
    await this.writeOne(key, value);
  }

  private async writeOne(key: string, value: ConfigValue): Promise<void> {
    const one: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    one.set(key, value);
    await this.store.persist(one);
  }
}
