// Kotlin 源: app/src/main/java/io/legado/app/feature/reader/legacy/LegacyReaderPaginationStyleFactory.kt
//          （pageUnderline 的构造段）+ help/config/ReadBookConfig.kt（Config.curUnderlineColor）
//
// #792 / 784-a 数据生产层：ReadBookConfig 的 underline / underlineHeight / underlinePadding /
// underlineExtend / dottedLine / dottedBase / dottedRatio / underlineColor(Night) → ReaderPageUnderline。
// 上游原函数在 LegacyReaderPaginationStyleFactory.create() 里内联读取 ReadBookConfig 单例；
// 本端以 ReadBookConfig 实例 + 模式开关为入参，字段换算逐项照抄（含 Int.dpToPx 的截断）。
// bgAlpha 不在本工厂：它是页面背景不透明度（ReadBookConfig.bgAlpha → readerBackgroundAlpha），
// 上游 Render 侧已在 ReaderView.pageBackground / PORTING.md §3.1 接线，与高亮底色无乘法关系。

import type { ReadBookConfig } from '../../../../help/config/ReadBookConfig';
import { ReaderPageUnderline } from '../layout/ReaderPaginator';
import { ColorUtils } from '../../../../ui/common/theme/ColorUtils';

export class ReaderPageUnderlineFactory {
  /**
   * 上游 Config.curUnderlineColor()：两态（nightThemeValue）：夜间 -> underlineColorNight，白天 -> underlineColor；
   * 解析失败时的兜底与上游 ensureColorInts 的 toColorIntSafe 默认值一致（夜 #FFADADAD / 日 #FF3E3D3B）。
   */
  static resolveColorArgb(config: ReadBookConfig, isNightTheme: boolean): number {
    const raw: string = isNightTheme ? config.underlineColorNight : config.underlineColor;
    const parsed: number | null = ColorUtils.parseArgb(raw);
    if (parsed !== null) return parsed;
    return isNightTheme ? (0xFFADADAD | 0) : (0xFF3E3D3B | 0);
  }

  /**
   * 上游 LegacyReaderPaginationStyleFactory.create() 的 pageUnderline 段：
   *   underline.takeIf { it && ReadBook.book?.isImage != true }?.let {
   *       ReaderPageUnderline(
   *           colorArgb = ReadBookConfig.durConfig.curUnderlineColor(),
   *           widthPx = underlineHeight.toFloat(),
   *           offsetPx = (underlinePadding - 10).dpToPx().toFloat(),
   *           extendToColumn = underlineExtend,
   *           dashed = dottedLine && !isEInkMode,
   *           dashOnPx = dottedBase, dashOffPx = dottedRatio) }
   */
  static fromConfig(
    config: ReadBookConfig,
    densityPx: number,
    isEInkMode: boolean,
    isNightTheme: boolean,
    isImageBook: boolean = false,
  ): ReaderPageUnderline | null {
    if (!(config.underline && !isImageBook)) return null;
    // Kotlin Int.dpToPx(): toFloat().dpToPx().toInt() —— 先乘密度再向零截断，不是四舍五入。
    const rawOffset: number = Math.trunc((config.underlinePadding - 10) * densityPx);
    const offsetPx: number = rawOffset === 0 ? 0 : rawOffset;
    return new ReaderPageUnderline({
      colorArgb: ReaderPageUnderlineFactory.resolveColorArgb(config, isNightTheme),
      widthPx: config.underlineHeight,
      offsetPx: offsetPx,
      extendToColumn: config.underlineExtend,
      dashed: config.dottedLine && !isEInkMode,
      dashOnPx: config.dottedBase,
      dashOffPx: config.dottedRatio,
    });
  }
}
