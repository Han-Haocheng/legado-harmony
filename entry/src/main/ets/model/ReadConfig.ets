import { Constants, ReadTheme } from '../common/Constants';

/**
 * 阅读排版配置，持久化在 preferences。
 */
export class ReadConfig {
  fontSize: number = Constants.DEFAULT_FONT_SIZE;
  lineHeight: number = Constants.DEFAULT_LINE_HEIGHT;
  pagePadding: number = Constants.DEFAULT_PAGE_PADDING;
  theme: number = ReadTheme.LIGHT;
  /** 是否显示章节标题 */
  showChapterTitle: boolean = true;

  static copyOf(other: ReadConfig): ReadConfig {
    const config = new ReadConfig();
    config.fontSize = other.fontSize;
    config.lineHeight = other.lineHeight;
    config.pagePadding = other.pagePadding;
    config.theme = other.theme;
    config.showChapterTitle = other.showChapterTitle;
    return config;
  }
}
