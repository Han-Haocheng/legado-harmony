import { ContentSplitPolicy } from '../../../../model/audio/ReadAloudTypes';
import { SpeechEmotionDetector } from './SpeechEmotionDetector';
import {
  CanonicalSpeechParagraph,
  SpeechResolutionSource,
  SpeechRoleType,
  SpeechSegmentDraft
} from '../../../../domain/model/readaloud/ReadAloudSpeechModels';


/**
 * 确定性、与分页无关的朗读切分。
 *
 * 上游对照：help/readaloud/segment/RuleBasedSpeechSegmenter.kt（232 行，逐行搬运）。
 * 不变式（上游注释里的契约，照抄）：每个非空输入段落都被有序、互不重叠的输出区间完全覆盖；
 * 角色身份的解析留给后续阶段，这里只做规则切分。
 *
 * 输入段落已经是「内容划分方式」切好的朗读单元；policy.allowRoleSplits 为 false 时
 * （整段/整页划分）不再在单元内按引号与冒号拆出角色片段，保证一个单元就是一个播放片段。
 *
 * ArkTS 侧差异：Kotlin 的 Char 在这里是长度为 1 的 string（charAt 取），集合判断沿用同一字符；
 * 端点与 substring 全是 UTF-16 code unit，与 Kotlin 的 String 下标一致。
 */
export class RuleBasedSpeechSegmenter {
  static readonly VERSION: string = 'rule-segmenter-v3-content-split';

  /** 上游 quotePairs：开引号 -> 闭引号。ASCII 单引号与自身配对（英文撇号由 isWordApostrophe 排除）。 */
  private static readonly quoteOpens: string[] = ['\u201C', '\u2018', '\u300C', '\u300E', '"', '\''];
  private static readonly quoteCloses: string[] = ['\u201D', '\u2019', '\u300D', '\u300F', '"', '\''];
  private static readonly sentencePunctuation: Set<string> =
    new Set<string>(['\u3002', '\uFF01', '\uFF1F', '\u2026', '!', '?']);
  private static readonly thoughtCueRegex: RegExp =
    new RegExp('(?:心想|心道|暗道|想道)[，,：:\\s]*$');
  private static readonly speechCueRegex: RegExp =
    new RegExp('(?:说|说道|问|问道|答|答道|喊|喊道|叫|叫道|喝道|笑道|低声道|沉声道|怒道|开口道)$');
  private static readonly letterOrDigitRegex: RegExp = new RegExp('[\\p{L}\\p{N}]', 'u');

  private static closeCharOf(open: string): string {
    for (let i = 0; i < RuleBasedSpeechSegmenter.quoteOpens.length; i++) {
      if (RuleBasedSpeechSegmenter.quoteOpens[i] === open) {
        return RuleBasedSpeechSegmenter.quoteCloses[i];
      }
    }
    return open;
  }

  private static isQuoteChar(ch: string): boolean {
    for (const open of RuleBasedSpeechSegmenter.quoteOpens) {
      if (open === ch) {
        return true;
      }
    }
    return false;
  }

