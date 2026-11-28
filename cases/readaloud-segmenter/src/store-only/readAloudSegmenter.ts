// RuleBasedSpeechSegmenter.kt + SpeechEmotionDetector.kt 的 1:1 转写：
// io.legado.app.help.readaloud.segment
// 上游：app/src/main/java/io/legado/app/help/readaloud/segment/RuleBasedSpeechSegmenter.kt（232 行）
//      app/src/main/java/io/legado/app/help/readaloud/segment/SpeechEmotionDetector.kt（30 行）
//      （harmony/ohos7 基线；闭包 includeLoc 1401、coupled 0、unresolved 0、manualExtractions 0）
//
// 1:1 项：对象/函数名、参数顺序与默认值、分支顺序、正则结构、UTF-16 code unit 下标语义
//         （String.length 与 Kotlin 一致，代理对算 2 个 code unit）。
//
// 结构映射（Kotlin → TS/ArkTS，均为语言构造差异，不是语义差异）：
//   object RuleBasedSpeechSegmenter / SpeechEmotionDetector → 静态成员类
//   enum SpeechRoleType / SpeechResolutionSource / SpeechEmotion → 字符串常量 + 类型放宽为 string
//     （与上游 storageValue 逐字一致；Kotlin 侧比较的是枚举引用，TS 侧比较值，等价）
//   data class CanonicalSpeechParagraph / SpeechSegmentDraft → 带 readonly 字段的类
//     （SpeechSegmentDraft.copy(end,text,confidence) 只复制合并分支用到的三个字段）
//   ContentSplitPolicy（data class，含 identifier）→ 同名字段类，symbols 用 Array<string> 代替 Set<Char>
//   mapOf(引号对) / setOf(标点) → Array<OpenClose> / Array<string>（ArkTS 侧 Set/Map 支持不稳，
//     上游只做「成员判断」，用 indexOf 表达同一语义）
//   Char.trimEnd / String.trim → kotlinTrimEnd / kotlinTrim（Kotlin Char.isWhitespace 全口径）
//   Regex.containsMatchIn → RegExp.test（Kotlin Regex 无 u 标志，JS 侧同样不加）

/** Kotlin Char.isWhitespace（= Character.isWhitespace || Character.isSpaceChar）全口径。 */
export function isKotlinWhitespace(code: number): boolean {
  if (code >= 0x09 && code <= 0x0d) {
    return true;
  }
  if (code >= 0x1c && code <= 0x1f) {
    return true;
  }
  if (code === 0x20 || code === 0xa0 || code === 0x1680) {
    return true;
  }
  if (code >= 0x2000 && code <= 0x200a) {
    return true;
  }
  return code === 0x2028 || code === 0x2029 || code === 0x202f || code === 0x205f || code === 0x3000;
}

/** Kotlin String.trimEnd()（无参口径：按 Char.isWhitespace 去尾）。 */
export function kotlinTrimEnd(text: string): string {
  let end: number = text.length;
  while (end > 0 && isKotlinWhitespace(text.charCodeAt(end - 1))) {
    end = end - 1;
  }
  return text.substring(0, end);
}

/** Kotlin String.trim()（无参口径）。 */
export function kotlinTrim(text: string): string {
  let start: number = 0;
  let end: number = text.length;
  while (start < end && isKotlinWhitespace(text.charCodeAt(start))) {
    start = start + 1;
  }
  while (end > start && isKotlinWhitespace(text.charCodeAt(end - 1))) {
    end = end - 1;
  }
  return text.substring(start, end);
}

export const ROLE_NARRATOR: string = "narrator";
export const ROLE_CHARACTER: string = "character";
export const ROLE_THOUGHT: string = "thought";
export const ROLE_UNKNOWN: string = "unknown";

export const SOURCE_RULE: string = "rule";
export const SOURCE_LOCAL: string = "local";
export const SOURCE_AI: string = "ai";
export const SOURCE_USER: string = "user";
export const SOURCE_FALLBACK: string = "fallback";

