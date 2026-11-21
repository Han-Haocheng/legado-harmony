import { ContentSplitPolicy, ReadAloudSplitUnit } from '../../../../model/audio/ReadAloudTypes';
import { ReadAloudContentSplitMode } from '../../../../help/config/settings/SettingsEnums';

/**
 * 章节语义文本 -> 朗读划分单元（内容划分方式）。
 *
 * 上游对照：domain/model/readaloud/ReadAloudContentSplit.kt 的 ReadAloudSplitSymbol /
 * ContentSplitPolicies / ReadAloudContentSplitSetting / ReadAloudContentSplitter（244 行里
 * 除数据类以外的全部逻辑，逐行搬运）。
 *
 * 关键语义（上游注释，照抄）：
 *  - 「按符号」与「默认」把选中的标点切在单元末尾（标点本身保留在单元里，不丢字）；
 *  - 「整段/整页」由调用方提供已经切好的行段落，这里只负责透明返回；
 *  - Default 就是「整段」：开了多角色不该偷偷把句子切碎（用户口径：默认就是整段）。
 */
export class ReadAloudSplitSymbol {
  static readonly FullStop: string = '\u3002';
  static readonly Exclamation: string = '\uFF01';
  static readonly Question: string = '\uFF1F';
  static readonly Ellipsis: string = '\u2026';
  static readonly Semicolon: string = '\uFF1B';
  static readonly Comma: string = '\uFF0C';
  static readonly EnumerationComma: string = '\u3001';
  static readonly Colon: string = '\uFF1A';
  static readonly Dot: string = '.';
  static readonly Bang: string = '!';
  static readonly QuestionMark: string = '?';
  static readonly HalfSemicolon: string = ';';
  static readonly HalfComma: string = ',';
  static readonly HalfColon: string = ':';

  /** 上游可选项顺序（设置页展示顺序）。 */
  static all(): string[] {
    return [
      ReadAloudSplitSymbol.FullStop, ReadAloudSplitSymbol.Exclamation,
      ReadAloudSplitSymbol.Question, ReadAloudSplitSymbol.Ellipsis,
      ReadAloudSplitSymbol.Semicolon, ReadAloudSplitSymbol.Comma,
      ReadAloudSplitSymbol.EnumerationComma, ReadAloudSplitSymbol.Colon,
      ReadAloudSplitSymbol.Dot, ReadAloudSplitSymbol.Bang,
      ReadAloudSplitSymbol.QuestionMark, ReadAloudSplitSymbol.HalfSemicolon,
      ReadAloudSplitSymbol.HalfComma, ReadAloudSplitSymbol.HalfColon,
    ];
  }

  /** 「默认」与「按符号」在未另行选择时的句末标点集合。 */
  static sentenceEnds(): Set<string> {
    return new Set<string>([ReadAloudSplitSymbol.FullStop, ReadAloudSplitSymbol.Exclamation,
      ReadAloudSplitSymbol.Question, ReadAloudSplitSymbol.Ellipsis]);
  }

  static fromSymbol(symbol: string): string | null {
    for (const item of ReadAloudSplitSymbol.all()) {
      if (item === symbol) {
        return item;
      }
    }
    return null;
  }

  /** 把存储值过滤成合法标点集合；空集合回退到句末标点，避免「按符号」退化成整段。 */
  static resolveSymbols(stored: Set<string>): Set<string> {
    const resolved = new Set<string>();
    for (const item of stored) {
      if (item.length === 0) {
        continue;
      }
      const symbol: string = item.charAt(0);
      if (ReadAloudSplitSymbol.fromSymbol(symbol) !== null) {
        resolved.add(symbol);
      }
    }
    if (resolved.size === 0) {
      return ReadAloudSplitSymbol.sentenceEnds();
    }
    return resolved;
  }

  static storageValues(symbols: Set<string>): Set<string> {
    const values = new Set<string>();
    for (const symbol of symbols) {
      values.add(symbol);
    }
    return values;
  }
}

/** 上游 object ContentSplitPolicies。 */
export class ContentSplitPolicies {
  /**
   * 把「默认」定成具体划分方式。
   *
   * 建章节与取播放单元必须用同一个结果：只在一侧解析会让章节切分与播放单元粒度不一致。
   * 注意上游签名带 useMultiSpeaker 但实现不使用它（默认恒为整段），这里保留同形签名。
   */
  static resolve(mode: string, useMultiSpeaker: boolean): string {
    if (mode === ReadAloudContentSplitMode.Default) {
      return ReadAloudContentSplitMode.Paragraph;
    }
    return mode;
  }

