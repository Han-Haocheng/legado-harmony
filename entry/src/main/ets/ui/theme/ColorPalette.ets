/**
 * HSV 色板 + HSV/Alpha 滑条（Miuix ColorPalette 的 ArkUI 复刻）。
 * Kotlin 源: miuix-core 0.9.4 `top/yukonga/miuix/kmp/basic/ColorPalette.kt`
 *            （本仓库快照：.refs/miuix-ColorPalette.kt，441 行，Apache-2.0，由 W2 Lead 从阿里云 Maven 镜像取的 sources.jar）
 *
 * 逐行对照的部分：
 *   - `buildRowSV(rows)`：行 → (饱和度, 明度)。rows == 7 走硬编码表（sArr/vArr），其它行数走
 *     `topBrightCut = min(0.34, 2/(rows-1))` + sRamp/t 的斜坡 + lerp(1, 0.20, k)；
 *   - `buildGrayV(rows)`：灰列明度 1 → 0 线性递减；
 *   - `cellColor(col,row,...)`：最后一列（includeGrayColumn 时）是灰列（Hsv(0,0,grayV*100)），
 *     其余列 hue = (col * 360/hueColumns) % 360，S/V 取该行的 (s,v)*100；
 *   - `pointToCell`：x/y 归一后乘列/行数取整并 clamp，RTL 时列镜像（本端暂不处理 RTL，见差异）；
 *   - `indexOfNearestRowSV` / `indexOfNearestGrayV`：平方距离最近邻（不是四舍五入）；
 *   - `hsvEqualApprox`：h 差取 min(dh,360-dh) ≤ 1.5°、s/v 差 ≤ 0.02 才算「同色」（防止回调把选中格弹走）；
 *   - 选中指示器：白色 6dp 圆环 + 黑色 25% 径向辉光，圆直径 = indicatorRadius*2；
 *   - 布局：Column(spacedBy 12dp) →（可选预览条 26dp）→ 色板（fillMaxWidth, height 180dp）→ HsvAlphaSlider。
 *
 * 与上游的差异（ArkUI 适配，逐条登记）：
 *   1. `squircleBackground` / `squircleClip`（Miuix 的圆角方形）→ 普通 `borderRadius`。ArkUI 没有 squircle；
 *      视觉上圆角略不同，功能一致。
 *   2. 上游画布用 Canvas 一次性绘制 `PaletteGrid`；ArkUI 用 Column/Row 单元格铺（8×13=104 个单元格，
 *      数量固定、不参与滚动，开销可接受），选中指示器用 `Circle` 叠加并按单元格中心定位。
 *   3. `HsvAlphaSlider` 与通用 `ColorSlider` 已按 .refs/miuix-ColorPicker.kt（同一 sources.jar 的 ColorPicker.kt，
 *      1203 行）第 344-367 行 / 第 1152-1296 行逐行对照：HsvAlphaSlider 本体只是「两个端点色 + 棋盘 + 通用滑条」，
 *      没有任何 HSV 渐变逻辑；ColorSlider 精确尺寸 indicatorSizeDp=20 / sliderHeightDp=26 / 胶囊 /
 *      渐变 startX = halfSliderHeightPx（两端 clamp）/ 触摸换算 handleSliderInteraction，全部照抄。
 *      本端唯一差异：用「棋盘 Canvas + 渐变 Canvas + Circle 滑块」三层替代上游单个 Canvas(drawWithCache)，
 *      因为 ArkUI 的 linearGradient 不能指定 startX/endX 内缩。
 *   4. 上游支持 RTL 镜像；本端暂不做 RTL（鸿蒙工程目前只有中文/英文布局）。
 */

/** HSV 颜色（h 0..360，s/v/a 0..1）——对应 Miuix 的 `Hsv` + alpha */
export class HsvColor {
  hue: number = 0;
  saturation: number = 0;
  value: number = 0;
  alpha: number = 1;

  constructor(hue: number, saturation: number, value: number, alpha: number) {
    this.hue = hue;
    this.saturation = saturation;
    this.value = value;
    this.alpha = alpha;
  }
}

