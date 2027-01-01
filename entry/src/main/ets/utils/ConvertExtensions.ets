/**
 * 上游 utils/ConvertExtensions.kt（130 行）1:1 落地：`object ConvertUtils` 的纯转换段 +
 * Int.hexString 扩展。
 *
 * 已转函数（golden 覆盖）：GB/MB/KB、toInt(Any)、toInt(ByteArray)→toIntFromBytes、
 *   toFloat(Any)、toString(Array<Any>, tag)、formatFileSize、toString(InputStream, charset)→
 *   toStringFromStream、Int.hexString→hexString。
 * 未转写（B 档平台段，按步 11b 记入 README「转写面」）：toBitmap / toDrawable（android.graphics
 *   Bitmap/Drawable/Resources 无同步等价物）、Int.dpToPx / Int.spToPx / Float.dpToPx / Float.spToPx
 *   （android.util.TypedValue + Resources.displayMetrics）。
 *
 * 平台边界（档 4 替身）：
 *  - java.lang.Integer.parseInt / Float.parseFloat → 本文件 parseIntStrict / parseFloatStrict
 *    （严格十进制/符号/32 位范围；Float 按 Math.fround 复刻 float32 舍入，含 NaN/Infinity/hex float）；
 *  - java.text.DecimalFormat("#.##") → formatHash2（HALF_EVEN，定义域同既有 service/localBook/import/Utils 实现）；
 *  - java.io.BufferedReader(InputStreamReader(is, charset)) → InputStream 结构化接口 + Charsets 解码 +
 *    readLine 语义（\n / \r / \r\n 分行，逐行追加 '\n'；UTF-8 之外编码走 Charsets.forName）。
 *  - java.lang.StringBuilder.append(Any) → String(obj)；toInt(Any)/toFloat(Any) 的数值入参按 ArkTS
 *    number 的整数/小数文本（Int 语义；Double 尾 .0 的文本差异见 README 失效范围）。
 */
import { forName } from './Charsets';
import type { InputStream } from './InputStreamExtensions';

/** Kotlin trim：去掉两端 <= U+0020 的字符（Java String.trim 语义） */
function trimAscii(value: string): string {
  let start: number = 0;
  let end: number = value.length;
  while (start < end && value.charCodeAt(start) <= 0x20) {
    start++;
  }
  while (end > start && value.charCodeAt(end - 1) <= 0x20) {
    end--;
  }
  return value.substring(start, end);
}

function stringify(value: Object): string {
  if (typeof value === 'string') {
    return value as string;
  }
  return String(value);
}

/** java.lang.Integer.parseInt 的等价物：严格十进制 + 可选符号 + int32 范围；失败抛错 */
function parseIntStrict(text: string): number {
  const matched: RegExpExecArray | null = new RegExp('^([+-]?)([0-9]+)$').exec(text);
  if (matched === null) {
    throw new Error('NumberFormatException: ' + text);
  }
  const magnitude: number = Number(matched[2]);
  const signed: number = matched[1] === '-' ? -magnitude : magnitude;
  if (signed > 2147483647 || signed < -2147483648) {
    throw new Error('NumberFormatException: out of int range');
  }
  return signed;
}

/** java.lang.Float.parseFloat 的等价物：失败返回 -1f（上游 runCatching.getOrDefault(-1f)） */
function parseFloatStrict(text: string): number {
  const s: string = trimAscii(text);
  if (s === 'NaN') {
    return NaN;
  }
  if (s === 'Infinity' || s === '+Infinity') {
    return Infinity;
  }
  if (s === '-Infinity') {
    return -Infinity;
  }
  const hex: RegExpExecArray | null =
    new RegExp('^([+-]?)0[xX]([0-9a-fA-F]+(?:\\.[0-9a-fA-F]*)?|\\.[0-9a-fA-F]+)[pP]([+-]?[0-9]+)[fFdD]?$').exec(s);
  if (hex !== null) {
    const mantissa: string = hex[2];
    const dot: number = mantissa.indexOf('.');
    const intPart: string = dot >= 0 ? mantissa.substring(0, dot) : mantissa;
    const fracPart: string = dot >= 0 ? mantissa.substring(dot + 1) : '';
    let value: number = intPart.length > 0 ? parseInt(intPart, 16) : 0;
    let scale: number = 1;
    for (let i: number = 0; i < fracPart.length; i++) {
      scale *= 16;
      value += parseInt(fracPart.charAt(i), 16) / scale;
    }
    value = value * Math.pow(2, Number(hex[3]));
    if (hex[1] === '-') {
      value = -value;
    }
    return Math.fround(value);
  }
  const dec: RegExpExecArray | null =
    new RegExp('^([+-]?(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?)[fFdD]?$').exec(s);
  if (dec === null) {
    throw new Error('NumberFormatException: ' + text);
  }
  return Math.fround(Number(dec[1]));
}

/**
 * DecimalFormat("#.##")：最少 0 位、最多 2 位小数，HALF_EVEN（Java 默认 RoundingMode）。
 * 定义域与 golden 一致：x = 字节数 / 1024^digitGroups，量级 < 2^40，x*100 在 double 内可精确表示。
 */
