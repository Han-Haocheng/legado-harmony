// CastMarkers.kt + CastSyntax.kt 的 1:1 转写：io.legado.app.feature.reader.core.cast
// 上游：app/src/main/java/io/legado/app/feature/reader/core/cast/CastMarkers.kt（267 行）
//      app/src/main/java/io/legado/app/feature/reader/core/cast/CastSyntax.kt（108 行）
//      （harmony/ohos7 基线；闭包 includeLoc 375、unresolved 0、manualExtractions 0）
//
// 1:1 项：类名 / 函数名 / 参数名、分支顺序、正则结构、下标夹紧（coerceIn）、
//         UTF-16 code unit 下标语义（String.length 与 Kotlin 一致，代理对算 2）。
//
// 结构映射（Kotlin → TS/ArkTS，均为语言构造差异，不是语义差异）：
//   object CastMarkers                     → 静态成员类 CastMarkers
//   object CastSyntaxHolder                → 静态可变成员类 CastSyntaxHolder.current
//   嵌套类 CastQuoteTracker / Spoken /     → 顶层导出类（ArkTS 不支持类内嵌套类；
//     Parsed / Match / ClosedSpan            字段与构造顺序保持 1:1）
//   companion object 常量（DEFAULT_*、      → 模块级 const DEFAULT_MARK_START 等；
//     ALT_SEPARATORS、CastSyntax.DEFAULT）    CastSyntax.DEFAULT → DEFAULT_CAST_SYNTAX
//   Char                                   → string（长度 1；代理对按 2 个 code unit 逐个喂入，
//                                            与 Kotlin for (ch in text) 一致）
//   private val syntax get() = Holder.current → currentSyntax()（纯转发，语义相同）
//   internal injectParagraph(onInsert)     → 同一个方法加可选第 4 参数（internal 重载合并）
//   Regex.escape(literal)                  → regexEscape(literal)：正则元字符逐个加反斜杠，
//                                            是 Kotlin 的 \Q…\E 的等价展开（PIPELINE 硬性规则 6）
//   String.trim() / isBlank()              → kotlinTrim / kotlinIsBlank：按 Kotlin Char.isWhitespace
//                                            全口径（= Character.isWhitespace || Character.isSpaceChar，
//                                            28 码点，含 U+00A0 / U+2007 / U+202F），不用 JS 的 trim 口径
//   Regex 的 {1,24} / {1,12}               → 正则必须带 u 标志：Java Pattern 按**码点**计量词，JS 无 u 时按
//                                            **code unit** 计（13 个 emoji 的名字在 Java 匹配成功、无 u 失败）

export const DEFAULT_MARK_START: string = "<<";
export const DEFAULT_MARK_END: string = ">>";
export const DEFAULT_POOL_START: string = "（";
export const DEFAULT_POOL_END: string = "）";
export const ALT_SEPARATORS: string = ".,、";

/** 会破坏字符类的字符（CastSyntax.kt 末尾 escapeForCharacterClass 的同一份集合）。 */
const CLASS_ESCAPE_CHARS: string = "\\]^-[";
/** JS 正则元字符（Kotlin Regex.escape 用 \Q…\E 表达，这里逐个转义，含义等价）。 */
const REGEX_META: string = "\\^$.|?*+()[]{}";

/** 一段锚点对话：[start] 是开引号在喂入流里的下标，[endExclusive] 是闭引号后一位。 */
export class ClosedSpan {
    readonly ordinal: number;
    readonly start: number;
    readonly endExclusive: number;

    constructor(ordinal: number, start: number, endExclusive: number) {
        this.ordinal = ordinal;
        this.start = start;
        this.endExclusive = endExclusive;
    }
}

/** 从标记原文或「名字（池）」标签解析出来的两个字段。 */
export class Parsed {
    readonly name: string;
    readonly voicePoolLabel: string;

    constructor(name: string, voicePoolLabel: string) {
        this.name = name;
        this.voicePoolLabel = voicePoolLabel;
    }
}

/** 标记在段内的出现。 */
export class Match {
    readonly start: number;
    readonly end: number;
    readonly raw: string;
    readonly name: string;
    readonly voicePoolLabel: string;

    constructor(start: number, end: number, raw: string, name: string, voicePoolLabel: string) {
        this.start = start;
        this.end = end;
        this.raw = raw;
        this.name = name;
        this.voicePoolLabel = voicePoolLabel;
    }
}