/** 颜色换算（Miuix `color.toHsv()` / `Hsv(h,s,v).toColor()` 的等价实现，s/v 用 0..1 而非 0..100） */
export class ColorHsv {
  /** ARGB → HSV */
  static toHsv(argb: number): HsvColor {
    const a: number = ((argb >>> 24) & 0xFF) / 255;
    const r: number = ((argb >>> 16) & 0xFF) / 255;
    const g: number = ((argb >>> 8) & 0xFF) / 255;
    const b: number = (argb & 0xFF) / 255;
    const max: number = Math.max(r, Math.max(g, b));
    const min: number = Math.min(r, Math.min(g, b));
    const delta: number = max - min;
    let hue: number = 0;
    if (delta > 0) {
      if (max === r) {
        hue = 60 * (((g - b) / delta) % 6);
      } else if (max === g) {
        hue = 60 * ((b - r) / delta + 2);
      } else {
        hue = 60 * ((r - g) / delta + 4);
      }
    }
    if (hue < 0) {
      hue = hue + 360;
    }
    const saturation: number = max === 0 ? 0 : delta / max;
    return new HsvColor(hue, saturation, max, a);
  }

  /** HSV → ARGB */
  static toArgb(hue: number, saturation: number, value: number, alpha: number): number {
    const h: number = ((hue % 360) + 360) % 360;
    const c: number = value * saturation;
    const x: number = c * (1 - Math.abs(((h / 60) % 2) - 1));
    const m: number = value - c;
    let r: number = 0;
    let g: number = 0;
    let b: number = 0;
    if (h < 60) {
      r = c; g = x; b = 0;
    } else if (h < 120) {
      r = x; g = c; b = 0;
    } else if (h < 180) {
      r = 0; g = c; b = x;
    } else if (h < 240) {
      r = 0; g = x; b = c;
    } else if (h < 300) {
      r = x; g = 0; b = c;
    } else {
      r = c; g = 0; b = x;
    }
    const a: number = Math.round(Math.min(Math.max(alpha, 0), 1) * 255);
    const red: number = Math.round((r + m) * 255);
    const green: number = Math.round((g + m) * 255);
    const blue: number = Math.round((b + m) * 255);
    return (a * 0x1000000) + (red * 0x10000) + (green * 0x100) + blue;
  }

  /** 只替换 alpha（上游 `copy(alpha = it)`） */
  static withAlpha(argb: number, alpha: number): number {
    const a: number = Math.round(Math.min(Math.max(alpha, 0), 1) * 255);
    return (a * 0x1000000) + (argb & 0xFFFFFF);
  }
}

/** 一格（含行列号与颜色） */
export class PaletteCell {
  row: number = 0;
  col: number = 0;
  argb: number = 0;

  constructor(row: number, col: number, argb: number) {
    this.row = row;
    this.col = col;
    this.argb = argb;
  }
}

/** 一行格子 */
export class PaletteRow {
  cells: PaletteCell[] = [];

  constructor(cells: PaletteCell[]) {
    this.cells = cells;
  }
}

/** 行 → (saturation, value)；逐行对照 buildRowSV */
class RowSV {
  s: number = 1;
  v: number = 1;

  constructor(s: number, v: number) {
    this.s = s;
    this.v = v;
  }
}

/**
 * HSV 色板。
 * 参数与上游同名同义（color 用 ARGB 整型，onColorChanged 回 ARGB 整型）。
 */
@Component
export struct ColorPalette {
  @Prop @Watch('onColorPropChange') color: number = 0xFF000000;
  onColorChanged: (argb: number) => void = () => {};
  @Prop rows: number = 7;
  @Prop hueColumns: number = 12;
  @Prop includeGrayColumn: boolean = true;
  @Prop showPreview: boolean = true;
  @Prop cornerRadius: number = 16;
  @Prop indicatorRadius: number = 10;

  @State private selectedRow: number = 0;
  @State private selectedCol: number = 0;
  @State private alpha: number = 1;
  @State private widthVp: number = 0;
  @State private heightVp: number = 0;
  /** 上游 lastAcceptedHSV：上一次由本组件发出的 HSV，用来避免父组件回传颜色时把选中格弹走 */
  private lastAcceptedHsv: HsvColor | null = null;

