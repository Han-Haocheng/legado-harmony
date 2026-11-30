import { DictPair } from './TranslationModels';

/**
 * 上游 domain/model/TranslationDictionaryPolicy.kt（140 行）的 1:1 落地。
 *
 * 术语表策略三件套：归一化（比较用键）、新词条准入（别把 the/a/an、缩写、小写普通词收进表）、
 * 相关性选择（只把本章出现的术语塞进提示词），外加合并规则（处理 Mr Smith / Smith 这类敬称变体）。
 *
 * 自检（输入 → 期望，手算自上游代码）：
 *  A. normalizeOriginal(" Mr.  Smith ")        → "mr smith"（敬称去尾点并保留原大小写后再整体小写）
 *  B. normalizeOriginal("DR Who")              → "dr who"
 *  C. normalizeOriginal("Doctor Who")          → "doctor who"（不在敬称表里，不动）
 *  D. isValidNewOriginal("Jack")               → true（首字母大写）
 *  E. isValidNewOriginal("jack")               → false（小写普通词，没有大写、无双大写、非全大写）
 *  F. isValidNewOriginal("the a")              → false（两个都是停用词，contentTokens 为空）
 *  G. isValidNewOriginal("iPhone")             → true（第二个字母起有大写）
 *  H. isValidNewOriginal("NASA")               → true（多字母且全大写）
 *  I. isValidNewOriginal("杰克")               → true（非拉丁文字直接放行）
 *  J. isValidNewOriginal("Mr")                 → false（长度 <= 1 的 token，且它本身是敬称停用词）
 *  K. selectRelevantPairs([("Jack","杰克")], "Jack went home")                     → 保留
 *  L. selectRelevantPairs([("Jack","杰克")], "Rose went home")                     → 丢弃
 *  M. selectRelevantPairs([("Mr Smith","史密斯先生")], "Smith arrived")            → 保留（去掉敬称后命中）
 *  N. selectRelevantPairs([("Harry Potter","哈利·波特")], "Potter smiled")         → 保留（多 token 专名任一命中）
 *  O. mergeDiscoveredPairs([("Jack","杰克")], [(" jack ","雅克")])                   → 丢弃重复（归一化相同）
 *  P. mergeDiscoveredPairs([("Smith","史密斯")], [("Mr Smith","史密斯先生")])       → 丢弃（敬称变体已存在）
 *
 * 已知实现差异（只影响判定细节，不影响上表）：
 *  - 上游用 `[\\p{L}\\p{N}]+` 与 `Character.isLetter`：ArkTS 的 Unicode 属性正则/字符分类不可靠，
 *    这里用「显式码段 + 手写 isLetterCode/isDigit」覆盖拉丁、CJK、假名、谚文、西里尔、希腊、阿拉伯；
 *    表外文字会被当成「非字母」→ 走 isValidNewOriginal 的「非拉丁直接放行」分支（与上游结论同向）。
 *  - 上游 containsTokenSequence 用带 lookbehind 的正则；这里改成等价写法：正则匹配后用
 *    「前后一个字符不是字母/数字」手工判边界（lookbehind 在 ArkTS 上不保证可用）。
 */
export class TranslationDictionaryPolicy {
  static readonly HONORIFICS: string[] = ['mr', 'mrs', 'ms', 'miss', 'dr', 'sir', 'lady', 'lord',
    'professor', 'prof', 'captain', 'capt', 'king', 'queen', 'prince', 'princess'];
  static readonly STOP_WORDS: string[] = ['mr', 'mrs', 'ms', 'miss', 'dr', 'sir', 'lady', 'lord',
    'professor', 'prof', 'captain', 'capt', 'king', 'queen', 'prince', 'princess',
    'the', 'a', 'an', 'of', 'and', 'to', 'or', 'for', 'in', 'on', 'at', 'by'];

