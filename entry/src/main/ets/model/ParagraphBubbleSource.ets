/**
 * 上游 model/ParagraphBubbleSource.kt（238 行）的 ArkTS 1:1 转写（model 批 M-5 / #678）。
 *
 * 对齐口径：object → 类静态面；`Spec` data class 字段逐字对齐；parse/isParagraphComment 的判定顺序、
 * 缓存键（开关位|src）、缓存条目数上限 512、超长直通（4096）逐字对齐。
 *
 * 平台差异（B 档，登记见 cases/model-remote-m5/README.md）：
 *   - `ParagraphBubbleRenderer.SCHEME_PREFIX`（M-6 未落，D 档）：本文件局部常量 `SCHEME_PREFIX` 暂持
 *     上游同值 `bubble://paragraph`；M-6 落 Renderer 后改为引用其常量（同值，无第二份语义）。
 *   - `android.net.Uri.decode` → 本文件 `uriDecode`（decodeURIComponent；非法 percent 序列退回原串，
 *     不把 `+` 当空格，与 Android Uri.decode 同口径）；`android.util.Base64.decode(DEFAULT)` →
 *     `util.Base64Helper.decodeSync`（先剥空白）+ `util.TextDecoder` UTF-8 解码。
 *   - `BubbleSettings.forceSoftwareParagraphBubble` 沿用本地 BubbleSettings（网关未就绪时为 false）。
 *   - `AnalyzeUrl.paramPattern` 本地 AnalyzeUrl 未导出 → 本文件同字面量 `\s*,\s*(?=\{)`（与 M-2 CustomUrl 同口径）。
 *   - `GSON.fromJsonObject<Map<String,String>>` → `JSON.parse` + 仅接受字符串/数字/布尔（对象/数组/坏 JSON 返回 null）。
 *   - `synchronized(parseCacheLock)`：ArkTS 单线程事件循环，去掉锁（不改可见行为）；LRU 用 Map 访问序重插实现。
 */
import { util } from '@kit.ArkTS';
import { BubbleSettings } from '../help/config/BubbleSettings';

const NATIVE_PREFIX: string = 'dp:';
const SCHEME_PREFIX: string = 'bubble://paragraph';
const MAX_CACHE_ENTRIES: number = 512;
const MAX_CACHED_SRC_LENGTH: number = 4096;
const PARAM_PATTERN: RegExp = /\s*,\s*(?=\{)/;
const SVG_TEXT_REGEX: RegExp = /<text[^>]*>([^<]{1,16})<\/text>/i;
const TEXT_PARAM_REGEX: RegExp = /(?:^|[?&,])(?:displayText|num|count|text|label)=([^&,\s]{1,48})/i;
const COLOR_PARAM_REGEX: RegExp = /(?:^|[?&,])(?:displayColor|color)=([^&,\s]{1,32})/i;
const FORCED_BUBBLE_TYPES: Set<string> = new Set<string>([
  'qd', 'fqpl', 'fanqie', 'cmt', 'comment', 'comments', 'review', 'paragraph', 'paragraphcomment',
]);

/** 上游 `ParagraphBubbleSource.Spec` data class */
export class ParagraphBubbleSpec {
  readonly displayText: string;
  readonly status: string;
  readonly displayColor: string | null;

  constructor(displayText: string, status: string, displayColor: string | null) {
    this.displayText = displayText;
    this.status = status;
    this.displayColor = displayColor;
  }
}

/** Java LinkedHashMap(accessOrder=true) 的 LRU 访问序：Map 插入序 + 命中重插 + 超限淘汰队首。 */
const parseCache: Map<string, ParagraphBubbleSpec | null> = new Map<string, ParagraphBubbleSpec | null>();

/** 上游 Kotlin `String.substringAfter(delimiter, missingDelimiterValue)`。 */
function substringAfter(text: string, delimiter: string, missing: string | null = null): string {
  const index: number = text.indexOf(delimiter);
  if (index < 0) {
    return missing === null ? text : missing;
  }
  return text.substring(index + delimiter.length);
}

/** 上游 Kotlin `String.substringBefore(delimiter)`。 */
function substringBefore(text: string, delimiter: string): string {
  const index: number = text.indexOf(delimiter);
  return index < 0 ? text : text.substring(0, index);
}

/** 上游 android.net.Uri.decode：百分号解码，非法序列退回原串；不把 '+' 当空格。 */
function uriDecode(value: string): string {
  try {
    return decodeURIComponent(value);
  } catch (err) {
    return value;
  }
}

/** 上游 android.util.Base64.decode(payload, DEFAULT).toString(UTF_8)：失败返回 null。 */
function decodeBase64Utf8(payload: string): string | null {
  try {
    const cleaned: string = payload.replace(/\s+/g, '');
    const bytes: Uint8Array = new util.Base64Helper().decodeSync(cleaned);
    const options: util.TextDecoderOptions = { ignoreBOM: true };
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', options);
    return decoder.decodeToString(bytes);
  } catch (err) {
    return null;
  }
}

/** 上游 `GSON.fromJsonObject<Map<String, String>>`: 仅接受 JSON 对象，值限 string/number/boolean。 */
function parseStringMap(json: string): Map<string, string | null> | null {
  let parsed: Object | null = null;
  try {
    parsed = JSON.parse(json) as Object;
  } catch (err) {
    return null;
  }
  if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
    return null;
  }
  const record: Record<string, Object | null> = parsed as Record<string, Object | null>;
  const keys: string[] = Object.keys(record);
  const out: Map<string, string | null> = new Map<string, string | null>();
  for (let i = 0; i < keys.length; i++) {
    const key: string = keys[i];
    const value: Object | null = record[key];
    if (value === null || value === undefined) {
      out.set(key, null);
    } else if (typeof value === 'string') {
      out.set(key, value as string);
    } else if (typeof value === 'number' || typeof value === 'boolean') {
      out.set(key, String(value));
    } else {
      return null;
    }
  }
  return out;
}