export const EMOTION_NEUTRAL: string = "neutral";
export const EMOTION_CHEERFUL: string = "cheerful";
export const EMOTION_SAD: string = "sad";
export const EMOTION_ANGRY: string = "angry";
export const EMOTION_FEARFUL: string = "fearful";
export const EMOTION_SURPRISED: string = "surprised";
export const EMOTION_DISGUSTED: string = "disgusted";
export const EMOTION_WHISPERING: string = "whispering";
export const EMOTION_CALM: string = "calm";

/** CanonicalSpeechParagraph（ReadAloudSpeechModels.kt:124）。 */
export class CanonicalSpeechParagraph {
  readonly index: number;
  readonly text: string;
  readonly chapterPosition: number;

  constructor(index: number, text: string, chapterPosition: number) {
    this.index = index;
    this.text = text;
    this.chapterPosition = chapterPosition;
  }
}

/** SpeechSegmentDraft（ReadAloudSpeechModels.kt:130），默认值同上游。 */
export class SpeechSegmentDraft {
  readonly paragraphIndex: number;
  readonly start: number;
  readonly end: number;
  readonly chapterPosition: number;
  readonly text: string;
  readonly roleType: string;
  readonly confidence: number;
  readonly emotion: string;
  readonly source: string;

  constructor(
    paragraphIndex: number,
    start: number,
    end: number,
    chapterPosition: number,
    text: string,
    roleType: string,
    confidence: number,
    emotion: string,
    source: string,
  ) {
    this.paragraphIndex = paragraphIndex;
    this.start = start;
    this.end = end;
    this.chapterPosition = chapterPosition;
    this.text = text;
    this.roleType = roleType;
    this.confidence = confidence;
    this.emotion = emotion;
    this.source = source;
  }

  /** Kotlin previous.copy(end=, text=, confidence=)：其余字段沿用本条。 */
  copyMerged(end: number, text: string, confidence: number): SpeechSegmentDraft {
    return new SpeechSegmentDraft(
      this.paragraphIndex,
      this.start,
      end,
      this.chapterPosition,
      text,
      this.roleType,
      confidence,
      this.emotion,
      this.source,
    );
  }
}

/** ContentSplitPolicy（ReadAloudContentSplit.kt:22）：只保留切分真正消费的字段与 identifier。 */
export class ContentSplitPolicy {
  readonly mode: string;
  readonly symbols: string[];
  readonly allowRoleSplits: boolean;
  readonly identifier: string;

  constructor(mode: string, symbols: string[], allowRoleSplits: boolean) {
    this.mode = mode;
    this.symbols = symbols;
    this.allowRoleSplits = allowRoleSplits;
    const sorted: string[] = symbols.slice();
    sorted.sort();
    this.identifier = mode + ":" + (allowRoleSplits ? "1" : "0") + ":" + sorted.join("");
  }
}

class OpenClose {
  readonly open: string;
  readonly close: string;

  constructor(open: string, close: string) {
    this.open = open;
    this.close = close;
  }
}

class OpenQuote {
  readonly close: string;
  readonly roleType: string;
  readonly emotion: string;

  constructor(close: string, roleType: string, emotion: string) {
    this.close = close;
    this.roleType = roleType;
    this.emotion = emotion;
  }
}

const QUOTE_PAIRS: OpenClose[] = [
  new OpenClose("\u201c", "\u201d"),
  new OpenClose("\u2018", "\u2019"),
  new OpenClose("\u300c", "\u300d"),
  new OpenClose("\u300e", "\u300f"),
  new OpenClose("\"", "\""),
  new OpenClose("'", "'"),
];

const SENTENCE_PUNCTUATION: string[] = ["\u3002", "\uff01", "\uff1f", "\u2026", "!", "?"];

const THOUGHT_CUE = new RegExp("(?:\u5fc3\u60f3|\u5fc3\u9053|\u6697\u9053|\u60f3\u9053)[\uff0c,\uff1a:\\s]*$");
const SPEECH_CUE = new RegExp(
  "(?:\u8bf4|\u8bf4\u9053|\u95ee|\u95ee\u9053|\u7b54|\u7b54\u9053|\u558a|\u558a\u9053|\u53eb|\u53eb\u9053|\u559d\u9053|\u7b11\u9053|\u4f4e\u58f0\u9053|\u6c89\u58f0\u9053|\u6012\u9053|\u5f00\u53e3\u9053)$",
);