  static normalizeOriginal(value: string): string {
    const collapsed: string = TranslationDictionaryPolicy.collapseWhitespace(value);
    const tokens: string[] = collapsed.split(' ');
    if (tokens.length > 0) {
      const first: string = TranslationDictionaryPolicy.removeSuffixDot(tokens[0]);
      if (TranslationDictionaryPolicy.HONORIFICS.indexOf(first.toLowerCase()) >= 0) {
        tokens[0] = first;
      }
    }
    return tokens.join(' ').toLowerCase();
  }

  static isValidNewOriginal(value: string): boolean {
    const normalized: string = TranslationDictionaryPolicy.collapseWhitespace(value);
    if (normalized.length === 0) {
      return false;
    }
    let hasLetter: boolean = false;
    for (const ch of normalized) {
      if (TranslationDictionaryPolicy.isLetterCode(ch.codePointAt(0) ?? 0)) {
        hasLetter = true;
        break;
      }
    }
    if (!hasLetter) {
      return false;
    }
    if (!TranslationDictionaryPolicy.isPrimarilyLatin(normalized)) {
      return true;
    }
    const tokens: string[] = TranslationDictionaryPolicy.tokenize(normalized);
    if (tokens.length === 2 && TranslationDictionaryPolicy.isArticle(tokens[0])
      && TranslationDictionaryPolicy.codePointCount(tokens[1]) === 1
      && TranslationDictionaryPolicy.firstCodePointIsUppercase(tokens[1])) {
      return true;
    }
    const contentTokens: string[] = tokens.filter((token: string): boolean => {
      return TranslationDictionaryPolicy.STOP_WORDS.indexOf(token.toLowerCase()) < 0;
    });
    for (const token of contentTokens) {
      if (TranslationDictionaryPolicy.isProperNameToken(token)) {
        return true;
      }
    }
    return tokens.length > 1 && contentTokens.length === 1
      && TranslationDictionaryPolicy.codePointCount(contentTokens[0]) === 1
      && TranslationDictionaryPolicy.firstCodePointIsUppercase(contentTokens[0]);
  }

  static selectRelevantPairs(pairs: DictPair[], chunk: string): DictPair[] {
    const selected: DictPair[] = [];
    for (const pair of pairs) {
      const original: string = TranslationDictionaryPolicy.collapseWhitespace(pair.original);
      if (original.length === 0) {
        continue;
      }
      if (TranslationDictionaryPolicy.containsTokenSequence(chunk, original)) {
        selected.push(pair);
        continue;
      }
      const baseName: string | null = TranslationDictionaryPolicy.stripLeadingHonorific(original);
      if (baseName !== null && TranslationDictionaryPolicy.containsTokenSequence(chunk, baseName)) {
        selected.push(pair);
        continue;
      }
      const tokens: string[] = TranslationDictionaryPolicy.tokenize(original).filter((token: string): boolean => {
        return TranslationDictionaryPolicy.STOP_WORDS.indexOf(token.toLowerCase()) < 0;
      }).filter((token: string): boolean => TranslationDictionaryPolicy.isProperNameToken(token));
      if (tokens.length > 1) {
        let matched: boolean = false;
        for (const token of tokens) {
          if (TranslationDictionaryPolicy.containsTokenSequence(chunk, token)) {
            matched = true;
            break;
          }
        }
        if (matched) {
          selected.push(pair);
        }
      }
    }
    return selected;
  }

