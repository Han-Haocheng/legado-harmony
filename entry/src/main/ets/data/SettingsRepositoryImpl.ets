import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { Constants } from '../common/Constants';
import { Logger } from '../common/Logger';
import { ReadConfig } from '../model/ReadConfig';
import { SettingsRepository } from './SettingsRepository';

const KEY_FONT_SIZE: string = 'read_font_size';
const KEY_LINE_HEIGHT: string = 'read_line_height';
const KEY_PAGE_PADDING: string = 'read_page_padding';
const KEY_THEME: string = 'read_theme';
const KEY_SHOW_CHAPTER_TITLE: string = 'read_show_chapter_title';

/**
 * SettingsRepository 的 preferences 实现。ReadConfig 各字段一列一键，读不到时用默认值。
 */
export class SettingsRepositoryImpl implements SettingsRepository {
  private context: common.UIAbilityContext;
  private pref: preferences.Preferences | null = null;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  async loadReadConfig(): Promise<ReadConfig> {
    try {
      const pref: preferences.Preferences = await this.getPref();
      const defaults: ReadConfig = new ReadConfig();
      const config: ReadConfig = new ReadConfig();
      config.fontSize = SettingsRepositoryImpl.readNumber(await pref.get(KEY_FONT_SIZE, defaults.fontSize),
        defaults.fontSize);
      config.lineHeight = SettingsRepositoryImpl.readNumber(await pref.get(KEY_LINE_HEIGHT, defaults.lineHeight),
        defaults.lineHeight);
      config.pagePadding = SettingsRepositoryImpl.readNumber(await pref.get(KEY_PAGE_PADDING, defaults.pagePadding),
        defaults.pagePadding);
      config.theme = SettingsRepositoryImpl.readNumber(await pref.get(KEY_THEME, defaults.theme), defaults.theme);
      config.showChapterTitle = SettingsRepositoryImpl.readBoolean(
        await pref.get(KEY_SHOW_CHAPTER_TITLE, defaults.showChapterTitle), defaults.showChapterTitle);
      return config;
    } catch (err) {
      Logger.error('SettingsRepositoryImpl.loadReadConfig failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async saveReadConfig(config: ReadConfig): Promise<void> {
    try {
      const pref: preferences.Preferences = await this.getPref();
      await pref.put(KEY_FONT_SIZE, config.fontSize);
      await pref.put(KEY_LINE_HEIGHT, config.lineHeight);
      await pref.put(KEY_PAGE_PADDING, config.pagePadding);
      await pref.put(KEY_THEME, config.theme);
      await pref.put(KEY_SHOW_CHAPTER_TITLE, config.showChapterTitle);
      await pref.flush();
    } catch (err) {
      Logger.error('SettingsRepositoryImpl.saveReadConfig failed: ' + (err as Error).message);
      throw err as Error;
    }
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