function closeCharOf(open: string): string {
  for (const pair of QUOTE_PAIRS) {
    if (pair.open === open) {
      return pair.close;
    }
  }
  return open;
}

function isQuoteChar(ch: string): boolean {
  for (const pair of QUOTE_PAIRS) {
    if (pair.open === ch) {
      return true;
    }
  }
  return false;
}

/** Kotlin String.isWordApostrophe(index)：两侧都是字母或数字时该 ' 属于单词。 */
function isWordApostrophe(text: string, index: number): boolean {
  if (text.charAt(index) !== "'") {
    return false;
  }
  if (index - 1 < 0 || index + 1 >= text.length) {
    return false;
  }
  const before: string = text.charAt(index - 1);
  const after: string = text.charAt(index + 1);
  return isLetterOrDigit(before) && isLetterOrDigit(after);
}

/** Char.isLetterOrDigit：Java 侧按 Unicode 类别 Letter|Digit。 */
function isLetterOrDigit(ch: string): boolean {
  return /[\p{L}\p{Nd}]/u.test(ch);
}

/** Kotlin String.indexOfNextQuote(start)。 */
function indexOfNextQuote(text: string, start: number): number {
  let index: number = start;
  while (index < text.length) {
    const value: string = text.charAt(index);
    if (isQuoteChar(value) && !isWordApostrophe(text, index)) {
      return index;
    }
    index = index + 1;
  }
  return -1;
}

function makeSegment(
  paragraph: CanonicalSpeechParagraph,
  start: number,
  end: number,
  roleType: string,
  confidence: number,
  emotion: string,
): SpeechSegmentDraft {
  return new SpeechSegmentDraft(
    paragraph.index,
    start,
    end,
    paragraph.chapterPosition + start,
    paragraph.text.substring(start, end),
    roleType,
    confidence,
    emotion,
    SOURCE_RULE,
  );
}

/** SpeechEmotionDetector：返回 SpeechEmotion.storageValue（上游返回枚举，调用方只取 storageValue）。 */
const EMOTION_ANGRY_CUE = new RegExp("\u6012\u9053|\u6012\u543c|\u543c\u9053|\u5486\u54ee|\u66b4\u559d|\u5389\u58f0|\u6124\u6012|\u607c\u6012|\u6c14\u6025|\u6df7\u86cb|\u8be5\u6b7b");
const EMOTION_FEARFUL_CUE = new RegExp("\u60ca\u6050|\u6050\u60e7|\u5bb3\u6015|\u754f\u60e7|\u98a4\u58f0|\u98a4\u6296|\u53d1\u6296|\u6bdb\u9aa8\u6002\u7136|\u4e0d\u5bd2\u800c\u6817");
const EMOTION_SAD_CUE = new RegExp("\u54ed\u9053|\u54ed\u558a|\u62bd\u6ce3|\u54fd\u54bd|\u60b2\u4f24|\u60b2\u75db|\u4f24\u5fc3|\u6cea\u6d41|\u843d\u6cea|\u555c\u6ce3");
const EMOTION_DISGUSTED_CUE = new RegExp("\u538c\u6076|\u5acc\u6076|\u6076\u5fc3|\u9119\u5937|\u4e0d\u5c51|\u55e4\u4e4b\u4ee5\u9f3b");
const EMOTION_CHEERFUL_CUE = new RegExp("\u7b11\u9053|\u7b11\u7740|\u5927\u7b11|\u8f7b\u7b11|\u5f00\u5fc3|\u9ad8\u5174|\u6b23\u559c|\u5174\u594b|\u6b22\u547c|\u559c\u60a6");
const EMOTION_SURPRISED_CUE = new RegExp("\u60ca\u8bb6|\u9707\u60ca|\u60ca\u547c|\u5931\u58f0\u9053|\u96be\u4ee5\u7f6e\u4fe1|\u600e\u4e48\u53ef\u80fd|\u7adf\u7136|\u5c45\u7136");
const EMOTION_WHISPERING_CUE = new RegExp("\u4f4e\u58f0|\u8f7b\u58f0|\u5c0f\u58f0|\u8033\u8bed|\u5450\u5583|\u5462\u5583|\u6084\u58f0|\u538b\u4f4e\u58f0\u97f3");
const EMOTION_CALM_CUE = new RegExp("\u5e73\u9759|\u6de1\u6de1\u5730|\u6de1\u7136|\u4ece\u5bb9|\u51b7\u9759|\u4e0d\u7d27\u4e0d\u6162");

