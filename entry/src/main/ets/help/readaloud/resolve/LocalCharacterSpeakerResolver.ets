import {
  CanonicalSpeechParagraph,
  ChapterSpeechSegment,
  SpeechResolutionSource,
  SpeechRoleType,
} from '../../../model/audio/ReadAloudTypes';
import { SpeakerCharacter } from '../../../domain/usecase/ResolveLocalSpeakersUseCase';

/**
 * LocalCharacterSpeakerResolver —— 上游 help/readaloud/resolve/LocalCharacterSpeakerResolver.kt
 * （108 行，object）逐项复刻。上游 pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 1:1 项：对象名 / 常量 VERSION / 函数名与分支顺序 / 正则结构 / 别名归一化字符集 /
 * UTF-16 code unit 下标语义（before = 前 64 code unit、after = 后 64 code unit）。
 *
 * 结构映射（Kotlin → ArkTS，均为语言构造差异，不是语义差异）：
 *   object LocalCharacterSpeakerResolver               → 静态成员类
 *   segment.copy(...)                                  → copyResolved(segment, ...) 新建同字段对象
 *   Regex.escape(alias)                                → regexEscape(alias)：正则元字符逐个加反斜杠
 *   Regex 的 \s（Java 口径 = 空格/\t/\n/\x0B/\f/\r） → 显式字符类 WS（不用 JS 的 \s 口径，
 *                                                        后者多出 U+00A0 等 28 个码点）
 *   String.trim() / isBlank()                          → kotlinTrim / kotlinIsBlank（Char.isWhitespace 全口径）
 *   String.trim(vararg chars)                          → kotlinTrimChars：两端去掉集合内任意字符
 *   linkedMapOf 别名 → 候选人                           → 保序数组 AliasOwners（等价 LinkedHashMap 插入序）
 *   paragraphs.associateBy(index)                      → Map<number, CanonicalSpeechParagraph>（重复 index 后者覆盖）
 *
 * ArkTS 运行面差异（行为等价，见 cases/readaloud-local-resolver/README.md 证据边界）：
 *   (?<![\p{L}\p{N}_])（负向后行断言）→ (?:^|[^\p{L}\p{N}_])（前导消费一个非词字符）。
 *   正则只做 containsMatchIn 布尔判定且锚定 $，消费前导字符不改变「alias 前紧邻字符不是
 *   字母/数字/下划线，或 alias 位于串首」这一判据。afterRegex 里该断言前导的字符集
 *   全是非词字符（或串首），断言恒真，故省略。
 *   依据：本仓 known-deviations 记载 lookbehind 在 ArkTS 上不保证可用（
 *   TranslationDictionaryPolicy.ets / SearchBooksUseCase.ets 同款处置）。
 */