/** 上游 `Map<String, String>.valueIgnoreCase(name)`：先精确命中，再大小写不敏感首个命中。 */
function valueIgnoreCase(options: Map<string, string | null>, name: string): string | null {
  if (options.has(name)) {
    const exact: string | null | undefined = options.get(name);
    return exact === undefined ? null : exact;
  }
  const lower: string = name.toLowerCase();
  let found: string | null = null;
  let matched: boolean = false;
  options.forEach((value: string | null, key: string) => {
    if (!matched && key.toLowerCase() === lower) {
      found = value;
      matched = true;
    }
  });
  return found;
}

export class ParagraphBubbleSource {
  static readonly NATIVE_PREFIX: string = NATIVE_PREFIX;
  /** 上游取 ParagraphBubbleRenderer.SCHEME_PREFIX（M-6 未落）；先落同值常量，M-6 接线时改引用。 */
  static readonly SCHEME_PREFIX: string = SCHEME_PREFIX;

  /** 该 src 是否应该渲染成气泡；返回 null 表示按普通图片处理。 */
  static parse(src: string): ParagraphBubbleSpec | null {
    const value: string = src.trim();
    if (value.length === 0) {
      return null;
    }
    if (value.length > MAX_CACHED_SRC_LENGTH) {
      return ParagraphBubbleSource.parseUncached(value);
    }
    const forced: boolean = BubbleSettings.forceSoftwareParagraphBubble;
    const key: string = (forced ? '1|' : '0|') + value;
    if (parseCache.has(key)) {
      const cached: ParagraphBubbleSpec | null | undefined = parseCache.get(key);
      const result: ParagraphBubbleSpec | null = cached === undefined ? null : cached;
      // LinkedHashMap accessOrder=true：命中重插到队尾
      parseCache.delete(key);
      parseCache.set(key, result);
      return result;
    }
    const spec: ParagraphBubbleSpec | null = ParagraphBubbleSource.parseUncached(value);
    parseCache.set(key, spec);
    while (parseCache.size > MAX_CACHE_ENTRIES) {
      const eldest: string | undefined = parseCache.keys().next().value;
      if (eldest === undefined) {
        break;
      }
      parseCache.delete(eldest);
    }
    return spec;
  }

  static isParagraphComment(src: string): boolean {
    const value: string = src.trim();
    const lower: string = value.toLowerCase();
    if (lower.startsWith(NATIVE_PREFIX.toLowerCase()) || lower.startsWith(SCHEME_PREFIX.toLowerCase())) {
      return true;
    }
    const options: Map<string, string | null> | null =
      ParagraphBubbleSource.readOptions(value, value.indexOf(',{'));
    if (options === null) {
      return false;
    }
    return ParagraphBubbleSource.hasParagraphCommentMetadata(options);
  }