export class SpeechEmotionDetector {
  static detect(text: string, context: string): string {
    const sample: string = context + text;
    if (EMOTION_ANGRY_CUE.test(sample)) {
      return EMOTION_ANGRY;
    }
    if (EMOTION_FEARFUL_CUE.test(sample)) {
      return EMOTION_FEARFUL;
    }
    if (EMOTION_SAD_CUE.test(sample)) {
      return EMOTION_SAD;
    }
    if (EMOTION_DISGUSTED_CUE.test(sample)) {
      return EMOTION_DISGUSTED;
    }
    if (EMOTION_CHEERFUL_CUE.test(sample)) {
      return EMOTION_CHEERFUL;
    }
    if (EMOTION_SURPRISED_CUE.test(sample)) {
      return EMOTION_SURPRISED;
    }
    if (EMOTION_WHISPERING_CUE.test(sample)) {
      return EMOTION_WHISPERING;
    }
    if (EMOTION_CALM_CUE.test(sample)) {
      return EMOTION_CALM;
    }
    return EMOTION_NEUTRAL;
  }
}

export class RuleBasedSpeechSegmenter {
  static readonly VERSION: string = "rule-segmenter-v3-content-split";

  /** segment(paragraphs)：上游重载走 ContentSplitPolicy.SentenceLevel（mode=default、句末标点、允许段内拆分）。 */
  static segmentSentenceLevel(paragraphs: CanonicalSpeechParagraph[]): SpeechSegmentDraft[] {
    return RuleBasedSpeechSegmenter.segment(
      paragraphs,
      new ContentSplitPolicy("default", ["\u2026", "\u3002", "\uff01", "\uff1f"], true),
    );
  }

  static segment(
    paragraphs: CanonicalSpeechParagraph[],
    policy: ContentSplitPolicy | null,
  ): SpeechSegmentDraft[] {
    if (paragraphs.length === 0) {
      return [];
    }
    if (policy !== null && !policy.allowRoleSplits) {
      const flat: SpeechSegmentDraft[] = [];
      for (const paragraph of paragraphs) {
        if (paragraph.text.length !== 0) {
          flat.push(makeSegment(paragraph, 0, paragraph.text.length, ROLE_NARRATOR, 0.95, ""));
        }
      }
      return flat;
    }
    const result: SpeechSegmentDraft[] = [];
    let openQuote: OpenQuote | null = null;

    for (const paragraph of paragraphs) {
      const text: string = paragraph.text;
      if (text.length === 0) {
        continue;
      }
      let cursor: number = 0;

      if (openQuote !== null) {
        const pending: OpenQuote = openQuote;
        const close: number = text.indexOf(pending.close);
        if (close < 0) {
          result.push(makeSegment(paragraph, 0, text.length, pending.roleType, 0.68, pending.emotion));
          continue;
        }
        result.push(makeSegment(paragraph, 0, close + 1, pending.roleType, 0.68, pending.emotion));
        cursor = close + 1;
        openQuote = null;
      }

      while (cursor < text.length) {
        const openIndex: number = indexOfNextQuote(text, cursor);
        if (openIndex < 0) {
          RuleBasedSpeechSegmenter.addPlainSegments(result, paragraph, cursor, text.length);
          break;
        }
        RuleBasedSpeechSegmenter.addPlainSegments(result, paragraph, cursor, openIndex);
        const open: string = text.charAt(openIndex);
        const closeChar: string = closeCharOf(open);
        const closeIndex: number = text.indexOf(closeChar, openIndex + 1);
        const roleType: string = RuleBasedSpeechSegmenter.quoteRole(text, openIndex, closeIndex);
        const contextStart: number = openIndex - 32 > 0 ? openIndex - 32 : 0;
        const context: string = text.substring(contextStart, openIndex);
        const spokenText: string = text.substring(
          openIndex + 1,
          closeIndex < 0 ? text.length : closeIndex,
        );
        const emotion: string = roleType === ROLE_NARRATOR
          ? ""
          : SpeechEmotionDetector.detect(spokenText, context);
        if (closeIndex < 0) {
          result.push(makeSegment(paragraph, openIndex, text.length, roleType, 0.68, emotion));
          openQuote = new OpenQuote(closeChar, roleType, emotion);
          break;
        }
        result.push(makeSegment(paragraph, openIndex, closeIndex + 1, roleType, 0.72, emotion));
        cursor = closeIndex + 1;
      }
    }

    return RuleBasedSpeechSegmenter.mergeAdjacent(result);
  }