  aboutToAppear(): void {
    this.syncFromColor();
  }

  /** @Watch 回调：color 变化时（含父组件回传自己发出的颜色）按上游 LaunchedEffect 逻辑同步选中格 */
  private onColorPropChange(): void {
    this.syncFromColor();
  }

  /** 上游 LaunchedEffect(color, rows, hueColumns, includeGrayColumn) 的同步逻辑 */
  private syncFromColor(): void {
    const hsv: HsvColor = ColorHsv.toHsv(this.color);
    const last: HsvColor | null = this.lastAcceptedHsv;
    if (last !== null && ColorPalette.hsvEqualApprox(last, hsv)) {
      this.alpha = hsv.alpha;
      return;
    }
    const isGray: boolean = this.includeGrayColumn && hsv.saturation < 0.05;
    const totalColumns: number = this.totalColumns();
    if (isGray) {
      this.selectedCol = totalColumns - 1;
      this.selectedRow = ColorPalette.indexOfNearestGrayV(hsv.value, this.buildGrayV());
    } else {
      const k: number = (hsv.hue % 360) / 360 * this.hueColumns;
      this.selectedCol = Math.min(Math.max(Math.round(k), 0), this.hueColumns - 1);
      this.selectedRow = ColorPalette.indexOfNearestRowSV(hsv.saturation, hsv.value, this.buildRowSV());
    }
    this.alpha = hsv.alpha;
    this.lastAcceptedHsv = hsv;
  }

  // ------------------------------------------------ 上游纯函数逐行对照

  private totalColumns(): number {
    return this.hueColumns + (this.includeGrayColumn ? 1 : 0);
  }

  /** buildRowSV（rows == 7 用硬编码表，其它走斜坡） */
  private buildRowSV(): RowSV[] {
    const rows: number = this.rows;
    if (rows <= 1) {
      return [new RowSV(1, 1)];
    }
    if (rows === 7) {
      const sArr: number[] = [0.10, 0.35, 0.70, 1.00, 1.00, 1.00, 1.00];
      const vArr: number[] = [1.00, 1.00, 1.00, 0.85, 0.65, 0.45, 0.20];
      const fixed: RowSV[] = [];
      for (let i: number = 0; i < 7; i++) {
        fixed.push(new RowSV(sArr[i], vArr[i]));
      }
      return fixed;
    }
    const topBrightCut: number = Math.min(0.34, 2 / (rows - 1));
    const list: RowSV[] = [];
    for (let i: number = 0; i < rows; i++) {
      const t: number = i / (rows - 1);
      const sRamp: number = ColorPalette.clamp(t / 0.35, 0, 1);
      const s: number = ColorPalette.clamp(0.10 + 0.90 * sRamp, 0, 1);
      let v: number = 1;
      if (t > topBrightCut) {
        const k: number = ColorPalette.clamp((t - topBrightCut) / (1 - topBrightCut), 0, 1);
        v = ColorPalette.lerp(1, 0.20, k);
      }
      list.push(new RowSV(s, v));
    }
    return list;
  }

  /** buildGrayV */
  private buildGrayV(): number[] {
    const rows: number = this.rows;
    if (rows <= 1) {
      return [1];
    }
    const list: number[] = [];
    for (let i: number = 0; i < rows; i++) {
      list.push(1 - (i / (rows - 1)));
    }
    return list;
  }

  /** cellColor */
  private cellColor(col: number, row: number, rowSV: RowSV[], grayV: number[]): number {
    const totalColumns: number = this.totalColumns();
    const s: number = rowSV[row].s;
    const v: number = rowSV[row].v;
    if (this.includeGrayColumn && col === totalColumns - 1) {
      return ColorHsv.toArgb(0, 0, grayV[row], 1);
    }
    const step: number = 360 / this.hueColumns;
    const h: number = (col * step) % 360;
    return ColorHsv.toArgb(h, s, v, 1);
  }

