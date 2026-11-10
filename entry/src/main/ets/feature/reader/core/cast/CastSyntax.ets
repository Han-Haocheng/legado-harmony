/**
 * Kotlin 源: feature/reader/core/cast/CastSyntax.kt（108 行）
 *
 * 多角色标记语法：<markStart>名字<poolStart>声音池<poolEnd><markEnd>，默认 `<<名字（池）>>`。
 * 符号可被用户改，所以生成与解析都必须走本类而不是字面量。
 *
 * 与 JVM 语义对齐的两个点：
 *   1. Kotlin Regex.escape 用 \Q...\E；JS 没有 \Q，改用元字符逐个转义（escapeRegexLiteral）。
 *   2. 名字/池的 forbidden 字符集先逐个 escapeForCharacterClass 再 distinct 拼接，
 *      顺序与 JVM 一致（决定正则里字符类的先后，虽然语义等价，但保住逐字节可复现）。
 */

import { escapeRegexLiteral, firstMatch } from "../../../../utils/kt/KtRegex";
import { ktTrim, ktTake, ktIsBlank } from "../../../../utils/kt/KtText";

/** Kotlin: private fun String.escapeForCharacterClass()。 */
function escapeForCharacterClass(value: string): string {
  let out: string = "";
  for (let i = 0; i < value.length; i++) {
    const c: string = value.charAt(i);
    if ("\\]^-[".indexOf(c) >= 0) out += "\\" + c;
    out += c;
  }
  return out;
}

export interface CastSyntaxOptions {
  markStart?: string;
  markEnd?: string;
  poolStart?: string;
  poolEnd?: string;
}

/** Kotlin data class（Pair 的等价物）：parse 的返回值。 */
export interface CastSyntaxParseResult {
  name: string;
  voicePoolLabel: string;
}

export class CastSyntax {
  static readonly DEFAULT_MARK_START: string = "<<";
  static readonly DEFAULT_MARK_END: string = ">>";
  static readonly DEFAULT_POOL_START: string = "（";
  static readonly DEFAULT_POOL_END: string = "）";
  /** 声音池的单字符等价分隔（解析侧接受，生成侧不用）。 */
  static readonly ALT_SEPARATORS: string = ".,、";

  readonly markStart: string;
  readonly markEnd: string;
  readonly poolStart: string;
  readonly poolEnd: string;
  /** 已分配标记：配置形式 `<<名（池）>>`/`<<名>>`，以及 `.`/`·` 等等价分隔形式。 */
  readonly markerRegex: RegExp;
  /** 名字合法性（弹层输入与标记语法双重约束）。 */
  private readonly nameRegex: RegExp;

  constructor(options?: CastSyntaxOptions) {
    const value: CastSyntaxOptions = options === undefined ? {} : options;
    this.markStart = value.markStart ?? CastSyntax.DEFAULT_MARK_START;
    this.markEnd = value.markEnd ?? CastSyntax.DEFAULT_MARK_END;
    this.poolStart = value.poolStart ?? CastSyntax.DEFAULT_POOL_START;
    this.poolEnd = value.poolEnd ?? CastSyntax.DEFAULT_POOL_END;

    // Kotlin: buildList { ... }.map { it.escapeForCharacterClass() }.distinct().joinToString("")
    const rawForbidden: string[] = [];
    CastSyntax.pushChars(rawForbidden, this.markStart);
    CastSyntax.pushChars(rawForbidden, this.markEnd);
    CastSyntax.pushChars(rawForbidden, this.poolStart);
    CastSyntax.pushChars(rawForbidden, this.poolEnd);
    CastSyntax.pushChars(rawForbidden, CastSyntax.ALT_SEPARATORS);
    // & 是 HTML 语义文本的转义起点；｜ | ， 是「本书角色记忆」的字段与别名分隔符。两套语法共用同一份禁列。
    const fixed: string[] = ["“", "”", "‘", "’", "「", "」", "『", "』", "\"", "'", "\n", "&", "｜", "|", "，"];
    for (const item of fixed) rawForbidden.push(item);
    const distinct: string[] = [];
    for (const item of rawForbidden) {
      const escaped: string = escapeForCharacterClass(item);
      if (distinct.indexOf(escaped) < 0) distinct.push(escaped);
    }
    const forbidden: string = distinct.join("");

    this.markerRegex = new RegExp(
      escapeRegexLiteral(this.markStart) + "([^" + forbidden + "]{1,24})" +
        "(?:" + escapeRegexLiteral(this.poolStart) + "([^" + forbidden + "]{1,12})" +
        escapeRegexLiteral(this.poolEnd) + "|[" + CastSyntax.ALT_SEPARATORS + "]([^" + forbidden + "]{1,12}))?" +
        escapeRegexLiteral(this.markEnd),
    );
    this.nameRegex = new RegExp("^[^" + forbidden + "]{1,24}$");
  }

  private static pushChars(target: string[], value: string): void {
    for (let i = 0; i < value.length; i++) target.push(value.charAt(i));
  }

  isValidName(name: string): boolean {
    return this.nameRegex.test(ktTrim(name));
  }

  /** 标记全文；名字非法返回 null。 */
  markerText(characterName: string, voicePoolLabel: string): string | null {
    const name: string = ktTake(ktTrim(characterName), 24);
    if (!this.isValidName(name)) return null;
    const pool: string = ktTake(ktTrim(voicePoolLabel), 12);
    if (pool.length === 0) {
      return this.markStart + name + this.markEnd;
    }
    return this.markStart + name + this.poolStart + pool + this.poolEnd + this.markEnd;
  }

  /** 胶囊显示标签：`名字（池）`，与标记同一份符号配置。 */
  labelOf(characterName: string, voicePoolLabel: string): string {
    const name: string = ktTake(ktTrim(characterName), 24);
    const pool: string = ktTake(ktTrim(voicePoolLabel), 12);
    return pool.length === 0 ? name : name + this.poolStart + pool + this.poolEnd;
  }

  /** 去掉标记包裹并拆出名字与池：接受括号与单字符分隔两种内部形式。 */
  parse(text: string): CastSyntaxParseResult | null {
    const match: RegExpExecArray | null = firstMatch(this.markerRegex, ktTrim(text));
    if (match === null) return null;
    const name: string = ktTrim(match[1] === undefined ? "" : match[1]);
    const group2: string = match[2] === undefined ? "" : match[2];
    const group3: string = match[3] === undefined ? "" : match[3];
    const pool: string = ktTrim(ktIsBlank(group2) ? group3 : group2);
    if (name.length === 0) return null;
    return { name: name, voicePoolLabel: pool };
  }

  static readonly DEFAULT: CastSyntax = new CastSyntax();
}

/**
 * 当前生效的标记语法。运行时由 CastSyntaxStore 从 prefs 装载；未装载时用默认符号，
 * 保证纯 Kotlin 链路（测量、分段）永远可用。
 */
export class CastSyntaxHolder {
  static current: CastSyntax = CastSyntax.DEFAULT;
}