/** CastSyntax.parse 的返回（Kotlin 用 Pair<String, String>）。 */
export class CastPair {
    readonly first: string;
    readonly second: string;

    constructor(first: string, second: string) {
        this.first = first;
        this.second = second;
    }
}

/** 一次正则命中的下标与分组；Kotlin 侧对应 MatchResult。 */
export class MatchSpan {
    readonly index: number;
    readonly length: number;
    readonly value: string;
    /** [1] 名字、[2] 括号池、[3] 单字符分隔池；未参与匹配的分组为空串（Kotlin groupValues 口径）。 */
    readonly groups: string[];

    constructor(index: number, length: number, value: string, groups: string[]) {
        this.index = index;
        this.length = length;
        this.value = value;
        this.groups = groups;
    }
}

export type InsertListener = (index: number, length: number) => void;

/** 引号对的一项（Kotlin 用 Pair<Char, Char>）。 */
export class CharPair {
    readonly open: string;
    readonly close: string;

    constructor(open: string, close: string) {
        this.open = open;
        this.close = close;
    }
}

function charStrings(text: string): string[] {
    const out: string[] = [];
    for (let i = 0; i < text.length; i++) {
        out.push(text.charAt(i));
    }
    return out;
}

function appendAll(target: string[], items: string[]): void {
    for (const item of items) {
        target.push(item);
    }
}

/** CastSyntax.kt 末尾的 private fun String.escapeForCharacterClass()。 */
function escapeForCharacterClass(text: string): string {
    let out: string = "";
    for (let i = 0; i < text.length; i++) {
        const ch: string = text.charAt(i);
        if (CLASS_ESCAPE_CHARS.indexOf(ch) >= 0) {
            out += "\\";
        }
        out += ch;
    }
    return out;
}

/** Kotlin Regex.escape 的等价展开：把字面量里的正则元字符逐个转义。 */
function regexEscape(literal: string): string {
    let out: string = "";
    for (let i = 0; i < literal.length; i++) {
        const ch: string = literal.charAt(i);
        if (REGEX_META.indexOf(ch) >= 0) {
            out += "\\";
        }
        out += ch;
    }
    return out;
}

/**
 * Kotlin Char.isWhitespace 全口径（Kotlin String.trim / isBlank 的实现基础）：
 * Character.isWhitespace(ch) || Character.isSpaceChar(ch)，共 28 个码点。
 * 与 java.lang.Character.isWhitespace 单算（25 码点）相比多出 U+00A0 / U+2007 / U+202F 三个
 * NO-BREAK 空格：它们属 Zs（isSpaceChar 认），但 isWhitespace 明确排除。
 * 不用 JS 的 trim() / 反斜杠 s 口径：JS 会把 U+FEFF 也算空白，而 Kotlin 不算。
 */
function isKotlinWhitespace(ch: string): boolean {
    const code: number = ch.charCodeAt(0);
    if (code === 32) {
        return true;
    }
    if (code >= 9 && code <= 13) {
        return true;
    }
    if (code >= 28 && code <= 31) {
        return true;
    }
    if (code === 0x1680) {
        return true;
    }
    if (code >= 0x2000 && code <= 0x2006) {
        return true;
    }
    if (code >= 0x2008 && code <= 0x200A) {
        return true;
    }
    if (code === 0x2028 || code === 0x2029 || code === 0x205F || code === 0x3000) {
        return true;
    }
    if (code === 0x00A0 || code === 0x2007 || code === 0x202F) {
        // Character.isSpaceChar 独有、Character.isWhitespace 不含的三个 NO-BREAK 空格
        return true;
    }
    return false;
}

function kotlinTrim(text: string): string {
    let begin: number = 0;
    let end: number = text.length;
    while (begin < end && isKotlinWhitespace(text.charAt(begin))) {
        begin++;
    }
    while (end > begin && isKotlinWhitespace(text.charAt(end - 1))) {
        end--;
    }
    return text.substring(begin, end);
}

function kotlinIsBlank(text: string): boolean {
    for (let i = 0; i < text.length; i++) {
        if (!isKotlinWhitespace(text.charAt(i))) {
            return false;
        }
    }
    return true;
}