  /** indexOfNearestGrayV：平方距离最近邻 */
  private static indexOfNearestGrayV(targetV: number, grayV: number[]): number {
    let idx: number = 0;
    let minVal: number = Number.MAX_VALUE;
    for (let i: number = 0; i < grayV.length; i++) {
      const diff: number = targetV - grayV[i];
      const d: number = diff * diff;
      if (d < minVal) {
        minVal = d;
        idx = i;
      }
    }
    return idx;
  }

  /** indexOfNearestRowSV：二维平方距离最近邻 */
  private static indexOfNearestRowSV(targetS: number, targetV: number, rowSV: RowSV[]): number {
    let idx: number = 0;
    let minVal: number = Number.MAX_VALUE;
    for (let i: number = 0; i < rowSV.length; i++) {
      const ds: number = targetS - rowSV[i].s;
      const dv: number = targetV - rowSV[i].v;
      const d: number = ds * ds + dv * dv;
      if (d < minVal) {
        minVal = d;
        idx = i;
      }
    }
    return idx;
  }

  /** hsvEqualApprox：色相差取最短弧、s/v 用 0.02 容差 */
  private static hsvEqualApprox(a: HsvColor, b: HsvColor): boolean {
    const dhRaw: number = Math.abs(a.hue - b.hue);
    const dh: number = Math.min(dhRaw, 360 - dhRaw);
    return dh <= 1.5 && Math.abs(a.saturation - b.saturation) <= 0.02
      && Math.abs(a.value - b.value) <= 0.02;
  }

  private static clamp(value: number, min: number, max: number): number {
    return Math.min(Math.max(value, min), max);
  }

  /** Kotlin `lerp(start, stop, fraction)` */
  private static lerp(start: number, stop: number, fraction: number): number {
    return start + (stop - start) * fraction;
  }

  // ------------------------------------------------ 交互

  private baseColor(): number {
    return this.cellColor(this.selectedCol, this.selectedRow, this.buildRowSV(), this.buildGrayV());
  }

  /** 当前选中格的 HSV（上游 ColorPalette 里 `baseColor.toHsv()`） */
  private baseHsv(): HsvColor {
    return ColorHsv.toHsv(this.baseColor());
  }

  private emit(argb: number): void {
    const hsv: HsvColor = ColorHsv.toHsv(argb);
    this.lastAcceptedHsv = hsv;
    this.onColorChanged(argb);
  }

  /** pointToCell：把触点换算成行列（宽高按 onAreaChange 拿到的 vp 值） */
  private pointToCell(x: number, y: number): PaletteCell {
    const totalColumns: number = this.totalColumns();
    const width: number = this.widthVp <= 0 ? 1 : this.widthVp;
    const height: number = this.heightVp <= 0 ? 1 : this.heightVp;
    const cx: number = Math.min(Math.max(x, 0), width - 0.001);
    const cy: number = Math.min(Math.max(y, 0), height - 0.001);
    const col: number = ColorPalette.clamp(Math.floor((cx / width) * totalColumns), 0, totalColumns - 1);
    const row: number = ColorPalette.clamp(Math.floor((cy / height) * this.rows), 0, this.rows - 1);
    return new PaletteCell(row, col, 0);
  }

  private onPointer(x: number, y: number): void {
    const cell: PaletteCell = this.pointToCell(x, y);
    this.selectedRow = cell.row;
    this.selectedCol = cell.col;
    this.emit(ColorHsv.withAlpha(this.baseColor(), this.alpha));
  }

  private onAlphaChanged(alpha: number): void {
    this.alpha = alpha;
    this.emit(ColorHsv.withAlpha(this.baseColor(), alpha));
  }

  private paletteRows(): PaletteRow[] {
    const rowSV: RowSV[] = this.buildRowSV();
    const grayV: number[] = this.buildGrayV();
    const totalColumns: number = this.totalColumns();
    const result: PaletteRow[] = [];
    for (let row: number = 0; row < this.rows; row++) {
      const cells: PaletteCell[] = [];
      for (let col: number = 0; col < totalColumns; col++) {
        cells.push(new PaletteCell(row, col, this.cellColor(col, row, rowSV, grayV)));
      }
      result.push(new PaletteRow(cells));
    }
    return result;
  }