function formatHash2(x: number): string {
  if (x === 0) {
    return '0';
  }
  const negative: boolean = x < 0;
  const value: number = negative ? -x : x;
  const scaled: number = value * 100;
  const floorValue: number = Math.floor(scaled);
  const fraction: number = scaled - floorValue;
  let rounded: number;
  if (fraction > 0.5) {
    rounded = floorValue + 1;
  } else if (fraction < 0.5) {
    rounded = floorValue;
  } else {
    rounded = floorValue % 2 === 0 ? floorValue : floorValue + 1;
  }
  const intPart: number = Math.floor(rounded / 100);
  const fracPart: number = rounded % 100;
  let text: string = String(intPart);
  if (fracPart !== 0) {
    let frac: string = fracPart < 10 ? '0' + String(fracPart) : String(fracPart);
    while (frac.length > 0 && frac.charAt(frac.length - 1) === '0') {
      frac = frac.substring(0, frac.length - 1);
    }
    text = text + '.' + frac;
  }
  return negative ? '-' + text : text;
}

/** 上游 object ConvertUtils（ArkTS 用 class + static 保持同名调用形式） */
export class ConvertUtils {
  static readonly GB: number = 1073741824;
  static readonly MB: number = 1048576;
  static readonly KB: number = 1024;

  /** 上游 fun toInt(obj: Any): Int（Integer.parseInt(obj.toString())，失败 -1） */
  static toInt(obj: Object): number {
    try {
      return parseIntStrict(stringify(obj));
    } catch (err) {
      return -1;
    }
  }

  /** 上游 fun toInt(bytes: ByteArray): Int（小端累加，Int 32 位回绕；ArkTS 重载拆名） */
  static toIntFromBytes(bytes: Uint8Array): number {
    let result: number = 0;
    for (let i: number = 0; i < bytes.length; i++) {
      result = (result + ((bytes[i] & 0xff) << (8 * i))) | 0;
    }
    return result;
  }

  /** 上游 fun toFloat(obj: Any): Float（Float.parseFloat(obj.toString())，失败 -1f） */
  static toFloat(obj: Object): number {
    try {
      return parseFloatStrict(stringify(obj));
    } catch (err) {
      return -1;
    }
  }

  /** 上游 fun toString(objects: Array<Any>, tag: String): String（逐项 append 后再 append tag） */
  static toString(objects: Object[], tag: string): string {
    let out: string = '';
    for (let i: number = 0; i < objects.length; i++) {
      out += String(objects[i]);
      out += tag;
    }
    return out;
  }

  /** 上游 fun formatFileSize(length: Long): String */
  static formatFileSize(length: number): string {
    if (length <= 0) {
      return '0';
    }
    const units: string[] = ['b', 'kb', 'M', 'G', 'T'];
    const digitGroups: number = Math.trunc(Math.log10(length) / Math.log10(1024.0));
    return formatHash2(length / Math.pow(1024.0, digitGroups)) + ' ' + units[digitGroups];
  }

  /** 上游 fun toString(is: InputStream, charset: String = "utf-8"): String（ArkTS 重载拆名） */
  static toStringFromStream(input: InputStream, charset: string = 'utf-8'): string {
    let out: string = '';
    try {
      const chunks: Uint8Array[] = [];
      let total: number = 0;
      const buffer: Uint8Array = new Uint8Array(8192);
      while (true) {
        const n: number = input.read(buffer, 0, buffer.length);
        if (n < 0) {
          break;
        }
        if (n === 0) {
          continue;
        }
        const copy: Uint8Array = new Uint8Array(n);
        copy.set(buffer.subarray(0, n));
        chunks.push(copy);
        total += n;
      }
      const all: Uint8Array = new Uint8Array(total);
      let offset: number = 0;
      for (let i: number = 0; i < chunks.length; i++) {
        all.set(chunks[i], offset);
        offset += chunks[i].length;
      }
      const decoded: string = forName(charset).decode(all);
      // BufferedReader.readLine：\n / \r / \r\n 分行，每读到一行就 append(line).append('\n')
      let lineStart: number = 0;
      let i: number = 0;
      while (i < decoded.length) {
        const code: number = decoded.charCodeAt(i);
        if (code === 0x0a || code === 0x0d) {
          out += decoded.substring(lineStart, i) + '\n';
          if (code === 0x0d && i + 1 < decoded.length && decoded.charCodeAt(i + 1) === 0x0a) {
            i++;
          }
          i++;
          lineStart = i;
        } else {
          i++;
        }
      }
      if (lineStart < decoded.length) {
        out += decoded.substring(lineStart) + '\n';
      }
      input.close();
    } catch (err) {
      // 上游 runCatching 吞掉 IOException/编码错误，返回已拼接内容
    }
    return out;
  }
}

/** 上游 val Int.hexString: String get() = Integer.toHexString(this)（小写、负数 8 位补码） */
export function hexString(value: number): string {
  return (value >>> 0).toString(16);
}