/** Kotlin Int.coerceIn(min, max)：min > max 时抛 IllegalArgumentException。 */
function coerceIn(value: number, minimum: number, maximum: number): number {
    if (minimum > maximum) {
        throw new Error("IllegalArgumentException: Cannot coerce value to an empty range: maximum " +
            maximum + " is less than minimum " + minimum + ".");
    }
    if (value < minimum) {
        return minimum;
    }
    if (value > maximum) {
        return maximum;
    }
    return value;
}

function spaces(count: number): string {
    let out: string = "";
    for (let i = 0; i < count; i++) {
        out += " ";
    }
    return out;
}

/** Kotlin String.take(n)（按 UTF-16 code unit 截断）。 */
function take(text: string, count: number): string {
    return text.length <= count ? text : text.substring(0, count);
}

/**
 * 多角色标记语法（CastSyntax.kt）。
 * 符号可被用户改，生成与解析都必须走本类而不是字面量。
 */
export class CastSyntax {
    readonly markStart: string;
    readonly markEnd: string;
    readonly poolStart: string;
    readonly poolEnd: string;
    /** 名字/池里禁止出现的字符（已按字符类转义）。 */
    private readonly forbidden: string;
    private readonly markerPattern: string;
    /** 与 Kotlin 的 markerRegex 对应（带 g，供 String.replace 全量替换）。 */
    readonly markerRegex: RegExp;
    private readonly nameRegex: RegExp;

    constructor(
        markStart: string = DEFAULT_MARK_START,
        markEnd: string = DEFAULT_MARK_END,
        poolStart: string = DEFAULT_POOL_START,
        poolEnd: string = DEFAULT_POOL_END,
    ) {
        this.markStart = markStart;
        this.markEnd = markEnd;
        this.poolStart = poolStart;
        this.poolEnd = poolEnd;
        this.forbidden = buildForbidden(markStart, markEnd, poolStart, poolEnd);
        this.markerPattern = regexEscape(markStart) + "([^" + this.forbidden + "]{1,24})" +
            "(?:" + regexEscape(poolStart) + "([^" + this.forbidden + "]{1,12})" + regexEscape(poolEnd) +
            "|[" + ALT_SEPARATORS + "]([^" + this.forbidden + "]{1,12}))?" +
            regexEscape(markEnd);
        // u 标志：量词 {1,24} / {1,12} 按码点计数，与 Java Pattern 一致（无 u 时 JS 按 code unit 计数）
        this.markerRegex = new RegExp(this.markerPattern, "gu");
        this.nameRegex = new RegExp("^[^" + this.forbidden + "]{1,24}$", "u");
    }

    /** 名字合法性（弹层输入与标记语法双重约束）。Kotlin: name.trim().matches(nameRegex)。 */
    isValidName(name: string): boolean {
        return this.nameRegex.test(kotlinTrim(name));
    }

    /** 标记全文；名字非法返回 null。 */
    markerText(characterName: string, voicePoolLabel: string): string | null {
        const name: string = take(kotlinTrim(characterName), 24);
        if (!this.isValidName(name)) {
            return null;
        }
        const pool: string = take(kotlinTrim(voicePoolLabel), 12);
        if (pool.length === 0) {
            return this.markStart + name + this.markEnd;
        }
        return this.markStart + name + this.poolStart + pool + this.poolEnd + this.markEnd;
    }

    /** 胶囊显示标签：「名字（池）」，与标记同一份符号配置。 */
    labelOf(characterName: string, voicePoolLabel: string): string {
        const name: string = take(kotlinTrim(characterName), 24);
        const pool: string = take(kotlinTrim(voicePoolLabel), 12);
        return pool.length === 0 ? name : name + this.poolStart + pool + this.poolEnd;
    }

    /** 去掉标记包裹并拆出名字与池：接受括号与单字符分隔两种内部形式。 */
    parse(text: string): CastPair | null {
        const match: MatchSpan | null = this.firstMatch(kotlinTrim(text));
        if (match === null) {
            return null;
        }
        const name: string = kotlinTrim(match.groups[1]);
        const poolText: string = match.groups[2];
        const pool: string = kotlinTrim(kotlinIsBlank(poolText) ? match.groups[3] : poolText);
        if (name.length === 0) {
            return null;
        }
        return new CastPair(name, pool);
    }

    /** 等价于 Kotlin markerRegex.find(text)（首个命中）。 */
    firstMatch(text: string): MatchSpan | null {
        const all: MatchSpan[] = this.runAll(text, false);
        return all.length === 0 ? null : all[0];
    }

