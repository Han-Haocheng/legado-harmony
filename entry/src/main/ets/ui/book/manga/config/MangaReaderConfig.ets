/**
 * 漫画阅读器配置常量 —— 上游 ui/book/manga/config/ 四个文件的逐项搬运：
 *  - MangaScrollMode.kt（11 行）
 *  - MangaPageConfig.kt（30 行：MangaPageScaleType / MangaZoomStartPosition / MangaWidePageMode / MangaDoublePageMode）
 *  - MangaColorFilterConfig.kt（23 行：按书保存的色彩滤镜 JSON，键名写死 r/g/b/a/l/autoBrightness）
 *
 * 数值与上游一一对应，不要重排（写回的书籍设置、历史数据都按数值解释）。
 */
export class MangaScrollMode {
  /** 单页式（从左到右） */
  static readonly PAGE_LEFT_TO_RIGHT: number = 1;
  /** 单页式（从右到左） */
  static readonly PAGE_RIGHT_TO_LEFT: number = 2;
  /** 单页式（从上到下） */
  static readonly PAGE_TOP_TO_BOTTOM: number = 3;
  /** 条漫 */
  static readonly WEBTOON: number = 4;
  /** 条漫（页面有空隙） */
  static readonly WEBTOON_WITH_GAP: number = 5;

  static isWebtoon(mode: number): boolean {
    return mode === MangaScrollMode.WEBTOON || mode === MangaScrollMode.WEBTOON_WITH_GAP;
  }

  static label(mode: number): string {
    if (mode === MangaScrollMode.PAGE_LEFT_TO_RIGHT) {
      return '单页（左到右）';
    }
    if (mode === MangaScrollMode.PAGE_RIGHT_TO_LEFT) {
      return '单页（右到左）';
    }
    if (mode === MangaScrollMode.PAGE_TOP_TO_BOTTOM) {
      return '单页（上到下）';
    }
    if (mode === MangaScrollMode.WEBTOON) {
      return '条漫';
    }
    if (mode === MangaScrollMode.WEBTOON_WITH_GAP) {
      return '条漫（有空隙）';
    }
    return '条漫';
  }
}

export class MangaPageScaleType {
  static readonly FIT_SCREEN: number = 0;
  static readonly STRETCH: number = 1;
  static readonly FIT_WIDTH: number = 2;
  static readonly FIT_HEIGHT: number = 3;
  static readonly ORIGINAL: number = 4;
  static readonly SMART_FIT: number = 5;

  static label(type: number): string {
    if (type === MangaPageScaleType.STRETCH) {
      return '拉伸';
    }
    if (type === MangaPageScaleType.FIT_WIDTH) {
      return '适应宽度';
    }
    if (type === MangaPageScaleType.FIT_HEIGHT) {
      return '适应高度';
    }
    if (type === MangaPageScaleType.ORIGINAL) {
      return '原始大小';
    }
    if (type === MangaPageScaleType.SMART_FIT) {
      return '智能适应';
    }
    return '适应屏幕';
  }
}

export class MangaZoomStartPosition {
  static readonly AUTOMATIC: number = 0;
  static readonly LEFT: number = 1;
  static readonly RIGHT: number = 2;
  static readonly CENTER: number = 3;

  static label(position: number): string {
    if (position === MangaZoomStartPosition.LEFT) {
      return '左侧';
    }
    if (position === MangaZoomStartPosition.RIGHT) {
      return '右侧';
    }
    if (position === MangaZoomStartPosition.CENTER) {
      return '居中';
    }
    return '自动';
  }
}

export class MangaWidePageMode {
  static readonly NORMAL: number = 0;
  static readonly FIT_WIDTH: number = 1;
  static readonly ROTATE_TO_FIT: number = 2;
  static readonly SPLIT: number = 3;

  static label(mode: number): string {
    if (mode === MangaWidePageMode.FIT_WIDTH) {
      return '适应宽度';
    }
    if (mode === MangaWidePageMode.ROTATE_TO_FIT) {
      return '旋转适应';
    }
    if (mode === MangaWidePageMode.SPLIT) {
      return '拆分';
    }
    return '正常';
  }
}

export class MangaDoublePageMode {
  static readonly OFF: number = 0;
  static readonly LANDSCAPE: number = 1;
  static readonly ALWAYS: number = 2;

  static label(mode: number): string {
    if (mode === MangaDoublePageMode.LANDSCAPE) {
      return '横屏';
    }
    if (mode === MangaDoublePageMode.ALWAYS) {
      return '始终';
    }
    return '关闭';
  }
}

/**
 * 漫画滤镜（上游 MangaColorFilterConfig）：落在 book.mangaColorFilter 的 JSON 字符串里。
 * 键名写死单字母（r/g/b/a/l/autoBrightness），与上游 @SerializedName 一致，旧数据可读回。
 */
export class MangaColorFilterConfig {
  r: number = 0;
  g: number = 0;
  b: number = 0;
  a: number = 0;
  /** 亮度偏移 -255..255 */
  l: number = 0;
  autoBrightness: boolean = true;

  static fromJson(text: string | null): MangaColorFilterConfig {
    const config: MangaColorFilterConfig = new MangaColorFilterConfig();
    if (text === null || text.trim().length === 0) {
      return config;
    }
    try {
      const raw: Record<string, Object | null> = JSON.parse(text) as Record<string, Object | null>;
      config.r = MangaColorFilterConfig.intOf(raw['r'], 0);
      config.g = MangaColorFilterConfig.intOf(raw['g'], 0);
      config.b = MangaColorFilterConfig.intOf(raw['b'], 0);
      config.a = MangaColorFilterConfig.intOf(raw['a'], 0);
      config.l = MangaColorFilterConfig.intOf(raw['l'], 0);
      const auto: Object | null | undefined = raw['autoBrightness'];
      config.autoBrightness = auto === undefined || auto === null ? true : String(auto) === 'true';
    } catch (err) {
      // 上游对坏 JSON 会抛；这里按「无滤镜」回退，避免坏一本书的配置让阅读器打不开（已登记张 PORTING.md）
      return config;
    }
    return config;
  }

  private static intOf(value: Object | null | undefined, fallback: number): number {
    if (value === undefined || value === null) {
      return fallback;
    }
    const parsed: number = Number(value);
    return Number.isFinite(parsed) ? Math.round(parsed) : fallback;
  }

  /** 上游 toJson：全 0 时返回空串（等价「没有滤镜」） */
  toJson(): string {
    if (this.r === 0 && this.g === 0 && this.b === 0 && this.a === 0 && this.l === 0) {
      return '';
    }
    return JSON.stringify(this);
  }

  isDefault(): boolean {
    return this.r === 0 && this.g === 0 && this.b === 0 && this.a === 0 && this.l === 0;
  }
}