  private static addPlainSegments(
    output: SpeechSegmentDraft[],
    paragraph: CanonicalSpeechParagraph,
    start: number,
    end: number,
  ): void {
    if (start >= end) {
      return;
    }
    const text: string = paragraph.text;
    let colon: number = -1;
    let probe: number = start;
    while (probe < end) {
      const ch: string = text.charAt(probe);
      if (ch === "\uff1a" || ch === ":") {
        colon = probe;
        break;
      }
      probe = probe + 1;
    }
    if (colon >= 0) {
      const cue: string = kotlinTrimEnd(text.substring(start, colon));
      if (cue.length >= 1 && cue.length <= 24 && SPEECH_CUE.test(cue)) {
        output.push(makeSegment(paragraph, start, colon + 1, ROLE_NARRATOR, 0.9, ""));
        if (colon + 1 < end) {
          const emotion: string = SpeechEmotionDetector.detect(text.substring(colon + 1, end), cue);
          output.push(makeSegment(paragraph, colon + 1, end, ROLE_CHARACTER, 0.58, emotion));
        }
        return;
      }
    }
    output.push(makeSegment(paragraph, start, end, ROLE_NARRATOR, 0.95, ""));
  }

  private static quoteRole(text: string, openIndex: number, closeIndex: number): string {
    const contextStart: number = openIndex - 24 > 0 ? openIndex - 24 : 0;
    const contextBefore: string = text.substring(contextStart, openIndex);
    if (THOUGHT_CUE.test(contextBefore)) {
      return ROLE_THOUGHT;
    }
    if (closeIndex < 0) {
      return ROLE_CHARACTER;
    }
    const inner: string = kotlinTrim(text.substring(openIndex + 1, closeIndex));
    if (inner.length >= 6 || containsAny(inner, SENTENCE_PUNCTUATION)) {
      return ROLE_CHARACTER;
    }
    return ROLE_NARRATOR;
  }

  private static mergeAdjacent(segments: SpeechSegmentDraft[]): SpeechSegmentDraft[] {
    if (segments.length < 2) {
      return segments;
    }
    const result: SpeechSegmentDraft[] = [];
    for (const segment of segments) {
      const previous: SpeechSegmentDraft | null = result.length === 0 ? null : result[result.length - 1];
      if (
        previous !== null &&
        previous.paragraphIndex === segment.paragraphIndex &&
        previous.end === segment.start &&
        previous.roleType === segment.roleType &&
        previous.source === segment.source &&
        previous.emotion === segment.emotion
      ) {
        result[result.length - 1] = previous.copyMerged(
          segment.end,
          previous.text + segment.text,
          Math.min(previous.confidence, segment.confidence),
        );
      } else {
        result.push(segment);
      }
    }
    return result;
  }
}

function containsAny(text: string, chars: string[]): boolean {
  for (let i = 0; i < text.length; i = i + 1) {
    if (chars.indexOf(text.charAt(i)) >= 0) {
      return true;
    }
  }
  return false;
}