  static mergeDiscoveredPairs(existing: DictPair[], discovered: DictPair[]): DictPair[] {
    const merged: DictPair[] = existing.slice();
    for (const rawPair of discovered) {
      const pair: DictPair = new DictPair(TranslationDictionaryPolicy.collapseWhitespace(rawPair.original),
        rawPair.translation.trim());
      if (pair.original.length === 0 || pair.translation.length === 0) {
        continue;
      }
      const normalized: string = TranslationDictionaryPolicy.normalizeOriginal(pair.original);
      let duplicated: boolean = false;
      for (const existingPair of merged) {
        if (TranslationDictionaryPolicy.normalizeOriginal(existingPair.original) === normalized) {
          duplicated = true;
          break;
        }
      }
      if (duplicated) {
        continue;
      }
      const candidateBase: string | null = TranslationDictionaryPolicy.stripLeadingHonorific(pair.original);
      if (candidateBase !== null) {
        const normalizedBase: string = TranslationDictionaryPolicy.normalizeOriginal(candidateBase);
        let baseDuplicated: boolean = false;
        for (const existingPair of merged) {
          if (TranslationDictionaryPolicy.normalizeOriginal(existingPair.original) === normalizedBase) {
            baseDuplicated = true;
            break;
          }
          const existingBase: string | null =
            TranslationDictionaryPolicy.stripLeadingHonorific(existingPair.original);
          if (existingBase !== null
            && TranslationDictionaryPolicy.normalizeOriginal(existingBase) === normalizedBase) {
            baseDuplicated = true;
            break;
          }
        }
        if (baseDuplicated) {
          continue;
        }
      } else {
        const kept: DictPair[] = [];
        for (const existingPair of merged) {
          const existingBase: string | null =
            TranslationDictionaryPolicy.stripLeadingHonorific(existingPair.original);
          if (existingBase !== null
            && TranslationDictionaryPolicy.normalizeOriginal(existingBase) === normalized) {
            continue;
          }
          kept.push(existingPair);
        }
        merged.length = 0;
        for (const keptPair of kept) {
          merged.push(keptPair);
        }
      }
      merged.push(pair);
    }
    return merged;
  }

  private static stripLeadingHonorific(value: string): string | null {
    const normalized: string = TranslationDictionaryPolicy.collapseWhitespace(value);
    const firstSpace: number = normalized.indexOf(' ');
    if (firstSpace <= 0) {
      return null;
    }
    const first: string = TranslationDictionaryPolicy.removeSuffixDot(normalized.substring(0, firstSpace))
      .toLowerCase();
    if (TranslationDictionaryPolicy.HONORIFICS.indexOf(first) < 0) {
      return null;
    }
    const rest: string = normalized.substring(firstSpace + 1).trim();
    return rest.length === 0 ? null : rest;
  }

  /** 上游用「带 lookbehind 的分词边界正则」；这里等价位：匹配后再手工检查前后字符。 */
  private static containsTokenSequence(text: string, term: string): boolean {
    const termTokens: string[] = term.split(/\s+/);
    const parts: string[] = [];
    for (const token of termTokens) {
      parts.push(TranslationDictionaryPolicy.escapeRegExp(token));
    }
    const pattern: string = parts.join('\\s+');
    const regex: RegExp = new RegExp(pattern, 'gi');
    let match: RegExpExecArray | null = regex.exec(text);
    while (match !== null) {
      const start: number = match.index;
      const end: number = start + match[0].length;
      const beforeOk: boolean = start === 0
        || !TranslationDictionaryPolicy.isWordCode(text.codePointAt(start - 1) ?? 0);
      const afterOk: boolean = end >= text.length
        || !TranslationDictionaryPolicy.isWordCode(text.codePointAt(end) ?? 0);
      if (beforeOk && afterOk) {
        return true;
      }
      regex.lastIndex = start + 1;
      match = regex.exec(text);
    }
    return false;
  }

  private static isPrimarilyLatin(value: string): boolean {
    let letterCount: number = 0;
    let latinCount: number = 0;
    for (const ch of value) {
      const codePoint: number = ch.codePointAt(0) ?? 0;
      if (!TranslationDictionaryPolicy.isLetterCode(codePoint)) {
        continue;
      }
      letterCount++;
      if (TranslationDictionaryPolicy.isLatinLetterCode(codePoint)) {
        latinCount++;
      }
    }
    if (letterCount === 0) {
      return false;
    }
    return latinCount * 2 >= letterCount;
  }

