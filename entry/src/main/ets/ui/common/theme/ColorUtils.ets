/**
 * ColorUtils —— 颜色字符串/整数换算的**唯一**实现（ui/common 提供给全仓）。
 *
 * 为什么有这一层（2026-12-03 实测，四处私有实现）：
 *   1) ui/theme/ColorPickerSheet.ets:36-72  ColorHex.format/normalize/parse（parse 非法返 null）
 *   2) ui/book/readaloud/cast/CastCapsuleStyleScreen.ets:126-176  CapsuleColor.hexValid/argb（非法返 0 = 清空）
 *   3) view/ReaderView.ets:77-95  withAlpha(string, alpha)（支持 #RGB 缩写，非 hex 原样返回）
 *   4) ui/theme/ColorPalette.ets:105  ColorHsv.withAlpha(argb, alpha)（整数版，属 HSV 数据面，**保留在原位**）
 *
 * 收敛口径（裁决 ⑤，2026-12-03）：
 *   - 只保留一个解析出口 parseArgb(hex): number | null，非法返 null；**不提供** parseArgbOrClear。
 *     需要「非法即清空（0）」的调用点自己写 `ColorUtils.parseArgb(x) ?? 0`，一行、意图清楚。
 *   - 上述 1)、2)、3) 三处私有实现随各自屏幕迁移同批删除（1)、2) 在 B1b，3) 在 B3）；
 *     本文件落地时它们仍在，但**不得**再新增第二份（门禁 M5 vendoredHelpers 守）。
 *   - 4) 是 HSV 类的成员方法，语义是「整数 ARGB 调 alpha」，与本文件的 withAlpha(argb, alpha) 重叠：
 *     迁移时改调本文件并删掉 HSV 那份；HSV 的 toArgb 仍留在主题数据面。
 *
 * 不依赖 ArkUI：纯函数，可被数据面、渲染核心、UI 任一侧引用（避免 view/ ↔ ui/ 的方向倒挂）。
 */

/** 允许的十六进制字符（小写也收，上游 AppTextField 的校验只收大写，normalize 会先转大写） */
const HEX_CHARS: string = '0123456789ABCDEF';

export class ColorUtils {
  /**
   * 规整输入：trim + 转大写 + 只保留第一个 '#'（上游 normalizeHexInput 逐字对应）。
   * ColorPickerSheet.ets:44-51 的原实现。
   */
  static normalize(input: string): string {
    const trimmed: string = input.trim().toUpperCase();
    if (trimmed.charAt(0) === '#') {
      return '#' + trimmed.substring(1).split('#').join('');
    }
    return trimmed;
  }

  /**
   * '#RRGGBB' / '#AARRGGBB' -> ARGB 整数；6 位补 FF 不透明。
   * 长度不是 6/8 或含非十六进制字符 -> **null**（裁决 ⑤：唯一非法出口）。
   * ColorPickerSheet.ets:53-71 的原实现（上游 parseHexColor）。
   */
  static parseArgb(input: string): number | null {
    let hex: string = input.trim();
    if (hex.charAt(0) === '#') {
      hex = hex.substring(1);
    }
    if (hex.length !== 6 && hex.length !== 8) {
      return null;
    }
    for (let i: number = 0; i < hex.length; i++) {
      if (HEX_CHARS.indexOf(hex.charAt(i).toUpperCase()) < 0) {
        return null;
      }
    }
    const argb: string = hex.length === 6 ? 'FF' + hex : hex;
    return Number.parseInt(argb, 16) | 0;
  }

  /** ARGB 整数 -> '#AARRGGBB'（大写、左补 0 到 8 位）。ColorPickerSheet.ets:37-42 的原实现（上游 asHexColorString） */
  static toHex(argb: number): string {
    const hex: string = (argb >>> 0).toString(16).toUpperCase();
    const padded: string = hex.length < 8 ? '0'.repeat(8 - hex.length) + hex : hex;
    return '#' + padded;
  }

  /** 整数 ARGB 的整体不透明度：alpha 0..1，越界夹取（ColorPalette.ets:105 的等价实现） */
  static withAlpha(argb: number, alpha: number): number {
    const clamped: number = Math.max(0, Math.min(1, alpha));
    const a: number = Math.round(clamped * 255);
    return ((a << 24) | (argb & 0x00FFFFFF)) | 0;
  }

  /**
   * 字符串颜色加不透明度：'#RGB' 先展开成 6 位，再写 alpha；输出 '#AARRGGBB'。
   * 非 '#' 开头、长度非法 -> 原样返回（宁可保持原色，也不凭空造一个 ArkUI 不认的串）。
   * view/ReaderView.ets:73-95 的原实现。
   */
  static applyAlphaHex(color: string, alpha: number): string {
    if (color.length === 0 || color.charAt(0) !== '#') {
      return color;
    }
    let hex: string = color.substring(1);
    if (hex.length === 3) {
      hex = hex.charAt(0) + hex.charAt(0) + hex.charAt(1) + hex.charAt(1) + hex.charAt(2) + hex.charAt(2);
    }
    if (hex.length !== 6 && hex.length !== 8) {
      return color;
    }
    const rgb: string = hex.length === 8 ? hex.substring(2) : hex;
    const head: string = Math.round(Math.max(0, Math.min(1, alpha)) * 255).toString(16).toUpperCase();
    const padded: string = head.length < 2 ? '0' + head : head;
    return '#' + padded + rgb;
  }
}