  static forMode(mode: string,
    storedSymbols: Set<string> = new Set<string>()): ContentSplitPolicy {
    switch (mode) {
      case ReadAloudContentSplitMode.Default:
        return new ContentSplitPolicy(ReadAloudContentSplitMode.Paragraph,
          new Set<string>(), false);
      case ReadAloudContentSplitMode.Symbols:
        return new ContentSplitPolicy(mode, ReadAloudSplitSymbol.resolveSymbols(storedSymbols), true);
      default:
        return new ContentSplitPolicy(mode, new Set<string>(), false);
    }
  }
}

/**
 * 上游 object ReadAloudContentSplitSetting：方式|标点 的紧凑编码（UI 只经单一意图通道回传）。
 */
export class ReadAloudContentSplitSetting {
  private static readonly SEPARATOR: string = '|';

  static encode(mode: string, symbols: Set<string>): string {
    const sorted: string[] = Array.from(symbols);
    sorted.sort();
    return mode + ReadAloudContentSplitSetting.SEPARATOR + sorted.join('');
  }

  /** 返回 [方式, 标点集合]；方式解析失败回 Default（与 fromStorage 一致）。 */
  static decode(value: string): Object[] {
    const index: number = value.indexOf(ReadAloudContentSplitSetting.SEPARATOR);
    const modePart: string = index < 0 ? value : value.substring(0, index);
    const symbolPart: string = index < 0 ? '' : value.substring(index + 1);
    const symbols = new Set<string>();
    for (const ch of symbolPart.split('')) {
      if (ch.length > 0) {
        symbols.add(ch);
      }
    }
    return [ReadAloudContentSplitMode.fromStorage(modePart), symbols];
  }
}

/** 上游 object ReadAloudContentSplitter。 */
export class ReadAloudContentSplitter {
  static splitLines(semanticContent: string, policy: ContentSplitPolicy): ReadAloudSplitUnit[] {
    return ReadAloudContentSplitter.splitParagraphs(
      ReadAloudContentSplitter.lineParagraphs(semanticContent), policy);
  }

  private static splitsAtSymbols(policy: ContentSplitPolicy): boolean {
    return policy.symbols.size > 0 &&
      (policy.mode === ReadAloudContentSplitMode.Symbols ||
        policy.mode === ReadAloudContentSplitMode.Default);
  }

  static splitParagraphs(paragraphs: ReadAloudSplitUnit[],
    policy: ContentSplitPolicy): ReadAloudSplitUnit[] {
    if (!ReadAloudContentSplitter.splitsAtSymbols(policy)) {
      return paragraphs;
    }
    const result: ReadAloudSplitUnit[] = [];
    for (const paragraph of paragraphs) {
      const pieces: ReadAloudSplitUnit[] =
        ReadAloudContentSplitter.splitAtSymbols(paragraph, policy.symbols);
      for (const piece of pieces) {
        result.push(piece);
      }
    }
    return result;
  }

  /** 章节语义文本按换行切段，不引入额外字符位置。 */
  static lineParagraphs(semanticContent: string): ReadAloudSplitUnit[] {
    const result: ReadAloudSplitUnit[] = [];
    let start: number = 0;
    for (let index = 0; index < semanticContent.length; index++) {
      if (semanticContent.charAt(index) === '\n') {
        if (index > start) {
          result.push(new ReadAloudSplitUnit(semanticContent.substring(start, index), start));
        }
        start = index + 1;
      }
    }
    if (start < semanticContent.length) {
      result.push(new ReadAloudSplitUnit(semanticContent.substring(start), start));
    }
    return result;
  }

  private static splitAtSymbols(paragraph: ReadAloudSplitUnit,
    symbols: Set<string>): ReadAloudSplitUnit[] {
    const text: string = paragraph.text;
    if (text.length === 0) {
      return [];
    }
    const result: ReadAloudSplitUnit[] = [];
    let start: number = 0;
    let index: number = 0;
    while (index < text.length) {
      if (!symbols.has(text.charAt(index))) {
        index++;
        continue;
      }
      // 连续标点视为一个整体，切在同一单元末尾
      let end: number = index + 1;
      while (end < text.length && symbols.has(text.charAt(end))) {
        end++;
      }
      result.push(new ReadAloudSplitUnit(text.substring(start, end), paragraph.chapterPosition + start));
      start = end;
      index = end;
    }
    if (start < text.length) {
      result.push(new ReadAloudSplitUnit(text.substring(start), paragraph.chapterPosition + start));
    }
    return result;
  }
}