  private static isProperNameToken(token: string): boolean {
    const codePoints: number[] = TranslationDictionaryPolicy.toCodePoints(token);
    if (codePoints.length <= 1) {
      return false;
    }
    if (TranslationDictionaryPolicy.isUpperCode(codePoints[0])) {
      return true;
    }
    let upperInRest: boolean = false;
    for (let index: number = 1; index < codePoints.length; index++) {
      if (TranslationDictionaryPolicy.isUpperCode(codePoints[index])) {
        upperInRest = true;
        break;
      }
    }
    if (upperInRest) {
      return true;
    }
    let letters: number = 0;
    let allUpper: boolean = true;
    for (const codePoint of codePoints) {
      if (TranslationDictionaryPolicy.isLetterCode(codePoint)) {
        letters++;
        if (!TranslationDictionaryPolicy.isUpperCode(codePoint)) {
          allUpper = false;
        }
      }
    }
    return letters > 1 && allUpper;
  }

  private static codePointCount(value: string): number {
    return TranslationDictionaryPolicy.toCodePoints(value).length;
  }

  private static firstCodePointIsUppercase(value: string): boolean {
    if (value.length === 0) {
      return false;
    }
    return TranslationDictionaryPolicy.isUpperCode(value.codePointAt(0) ?? 0);
  }

  private static toCodePoints(value: string): number[] {
    const codePoints: number[] = [];
    for (const ch of value) {
      codePoints.push(ch.codePointAt(0) ?? 0);
    }
    return codePoints;
  }

  private static isArticle(token: string): boolean {
    const lower: string = token.toLowerCase();
    return lower === 'the' || lower === 'a' || lower === 'an';
  }

  private static collapseWhitespace(value: string): string {
    return value.trim().replace(/\s+/g, ' ');
  }

  private static removeSuffixDot(value: string): string {
    return value.endsWith('.') ? value.substring(0, value.length - 1) : value;
  }

  private static escapeRegExp(value: string): string {
    return value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  }

  /** 上游 tokenRegex = [\p{L}\p{N}]+ 的手写等价（见文件头实现差异） */
  private static tokenize(value: string): string[] {
    const tokens: string[] = [];
    let current: string = '';
    for (const ch of value) {
      const codePoint: number = ch.codePointAt(0) ?? 0;
      if (TranslationDictionaryPolicy.isLetterCode(codePoint)
        || TranslationDictionaryPolicy.isDigitCode(codePoint)) {
        current += ch;
      } else if (current.length > 0) {
        tokens.push(current);
        current = '';
      }
    }
    if (current.length > 0) {
      tokens.push(current);
    }
    return tokens;
  }

  private static isWordCode(codePoint: number): boolean {
    return TranslationDictionaryPolicy.isLetterCode(codePoint)
      || TranslationDictionaryPolicy.isDigitCode(codePoint);
  }

  private static isDigitCode(codePoint: number): boolean {
    return codePoint >= 0x30 && codePoint <= 0x39;
  }

  private static isLatinLetterCode(codePoint: number): boolean {
    return (codePoint >= 0x41 && codePoint <= 0x5A) || (codePoint >= 0x61 && codePoint <= 0x7A)
      || (codePoint >= 0xC0 && codePoint <= 0x24F) || (codePoint >= 0x1E00 && codePoint <= 0x1EFF);
  }

  private static isUpperCode(codePoint: number): boolean {
    if (codePoint >= 0x41 && codePoint <= 0x5A) {
      return true;
    }
    if (codePoint >= 0xC0 && codePoint <= 0x24F) {
      return TranslationDictionaryPolicy.LATIN_UPPER_EXTRA.indexOf(codePoint) >= 0;
    }
    return false;
  }