/** Kotlin Char.isWhitespace（= Character.isWhitespace || Character.isSpaceChar）全口径。 */
function isKotlinWhitespace(code: number): boolean {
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

function kotlinTrim(text: string): string {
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

function kotlinIsBlank(text: string): boolean {
  let index: number = 0;
  while (index < text.length) {
    if (!isKotlinWhitespace(text.charCodeAt(index))) {
      return false;
    }
    index = index + 1;
  }
  return true;
}

/** Kotlin String.trim(vararg charsToTrim)：两端去掉集合内任意字符。 */
function kotlinTrimChars(text: string, chars: string[]): string {
  let start: number = 0;
  let end: number = text.length;
  while (start < end && chars.indexOf(text.charAt(start)) >= 0) {
    start = start + 1;
  }
  while (end > start && chars.indexOf(text.charAt(end - 1)) >= 0) {
    end = end - 1;
  }
  return text.substring(start, end);
}

/** Kotlin Regex.escape 的等价展开：只有正则元字符需要反斜杠。 */
const REGEX_META: string = '\\^$.|?*+()[]{}';

function regexEscape(literal: string): string {
  let out: string = '';
  for (let index: number = 0; index < literal.length; index = index + 1) {
    const ch: string = literal.charAt(index);
    if (REGEX_META.indexOf(ch) >= 0) {
      out = out + '\\' + ch;
    } else {
      out = out + ch;
    }
  }
  return out;
}

/** Java 正则 \s 的字符集合（不含 U+00A0 等 Unicode 空白）。 */
const WS: string = ' \\t\\n\\u000b\\f\\r';
const WS_RUN: RegExp = new RegExp('[' + WS + ']+');

/** 别名边界：(?<![\p{L}\p{N}_]) 的前导消费等价写法（见文件头 ArkTS 运行面差异）。 */
const BOUNDARY_PREFIX: string = '(?:^|[^\\p{L}\\p{N}_])';

const CONTEXT_LENGTH: number = 64;

const SPEECH_VERB: string =
  '(?:说道|说|问道|问|答道|答|喊道|喊|叫道|叫|喝道|笑道|低声道|沉声道|怒道|开口道)';
const THOUGHT_VERB: string = '(?:心想|心道|暗道|想道)';

/** 别名归一化要去掉的两端点字符（上游 trim('“','”','‘','’','"','\'','《','》','，',',','。','：',':')）。 */
const TRIMMED_ALIAS_CHARS: string[] = [
  '\u201c', '\u201d', '\u2018', '\u2019', '"', "'", '\u300a', '\u300b',
  '\uff0c', ',', '\u3002', '\uff1a', ':',
];

class AliasCandidate {
  readonly alias: string;
  readonly character: SpeakerCharacter;
  private readonly beforeSpeech: RegExp;
  private readonly beforeVerb: RegExp;
  private readonly after: RegExp;
  private readonly thought: RegExp;

  constructor(alias: string, character: SpeakerCharacter) {
    this.alias = alias;
    this.character = character;
    const escaped: string = regexEscape(alias);
    const verbs: string = '(?:' + SPEECH_VERB + '|' + THOUGHT_VERB + ')';
    this.beforeSpeech = new RegExp(
      BOUNDARY_PREFIX + escaped + '[' + WS + ']*' + verbs + '?[' + WS + ']*[\\uff1a:][' + WS + ']*$', 'u');
    this.beforeVerb = new RegExp(
      BOUNDARY_PREFIX + escaped + '[' + WS + ']*' + verbs + '[' + WS + ']*[\\uff0c,' + WS + ']*$', 'u');
    this.after = new RegExp(
      '^[\\uff0c,\\u3002.!\\uff01?\\uff1f' + WS + ']*' + escaped + '[' + WS + ']*' + verbs, 'u');
    this.thought = new RegExp(
      BOUNDARY_PREFIX + escaped + '[' + WS + ']*' + THOUGHT_VERB + '[' + WS + ']*[\\uff0c,\\uff1a:' + WS + ']*$', 'u');
  }

  matchesBefore(context: string, roleType: SpeechRoleType): boolean {
    const thoughtMatch: boolean = roleType === SpeechRoleType.Thought ? this.thought.test(context) : false;
    return thoughtMatch || this.beforeSpeech.test(context) || this.beforeVerb.test(context);
  }

  matchesAfter(context: string): boolean {
    return this.after.test(context);
  }
}

class AliasOwners {
  readonly alias: string;
  readonly owners: SpeakerCharacter[];

  constructor(alias: string, owners: SpeakerCharacter[]) {
    this.alias = alias;
    this.owners = owners;
  }
}

function clamp(value: number, low: number, high: number): number {
  if (value < low) {
    return low;
  }
  if (value > high) {
    return high;
  }
  return value;
}

function normalizeAlias(text: string): string {
  return kotlinTrimChars(kotlinTrim(text), TRIMMED_ALIAS_CHARS).replace(WS_RUN, '');
}

function shouldResolve(segment: ChapterSpeechSegment): boolean {
  return !segment.userLocked &&
    segment.characterId === null &&
    (segment.roleType === SpeechRoleType.Character || segment.roleType === SpeechRoleType.Thought);
}

function containsCharacterId(list: SpeakerCharacter[], id: string): boolean {
  for (const item of list) {
    if (item.id === id) {
      return true;
    }
  }
  return false;
}

/** 上游 segment.copy(characterId=, characterName=, confidence=, source=) 的逐字段复制。 */
function copyResolved(segment: ChapterSpeechSegment, characterId: string, characterName: string,
  confidence: number, source: SpeechResolutionSource): ChapterSpeechSegment {
  const copy: ChapterSpeechSegment = new ChapterSpeechSegment();
  copy.id = segment.id;
  copy.analysisId = segment.analysisId;
  copy.bookUrl = segment.bookUrl;
  copy.chapterIndex = segment.chapterIndex;
  copy.paragraphIndex = segment.paragraphIndex;
  copy.start = segment.start;
  copy.end = segment.end;
  copy.chapterPosition = segment.chapterPosition;
  copy.text = segment.text;
  copy.roleType = segment.roleType;
  copy.characterId = characterId;
  copy.characterName = characterName;
  copy.emotion = segment.emotion;
  copy.voiceEffect = segment.voiceEffect;
  copy.confidence = confidence;
  copy.source = source;
  copy.userLocked = segment.userLocked;
  copy.createdAt = segment.createdAt;
  copy.updatedAt = segment.updatedAt;
  return copy;
}

export class LocalCharacterSpeakerResolver {
  static readonly VERSION: string = 'local-character-resolver-v1';

  static resolve(paragraphs: CanonicalSpeechParagraph[], segments: ChapterSpeechSegment[],
    characters: SpeakerCharacter[]): ChapterSpeechSegment[] {
    if (segments.length === 0 || characters.length === 0) {
      return segments;
    }
    const paragraphsByIndex: Map<number, CanonicalSpeechParagraph> =
      new Map<number, CanonicalSpeechParagraph>();
    for (const paragraph of paragraphs) {
      paragraphsByIndex.set(paragraph.index, paragraph);
    }
    const aliases: AliasCandidate[] = LocalCharacterSpeakerResolver.buildAliasCandidates(characters);
    if (aliases.length === 0) {
      return segments;
    }

    const result: ChapterSpeechSegment[] = [];
    for (const segment of segments) {
      if (!shouldResolve(segment)) {
        result.push(segment);
        continue;
      }
      const paragraph: CanonicalSpeechParagraph | undefined = paragraphsByIndex.get(segment.paragraphIndex);
      if (paragraph === undefined) {
        result.push(segment);
        continue;
      }
      const paragraphText: string = paragraph.text;
      const length: number = paragraphText.length;
      const start: number = clamp(segment.start, 0, length);
      const end: number = clamp(segment.end, start, length);
      const beforeStart: number = start - CONTEXT_LENGTH > 0 ? start - CONTEXT_LENGTH : 0;
      const before: string = paragraphText.substring(beforeStart, start);
      const after: string = paragraphText.substring(end, end + CONTEXT_LENGTH);
      const matches: SpeakerCharacter[] = [];
      for (const candidate of aliases) {
        if (candidate.matchesBefore(before, segment.roleType) || candidate.matchesAfter(after)) {
          if (!containsCharacterId(matches, candidate.character.id)) {
            matches.push(candidate.character);
            if (matches.length === 2) {
              break;
            }
          }
        }
      }
      if (matches.length !== 1) {
        result.push(segment);
        continue;
      }
      const character: SpeakerCharacter = matches[0];
      result.push(copyResolved(segment, character.id, character.name,
        Math.max(segment.confidence, 0.94), SpeechResolutionSource.Local));
    }
    return result;
  }

  private static buildAliasCandidates(characters: SpeakerCharacter[]): AliasCandidate[] {
    const ownersByAlias: AliasOwners[] = [];
    for (const character of characters) {
      const candidates: string[] = [character.name];
      for (const alias of character.aliases) {
        candidates.push(alias);
      }
      const normalized: string[] = [];
      for (const raw of candidates) {
        const alias: string = normalizeAlias(raw);
        if (!kotlinIsBlank(alias) && normalized.indexOf(alias) < 0) {
          normalized.push(alias);
        }
      }
      for (const alias of normalized) {
        let entry: AliasOwners | null = null;
        for (const existing of ownersByAlias) {
          if (existing.alias === alias) {
            entry = existing;
            break;
          }
        }
        if (entry === null) {
          entry = new AliasOwners(alias, []);
          ownersByAlias.push(entry);
        }
        entry.owners.push(character);
      }
    }
    const result: AliasCandidate[] = [];
    for (const entry of ownersByAlias) {
      const unique: SpeakerCharacter[] = [];
      for (const owner of entry.owners) {
        if (!containsCharacterId(unique, owner.id)) {
          unique.push(owner);
        }
      }
      if (unique.length === 1) {
        result.push(new AliasCandidate(entry.alias, unique[0]));
      }
    }
    result.sort((left: AliasCandidate, right: AliasCandidate): number =>
      right.alias.length - left.alias.length);
    return result;
  }
}
