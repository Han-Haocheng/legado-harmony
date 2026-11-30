/**
 * ReadAloudContentSplit —— 上游 domain/model/readaloud/ReadAloudContentSplit.kt（244 行）逐项复刻。
 *
 * 纯计算，无平台依赖；语义要点全部保留：
 *  - chapterPosition 是唯一坐标来源，切分时按「段落起点 + 段内偏移」算，不做累加推算（累加会漂移）；
 *  - 「按符号」把标点切在单元末尾，标点留在单元里（连续标点视为一个整体）；
 *  - 「整段 / 整页」只透明返回调用方给的段落，段内不再切；
 *  - 空标点集合回退到句末标点（否则「按符号」会退化成整段）。
 *
 * 形态差异：
 *  - data class -> class（readonly 字段 + 构造器默认值）；Char -> string（单字符），Set<Char> -> Set<string>；
 *  - `object X` -> 全静态方法类；`enum class ReadAloudSplitSymbol(val symbol, val labelKey)` -> 常量实例类
 *    （ArkTS enum 挂不了 payload），entries / bySymbol 落成静态方法；
 *  - `Pair<Mode, Set<Char>>` -> ReadAloudContentSplitSettingValue { mode, symbols }；
 *  - ReadAloudContentSplitMode 由 help/config/settings/SettingsEnums.ets 提供（常量类 + fromStorage），不重复落。
 */
import { ReadAloudContentSplitMode } from '../../../help/config/settings/SettingsEnums';

/**
 * 一个朗读划分单元：在章节语义文本中的绝对位置 + 该位置的原始文本。
 * chapterPosition 是模型侧唯一坐标来源，调用方不得用累加偏移推算（按页切分不引入换行符，累加会漂移）。
 */
export class ReadAloudSplitUnit {
  readonly text: string;
  readonly chapterPosition: number;

  constructor(text: string, chapterPosition: number) {
    this.text = text;
    this.chapterPosition = chapterPosition;
  }
}

/**
 * 内容划分策略：把使用者选择的划分方式固化成切分所需的最小输入。
 * allowRoleSplits 为 false 时表示「一个划分单元内不再按引号/冒号拆成多个片段」。
 */
export class ContentSplitPolicy {
  readonly mode: string;
  /** 上游 Set<Char>，本端用单字符串集合（char 语义等价） */
  readonly symbols: Set<string>;
  readonly allowRoleSplits: boolean;
  /** 设置或缓存失效用的稳定标识，不参与切分计算。 */
  readonly identifier: string;

  constructor(mode: string, symbols: Set<string>, allowRoleSplits: boolean) {
    this.mode = mode;
    this.symbols = symbols;
    this.allowRoleSplits = allowRoleSplits;
    const sorted: string[] = Array.from(symbols).sort();
    this.identifier = mode + ':' + (allowRoleSplits ? '1' : '0') + ':' + sorted.join('');
  }

  /** 不指定划分方式时的默认策略：按句末标点划分并允许段内角色切分。 */
  static SentenceLevel(): ContentSplitPolicy {
    return new ContentSplitPolicy(ReadAloudContentSplitMode.Default,
      ReadAloudSplitSymbol.sentenceEnds(), true);
  }
}

/**
 * 把使用者选择的划分方式与标点集合解析成实际切分策略。
 * Default 就是「整段」：划分方式与多角色朗读是两个独立设置，开了多角色不该把句子切碎。
 */
export class ContentSplitPolicies {
  /** 整段划分：段落即单元，段内不再切分。 */
  static Paragraph(): ContentSplitPolicy {
    return ContentSplitPolicies.forMode(ReadAloudContentSplitMode.Paragraph, []);
  }

  /**
   * 把「默认」定成具体划分方式。建章节与取播放单元必须用同一个结果，
   * 只在一侧解析会让章节切分与播放单元粒度不一致。
   * 注：useMultiSpeaker 与上游一致地不参与判定（多角色不改变划分粒度）。
   */
  static resolve(mode: string, useMultiSpeaker: boolean): string {
    if (mode === ReadAloudContentSplitMode.Default) {
      return ReadAloudContentSplitMode.Paragraph;
    }
    return mode;
  }