    /** 等价于 Kotlin markerRegex.findAll(text)。 */
    allMatches(text: string): MatchSpan[] {
        return this.runAll(text, true);
    }

    private runAll(text: string, global: boolean): MatchSpan[] {
        // u 标志：与 Java Pattern 的码点计数对齐（见构造处 markerRegex 的说明）
        const regex: RegExp = new RegExp(this.markerPattern, global ? "gu" : "u");
        const out: MatchSpan[] = [];
        let current: RegExpExecArray | null = regex.exec(text);
        while (current !== null) {
            const groups: string[] = [];
            for (let i = 0; i < current.length; i++) {
                const piece: string | undefined = current[i];
                groups.push(piece === undefined ? "" : piece);
            }
            out.push(new MatchSpan(current.index, current[0].length, current[0], groups));
            if (!global) {
                break;
            }
            if (current[0].length === 0) {
                regex.lastIndex++;
            }
            current = regex.exec(text);
        }
        return out;
    }
}

function buildForbidden(markStart: string, markEnd: string, poolStart: string, poolEnd: string): string {
    const items: string[] = [];
    appendAll(items, charStrings(markStart));
    appendAll(items, charStrings(markEnd));
    appendAll(items, charStrings(poolStart));
    appendAll(items, charStrings(poolEnd));
    appendAll(items, charStrings(ALT_SEPARATORS));
    const fixed: string[] = [
        "\u201C", "\u201D", "\u2018", "\u2019", "\u300C", "\u300D", "\u300E", "\u300F",
        "\"", "'", "\n", "&", "\uFF5C", "|", "\uFF0C",
    ];
    appendAll(items, fixed);
    const escaped: string[] = [];
    for (const item of items) {
        const candidate: string = escapeForCharacterClass(item);
        if (escaped.indexOf(candidate) < 0) {
            escaped.push(candidate);
        }
    }
    return escaped.join("");
}

/** 默认语法实例（Kotlin 的 CastSyntax.DEFAULT）。 */
export const DEFAULT_CAST_SYNTAX: CastSyntax = new CastSyntax();

/** 当前生效的标记语法（Kotlin object CastSyntaxHolder）。 */
export class CastSyntaxHolder {
    static current: CastSyntax = DEFAULT_CAST_SYNTAX;
}

/** 一个还没闭合的引号：期望的闭符号、它占用的锚点序号（非锚点为 -1）、开符号在流里的下标。 */
class Frame {
    readonly close: string;
    readonly ordinal: number;
    readonly openAt: number;

    constructor(close: string, ordinal: number, openAt: number) {
        this.close = close;
        this.ordinal = ordinal;
        this.openAt = openAt;
    }
}

function currentSyntax(): CastSyntax {
    return CastSyntaxHolder.current;
}

/**
 * 送进引擎的那一句：文本 + 把引擎回传的下标换回正文绝对下标的映射。
 * Kotlin 里是 CastMarkers 的嵌套类，ArkTS 不支持嵌套类，故顶层化。
 */
export class Spoken {
    readonly text: string;
    private readonly storedEnd: number;
    private readonly mapper: (index: number) => number;

    constructor(text: string, storedEnd: number, mapper: (index: number) => number) {
        this.text = text;
        this.storedEnd = storedEnd;
        this.mapper = mapper;
    }

    /** 原样送给引擎（标记不删）：两份下标天然一致。 */
    static passThrough(text: string, base: number = 0): Spoken {
        return new Spoken(text, base + text.length, (index: number): number => {
            return coerceIn(base + index, base, base + text.length);
        });
    }

    /** 引擎回传的下标 → 正文（含标记）的绝对下标。 */
    storedOf(spokenIndex: number): number {
        return coerceIn(this.mapper(spokenIndex), 0, this.storedEnd);
    }
}

/**
 * 章级「分配锚点引号」跟踪器：注入侧与测量侧各持一个实例、喂同一字符流、同规则。
 */
export class CastQuoteTracker {
    private readonly stack: Frame[] = [];
    private nextOrdinal: number = 0;
    private position: number = 0;
    private lastCastOrdinalValue: number = -1;
    private lastClosedSpanValue: ClosedSpan | null = null;

    /** 最近一次命中的锚点 ordinal（仅 feed 返回 true 后有效）。 */
    get lastCastOrdinal(): number {
        return this.lastCastOrdinalValue;
    }

