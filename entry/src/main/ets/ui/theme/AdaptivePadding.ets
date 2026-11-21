/**
 * 边距自适应（引擎相关的那几个常数）。
 * Kotlin 源: ui/theme/AdaptivePadding.kt（127 行，逐个函数对照）
 *
 * 上游所有函数都只看一件事：当前是 Miuix 引擎还是 Material。
 * 本端只有 Material（ThemeEngine.capabilities().miuixEngine = false），所以 12dp 那一支走不到；
 * 但**分支结构照抄**——参数化 `miuix`，将来接 Miuix 时只改调用方，不改这里。默认值全部走 Material 支。
 *
 * 与 Compose 的形态差异（ArkUI 适配，不是行为改进）：
 *   Compose 返回 `Modifier.padding(...)` 或 `PaddingValues`；ArkTS 没有 Modifier 链，
 *   所以统一返回 `PaddingValues`（可空边）或单个数字，由页面把值塞进 `.padding({...})`。
 */

/** Compose PaddingValues 的对应物；-1 表示该边不设置 */
export class PaddingValues {
  top: number = 0;
  bottom: number = 0;
  start: number = 0;
  end: number = 0;

  constructor(top: number = 0, bottom: number = 0, start: number = 0, end: number = 0) {
    this.top = top;
    this.bottom = bottom;
    this.start = start;
    this.end = end;
  }

  /** 只关心上下边时用它（上游 adaptiveContentPaddingOnlyVertical） */
  static vertical(top: number, bottom: number): PaddingValues {
    return new PaddingValues(top, bottom, 0, 0);
  }
}

export class AdaptivePadding {
  /** 上游 LocalBottomOverlayPadding 的缺省值（宿主底部浮层的占位，默认 0） */
  static readonly DEFAULT_BOTTOM_OVERLAY_PADDING: number = 0;

  /** Miuix 引擎水平边距 12，Material 16 */
  private static horizontalOf(miuix: boolean): number {
    return miuix ? 12 : 16;
  }

  /** 上游 Modifier.adaptiveHorizontalPadding()：默认水平边距 */
  static horizontalPadding(miuix: boolean = false): number {
    return AdaptivePadding.horizontalOf(miuix);
  }

  /** 上游 Modifier.adaptiveHorizontalPaddingTab()：左侧 Miuix 12 / Material 0，右侧 Miuix 12 / Material 16 */
  static horizontalPaddingTab(miuix: boolean = false): PaddingValues {
    const start: number = miuix ? 12 : 0;
    const end: number = miuix ? 12 : 16;
    return new PaddingValues(0, 0, start, end);
  }

  /** 上游 Modifier.adaptiveHorizontalPadding(vertical)：水平按引擎，垂直照样传入 */
  static horizontalPaddingWithVertical(vertical: number, miuix: boolean = false): PaddingValues {
    const horizontal: number = AdaptivePadding.horizontalOf(miuix);
    return new PaddingValues(vertical, vertical, horizontal, horizontal);
  }

  /**
   * 上游 Modifier.adaptiveVerticalPadding()。
   * 注意：上游这个函数名叫 vertical，实现却是 `padding(horizontal = 12.dp / 8.dp)`——
   * 是个既有 bug（照抄，不修）。本端同样只返回一个「当作水平边距用」的数值。
   */
  static verticalPaddingValue(miuix: boolean = false): number {
    return miuix ? 12 : 8;
  }

  /** 上游 adaptiveHorizonalPadding()（上游函数名少个 t，这里改正常拼写，行为一致） */
  static horizonalPaddingValues(miuix: boolean = false): PaddingValues {
    const horizontal: number = AdaptivePadding.horizontalOf(miuix);
    return new PaddingValues(horizontal, horizontal, horizontal, horizontal);
  }

  /** 上游 adaptiveContentPaddingOnlyVertical(top, bottom) */
  static contentPaddingOnlyVertical(top: number, bottom: number, miuix: boolean = false): PaddingValues {
    const adjustedTop: number = miuix ? top + 8 : top;
    return new PaddingValues(adjustedTop, bottom, 0, 0);
  }

  /** 上游 adaptiveContentPadding(top, bottom)：水平 12/16，顶部 Miuix +12 / Material +16 */
  static contentPadding(top: number, bottom: number, miuix: boolean = false): PaddingValues {
    const horizontal: number = AdaptivePadding.horizontalOf(miuix);
    const adjustedTop: number = miuix ? top + 12 : top + 16;
    return new PaddingValues(adjustedTop, bottom, horizontal, horizontal);
  }

  /** 上游 adaptiveContentPadding(top, bottom, miuixHorizontal, m3Horizontal) */
  static contentPaddingWithHorizontal(top: number, bottom: number, miuixHorizontal: number,
    m3Horizontal: number, miuix: boolean = false): PaddingValues {
    const horizontal: number = miuix ? miuixHorizontal : m3Horizontal;
    const adjustedTop: number = miuix ? top + 12 : top + 16;
    return new PaddingValues(adjustedTop, bottom, horizontal, horizontal);
  }

  /** 上游 adaptiveContentPadding(top, bottom, horizontal)：水平固定，顶部仍按引擎加 */
  static contentPaddingFixedHorizontal(top: number, bottom: number, horizontal: number,
    miuix: boolean = false): PaddingValues {
    const adjustedTop: number = miuix ? top + 12 : top + 16;
    return new PaddingValues(adjustedTop, bottom, horizontal, horizontal);
  }

  /** 上游 adaptiveContentPaddingBookshelf(top, bottom, horizontal) */
  static contentPaddingBookshelf(top: number, bottom: number, horizontal: number,
    miuix: boolean = false): PaddingValues {
    const adjustedTop: number = miuix ? top + 12 : top + 8;
    const side: number = miuix ? 6 + horizontal : 4 + horizontal;
    return new PaddingValues(adjustedTop, bottom, side, side);
  }
}