  static segment(paragraphs: CanonicalSpeechParagraph[],
    policy: ContentSplitPolicy | null = null): SpeechSegmentDraft[] {
    if (paragraphs.length === 0) {
      return [];
    }
    if (policy !== null && !policy.allowRoleSplits) {
      const simple: SpeechSegmentDraft[] = [];
      for (const paragraph of paragraphs) {
        if (paragraph.text.length === 0) {
          continue;
        }
        simple.push(RuleBasedSpeechSegmenter.makeSegment(paragraph, 0, paragraph.text.length,
          SpeechRoleType.Narrator, 0.95, ''));
      }
      return simple;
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
        const quote: OpenQuote = openQuote;
        const close: number = text.indexOf(quote.close);
        if (close < 0) {
          result.push(RuleBasedSpeechSegmenter.makeSegment(paragraph, 0, text.length,
            quote.roleType, 0.68, quote.emotion));
          continue;
        }
        result.push(RuleBasedSpeechSegmenter.makeSegment(paragraph, 0, close + 1,
          quote.roleType, 0.68, quote.emotion));
        cursor = close + 1;
        openQuote = null;
      }
      while (cursor < text.length) {
        const openIndex: number = RuleBasedSpeechSegmenter.indexOfNextQuote(text, cursor);
        if (openIndex < 0) {
          RuleBasedSpeechSegmenter.addPlainSegments(result, paragraph, cursor, text.length);
          break;
        }
        RuleBasedSpeechSegmenter.addPlainSegments(result, paragraph, cursor, openIndex);
        const open: string = text.charAt(openIndex);
        const closeChar: string = RuleBasedSpeechSegmenter.closeCharOf(open);
        const closeIndex: number = text.indexOf(closeChar, openIndex + 1);
        const roleType: SpeechRoleType =
          RuleBasedSpeechSegmenter.quoteRole(text, openIndex, closeIndex);
        const context: string = text.substring(Math.max(openIndex - 32, 0), openIndex);
        const spokenText: string = text.substring(openIndex + 1,
          closeIndex < 0 ? text.length : closeIndex);
        const emotion: string = roleType === SpeechRoleType.Narrator ? ''
          : SpeechEmotionDetector.detect(spokenText, context);
        if (closeIndex < 0) {
          result.push(RuleBasedSpeechSegmenter.makeSegment(paragraph, openIndex, text.length,
            roleType, 0.68, emotion));
          openQuote = new OpenQuote(closeChar, roleType, emotion);
          break;
        }
        result.push(RuleBasedSpeechSegmenter.makeSegment(paragraph, openIndex, closeIndex + 1,
          roleType, 0.72, emotion));
        cursor = closeIndex + 1;
      }
    }
    return RuleBasedSpeechSegmenter.mergeAdjacent(result);
  }

  private static addPlainSegments(output: SpeechSegmentDraft[], paragraph: CanonicalSpeechParagraph,
    start: number, end: number): void {
    if (start >= end) {
      return;
    }
    const text: string = paragraph.text;
    let colon: number = -1;
    for (let i = start; i < end; i++) {
      if (text.charAt(i) === '\uFF1A' || text.charAt(i) === ':') {
        colon = i;
        break;
      }
    }
    if (colon >= 0) {
      const cue: string = text.substring(start, colon).trimEnd();
      if (cue.length >= 1 && cue.length <= 24 &&
        RuleBasedSpeechSegmenter.speechCueRegex.test(cue)) {
        output.push(RuleBasedSpeechSegmenter.makeSegment(paragraph, start, colon + 1,
          SpeechRoleType.Narrator, 0.9, ''));
        if (colon + 1 < end) {
          const emotion: string = SpeechEmotionDetector.detect(text.substring(colon + 1, end), cue);
          output.push(RuleBasedSpeechSegmenter.makeSegment(paragraph, colon + 1, end,
            SpeechRoleType.Character, 0.58, emotion));
        }
        return;
      }
    }
    output.push(RuleBasedSpeechSegmenter.makeSegment(paragraph, start, end,
      SpeechRoleType.Narrator, 0.95, ''));
  }

  private static quoteRole(text: string, openIndex: number, closeIndex: number): SpeechRoleType {
    const contextBefore: string = text.substring(Math.max(openIndex - 24, 0), openIndex);
    if (RuleBasedSpeechSegmenter.thoughtCueRegex.test(contextBefore)) {
      return SpeechRoleType.Thought;
    }
    if (closeIndex < 0) {
      return SpeechRoleType.Character;
    }
    const inner: string = text.substring(openIndex + 1, closeIndex).trim();
    let hasSentencePunctuation: boolean = false;
    for (const ch of inner.split('')) {
      if (RuleBasedSpeechSegmenter.sentencePunctuation.has(ch)) {
        hasSentencePunctuation = true;
        break;
      }
    }
    if (inner.length >= 6 || hasSentencePunctuation) {
      return SpeechRoleType.Character;
    }
    return SpeechRoleType.Narrator;
  }

  private static indexOfNextQuote(text: string, start: number): number {
    let index: number = start;
    while (index < text.length) {
      const value: string = text.charAt(index);
      if (RuleBasedSpeechSegmenter.isQuoteChar(value) &&
        !RuleBasedSpeechSegmenter.isWordApostrophe(text, index)) {
        return index;
      }
      index++;
    }
    return -1;
  }

  private static isWordApostrophe(text: string, index: number): boolean {
    if (text.charAt(index) !== '\'') {
      return false;
    }
    const before: string = index > 0 ? text.charAt(index - 1) : '';
    const after: string = index + 1 < text.length ? text.charAt(index + 1) : '';
    return before.length > 0 && RuleBasedSpeechSegmenter.letterOrDigitRegex.test(before) &&
      after.length > 0 && RuleBasedSpeechSegmenter.letterOrDigitRegex.test(after);
  }

  private static makeSegment(paragraph: CanonicalSpeechParagraph, start: number, end: number,
    roleType: SpeechRoleType, confidence: number, emotion: string): SpeechSegmentDraft {
    const segment = new SpeechSegmentDraft();
    segment.paragraphIndex = paragraph.index;
    segment.start = start;
    segment.end = end;
    segment.chapterPosition = paragraph.chapterPosition + start;
    segment.text = paragraph.text.substring(start, end);
    segment.roleType = roleType;
    segment.confidence = confidence;
    segment.emotion = emotion;
    segment.source = SpeechResolutionSource.Rule;
    return segment;
  }

  private static mergeAdjacent(segments: SpeechSegmentDraft[]): SpeechSegmentDraft[] {
    if (segments.length < 2) {
      return segments;
    }
    const result: SpeechSegmentDraft[] = [];
    for (const segment of segments) {
      const previous: SpeechSegmentDraft | null = result.length === 0
        ? null : result[result.length - 1];
      if (previous !== null && previous.paragraphIndex === segment.paragraphIndex &&
        previous.end === segment.start && previous.roleType === segment.roleType &&
        previous.source === segment.source && previous.emotion === segment.emotion) {
        previous.end = segment.end;
        previous.text = previous.text + segment.text;
        previous.confidence = Math.min(previous.confidence, segment.confidence);
      } else {
        result.push(segment);
      }
    }
    return result;
  }
}

/** 上游私有 data class OpenQuote。 */
class OpenQuote {
  close: string = '';
  roleType: SpeechRoleType = SpeechRoleType.Character;
  emotion: string = '';

  constructor(close: string, roleType: SpeechRoleType, emotion: string) {
    this.close = close;
    this.roleType = roleType;
    this.emotion = emotion;
  }
}