    /** 已经喂进去多少个字符（章级下标基准）。 */
    get fedCharacters(): number {
        return this.position;
    }

    /** 本次 feed 是否刚好闭合了一段锚点对话（每次 feed 重置）。 */
    get lastClosedSpan(): ClosedSpan | null {
        return this.lastClosedSpanValue;
    }

    feed(ch: string): boolean {
        this.lastClosedSpanValue = null;
        const at: number = this.position;
        this.position++;
        const top: Frame | null = this.stack.length === 0 ? null : this.stack[this.stack.length - 1];
        if (top !== null && ch === top.close) {
            this.stack.pop();
            if (top.ordinal >= 0) {
                this.lastClosedSpanValue = new ClosedSpan(top.ordinal, top.openAt, at + 1);
            }
            return false;
        }
        if (CastMarkers.CloseOnlyQuotes.has(ch)) {
            const depth: number = this.indexOfLastClose(ch);
            if (depth >= 0) {
                while (this.stack.length > depth + 1) {
                    this.stack.pop();
                }
                const frame: Frame = this.stack.pop() as Frame;
                if (frame.ordinal >= 0) {
                    this.lastClosedSpanValue = new ClosedSpan(frame.ordinal, frame.openAt, at + 1);
                }
            }
            return false;
        }
        for (const pair of CastMarkers.QuotePairs) {
            if (ch === pair.open) {
                const numbered: boolean = this.stack.length === 0;
                this.stack.push(new Frame(pair.close, numbered ? this.nextOrdinal : -1, at));
                if (numbered) {
                    this.lastCastOrdinalValue = this.nextOrdinal;
                    this.nextOrdinal++;
                    return true;
                }
                return false;
            }
        }
        return false;
    }

    /** ArrayDeque.indexOfLast { it.close == ch } 的等价实现（从栈顶往下找）。 */
    private indexOfLastClose(target: string): number {
        for (let i = this.stack.length - 1; i >= 0; i--) {
            if (this.stack[i].close === target) {
                return i;
            }
        }
        return -1;
    }
}

/** 成对引号表（与朗读分段器一致）：开 → 闭。不参与用户配置。 */
const QUOTE_PAIRS: CharPair[] = [
    new CharPair("\u201C", "\u201D"),
    new CharPair("\u2018", "\u2019"),
    new CharPair("\u300C", "\u300D"),
    new CharPair("\u300E", "\u300F"),
    new CharPair("\"", "\""),
    new CharPair("'", "'"),
];

/** 只当闭符号、从不作开符号的那几个引号：QuotePairs 的闭符号集减去开符号集。 */
const CLOSE_ONLY_QUOTES: Set<string> = closeOnlyQuotesOf(QUOTE_PAIRS);

/** QuotePairs 里单引号那一类的开字符（弯单引号与直单引号）。 */
const SINGLE_QUOTE_OPENS: Set<string> = new Set<string>(["\u2018", "'"]);

/** Kotlin object CastMarkers → 静态成员类。 */
export class CastMarkers {
    static readonly QuotePairs: CharPair[] = QUOTE_PAIRS;

    /** 只当闭符号、从不作开符号的那几个引号。 */
    static readonly CloseOnlyQuotes: Set<string> = CLOSE_ONLY_QUOTES;

    /** QuotePairs 里单引号那一类的开字符。 */
    static readonly SingleQuoteOpens: Set<string> = SINGLE_QUOTE_OPENS;

    /** 名字合法性（弹层输入与标记语法双重约束）。 */
    static isValidName(name: string): boolean {
        return currentSyntax().isValidName(name);
    }

    /** 已分配标记全文；名字非法返回 null。 */
    static markerText(characterName: string, voicePoolLabel: string): string | null {
        return currentSyntax().markerText(characterName, voicePoolLabel);
    }

    /** 胶囊显示标签：名字（池）。 */
    static labelOf(characterName: string, voicePoolLabel: string): string {
        return currentSyntax().labelOf(characterName, voicePoolLabel);
    }

    /**
     * 朗读侧：把标记换成**等长**空格。
     * 偏移计算用的那一份只能原地抹掉，删字符会让朗读偏移全线错位。
     */
    static blank(text: string): string {
        return text.replace(currentSyntax().markerRegex, (matched: string): string => spaces(matched.length));
    }