  private static parseUncached(value: string): ParagraphBubbleSpec | null {
    const lower: string = value.toLowerCase();
    if (lower.startsWith(SCHEME_PREFIX.toLowerCase())) {
      return ParagraphBubbleSource.parseBubbleScheme(value);
    }
    if (lower.startsWith(NATIVE_PREFIX.toLowerCase())) {
      return ParagraphBubbleSource.parseNative(value);
    }
    return ParagraphBubbleSource.parseForced(value);
  }

  private static parseBubbleScheme(src: string): ParagraphBubbleSpec | null {
    const query: string = substringAfter(src, '?', '');
    if (query.trim().length === 0) {
      return null;
    }
    const values: Map<string, string> = new Map<string, string>();
    const pairs: string[] = query.split('&');
    for (let i = 0; i < pairs.length; i++) {
      const pair: string = pairs[i];
      const key: string = substringBefore(pair, '=');
      if (key.trim().length === 0) {
        continue;
      }
      const value: string = substringAfter(pair, '=', '');
      values.set(key.toLowerCase(), uriDecode(value));
    }
    const displayText: string = ParagraphBubbleSource.ifBlank(values.get('displaytext') ?? '', values.get('num') ?? '');
    const displayColor: string = ParagraphBubbleSource.ifBlank(values.get('displaycolor') ?? '', values.get('color') ?? '');
    return ParagraphBubbleSource.buildSpec(displayText, values.get('status') ?? '', displayColor);
  }

  private static parseNative(src: string): ParagraphBubbleSpec | null {
    const payload: string = src.substring(NATIVE_PREFIX.length).trim();
    if (payload.length === 0) {
      return null;
    }
    const optionIndex: number = payload.indexOf(',{');
    const count: string = (optionIndex >= 0 ? payload.substring(0, optionIndex) : payload).trim();
    const options: Map<string, string | null> =
      ParagraphBubbleSource.readOptions(payload, optionIndex) ?? new Map<string, string | null>();
    const textOption: string | null = ParagraphBubbleSource.firstTextOption(options);
    return ParagraphBubbleSource.buildSpec(
      textOption !== null ? textOption : (count.trim().length > 0 ? count : null),
      valueIgnoreCase(options, 'status') ?? '',
      ParagraphBubbleSource.colorFromOptions(options) ?? ParagraphBubbleSource.colorFromParam(src));
  }

  private static parseForced(src: string): ParagraphBubbleSpec | null {
    if (!BubbleSettings.forceSoftwareParagraphBubble) {
      return null;
    }
    const options: Map<string, string | null> | null =
      ParagraphBubbleSource.readOptions(src, src.indexOf(',{'));
    if (options === null) {
      return null;
    }
    if (!ParagraphBubbleSource.isForcedCandidate(src, options)) {
      return null;
    }
    const textOption: string | null = ParagraphBubbleSource.firstTextOption(options);
    const textParam: string | null = ParagraphBubbleSource.textFromParam(src);
    const textSvg: string | null = ParagraphBubbleSource.textFromInlineSvg(src);
    let displayText: string | null = textOption;
    if (displayText === null) {
      displayText = textParam;
    }
    if (displayText === null) {
      displayText = textSvg;
    }
    return ParagraphBubbleSource.buildSpec(
      displayText,
      valueIgnoreCase(options, 'status') ?? '',
      ParagraphBubbleSource.colorFromOptions(options) ?? ParagraphBubbleSource.colorFromParam(src));
  }

  /**
   * 起点的段评图标是把数字画在内嵌 SVG 里（`<text>3</text>`）+ base64/scheme 编码的字符串，
   * 书源没有给出 displayText 参数时，这里就是唯一的数字来源。
   */
  private static textFromInlineSvg(src: string): string | null {
    if (!src.toLowerCase().startsWith('data:image/svg+xml')) {
      return null;
    }
    // 先掐掉尾随的 "{...}" 图片选项，否则编解码会在读到 JSON 时就失败
    const body: string = substringBefore(src, ',{');
    const base64Encoded: boolean = body.indexOf('base64,') >= 0;
    const payload: string = (base64Encoded ? substringAfter(body, 'base64,', '') : substringAfter(body, ',', '')).trim();
    if (payload.length === 0) {
      return null;
    }
    let markup: string | null;
    if (base64Encoded) {
      const decoded: string | null = decodeBase64Utf8(payload);
      markup = decoded !== null ? decoded : uriDecode(payload);
    } else {
      markup = uriDecode(payload);
    }
    const match: RegExpExecArray | null = SVG_TEXT_REGEX.exec(markup);
    if (match === null || match.length < 2) {
      return null;
    }
    const text: string = match[1].trim();
    return text.length > 0 ? text : null;
  }

