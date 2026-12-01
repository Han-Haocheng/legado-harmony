import { ColorHsv, ColorPalette } from './ColorPalette';
import { HosColors } from './HosTokens';
import { LegadoTypography } from './Typography';

/**
 * 颜色选择器（底部弹层）。
 * Kotlin 源: ui/widget/components/dialog/ColorPickerSheet.kt（182 行）+ 其依赖的
 *            miuix-core ColorPalette（本仓库快照 .refs/miuix-ColorPalette.kt，Apache-2.0）
 *
 * **逐行照抄的部分**：
 *   - 打开时用 initialColor 重置当前色与色值输入、清错误态（上游 LaunchedEffect(show, initialColor)）；
 *   - 顶栏：左「重置」→ 透明 #00000000；右「保存」→ 仅色值可解析且无错误时可用；
 *     保存动作是 **先 onColorSelected(argb) 再 onDismiss()**（与上游同序）；
 *   - 主体顺序：色板（rows = 8 / hueColumns = 12 / includeGrayColumn 默认 true / showPreview = false）
 *     + Spacer(32) +（40 预览方块 + 色值输入框）；
 *   - 色值三条工具函数与上游逐字一致（ColorHex.format / normalize / parse：6 位补 FF、8 位直用、非法即错误态）；
 *   - 色板本体已改为逐行对照 miuix 0.9.4（见 ColorPalette.ets 文件头），不再是重建。
 *
 * 色板与滑条现在**全部逐行对照**：ColorPalette.kt（.refs/miuix-ColorPalette.kt）+ ColorPicker.kt 里的
 * `HsvAlphaSlider` / `ColorSlider`（.refs/miuix-ColorPicker.kt，第 344-367 / 1152-1296 行），不再有重建件。
 *
 * **上游用的是哪个取色器（已核对）**：legado 的 ColorPickerSheet 用的是 Miuix `ColorPalette`（HSV 网格），
 * **不是** `OkHsvColorPicker`（OkHSV）。证据：ColorPickerSheet.kt 第 45 行 import
 * `top.yukonga.miuix.kmp.basic.ColorPalette`；全仓 `app/src/main/java` 里 `OkHsv` 命中数为 0；
 * Miuix 的 `OkHsvColorPicker` 只被它自己的 `ColorPicker(colorSpace = ColorSpace.HSV 默认)` 在 OKHSV 分支使用，
 * 与 legado 无关。
 *
 * **ArkUI 差异**：Miuix 的 `squircleBackground` / `squircleClip`（圆角方形）→ 普通 borderRadius；
 * 细节见 ColorPalette.ets 文件头的差异表。
 *
 * 依赖方向：本文件不引用 ui/config（避免 theme ↔ config 循环），配色由调用方以 props 传入；
 * 不给就落 Material 3 基线浅色值。
 */

/** 色值工具：与上游 ColorPickerSheet.kt 三个扩展函数逐字对应 */
export class ColorHex {
  /** 上游 asHexColorString：'#' + 大写十六进制、左补 0 到 8 位 */
  static format(argb: number): string {
    const hex: string = (argb >>> 0).toString(16).toUpperCase();
    const padded: string = hex.length < 8 ? '0'.repeat(8 - hex.length) + hex : hex;
    return '#' + padded;
  }

  /** 上游 normalizeHexInput：trim + 大写 + 保证单个 '#' */
  static normalize(input: string): string {
    const trimmed: string = input.trim().toUpperCase();
    if (trimmed.charAt(0) === '#') {
      return '#' + trimmed.substring(1).split('#').join('');
    }
    return trimmed;
  }

  /** 上游 parseHexColor：6 位补 FF / 8 位直接用；长度或字符非法返回 null */
  static parse(input: string): number | null {
    let hex: string = input.trim();
    if (hex.charAt(0) === '#') {
      hex = hex.substring(1);
    }
    if (hex.length !== 6 && hex.length !== 8) {
      return null;
    }
    for (let i: number = 0; i < hex.length; i++) {
      const c: string = hex.charAt(i);
      const isHexChar: boolean = (c >= '0' && c <= '9') || (c >= 'A' && c <= 'F') || (c >= 'a' && c <= 'f');
      if (!isHexChar) {
        return null;
      }
    }
    const argb: string = hex.length === 6 ? 'FF' + hex : hex;
    return Number.parseInt(argb, 16) | 0;
  }
}

const TYPO: LegadoTypography = LegadoTypography.material3();

@Component
export struct ColorPickerSheet {
  /** 是否显示（父组件控制；隐藏不销毁，下次打开按 initialColor 重置） */
  @Prop show: boolean = false;
  /** 初始色：ARGB 整型（与上游 ColorPickerSheet.initialColor 同名同义） */
  @Prop initialColor: number = 0xFF000000;
  onDismiss: () => void = () => {};
  /** 保存：回调 ARGB 整型，随后 onDismiss */
  onColorSelected: (argb: number) => void = () => {};

