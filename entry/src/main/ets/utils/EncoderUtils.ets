/**
 * 上游 utils/EncoderUtils.kt（51 行）1:1 落地：escape + Base64 编解码。
 *
 * 上游方法（@JvmOverloads 默认值逐项保留）：
 *   escape(src)                                        → escape
 *   base64Decode(str, flags = Base64.DEFAULT)          → base64Decode
 *   base64Encode(str, flags = Base64.NO_WRAP)          → base64EncodeText
 *   base64Encode(bytes, flags = Base64.NO_WRAP)        → base64Encode
 *   base64DecodeToByteArray(str, flags = Base64.DEFAULT) → base64DecodeToByteArray
 * ArkTS 无同名重载：字符串版改名 base64EncodeText（上游 base64Encode(String, Int)），字节版保留 base64Encode。
 *
 * 平台边界（档 4 替身）：android.util.Base64 在鸿蒙无同名类，这里按 Android flags 语义做纯逻辑实现：
 *  - DEFAULT=0 / NO_PADDING=1 / NO_WRAP=2 / CRLF=4 / URL_SAFE=8；
 *  - 编码默认每 76 字符换行（CRLF 决定 \r\n 或 \n），NO_WRAP 不换行；
 *  - 解码忽略空格/制表/CR/LF，按 4 字符对齐要求 '=' 结尾，非法字符抛 IllegalArgumentException。
 * 替身可证范围：本文件全部编解码走此实现，并与 golden 的 android.util.Base64 替身逐项对拍；
 * 替身失效范围：真实 Android 解码器对非字母表字符/缺填充/超长换行行的宽容边界未逐字符对拍。
 * UTF-8 编码/解码复用 utils/Charsets.ets 的 canonical。
 */
import { utf8Encode, forName } from './Charsets';

export const BASE64_DEFAULT: number = 0;
export const BASE64_NO_PADDING: number = 1;
export const BASE64_NO_WRAP: number = 2;
export const BASE64_CRLF: number = 4;
export const BASE64_URL_SAFE: number = 8;

const STANDARD_ALPHABET: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
const URL_SAFE_ALPHABET: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
const BASE64_WRAP_WIDTH: number = 76;

export class EncoderUtils {
  /** 上游 EncoderUtils.escape：字母数字原样，其它按 UTF-16 code unit 转 %xx / %uXXXX（小写十六进制）。 */
  static escape(src: string): string {
    let tmp: string = '';
    for (let i: number = 0; i < src.length; i++) {
      const charCode: number = src.charCodeAt(i);
      if ((charCode >= 48 && charCode <= 57) || (charCode >= 65 && charCode <= 90) ||
        (charCode >= 97 && charCode <= 122)) {
        tmp += src.charAt(i);
        continue;
      }
      let prefix: string;
      if (charCode < 16) {
        prefix = '%0';
      } else if (charCode < 256) {
        prefix = '%';
      } else {
        prefix = '%u';
      }
      tmp += prefix + charCode.toString(16);
    }
    return tmp;
  }

  /** 上游 base64Decode(str, flags = DEFAULT)：按 UTF-8 把解码字节转回字符串。 */
  static base64Decode(str: string, flags: number = BASE64_DEFAULT): string {
    const bytes: Uint8Array = EncoderUtils.base64DecodeToByteArray(str, flags);
    return forName('UTF-8').decode(bytes);
  }

  /** 上游 base64Encode(str, flags = NO_WRAP)：先 UTF-8 取字节再编码。 */
  static base64EncodeText(str: string, flags: number = BASE64_NO_WRAP): string {
    return EncoderUtils.base64Encode(utf8Encode(str), flags);
  }

