/**
 * 上游 utils/EncodingDetect.kt + utils/Utf8BomUtils.kt 的等价切片（只保留网络层用到的入口）。
 *
 * 上游 ResponseBody.text() 的字符集优先级（OkHttpUtils.kt）：
 *   1. 调用方显式 encode
 *   2. contentType()?.charset()
 *   3. EncodingDetect.getHtmlEncode(bytes)
 * 本文件负责第 3 步，并顺带提供第 0 步用到的 removeUTF8BOM。
 *
 * getHtmlEncode 照抄上游结构：先抠出 <head>...</head>（抠不到就整页当输入），再用 Jsoup 找 meta，
 * 依次看 meta[charset]、meta[http-equiv=content-type] 的 content 里的 charset=...；
 * 都没有才落到 getEncode（统计探测）。
 *
 * 与上游的差异（只剩第 1 条）：
 *  1. 上游用 Jsoup 解析 head；本端用「标签扫描 + 属性解析」等价实现，覆盖 meta 的三种常见写法。
 *     Jsoup 的容错（未闭合标签、编码声明乱写）不会 100% 复制 —— 书源页面里 meta 声明都是规范写法，
 *     差异面很小，但确实是差异。
 *  2. getEncode 已经接上 lib/icu4j 统计探测（utils/EncodingDetect.ets + lib/icu4j/，
 *     即 .refs/encoding-case 的移植，38 场景 golden 100% 一致）。本文件只保留「哪个入口」的编排。
 */
import { forName, CharsetCodec } from '../../utils/Charsets';
import { EncodingDetect as IcuEncodingDetect } from '../../utils/EncodingDetect';

const UTF8_BOM_0: number = 0xef;
const UTF8_BOM_1: number = 0xbb;
const UTF8_BOM_2: number = 0xbf;

export class Utf8BomUtils {
  /**
   * 上游 removeUTF8BOM(bytes) —— 注意上游判断是 `bytes.size > 3`（正好 3 字节的纯 BOM 不会被剥）。
   * 这个边界照抄，不修正。
   */
  static removeUTF8BOM(bytes: Uint8Array): Uint8Array {
    const containsBom: boolean = bytes.length > 3
      && bytes[0] === UTF8_BOM_0 && bytes[1] === UTF8_BOM_1 && bytes[2] === UTF8_BOM_2;
    if (containsBom) {
      return bytes.subarray(3);
    }
    return bytes;
  }

  static hasBom(bytes: Uint8Array): boolean {
    return bytes.length > 3
      && bytes[0] === UTF8_BOM_0 && bytes[1] === UTF8_BOM_1 && bytes[2] === UTF8_BOM_2;
  }
}

export class EncodingDetect {
  /** 上游 getHtmlEncode(bytes) */
  static getHtmlEncode(bytes: Uint8Array): string {
    const head: string | null = EncodingDetect.extractHead(bytes);
    const input: string = head === null ? EncodingDetect.latin1(bytes) : head;
    const metas: string[] = EncodingDetect.metaTags(input);
    for (const meta of metas) {
      const charset: string = EncodingDetect.attr(meta, 'charset');
      if (charset.length > 0) {
        return charset;
      }
      const httpEquiv: string = EncodingDetect.attr(meta, 'http-equiv');
      if (httpEquiv.toLowerCase() === 'content-type') {
        const content: string = EncodingDetect.attr(meta, 'content');
        const idx: number = content.toLowerCase().indexOf('charset=');
        const value: string = idx > -1 ? content.substring(idx + 'charset='.length)
          : (content.indexOf(';') >= 0 ? content.substring(content.indexOf(';') + 1) : content);
        if (value.trim().length > 0) {
          return value.trim();
        }
      }
    }
    return EncodingDetect.getEncode(bytes);
  }

  /**
   * 上游 getEncode(bytes)：lib/icu4j 的统计探测（CharsetDetector）。
   *
   * 上游实现在 utils/EncodingDetect.kt，依赖仓库内自带的 lib/icu4j 副本；本端用
   * utils/EncodingDetect.ets + lib/icu4j/*（.refs/encoding-case 的整体移植）承接，
   * 该移植对 38 个 fixture 场景与真实 Java ICU 逐场景一致（detect + detectAll 置信度）。
   */
  static getEncode(bytes: Uint8Array): string {
    return IcuEncodingDetect.getEncode(bytes);
  }

  /** 上游 headTagRegex = "(?i)<head>[\\s\\S]*?</head>" 与 bytes.indexOf 的两条路径 */
  private static extractHead(bytes: Uint8Array): string | null {
    const text: string = EncodingDetect.latin1(bytes);
    const lower: string = text.toLowerCase();
    const open: number = lower.indexOf('<head>');
    if (open > -1) {
      const close: number = lower.indexOf('</head>', open);
      if (close > -1) {
        return text.substring(open, close + '</head>'.length);
      }
    }
    const match: RegExpExecArray | null = /<head>[\s\S]*?<\/head>/i.exec(text);
    if (match === null) {
      return null;
    }
    return match[0];
  }

  /** 抠出全部 <meta ...> 标签的原始串（保持文档顺序，Jsoup 的 getElementsByTag 同样保序） */
  private static metaTags(html: string): string[] {
    const out: string[] = [];
    const regex: RegExp = /<meta\b[^>]*>/gi;
    let match: RegExpExecArray | null = regex.exec(html);
    while (match !== null) {
      out.push(match[0]);
      match = regex.exec(html);
    }
    return out;
  }

  /** 读标签里的属性值（Jsoup attr 语义：名字大小写不敏感，值去引号） */
  static attr(tag: string, name: string): string {
    const regex: RegExp = new RegExp('([a-zA-Z0-9_:-]+)\\s*=\\s*(\"[^\"]*\"|\'[^\']*\'|[^\\s>]+)', 'g');
    let match: RegExpExecArray | null = regex.exec(tag);
    while (match !== null) {
      const attrName: string = match[1].toLowerCase();
      if (attrName === name.toLowerCase()) {
        let value: string = match[2];
        if (value.length >= 2) {
          const first: string = value.charAt(0);
          if ((first === '\"' || first === '\'')
            && value.charAt(value.length - 1) === first) {
            value = value.substring(1, value.length - 1);
          }
        }
        return value;
      }
      match = regex.exec(tag);
    }
    return '';
  }

  /** 单字节映射（对应 JVM 的 String(bytes) 用 ISO-8859-1 读声明）；只用于扫描 ASCII 标签 */
  private static latin1(bytes: Uint8Array): string {
    const limit: number = bytes.length;
    let out: string = '';
    for (let i = 0; i < limit; i++) {
      out += String.fromCharCode(bytes[i]);
    }
    return out;
  }

}

/** 便捷入口：Java String(bytes, Charset.forName(name)) */
export function decodeWithCharset(bytes: Uint8Array, charset: string): string {
  const codec: CharsetCodec = forName(charset);
  return codec.decode(bytes);
}