  /** 拉丁扩展块里的常用大写字母（0xC0–0x24F 中非大写的码位不在表内） */
  static readonly LATIN_UPPER_EXTRA: number[] = [0xC0, 0xC1, 0xC2, 0xC3, 0xC4, 0xC5, 0xC6, 0xC7, 0xC8, 0xC9,
    0xCA, 0xCB, 0xCC, 0xCD, 0xCE, 0xCF, 0xD0, 0xD1, 0xD2, 0xD3, 0xD4, 0xD5, 0xD6, 0xD8, 0xD9, 0xDA, 0xDB,
    0xDC, 0xDD, 0xDE, 0x100, 0x102, 0x104, 0x106, 0x108, 0x10A, 0x10C, 0x10E, 0x110, 0x112, 0x114, 0x116,
    0x118, 0x11A, 0x11C, 0x11E, 0x120, 0x122, 0x124, 0x126, 0x128, 0x12A, 0x12C, 0x12E, 0x130, 0x132, 0x134,
    0x136, 0x139, 0x13B, 0x13D, 0x13F, 0x141, 0x143, 0x145, 0x147, 0x14A, 0x14C, 0x14E, 0x150, 0x152, 0x154,
    0x156, 0x158, 0x15A, 0x15C, 0x15E, 0x160, 0x162, 0x164, 0x166, 0x168, 0x16A, 0x16C, 0x16E, 0x170, 0x172,
    0x174, 0x176, 0x178, 0x179, 0x17B, 0x17D, 0x181, 0x182, 0x184, 0x186, 0x187, 0x189, 0x18A, 0x18B, 0x18E,
    0x18F, 0x190, 0x191, 0x193, 0x194, 0x196, 0x197, 0x198, 0x19C, 0x19D, 0x19F, 0x1A0, 0x1A2, 0x1A4, 0x1A6,
    0x1A7, 0x1A9, 0x1AC, 0x1AE, 0x1AF, 0x1B1, 0x1B2, 0x1B3, 0x1B5, 0x1B7, 0x1B8, 0x1BC, 0x1C4, 0x1C5, 0x1C7,
    0x1C8, 0x1CA, 0x1CB, 0x1CD, 0x1CF, 0x1D1, 0x1D3, 0x1D5, 0x1D7, 0x1D9, 0x1DB, 0x1DE, 0x1E0, 0x1E2, 0x1E4,
    0x1E6, 0x1E8, 0x1EA, 0x1EC, 0x1EE, 0x1F1, 0x1F2, 0x1F4, 0x1F6, 0x1F8, 0x1FA, 0x1FC, 0x1FE, 0x200, 0x202,
    0x204, 0x206, 0x208, 0x20A, 0x20C, 0x20E, 0x210, 0x212, 0x214, 0x216, 0x218, 0x21A, 0x21C, 0x21E, 0x220,
    0x222, 0x224, 0x226, 0x228, 0x22A, 0x22C, 0x22E, 0x230, 0x232, 0x23A, 0x23B, 0x23D, 0x23E, 0x241, 0x243,
    0x244, 0x245, 0x246, 0x248];

  private static isLetterCode(codePoint: number): boolean {
    return TranslationDictionaryPolicy.isLatinLetterCode(codePoint)
      || (codePoint >= 0x370 && codePoint <= 0x3FF)     // 希腊
      || (codePoint >= 0x400 && codePoint <= 0x4FF)     // 西里尔
      || (codePoint >= 0x590 && codePoint <= 0x5FF)     // 希伯来
      || (codePoint >= 0x600 && codePoint <= 0x6FF)     // 阿拉伯
      || (codePoint >= 0x900 && codePoint <= 0x97F)     // 天城文
      || (codePoint >= 0x3040 && codePoint <= 0x30FF)   // 平假名/片假名
      || (codePoint >= 0x3400 && codePoint <= 0x4DBF)   // CJK 扩展 A
      || (codePoint >= 0x4E00 && codePoint <= 0x9FFF)   // CJK
      || (codePoint >= 0xAC00 && codePoint <= 0xD7AF)   // 谚文
      || (codePoint >= 0xF900 && codePoint <= 0xFAFF);  // CJK 兼容
  }
}