  /** 选中格中心的百分比位置（用于叠加指示器） */
  private indicatorLeftPercent(): string {
    const totalColumns: number = this.totalColumns();
    return ((this.selectedCol + 0.5) / totalColumns * 100).toFixed(3) + '%';
  }

  private indicatorTopPercent(): string {
    return ((this.selectedRow + 0.5) / this.rows * 100).toFixed(3) + '%';
  }

  @Builder
  cellBox(cell: PaletteCell) {
    Row()
      .layoutWeight(1)
      .height('100%')
      .backgroundColor(cell.argb)
  }

  build() {
    Column() {
      if (this.showPreview) {
        Row()
          .width('100%')
          .height(26)
          .backgroundColor(this.color)
          .borderRadius(13)
          .margin({ bottom: 12 })
      }

      // 色板：height 180（上游 PaletteCanvas.height(180.dp)）
      Stack({ alignContent: Alignment.TopStart }) {
        Column() {
          ForEach(this.paletteRows(), (row: PaletteRow, rowIndex: number) => {
            Row() {
              ForEach(row.cells, (cell: PaletteCell, colIndex: number) => {
                this.cellBox(cell)
              }, (cell: PaletteCell, colIndex: number) =>
                rowIndex.toString() + '-' + colIndex.toString() + '-' + cell.argb.toString())
            }
            .layoutWeight(1)
            .width('100%')
          }, (row: PaletteRow, rowIndex: number) => rowIndex.toString())
        }
        .width('100%')
        .height('100%')

        // 选中指示器：白环 6vp + 黑色 25% 辉光（上游 drawCircle(white, 6dp) + radial glow）
        Stack() {
          Circle()
            .width(this.indicatorRadius * 2)
            .height(this.indicatorRadius * 2)
            .fill('#40000000')
          Circle()
            .width(this.indicatorRadius * 2)
            .height(this.indicatorRadius * 2)
            .fill(Color.Transparent)
            .stroke(Color.White)
            .strokeWidth(6)
        }
        .position({ x: this.indicatorLeftPercent(), y: this.indicatorTopPercent() })
        .translate({ x: -this.indicatorRadius, y: -this.indicatorRadius })
      }
      .width('100%')
      .height(180)
      .borderRadius(this.cornerRadius)
      .clip(true)
      .onAreaChange((oldValue: Area, newValue: Area) => {
        this.widthVp = Number(newValue.width);
        this.heightVp = Number(newValue.height);
      })
      .onTouch((event: TouchEvent) => {
        if (event.touches.length === 0) {
          return;
        }
        const touch: TouchObject = event.touches[0];
        this.onPointer(touch.x, touch.y);
      })

      // 上游 HsvAlphaSlider(currentHue, currentSaturation, currentValue, currentAlpha, onAlphaChanged)
      HsvAlphaSlider({
        hue: this.baseHsv().hue,
        saturation: this.baseHsv().saturation,
        value: this.baseHsv().value,
        alpha: this.alpha,
        onAlphaChanged: (alpha: number) => {
          this.onAlphaChanged(alpha);
        }
      })
        .margin({ top: 12 })

    }
    .width('100%')
  }

}

/**
 * 通用颜色滑条（Miuix ColorSlider 的 ArkUI 复刻）。
 * Kotlin 源: .refs/miuix-ColorPicker.kt 第 1152-1296 行（Apache-2.0）
 *
 * 精确参数（这些不是估计值，是源码里的常量）：
 *   - indicatorSizeDp = 20dp（滑块直径）；
 *   - sliderHeightDp = 26dp，外形容器 clip 成胶囊（半径 = 高度的一半 = 13）；
 *   - 渐变 **不是铺满**：startX = halfSliderHeightPx = 13dp，endX = 宽度 - 13dp，两端 clamp
 *     （所以 0..13 与 宽度-13..宽度 两段是端点色的纯色带）；
 *   - 边框 0.5dp、灰色 10% 透明；
 *   - 滑块圆心行程：centerX = value*(宽度 - 26) + 13，左上角 = centerX - 10；
 *   - 触摸换算 handleSliderInteraction：half = 13，effectiveWidth = 宽度 - 26，
 *     x 先 clamp 到 [13, 宽度-13]，再 (x - 13)/effectiveWidth，最后 clamp 0..1；
 *   - 滑块外观：白色 6dp 圆环 + 黑色 25% 径向辉光（外扩 2dp）。
 *
 * ArkUI 差异：上游用 Canvas(drawWithCache) 画渐变与辉光；本端用两个 Canvas 分层
 * （棋盘底层 + 渐变层），滑块用 Circle 叠加——因为 ArkUI 的 linearGradient 不能指定 startX/endX 的
 * 内缩，必须走 Canvas 才能复刻「两端 clamp」。
 */
