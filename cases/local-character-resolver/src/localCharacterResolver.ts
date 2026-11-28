// LocalCharacterSpeakerResolver.kt 的 1:1 转写：io.legado.app.help.readaloud.resolve
// 上游：app/src/main/java/io/legado/app/help/readaloud/resolve/LocalCharacterSpeakerResolver.kt（108 行）
//      （harmony/ohos7 基线；闭包 includeLoc 343、coupled 0、unresolved 0、manualExtractions 0）
//
// 1:1 项：对象名 / 函数名、分支顺序、正则结构、别名归一化字符集、UTF-16 code unit 下标语义。
//
// 结构映射（Kotlin → TS/ArkTS，均为语言构造差异，不是语义差异）：
//   object LocalCharacterSpeakerResolver            → 静态成员类
//   data class ChapterSpeechSegment / SpeakerCharacter → 带 readonly 字段的类（只保留被测路径消费的字段）
//   enum SpeechRoleType / SpeechResolutionSource    → 字符串常量（与上游 storageValue 逐字一致）
//   linkedMapOf 别名 → 候选人                        → MapEntry 数组（保持插入序，等价 LinkedHashMap）
//   Regex.escape(alias)                             → regexEscape(alias)：元字符逐个加反斜杠，
//                                                     是 Kotlin \Q…\E 的等价展开
//   Regex 的 \s（Java 口径 = 空格/\t/\n/\x0B/\f/\r）→ 显式字符类 WS_CHARS（不用 JS 的 \s 口径，
//                                                     后者多出 \u00a0 等 28 个码点）
//   String.trim(vararg chars)                       → kotlinTrimChars：两端去掉集合内任意字符
//   String.trim() / isBlank()                       → kotlinTrim / kotlinIsBlank（Char.isWhitespace 全口径）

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

