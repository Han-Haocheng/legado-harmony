import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { Constants } from '../common/Constants';
import { Logger } from '../utils/AppLog';
import { ReadBookConfig } from '../help/config/ReadBookConfig';
import { ConfigValue } from '../help/config/ConfigPrefs';
import { AppConfigStoreDao } from './dao/AppConfigStoreDao';

/**
 * 整份 ReadBookConfig 的 JSON 键。字段增删对存储层透明，不需要补列 / ALTER。
 */
const KEY_CONFIG_JSON: string = 'read_config_json';

/**
 * 旧版逐字段键：读取时只用于升级前已存在的数据；写入时仍然镜像一份，
 * 保证降级回旧版本后设置还在。
 */
const KEY_FONT_SIZE: string = 'read_font_size';
const KEY_LINE_HEIGHT: string = 'read_line_height';
const KEY_PAGE_PADDING: string = 'read_page_padding';
const KEY_THEME: string = 'read_theme';
const KEY_SHOW_CHAPTER_TITLE: string = 'read_show_chapter_title';

/** 本 DAO 自用的内部键，不属于上游 Config 的键空间，loadAll 不返回它们 */
/** 保留键：本 DAO 自己维护的「已写入过哪些键」清单（Preferences 没有 getAllKeys） */
const KEY_INDEX: string = 'cfg_keys';

const INTERNAL_KEYS: string[] = [
  KEY_CONFIG_JSON, KEY_FONT_SIZE, KEY_LINE_HEIGHT, KEY_PAGE_PADDING, KEY_THEME, KEY_SHOW_CHAPTER_TITLE,
  KEY_INDEX
];

/**
 * ConfigValue → Preferences 的编码前缀。
 *
 * 为什么要编码：Preferences 的 get(key, defValue) 在「存量值类型 ≠ defValue 类型」时返回 defValue，
 * 而 ArkTS 不支持索引签名、仓库里也没有 ESObject 的先例，所以 getAll() 拿回来的 Object 没法
 * 按键安全取值。改成「值带类型前缀的字符串」后，读回时前缀即类型，行为确定、可测。
 *
 * 与上游的差异（有意）：上游 DataStore 里是原生类型；本端盘上是 's:' / 'n:' / 'b:' / 'a:' 前缀串。
 * 对外接口（ConfigPrefStore）仍然是 ConfigValue，调用方感知不到。
 *
 * 兼容：没有前缀的存量字符串按 string 处理（早期写入的 read_config_json 就是这种），
 * 原生 number / boolean 存量值也照原类型返回。
 */
const TAG_STRING: string = 's:';
const TAG_NUMBER: string = 'n:';
const TAG_BOOLEAN: string = 'b:1';
const TAG_FALSE: string = 'b:0';
const TAG_ARRAY: string = 'a:';

/**
 * AppConfigStoreDao 的 Preferences 实现。
 *
 * loadReadConfig / saveReadConfig：整份 ReadBookConfig 序列化成一条 JSON（上游 Config 有 109 个字段，
 * 逐字段一列会让每加一个字段都要补键）；首次升级时若还没有 JSON，回退读旧的五个逐字段键，
 * 读到的值经兼容别名映射后立即写成 JSON 完成一次性迁移。
 *
 * loadAll / persist：W6 配置体系的通用键值端口，对应上游 preferences.all 与 dataStore.edit 的差量提交。
 */
export class AppConfigStoreDaoImpl implements AppConfigStoreDao {
  private context: common.UIAbilityContext;
  private pref: preferences.Preferences | null = null;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  // ---------- ConfigPrefStore：通用键值端口 ----------

  /**
   * 全量载入（对应上游 preferences.all）。内部键不返回。
   *
   * 为什么自己维护键清单：HarmonyOS Preferences 没有 getAllKeys()（只有 getAll() 返回 Object），
   * 而 ArkTS 不支持索引签名、仓库里没有 ESObject 先例，按 key 取值的安全做法是「我们自己知道有哪些 key」。
   * 因此 persist 每次把写入键并入 KEY_INDEX 这个保留键（JSON 数组），loadAll 按它逐个 get。
   */
  async loadAll(): Promise<Map<string, ConfigValue>> {
    const result: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    const pref: preferences.Preferences = await this.getPref();
    const keys: string[] = await this.readKeyIndex(pref);
    for (const key of keys) {
      if (INTERNAL_KEYS.indexOf(key) >= 0) {
        continue;
      }
      const stored: preferences.ValueType = await pref.get(key, '');
      result.set(key, AppConfigStoreDaoImpl.decode(stored));
    }
    return result;
  }