  static forMode(mode: string, storedSymbols: string[] = []): ContentSplitPolicy {
    if (mode === ReadAloudContentSplitMode.Default) {
      return new ContentSplitPolicy(ReadAloudContentSplitMode.Paragraph, new Set<string>(), false);
    }
    if (mode === ReadAloudContentSplitMode.Symbols) {
      return new ContentSplitPolicy(mode, ReadAloudSplitSymbol.resolveSymbols(storedSymbols), true);
    }
    return new ContentSplitPolicy(mode, new Set<string>(), false);
  }
}

/** 设置值「方式|标点」的编解码结果（上游 Pair<Mode, Set<Char>>）。 */
export class ReadAloudContentSplitSettingValue {
  readonly mode: string;
  readonly symbols: Set<string>;

  constructor(mode: string, symbols: Set<string>) {
    this.mode = mode;
    this.symbols = symbols;
  }
}

/** 「内容划分方式」设置值与其配套标点集合的编解码：`方式|标点` 紧凑编码（与上游一致）。 */
export class ReadAloudContentSplitSetting {
  private static readonly SEPARATOR: string = '|';

  static encode(mode: string, symbols: Set<string>): string {
    const sorted: string[] = Array.from(symbols).sort();
    return mode + ReadAloudContentSplitSetting.SEPARATOR + sorted.join('');
  }

  static decode(value: string): ReadAloudContentSplitSettingValue {
    const separator = ReadAloudContentSplitSetting.SEPARATOR;
    const separatorIndex = value.indexOf(separator);
    const modePart = separatorIndex < 0 ? value : value.substring(0, separatorIndex);
    const symbolPart = separatorIndex < 0 ? '' : value.substring(separatorIndex + separator.length);
    return new ReadAloudContentSplitSettingValue(ReadAloudContentSplitMode.fromStorage(modePart),
      ReadAloudContentSplitSetting.toSymbolSet(symbolPart));
  }

  /** 上游 symbolPart.toCharArray().toSet() */
  private static toSymbolSet(symbolPart: string): Set<string> {
    const symbols = new Set<string>();
    for (let i = 0; i < symbolPart.length; i++) {
      symbols.add(symbolPart.charAt(i));
    }
    return symbols;
  }
}

/** 「按符号」划分方式可选的标点。展示顺序与设置页顺序一致。 */
export class ReadAloudSplitSymbol {
  readonly symbol: string;
  readonly labelKey: string;

  constructor(symbol: string, labelKey: string) {
    this.symbol = symbol;
    this.labelKey = labelKey;
  }

  static readonly FullStop = new ReadAloudSplitSymbol('。', 'symbol_period');
  static readonly Exclamation = new ReadAloudSplitSymbol('！', 'symbol_exclamation');
  static readonly Question = new ReadAloudSplitSymbol('？', 'symbol_question');
  static readonly Ellipsis = new ReadAloudSplitSymbol('…', 'symbol_ellipsis');
  static readonly Semicolon = new ReadAloudSplitSymbol('；', 'symbol_semicolon');
  static readonly Comma = new ReadAloudSplitSymbol('，', 'symbol_comma');
  static readonly EnumerationComma = new ReadAloudSplitSymbol('、', 'symbol_enumeration_comma');
  static readonly Colon = new ReadAloudSplitSymbol('：', 'symbol_colon');
  static readonly Dot = new ReadAloudSplitSymbol('.', 'symbol_halfwidth_period');
  static readonly Bang = new ReadAloudSplitSymbol('!', 'symbol_halfwidth_exclamation');
  static readonly QuestionMark = new ReadAloudSplitSymbol('?', 'symbol_halfwidth_question');
  static readonly HalfSemicolon = new ReadAloudSplitSymbol(';', 'symbol_halfwidth_semicolon');
  static readonly HalfComma = new ReadAloudSplitSymbol(',', 'symbol_halfwidth_comma');
  static readonly HalfColon = new ReadAloudSplitSymbol(':', 'symbol_halfwidth_colon');

  /** 上游 entries（声明顺序即展示顺序） */
  static entries(): ReadAloudSplitSymbol[] {
    return [ReadAloudSplitSymbol.FullStop, ReadAloudSplitSymbol.Exclamation, ReadAloudSplitSymbol.Question,
      ReadAloudSplitSymbol.Ellipsis, ReadAloudSplitSymbol.Semicolon, ReadAloudSplitSymbol.Comma,
      ReadAloudSplitSymbol.EnumerationComma, ReadAloudSplitSymbol.Colon, ReadAloudSplitSymbol.Dot,
      ReadAloudSplitSymbol.Bang, ReadAloudSplitSymbol.QuestionMark, ReadAloudSplitSymbol.HalfSemicolon,
      ReadAloudSplitSymbol.HalfComma, ReadAloudSplitSymbol.HalfColon];
  }