export function kotlinIsBlank(text: string): boolean {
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
export function kotlinTrimChars(text: string, chars: string[]): string {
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
const REGEX_META: string = "\\^$.|?*+()[]{}";

export function regexEscape(literal: string): string {
  let out: string = "";
  for (let index: number = 0; index < literal.length; index = index + 1) {
    const ch: string = literal.charAt(index);
    if (REGEX_META.indexOf(ch) >= 0) {
      out = out + "\\" + ch;
    } else {
      out = out + ch;
    }
  }
  return out;
}

/** Java 正则 \s 的字符集合（不含 \u00a0 等 Unicode 空白）。 */
const WS: string = " \\t\\n\\u000b\\f\\r";
/** Java 正则 \s+ */
const WS_RUN = new RegExp("[" + WS + "]+");

export const ROLE_CHARACTER: string = "character";
export const ROLE_THOUGHT: string = "thought";

export const SOURCE_RULE: string = "rule";
export const SOURCE_LOCAL: string = "local";

const CONTEXT_LENGTH: number = 64;

const SPEECH_VERB: string =
  "(?:\\u8bf4\\u9053|\\u8bf4|\\u95ee\\u9053|\\u95ee|\\u7b54\\u9053|\\u7b54|\\u558a\\u9053|\\u558a|\\u53eb\\u9053|\\u53eb|\\u559d\\u9053|\\u7b11\\u9053|\\u4f4e\\u58f0\\u9053|\\u6c89\\u58f0\\u9053|\\u6012\\u9053|\\u5f00\\u53e3\\u9053)";
const THOUGHT_VERB: string = "(?:\\u5fc3\\u60f3|\\u5fc3\\u9053|\\u6697\\u9053|\\u60f3\\u9053)";
/** 别名前的边界：(?<![\p{L}\p{N}_])，避免「老张三」里的「张三」被当成说话人。 */
const BOUNDARY: string = "(?<![\\p{L}\\p{N}_])";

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

/** ChapterSpeechSegment（ReadAloudSpeechModels.kt:96）：只保留解析路径读写的字段。 */
export class ChapterSpeechSegment {
  readonly id: string;
  readonly analysisId: string;
  readonly bookUrl: string;
  readonly chapterIndex: number;
  readonly paragraphIndex: number;
  readonly start: number;
  readonly end: number;
  readonly chapterPosition: number;
  readonly text: string;
  readonly roleType: string;
  readonly characterId: string | null;
  readonly characterName: string;
  readonly emotion: string;
  readonly voiceEffect: string;
  readonly confidence: number;
  readonly source: string;
  readonly userLocked: boolean;
  readonly createdAt: number;
  readonly updatedAt: number;

  constructor(
    id: string,
    analysisId: string,
    bookUrl: string,
    chapterIndex: number,
    paragraphIndex: number,
    start: number,
    end: number,
    chapterPosition: number,
    text: string,
    roleType: string,
    characterId: string | null,
    characterName: string,
    emotion: string,
    voiceEffect: string,
    confidence: number,
    source: string,
    userLocked: boolean,
    createdAt: number,
    updatedAt: number,
  ) {
    this.id = id;
    this.analysisId = analysisId;
    this.bookUrl = bookUrl;
    this.chapterIndex = chapterIndex;
    this.paragraphIndex = paragraphIndex;
    this.start = start;
    this.end = end;
    this.chapterPosition = chapterPosition;
    this.text = text;
    this.roleType = roleType;
    this.characterId = characterId;
    this.characterName = characterName;
    this.emotion = emotion;
    this.voiceEffect = voiceEffect;
    this.confidence = confidence;
    this.source = source;
    this.userLocked = userLocked;
    this.createdAt = createdAt;
    this.updatedAt = updatedAt;
  }

  /** Kotlin segment.copy(characterId=, characterName=, confidence=, source=)。 */
  copyResolved(characterId: string, characterName: string, confidence: number, source: string): ChapterSpeechSegment {
    return new ChapterSpeechSegment(
      this.id,
      this.analysisId,
      this.bookUrl,
      this.chapterIndex,
      this.paragraphIndex,
      this.start,
      this.end,
      this.chapterPosition,
      this.text,
      this.roleType,
      characterId,
      characterName,
      this.emotion,
      this.voiceEffect,
      confidence,
      source,
      this.userLocked,
      this.createdAt,
      this.updatedAt,
    );
  }
}

/** SpeakerCharacter（ReadAloudSpeechModels.kt:189）。 */
export class SpeakerCharacter {
  readonly id: string;
  readonly name: string;
  readonly aliases: string[];
  readonly role: string;
  readonly voiceGender: string;
  readonly voiceAgeBand: string;
  readonly updatedAt: number;

  constructor(
    id: string,
    name: string,
    aliases: string[],
    role: string,
    voiceGender: string,
    voiceAgeBand: string,
    updatedAt: number,
  ) {
    this.id = id;
    this.name = name;
    this.aliases = aliases;
    this.role = role;
    this.voiceGender = voiceGender;
    this.voiceAgeBand = voiceAgeBand;
    this.updatedAt = updatedAt;
  }
}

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
    const verbs: string = "(?:" + SPEECH_VERB + "|" + THOUGHT_VERB + ")";
    this.beforeSpeech = new RegExp(
      BOUNDARY + escaped + "[" + WS + "]*" + verbs + "?[" + WS + "]*[\\uff1a:]" + "[" + WS + "]*$",
      "u",
    );
    this.beforeVerb = new RegExp(
      BOUNDARY + escaped + "[" + WS + "]*" + verbs + "[" + WS + "]*[\\uff0c," + WS + "]*$",
      "u",
    );
    this.after = new RegExp(
      "^[\\uff0c,\\u3002.!\\uff01?\\uff1f" + WS + "]*" + BOUNDARY + escaped + "[" + WS + "]*" + verbs,
      "u",
    );
    this.thought = new RegExp(
      BOUNDARY + escaped + "[" + WS + "]*" + THOUGHT_VERB + "[" + WS + "]*[\\uff0c,\\uff1a:" + WS + "]*$",
      "u",
    );
  }

  matchesBefore(context: string, roleType: string): boolean {
    const thoughtMatch: boolean = roleType === ROLE_THOUGHT ? this.thought.test(context) : false;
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
  const TRIMMED: string[] = [
    "\u201c", "\u201d", "\u2018", "\u2019", "\"", "'", "\u300a", "\u300b",
    "\uff0c", ",", "\u3002", "\uff1a", ":",
  ];
  return kotlinTrimChars(text, TRIMMED).replace(WS_RUN, "");
}

function shouldResolve(segment: ChapterSpeechSegment): boolean {
  return !segment.userLocked &&
    segment.characterId === null &&
    (segment.roleType === ROLE_CHARACTER || segment.roleType === ROLE_THOUGHT);
}

function containsCharacterId(list: SpeakerCharacter[], id: string): boolean {
  for (const item of list) {
    if (item.id === id) {
      return true;
    }
  }
  return false;
}

export class LocalCharacterSpeakerResolver {
  static readonly VERSION: string = "local-character-resolver-v1";

  static resolve(
    paragraphs: CanonicalSpeechParagraph[],
    segments: ChapterSpeechSegment[],
    characters: SpeakerCharacter[],
  ): ChapterSpeechSegment[] {
    if (segments.length === 0 || characters.length === 0) {
      return segments;
    }
    const paragraphsByIndex: CanonicalSpeechParagraph[] = [];
    for (const paragraph of paragraphs) {
      paragraphsByIndex[paragraph.index] = paragraph;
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
      if (segment.paragraphIndex < 0 || segment.paragraphIndex >= paragraphsByIndex.length) {
        result.push(segment);
        continue;
      }
      const paragraph: CanonicalSpeechParagraph = paragraphsByIndex[segment.paragraphIndex];
      if (paragraph === undefined) {
        result.push(segment);
        continue;
      }
      const length: number = paragraph.text.length;
      const start: number = clamp(segment.start, 0, length);
      const end: number = clamp(segment.end, start, length);
      const beforeStart: number = start - CONTEXT_LENGTH > 0 ? start - CONTEXT_LENGTH : 0;
      const before: string = paragraph.text.substring(beforeStart, start);
      const after: string = paragraph.text.substring(end, end + CONTEXT_LENGTH);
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
      result.push(
        segment.copyResolved(
          character.id,
          character.name,
          Math.max(segment.confidence, 0.94),
          SOURCE_LOCAL,
        ),
      );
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
    result.sort((left: AliasCandidate, right: AliasCandidate): number => right.alias.length - left.alias.length);
    return result;
  }
}