  /**
   * 批量写盘（对应上游 dataStore.edit 一次提交）。只写传入的键——W6 已做差量，这里不再比对。
   * 值为 null 表示「删掉这个键」（上游 Preferences 不支持存 null）。
   */
  async persist(values: Map<string, ConfigValue>): Promise<void> {
    if (values.size === 0) {
      return;
    }
    const pref: preferences.Preferences = await this.getPref();
    const deletes: string[] = [];
    const written: string[] = [];
    values.forEach((value: ConfigValue, key: string) => {
      if (value === null) {
        deletes.push(key);
        return;
      }
      pref.put(key, AppConfigStoreDaoImpl.encode(value));
      written.push(key);
    });
    for (const key of deletes) {
      await pref.delete(key);
    }
    await this.updateKeyIndex(pref, written, deletes);
    await pref.flush();
  }

  // ---------- 阅读设置（整份 JSON）----------

  async loadReadConfig(): Promise<ReadBookConfig> {
    try {
      const pref: preferences.Preferences = await this.getPref();
      const stored: preferences.ValueType = await pref.get(KEY_CONFIG_JSON, '');
      if (typeof stored === 'string') {
        const json: string = stored;
        if (json.length > 0) {
          try {
            return ReadBookConfig.normalize(JSON.parse(json) as ReadBookConfig);
          } catch (parseErr) {
            Logger.error('AppConfigStoreDaoImpl.loadReadConfig: 配置 JSON 损坏，回退旧键：'
              + (parseErr as Error).message);
          }
        }
      }
      const migrated: ReadBookConfig = await this.migrateLegacyKeys(pref);
      // 一次性迁移：写回 JSON 后，下次直接走上面的分支。
      try {
        await this.writeReadConfig(pref, migrated);
      } catch (migrateErr) {
        Logger.error('AppConfigStoreDaoImpl.loadReadConfig: 迁移写回失败（不影响本次读取）：'
          + (migrateErr as Error).message);
      }
      return migrated;
    } catch (err) {
      Logger.error('AppConfigStoreDaoImpl.loadReadConfig failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async saveReadConfig(config: ReadBookConfig): Promise<void> {
    try {
      const pref: preferences.Preferences = await this.getPref();
      await this.writeReadConfig(pref, config);
    } catch (err) {
      Logger.error('AppConfigStoreDaoImpl.saveReadConfig failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  /**
   * 读旧版逐字段键。只覆盖确实存过的字段，没存过的保持上游默认值，
   * 避免把新默认值反向写成旧值。
   */
  private async migrateLegacyKeys(pref: preferences.Preferences): Promise<ReadBookConfig> {
    const defaults: ReadBookConfig = new ReadBookConfig();
    const config: ReadBookConfig = new ReadBookConfig();
    if (await pref.has(KEY_FONT_SIZE)) {
      config.fontSize = AppConfigStoreDaoImpl.readNumber(
        await pref.get(KEY_FONT_SIZE, defaults.fontSize), defaults.fontSize);
    }
    if (await pref.has(KEY_LINE_HEIGHT)) {
      config.lineHeight = AppConfigStoreDaoImpl.readNumber(
        await pref.get(KEY_LINE_HEIGHT, defaults.lineHeight), defaults.lineHeight);
    }
    if (await pref.has(KEY_PAGE_PADDING)) {
      config.pagePadding = AppConfigStoreDaoImpl.readNumber(
        await pref.get(KEY_PAGE_PADDING, defaults.pagePadding), defaults.pagePadding);
    }
    if (await pref.has(KEY_THEME)) {
      config.theme = AppConfigStoreDaoImpl.readNumber(await pref.get(KEY_THEME, defaults.theme), defaults.theme);
    }
    if (await pref.has(KEY_SHOW_CHAPTER_TITLE)) {
      config.showChapterTitle = AppConfigStoreDaoImpl.readBoolean(
        await pref.get(KEY_SHOW_CHAPTER_TITLE, defaults.showChapterTitle), defaults.showChapterTitle);
    }
    return config;
  }

  /** 写 JSON 主体 + 镜像旧键。旧键只是降级兼容，加载时以 JSON 为准。 */
  private async writeReadConfig(pref: preferences.Preferences, config: ReadBookConfig): Promise<void> {
    const json: string = JSON.stringify(config);
    await pref.put(KEY_CONFIG_JSON, json);
    await pref.put(KEY_FONT_SIZE, config.fontSize);
    await pref.put(KEY_LINE_HEIGHT, config.lineHeight);
    await pref.put(KEY_PAGE_PADDING, config.pagePadding);
    await pref.put(KEY_THEME, config.theme);
    await pref.put(KEY_SHOW_CHAPTER_TITLE, config.showChapterTitle);
    await pref.flush();
  }

  private async getPref(): Promise<preferences.Preferences> {
    if (this.pref !== null) {
      return this.pref;
    }
    const pref: preferences.Preferences = await preferences.getPreferences(this.context, Constants.PREF_NAME);
    this.pref = pref;
    return pref;
  }

  // ---------- 键清单（替代 Preferences 缺失的 getAllKeys） ----------

  /** 读已写入键清单；没有 / 损坏都按空清单处理（下次 persist 重建） */
  private async readKeyIndex(pref: preferences.Preferences): Promise<string[]> {
    const stored: preferences.ValueType = await pref.get(KEY_INDEX, '');
    if (typeof stored !== 'string' || stored.length === 0) {
      return [];
    }
    try {
      return JSON.parse(stored as string) as string[];
    } catch (err) {
      Logger.warn('AppConfigStoreDaoImpl: 键清单损坏，按空清单处理');
      return [];
    }
  }

  /** 把本次写入 / 删除的键并入清单，再写回 */
  private async updateKeyIndex(pref: preferences.Preferences, written: string[], deleted: string[]): Promise<void> {
    const current: string[] = await this.readKeyIndex(pref);
    const merged: string[] = current.slice();
    for (const key of written) {
      if (merged.indexOf(key) < 0) {
        merged.push(key);
      }
    }
    let removed: boolean = false;
    for (const key of deleted) {
      const at: number = merged.indexOf(key);
      if (at >= 0) {
        merged.splice(at, 1);
        removed = true;
      }
    }
    if (written.length === 0 && !removed) {
      return;
    }
    await pref.put(KEY_INDEX, JSON.stringify(merged));
  }

  // ---------- 编解码 ----------

  /** ConfigValue → 带类型前缀的字符串 */
  private static encode(value: ConfigValue): string {
    if (typeof value === 'string') {
      return TAG_STRING + (value as string);
    }
    if (typeof value === 'number') {
      return TAG_NUMBER + (value as number).toString();
    }
    if (typeof value === 'boolean') {
      return (value as boolean) ? TAG_BOOLEAN : TAG_FALSE;
    }
    return TAG_ARRAY + JSON.stringify(value as string[]);
  }

  /** 盘上的值 → ConfigValue。无前缀的存量字符串按 string 处理，原生 number / boolean 原样返回。 */
  private static decode(stored: preferences.ValueType): ConfigValue {
    if (typeof stored === 'number') {
      return stored as number;
    }
    if (typeof stored === 'boolean') {
      return stored as boolean;
    }
    if (typeof stored !== 'string') {
      return null;
    }
    const text: string = stored as string;
    if (text === TAG_BOOLEAN) {
      return true;
    }
    if (text === TAG_FALSE) {
      return false;
    }
    if (text.startsWith(TAG_STRING)) {
      return text.substring(TAG_STRING.length);
    }
    if (text.startsWith(TAG_NUMBER)) {
      const parsed: number = Number(text.substring(TAG_NUMBER.length));
      return Number.isNaN(parsed) ? null : parsed;
    }
    if (text.startsWith(TAG_ARRAY)) {
      try {
        return JSON.parse(text.substring(TAG_ARRAY.length)) as string[];
      } catch (err) {
        return null;
      }
    }
    // 无前缀：早期写入的普通字符串（如 read_config_json）
    return text;
  }

  private static readNumber(value: preferences.ValueType, defValue: number): number {
    if (typeof value === 'number') {
      return value;
    }
    return defValue;
  }

  private static readBoolean(value: preferences.ValueType, defValue: boolean): boolean {
    if (typeof value === 'boolean') {
      return value;
    }
    return defValue;
  }
}