@Component
export struct ColorSlider {
  /** 0..1 */
  @Prop @Watch('onBrushChanged') value: number = 0;
  /** 渐变端点色（ARGB 整型，可多个；上游 drawBrushColors: List<Color>） */
  @Prop @Watch('onBrushChanged') brushColors: number[] = [0x00000000, 0xFF000000];
  /** 是否在滑条底下画棋盘（上游 Modifier.drawCheckerboard()，cell 3dp、#CCCCCC / #AAAAAA） */
  @Prop @Watch('onBrushChanged') checkerboard: boolean = false;
  onValueChanged: (value: number) => void = () => {};

  @State private widthVp: number = 0;
  @State private ready: boolean = false;

  private checkerSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private checkerCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.checkerSettings);
  private gradientSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private gradientCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.gradientSettings);

  private static readonly SLIDER_HEIGHT: number = 26;
  private static readonly INDICATOR_SIZE: number = 20;

  private onBrushChanged(): void {
    this.render();
  }

  /** ARGB → Canvas 可用的 rgba() 字符串 */
  private static toCss(argb: number): string {
    const a: number = ((argb >>> 24) & 0xFF) / 255;
    const r: number = (argb >>> 16) & 0xFF;
    const g: number = (argb >>> 8) & 0xFF;
    const b: number = argb & 0xFF;
    return 'rgba(' + r.toString() + ',' + g.toString() + ',' + b.toString() + ',' + a.toFixed(3) + ')';
  }

  private render(): void {
    if (!this.ready) {
      return;
    }
    // 棋盘层（只在 checkerboard 时画）
    const cw: number = this.checkerCtx.width;
    const ch: number = this.checkerCtx.height;
    if (cw > 0 && ch > 0) {
      this.checkerCtx.clearRect(0, 0, cw, ch);
      if (this.checkerboard) {
        const cell: number = 3;
        this.checkerCtx.fillStyle = '#CCCCCC';
        this.checkerCtx.fillRect(0, 0, cw, ch);
        this.checkerCtx.fillStyle = '#AAAAAA';
        let rowIndex: number = 0;
        for (let y: number = 0; y < ch; y = y + cell) {
          let colIndex: number = 0;
          for (let x: number = 0; x < cw; x = x + cell) {
            if ((rowIndex + colIndex) % 2 === 1) {
              this.checkerCtx.fillRect(x, y, cell, cell);
            }
            colIndex++;
          }
          rowIndex++;
        }
      }
    }
    // 渐变层
    const gw: number = this.gradientCtx.width;
    const gh: number = this.gradientCtx.height;
    if (gw > 0 && gh > 0) {
      this.gradientCtx.clearRect(0, 0, gw, gh);
      const half: number = gh / 2;
      const gradient: CanvasGradient = this.gradientCtx.createLinearGradient(half, 0, gw - half, 0);
      const colors: number[] = this.brushColors;
      const count: number = colors.length;
      for (let i: number = 0; i < count; i++) {
        gradient.addColorStop(count <= 1 ? 0 : i / (count - 1), ColorSlider.toCss(colors[i]));
      }
      this.gradientCtx.fillStyle = gradient;
      this.gradientCtx.fillRect(0, 0, gw, gh);
      // 边框 0.5dp 灰 10%
      this.gradientCtx.strokeStyle = 'rgba(128,128,128,0.1)';
      this.gradientCtx.lineWidth = 0.5;
      this.gradientCtx.strokeRect(0.25, 0.25, gw - 0.5, gh - 0.5);
    }
  }

  /** 上游 handleSliderInteraction */
  private static handleSliderInteraction(positionX: number, totalWidth: number, sliderSize: number): number {
    const halfSize: number = sliderSize / 2;
    const effectiveWidth: number = totalWidth - sliderSize;
    if (effectiveWidth <= 0) {
      return 0;
    }
    const constrainedX: number = Math.min(Math.max(positionX, halfSize), totalWidth - halfSize);
    const newPosition: number = (constrainedX - halfSize) / effectiveWidth;
    return Math.min(Math.max(newPosition, 0), 1);
  }

  private indicatorOffsetX(): number {
    const width: number = this.widthVp <= 0 ? 1 : this.widthVp;
    const effectiveWidth: number = width - ColorSlider.SLIDER_HEIGHT;
    const centerX: number = this.value * effectiveWidth + ColorSlider.SLIDER_HEIGHT / 2;
    return centerX - ColorSlider.INDICATOR_SIZE / 2;
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      // 棋盘底层（上游 drawCheckerboard 画在滑条底下）
      Canvas(this.checkerCtx)
        .width('100%')
        .height(ColorSlider.SLIDER_HEIGHT)
        .onReady(() => {
          this.ready = true;
          this.render();
        })

      // 渐变层
      Canvas(this.gradientCtx)
        .width('100%')
        .height(ColorSlider.SLIDER_HEIGHT)
        .onReady(() => {
          this.ready = true;
          this.render();
        })

      // 滑块（白色 6vp 圆环 + 黑色 25% 辉光）
      Stack() {
        Circle()
          .width(ColorSlider.INDICATOR_SIZE)
          .height(ColorSlider.INDICATOR_SIZE)
          .fill('#40000000')
        Circle()
          .width(ColorSlider.INDICATOR_SIZE)
          .height(ColorSlider.INDICATOR_SIZE)
          .fill(Color.Transparent)
          .stroke(Color.White)
          .strokeWidth(6)
      }
      .width(ColorSlider.INDICATOR_SIZE)
      .height(ColorSlider.INDICATOR_SIZE)
      .offset({ x: this.indicatorOffsetX(), y: 0 })
    }
    .width('100%')
    .height(ColorSlider.SLIDER_HEIGHT)
    .borderRadius(ColorSlider.SLIDER_HEIGHT / 2)
    .clip(true)
    .onAreaChange((oldValue: Area, newValue: Area) => {
      this.widthVp = Number(newValue.width);
    })
    .onTouch((event: TouchEvent) => {
      if (event.touches.length === 0) {
        return;
      }
      const width: number = this.widthVp <= 0 ? 1 : this.widthVp;
      const value: number = ColorSlider.handleSliderInteraction(event.touches[0].x, width,
        ColorSlider.SLIDER_HEIGHT);
      this.onValueChanged(value);
    })
  }
}

/**
 * HSV + Alpha 滑条。
 * Kotlin 源: .refs/miuix-ColorPicker.kt 第 344-367 行（HsvAlphaSlider）
 *
 * 上游本体非常薄：把 (h,s,v) 换成 baseColor，取 [baseColor(alpha=0), baseColor(alpha=1)] 两个端点色，
 * 交给通用 ColorSlider，并挂 Modifier.drawCheckerboard()。没有任何 HSV 渐变逻辑——本端照此实现。
 */
@Component
export struct HsvAlphaSlider {
  @Prop hue: number = 0;
  @Prop saturation: number = 0;
  @Prop value: number = 0;
  @Prop alpha: number = 1;
  onAlphaChanged: (alpha: number) => void = () => {};

  private baseColor(): number {
    return ColorHsv.toArgb(this.hue, this.saturation, this.value, 1);
  }

  build() {
    ColorSlider({
      value: this.alpha,
      brushColors: [ColorHsv.withAlpha(this.baseColor(), 0), ColorHsv.withAlpha(this.baseColor(), 1)],
      checkerboard: true,
      onValueChanged: (alpha: number) => {
        this.onAlphaChanged(alpha);
      }
    })
  }
}
