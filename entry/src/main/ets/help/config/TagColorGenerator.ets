/**
 * 上游：app/src/main/java/io/legado/app/help/config/TagColorGenerator.kt（33 行）
 *
 * 标签配色生成：把基础色转 HSL，按 8 个色相偏移（0/45/90/135/180/225/270/315）生成文本色与背景色。
 *
 * 平台边界（平台替身，档 4；详见 cases/help-h1-basics/README.md 与 docs/known-deviations.md）：
 *  - androidx.compose.ui.graphics.Color → 本端以 ARGB 32 位整数（有符号，同 Kotlin Int.toArgb()）承载；
 *  - androidx.core.graphics.ColorUtils.colorToHSL → 本端 colorToHsl（RGBToHSL 算法与 AOSP ColorUtils 一致）；
 *  - Color.hsl(h, s, l).toArgb() → 本端 hslToArgb（Compose hslToRgbComponent + sRGB 打包公式一致）；
 *  - Kotlin Float 是 IEEE-754 float32，本端 number 是 float64：每个 float 运算位点用 Math.fround 复现 float32 舍入，
 *    否则 HSL 往返后的通道舍入可能与 golden 差 1。
 *  - 上游 TagColorPair 定义在 ui/config/themeConfig/ThemeConfig.kt（本仓 UI 侧未移植），这里先同文件承载
 *    （字段名 textColor/bgColor 与默认值一致），待 ThemeConfig 落地后改引。
 */

/** 上游 ui/config/themeConfig/ThemeConfig.kt 的 data class TagColorPair(textColor: Int = 0, bgColor: Int = 0) */
export class TagColorPair {
  readonly textColor: number;
  readonly bgColor: number;

  constructor(textColor: number = 0, bgColor: number = 0) {
    this.textColor = textColor;
    this.bgColor = bgColor;
  }
}

const HUE_OFFSETS: number[] = [0, 45, 90, 135, 180, 225, 270, 315];

function clamp(value: number, low: number, high: number): number {
  if (value < low) {
    return low;
  }
  if (value > high) {
    return high;
  }
  return value;
}

/** 上游 androidx.core.graphics.ColorUtils.colorToHSL（RGBToHSL，alpha 忽略），float32 逐运算复现。 */
function colorToHsl(argb: number): number[] {
  const r: number = Math.fround(((argb >> 16) & 0xFF) / 255);
  const g: number = Math.fround(((argb >> 8) & 0xFF) / 255);
  const b: number = Math.fround((argb & 0xFF) / 255);

  const max: number = Math.max(r, Math.max(g, b));
  const min: number = Math.min(r, Math.min(g, b));
  const delta: number = Math.fround(max - min);

  let h: number = 0;
  let s: number = 0;
  const l: number = Math.fround(Math.fround(max + min) / 2);
  if (max === min) {
    h = 0;
    s = 0;
  } else {
    if (max === r) {
      h = Math.fround(Math.fround(Math.fround(g - b) / delta) % 6);
    } else if (max === g) {
      h = Math.fround(Math.fround(Math.fround(b - r) / delta) + 2);
    } else {
      h = Math.fround(Math.fround(Math.fround(r - g) / delta) + 4);
    }
    const denom: number = Math.fround(1 - Math.abs(Math.fround(Math.fround(2 * l) - 1)));
    s = Math.fround(delta / denom);
  }
  h = Math.fround(Math.fround(h * 60) % 360);
  if (h < 0) {
    h = Math.fround(h + 360);
  }
  return [clamp(h, 0, 360), clamp(s, 0, 1), clamp(l, 0, 1)];
}

/** 上游 Compose Color.kt：hslToRgbComponent(n, h, s, l)，float32 逐运算复现。 */
function hslToRgbComponent(n: number, h: number, s: number, l: number): number {
  const k: number = Math.fround(Math.fround(n + Math.fround(h / 30)) % 12);
  const a: number = Math.fround(s * Math.min(l, Math.fround(1 - l)));
  const inner: number = Math.min(Math.fround(k - 3), Math.min(Math.fround(9 - k), 1));
  const outer: number = Math.max(-1, inner);
  return Math.fround(l - Math.fround(a * outer));
}

/** 上游 Compose Color(red, green, blue, alpha, colorSpace=Srgb)：coerceIn(0,1) * 255f + 0.5f 后 toInt。 */
function channelByte(component: number): number {
  const clamped: number = component < 0 ? 0 : (component > 1 ? 1 : component);
  return Math.trunc(Math.fround(Math.fround(clamped * 255) + 0.5));
}

/** 上游 Color.hsl(h, s, l).toArgb()（alpha 默认 1f，sRGB 打包为有符号 32 位 ARGB）。 */
function hslToArgb(h: number, s: number, l: number): number {
  const r: number = channelByte(hslToRgbComponent(0, h, s, l));
  const g: number = channelByte(hslToRgbComponent(8, h, s, l));
  const b: number = channelByte(hslToRgbComponent(4, h, s, l));
  return ((255 << 24) | (r << 16) | (g << 8) | b) | 0;
}

export class TagColorGenerator {
  /** 上游 fun generateTagColors(baseColor: Color): List<TagColorPair>；baseColor 为本端 ARGB 32 位整数。 */
  static generateTagColors(baseColor: number): TagColorPair[] {
    const baseHsl: number[] = colorToHsl(baseColor);
    const baseHue: number = baseHsl[0];
    const result: TagColorPair[] = [];
    for (let i: number = 0; i < HUE_OFFSETS.length; i++) {
      const offset: number = HUE_OFFSETS[i];
      const newHue: number = Math.fround(Math.fround(baseHue + offset) % 360);
      const textColor: number = hslToArgb(newHue, Math.fround(0.75), Math.fround(0.45));
      const bgColor: number = hslToArgb(newHue, Math.fround(0.35), Math.fround(0.90));
      result.push(new TagColorPair(textColor, bgColor));
    }
    return result;
  }
}