  private static buildSpec(displayText: string | null, status: string | null,
    displayColor: string | null): ParagraphBubbleSpec | null {
    const text: string = displayText === null ? '' : displayText.trim();
    if (text.length === 0) {
      return null;
    }
    const statusValue: string = status === null ? '' : status.trim();
    const colorValue: string | null = displayColor === null ? null : displayColor.trim();
    return new ParagraphBubbleSpec(text, statusValue.length > 0 ? statusValue : 'normal',
      colorValue !== null && colorValue.length > 0 ? colorValue : null);
  }

  private static isForcedCandidate(src: string, options: Map<string, string | null>): boolean {
    const style: string | null = valueIgnoreCase(options, 'style');
    const styleText: boolean = style !== null && style.toLowerCase() === 'text';
    if (style !== null && style.trim().length > 0 && !styleText) {
      return false;
    }
    if (ParagraphBubbleSource.hasParagraphCommentMetadata(options)) {
      return true;
    }
    const head: string = substringBefore(src, ',{').trimStart();
    return styleText && head.toLowerCase().startsWith('data:image/svg+xml');
  }

  private static hasParagraphCommentMetadata(options: Map<string, string | null>): boolean {
    const type: string = (valueIgnoreCase(options, 'type') ?? '').toLowerCase();
    if (FORCED_BUBBLE_TYPES.has(type)) {
      return true;
    }
    const clickParts: string[] = [];
    const click: string | null = valueIgnoreCase(options, 'click');
    const pclick: string | null = valueIgnoreCase(options, 'pclick');
    if (click !== null) {
      clickParts.push(click);
    }
    if (pclick !== null) {
      clickParts.push(pclick);
    }
    const clickText: string = clickParts.join('\n').toLowerCase();
    return clickText.indexOf('showcmt(') >= 0 ||
      clickText.indexOf('showcomment(') >= 0 ||
      clickText.indexOf('paragraph') >= 0;
  }

  private static firstTextOption(options: Map<string, string | null>): string | null {
    const keys: string[] = ['displayText', 'num', 'count', 'text', 'label'];
    for (let i = 0; i < keys.length; i++) {
      const value: string | null = valueIgnoreCase(options, keys[i]);
      if (value !== null && value.trim().length > 0) {
        return value.trim();
      }
    }
    return null;
  }

  private static colorFromOptions(options: Map<string, string | null>): string | null {
    const displayColor: string | null = valueIgnoreCase(options, 'displayColor');
    if (displayColor !== null && displayColor.trim().length > 0) {
      return displayColor.trim();
    }
    const color: string | null = valueIgnoreCase(options, 'color');
    if (color !== null && color.trim().length > 0) {
      return color.trim();
    }
    return null;
  }

  private static textFromParam(src: string): string | null {
    const match: RegExpExecArray | null = TEXT_PARAM_REGEX.exec(src);
    if (match === null || match.length < 2) {
      return null;
    }
    return uriDecode(match[1]);
  }

  private static colorFromParam(src: string): string | null {
    const match: RegExpExecArray | null = COLOR_PARAM_REGEX.exec(src);
    if (match === null || match.length < 2) {
      return null;
    }
    return uriDecode(match[1]);
  }

  private static readOptions(source: string, optionIndex: number): Map<string, string | null> | null {
    let separator: number;
    if (optionIndex >= 0) {
      separator = optionIndex;
    } else {
      const match: RegExpExecArray | null = PARAM_PATTERN.exec(source);
      if (match === null) {
        return null;
      }
      separator = match.index;
    }
    return parseStringMap(source.substring(separator + 1));
  }

  private static ifBlank(value: string, fallback: string): string {
    return value.trim().length === 0 ? fallback : value;
  }
}