  /** 「默认」与「按符号」在未另行选择时的句末标点集合。 */
  static sentenceEnds(): Set<string> {
    return new Set<string>(['。', '！', '？', '…']);
  }

  static fromSymbol(symbol: string): ReadAloudSplitSymbol | null {
    for (const entry of ReadAloudSplitSymbol.entries()) {
      if (entry.symbol === symbol) {
        return entry;
      }
    }
    return null;
  }

  /** 把存储值过滤成合法标点集合；空集合回退到句末标点，避免「按符号」退化成整段。 */
  static resolveSymbols(stored: string[]): Set<string> {
    const known = new Set<string>();
    for (const entry of ReadAloudSplitSymbol.entries()) {
      known.add(entry.symbol);
    }
    const resolved = new Set<string>();
    for (const item of stored) {
      const first = item.length === 0 ? '' : item.charAt(0);
      if (first.length > 0 && known.has(first)) {
        resolved.add(first);
      }
    }
    return resolved.size === 0 ? ReadAloudSplitSymbol.sentenceEnds() : resolved;
  }

  static storageValues(symbols: Set<string>): Set<string> {
    const values = new Set<string>();
    symbols.forEach((symbol: string) => {
      values.add(symbol);
    });
    return values;
  }
}

/**
 * 按 policy 把章节语义文本切成朗读划分单元。
 * 「按符号」与「默认」把选中的标点切在单元末尾（标点保留在单元里，不丢字）；
 * 「整段/整页」由调用方提供已经切好的行段落，这里只负责透明返回。
 */
export class ReadAloudContentSplitter {

  static splitLines(semanticContent: string, policy: ContentSplitPolicy): ReadAloudSplitUnit[] {
    return ReadAloudContentSplitter.splitParagraphs(
      ReadAloudContentSplitter.lineParagraphs(semanticContent), policy);
  }

  private static splitsAtSymbols(policy: ContentSplitPolicy): boolean {
    return policy.symbols.size > 0 &&
      (policy.mode === ReadAloudContentSplitMode.Symbols || policy.mode === ReadAloudContentSplitMode.Default);
  }

  static splitParagraphs(paragraphs: ReadAloudSplitUnit[], policy: ContentSplitPolicy): ReadAloudSplitUnit[] {
    if (!ReadAloudContentSplitter.splitsAtSymbols(policy)) {
      return paragraphs;
    }
    const out: ReadAloudSplitUnit[] = [];
    for (const paragraph of paragraphs) {
      for (const unit of ReadAloudContentSplitter.splitAtSymbols(paragraph, policy.symbols)) {
        out.push(unit);
      }
    }
    return out;
  }

  /** 章节语义文本按换行切段，不引入额外字符位置。 */
  static lineParagraphs(semanticContent: string): ReadAloudSplitUnit[] {
    const out: ReadAloudSplitUnit[] = [];
    let start = 0;
    for (let index = 0; index < semanticContent.length; index++) {
      if (semanticContent.charAt(index) === '\n') {
        if (index > start) {
          out.push(new ReadAloudSplitUnit(semanticContent.substring(start, index), start));
        }
        start = index + 1;
      }
    }
    if (start < semanticContent.length) {
      out.push(new ReadAloudSplitUnit(semanticContent.substring(start), start));
    }
    return out;
  }

  private static splitAtSymbols(paragraph: ReadAloudSplitUnit,
    symbols: Set<string>): ReadAloudSplitUnit[] {
    const text = paragraph.text;
    if (text.length === 0) {
      return [];
    }
    const result: ReadAloudSplitUnit[] = [];
    let start = 0;
    let index = 0;
    while (index < text.length) {
      if (!symbols.has(text.charAt(index))) {
        index++;
        continue;
      }
      // 连续标点视为一个整体，切在同一单元末尾
      let end = index + 1;
      while (end < text.length && symbols.has(text.charAt(end))) {
        end++;
      }
      result.push(new ReadAloudSplitUnit(text.substring(start, end),
        paragraph.chapterPosition + start));
      start = end;
      index = end;
    }
    if (start < text.length) {
      result.push(new ReadAloudSplitUnit(text.substring(start), paragraph.chapterPosition + start));
    }
    return result;
  }
}