  /**
   * 配色由调用方传入（本文件不跨域依赖 ui/config）；缺省 = 系统令牌（与全应用同一套 $r('sys.color.*')，
   * 深浅色自动切换；不再写 Material 3 基线 hex）。
   */
  @Prop surfaceColor: ResourceColor = $r('sys.color.ohos_id_color_dialog_bg');
  @Prop onSurfaceColor: ResourceColor = $r('sys.color.ohos_id_color_text_primary');
  @Prop accentColor: ResourceColor = $r('sys.color.ohos_id_color_emphasize');
  @Prop containerColor: ResourceColor = $r('sys.color.ohos_id_color_card_bg');
  @Prop outlineVariantColor: ResourceColor = $r('sys.color.ohos_id_color_list_separator');
  @Prop errorColor: ResourceColor = $r('sys.color.ohos_id_color_warning');

  @State private currentColor: number = 0xFF000000;
  @State private hexInput: string = '#FF000000';
  @State private hexError: boolean = false;

  aboutToAppear(): void {
    this.resetFromInitial();
  }

  /** 上游 LaunchedEffect(show, initialColor)：打开时重置 */
  private resetFromInitial(): void {
    this.currentColor = this.initialColor;
    this.hexInput = ColorHex.format(this.initialColor);
    this.hexError = false;
  }

  private onHexChanged(value: string): void {
    const normalized: string = ColorHex.normalize(value);
    this.hexInput = normalized;
    const parsed: number | null = ColorHex.parse(normalized);
    if (parsed !== null) {
      this.currentColor = parsed;
      this.hexError = false;
    } else {
      this.hexError = normalized.length > 0;
    }
  }

  /** 色板/滑条回传（可能是带 alpha 的 ARGB） */
  private onPaletteColor(argb: number): void {
    this.currentColor = argb;
    this.hexInput = ColorHex.format(argb);
    this.hexError = false;
  }

  /** 上游顶栏「重置」：置透明 */
  private resetToTransparent(): void {
    this.currentColor = 0x00000000;
    this.hexInput = '#00000000';
    this.hexError = false;
  }

  /** 上游顶栏「保存」：先回调再关闭 */
  private save(): void {
    const parsed: number | null = ColorHex.parse(ColorHex.normalize(this.hexInput));
    if (parsed === null || this.hexError) {
      return;
    }
    this.onColorSelected(this.currentColor);
    this.onDismiss();
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.show) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(HosColors.maskLight)
          .onClick(() => {
            this.onDismiss();
          })

        Column() {
          Row() {
            Text('重置')
              .fontSize(TYPO.labelLarge.fontSize)
              .fontColor(this.accentColor)
              .height(44)
              .padding({ left: 16, right: 16 })
              .onClick(() => {
                this.resetToTransparent();
              })
            Text('选择颜色')
              .fontSize(TYPO.titleMedium.fontSize)
              .fontWeight(500)
              .fontColor(this.onSurfaceColor)
              .layoutWeight(1)
              .textAlign(TextAlign.Center)
            Text('保存')
              .fontSize(TYPO.labelLarge.fontSize)
              .fontColor(this.hexError ? this.outlineVariantColor : this.accentColor)
              .height(44)
              .padding({ left: 16, right: 16 })
              .onClick(() => {
                this.save();
              })
          }
          .width('100%')
          .height(56)
          .alignItems(VerticalAlign.Center)

          Scroll() {
            Column() {
              // 上游 ColorPalette(rows = 8, hueColumns = 12, showPreview = false)
              ColorPalette({
                color: this.currentColor,
                rows: 8,
                hueColumns: 12,
                includeGrayColumn: true,
                showPreview: false,
                cornerRadius: 16,
                indicatorRadius: 10,
                onColorChanged: (argb: number) => {
                  this.onPaletteColor(argb);
                }
              })
                .padding({ left: 16, right: 16 })

              // 上游 Spacer(32.dp)
              Row()
                .height(32)

              Row() {
                Row()
                  .width(40)
                  .height(40)
                  .backgroundColor(this.currentColor)
                  .borderRadius(8)
                  .border({ width: 1, color: this.outlineVariantColor, radius: 8 })
                TextInput({ text: this.hexInput })
                  .layoutWeight(1)
                  .height(44)
                  .fontSize(TYPO.bodyMedium.fontSize)
                  .margin({ left: 12 })
                  .backgroundColor(this.containerColor)
                  .borderRadius(8)
                  .border({
                    width: this.hexError ? 1 : 0,
                    color: this.hexError ? this.errorColor : this.containerColor
                  })
                  .onChange((value: string) => {
                    this.onHexChanged(value);
                  })
              }
              .width('100%')
              .padding({ left: 16, right: 16 })
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .padding({ top: 8, bottom: 24 })
          }
          .width('100%')
          .constraintSize({ maxHeight: '70%' })
          .scrollBar(BarState.Off)
        }
        .width('100%')
        .backgroundColor(this.surfaceColor)
        .borderRadius({ topLeft: 20, topRight: 20 })
      }
    }
    .width('100%')
    .height('100%')
  }
}