    /** 整段删掉标记：只在偏移已经用完、马上要发声或上屏的最后一步用。 */
    static strip(text: string): string {
        return CastMarkers.stripKeepingOffsets(text).text;
    }

    /**
     * 去掉标记的那一句 + 引擎下标 → 正文下标的还原表。
     * [text] 是正文从 [base] 起的那一截，storedOf 直接给出正文绝对下标。
     */
    static stripKeepingOffsets(text: string, base: number = 0): Spoken {
        const markers: number[][] = [];
        for (const span of currentSyntax().allMatches(text)) {
            markers.push([span.index, span.index + span.length]);
        }
        if (markers.length === 0) {
            return new Spoken(text, base + text.length, (index: number): number => base + index);
        }
        let out: string = "";
        let cursor: number = 0;
        for (const marker of markers) {
            out += text.substring(cursor, marker[0]);
            cursor = marker[1];
        }
        out += text.substring(cursor, text.length);
        const spokenLength: number = out.length;
        const storedEnd: number = base + text.length;
        return new Spoken(out, storedEnd, (index: number): number => {
            const spoken: number = coerceIn(index, 0, spokenLength);
            let removed: number = 0;
            for (const marker of markers) {
                // 引擎下标落在这一段标记之前：它前面删掉的字符数就是 removed
                if (spoken < marker[0] - removed) {
                    break;
                }
                removed += marker[1] - marker[0];
            }
            return coerceIn(base + spoken + removed, base, storedEnd);
        });
    }

    /** 段内标记出现位置（绝对偏移由调用方补）。 */
    static markerRanges(text: string): number[][] {
        const ranges: number[][] = [];
        for (const span of currentSyntax().allMatches(text)) {
            ranges.push([span.index, span.index + span.length]);
        }
        return ranges;
    }

    /** 从标记原文或「名字（池）」标签解析。 */
    static parse(text: string): Parsed | null {
        const pair: CastPair | null = currentSyntax().parse(text);
        if (pair === null) {
            return null;
        }
        return new Parsed(pair.first, pair.second);
    }

    /** 标记在段内的出现。 */
    static findMarkers(paragraph: string): Match[] {
        const out: Match[] = [];
        for (const span of currentSyntax().allMatches(paragraph)) {
            const name: string = kotlinTrim(span.groups[1]);
            const poolText: string = span.groups[2];
            const pool: string = kotlinTrim(kotlinIsBlank(poolText) ? span.groups[3] : poolText);
            out.push(new Match(span.index, span.index + span.length, span.value, name, pool));
        }
        return out;
    }

    /**
     * 把已分配标记注入一个段落的可见文本：锚点开引号后插 assignmentLabels 命中的标记。
     * [tracker] 章级共享、每段都要喂 —— 序号推进必须连续。
     * Kotlin 侧有两个重载（public 三参 / internal 四参），此处合并为带可选 onInsert 的一个方法。
     */
    static injectParagraph(
        paragraph: string,
        tracker: CastQuoteTracker,
        assignmentLabels: Map<number, string>,
        onInsert: InsertListener | null = null,
    ): string {
        if (paragraph.length === 0 || assignmentLabels.size === 0) {
            // 即使没有分配也要推进 tracker，保持与测量侧序号一致
            if (assignmentLabels.size === 0) {
                for (let i = 0; i < paragraph.length; i++) {
                    tracker.feed(paragraph.charAt(i));
                }
            }
            return paragraph;
        }
        let out: string = "";
        for (let index = 0; index < paragraph.length; index++) {
            const ch: string = paragraph.charAt(index);
            out += ch;
            if (tracker.feed(ch)) {
                const label: string | undefined = assignmentLabels.get(tracker.lastCastOrdinal);
                if (label !== undefined) {
                    out += label;
                    if (onInsert !== null) {
                        onInsert(index + 1, label.length);
                    }
                }
            }
        }
        return out;
    }
}

function closeOnlyQuotesOf(pairs: CharPair[]): Set<string> {
    const closes: string[] = [];
    for (const pair of pairs) {
        if (closes.indexOf(pair.close) < 0) {
            closes.push(pair.close);
        }
    }
    const opens: Set<string> = new Set<string>();
    for (const pair of pairs) {
        opens.add(pair.open);
    }
    const result: Set<string> = new Set<string>();
    for (const item of closes) {
        if (!opens.has(item)) {
            result.add(item);
        }
    }
    return result;
}