  /** 上游 base64Encode(bytes, flags = NO_WRAP)。 */
  static base64Encode(bytes: Uint8Array, flags: number = BASE64_NO_WRAP): string {
    const alphabet: string = (flags & BASE64_URL_SAFE) !== 0 ? URL_SAFE_ALPHABET : STANDARD_ALPHABET;
    const noPadding: boolean = (flags & BASE64_NO_PADDING) !== 0;
    let raw: string = '';
    let i: number = 0;
    while (i + 2 < bytes.length) {
      const triple: number = (bytes[i] << 16) | (bytes[i + 1] << 8) | bytes[i + 2];
      raw += alphabet.charAt((triple >> 18) & 0x3f);
      raw += alphabet.charAt((triple >> 12) & 0x3f);
      raw += alphabet.charAt((triple >> 6) & 0x3f);
      raw += alphabet.charAt(triple & 0x3f);
      i += 3;
    }
    const rest: number = bytes.length - i;
    if (rest === 1) {
      const single: number = bytes[i] << 16;
      raw += alphabet.charAt((single >> 18) & 0x3f);
      raw += alphabet.charAt((single >> 12) & 0x3f);
      if (!noPadding) {
        raw += '==';
      }
    } else if (rest === 2) {
      const pair: number = (bytes[i] << 16) | (bytes[i + 1] << 8);
      raw += alphabet.charAt((pair >> 18) & 0x3f);
      raw += alphabet.charAt((pair >> 12) & 0x3f);
      raw += alphabet.charAt((pair >> 6) & 0x3f);
      if (!noPadding) {
        raw += '=';
      }
    }
    if ((flags & BASE64_NO_WRAP) !== 0 || raw.length <= BASE64_WRAP_WIDTH) {
      return raw;
    }
    const separator: string = (flags & BASE64_CRLF) !== 0 ? '\r\n' : '\n';
    let wrapped: string = '';
    for (let p: number = 0; p < raw.length; p += BASE64_WRAP_WIDTH) {
      if (p > 0) {
        wrapped += separator;
      }
      wrapped += raw.substring(p, Math.min(p + BASE64_WRAP_WIDTH, raw.length));
    }
    return wrapped;
  }

  /** 上游 base64DecodeToByteArray(str, flags = DEFAULT)。 */
  static base64DecodeToByteArray(str: string, flags: number = BASE64_DEFAULT): Uint8Array {
    const alphabet: string = (flags & BASE64_URL_SAFE) !== 0 ? URL_SAFE_ALPHABET : STANDARD_ALPHABET;
    let clean: string = '';
    for (let i: number = 0; i < str.length; i++) {
      const ch: string = str.charAt(i);
      if (ch === ' ' || ch === '\t' || ch === '\r' || ch === '\n') {
        continue;
      }
      clean += ch;
    }
    if (clean.length % 4 !== 0) {
      throw new Error('IllegalArgumentException: bad base-64');
    }
    const bytes: number[] = [];
    let i: number = 0;
    while (i < clean.length) {
      const c0: number = base64Value(alphabet, clean.charAt(i));
      const c1: number = base64Value(alphabet, clean.charAt(i + 1));
      const c2raw: string = clean.charAt(i + 2);
      const c3raw: string = clean.charAt(i + 3);
      const c2: number = c2raw === '=' ? 0 : base64Value(alphabet, c2raw);
      const c3: number = c3raw === '=' ? 0 : base64Value(alphabet, c3raw);
      const triple: number = (c0 << 18) | (c1 << 12) | (c2 << 6) | c3;
      bytes.push((triple >> 16) & 0xff);
      if (c2raw !== '=') {
        bytes.push((triple >> 8) & 0xff);
      }
      if (c3raw !== '=') {
        bytes.push(triple & 0xff);
      }
      i += 4;
    }
    const out: Uint8Array = new Uint8Array(bytes.length);
    for (let k: number = 0; k < bytes.length; k++) {
      out[k] = bytes[k];
    }
    return out;
  }
}

function base64Value(alphabet: string, ch: string): number {
  const index: number = alphabet.indexOf(ch);
  if (index < 0) {
    throw new Error('IllegalArgumentException: invalid base64 character ' + ch);
  }
  return index;
}
