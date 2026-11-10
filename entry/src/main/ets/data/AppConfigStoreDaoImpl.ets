import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { Constants } from '../common/Constants';
import { Logger } from '../utils/AppLog';
import { ReadBookConfig } from '../help/config/ReadBookConfig';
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

/**
 * AppConfigStoreDao 的 preferences 实现。
 *
 * 存储形态：整份 ReadBookConfig 序列化成一条 JSON。上游 Config 有 109 个字段，
 * 逐字段一列会让每加一个字段都要补键、补读写；JSON 让字段增删对存储层透明。
 * 首次升级时若还没有 JSON，回退读旧的五个逐字段键，读到的值经兼容别名映射到
 * 上游字段（fontSize -> textSize、lineHeight -> lineSpacingExtra、
 * pagePadding -> 四边 padding、showChapterTitle -> titleMode），
 * 然后立即写成 JSON 完成一次性迁移。
 */
export class AppConfigStoreDaoImpl implements AppConfigStoreDao {
  private context: common.UIAbilityContext;
  private pref: preferences.Preferences | null = null;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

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
        await this.persist(pref, migrated);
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
      await this.persist(pref, config);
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
  private async persist(pref: preferences.Preferences, config: ReadBookConfig): Promise<void> {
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
