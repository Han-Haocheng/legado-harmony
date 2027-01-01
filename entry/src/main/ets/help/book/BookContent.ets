import type { ReplaceRule } from '../../data/entities/ReplaceRule';
import type { BookContentProcess } from '../../data/entities/BookContentProcess';
import type { ReaderLocalPresentation } from '../../feature/reader/core/source/ReaderLocalPresentation';

/**
 * 上游：app/src/main/java/io/legado/app/help/book/BookContent.kt（19 行）
 *
 * 正文处理结果数据类。1:1：类名 / 字段名 / 字段顺序 / 默认值 / toString 逐字对齐。
 * 注意同名异物：model/webBook/BookContent.ets 是上游 model/webBook/BookContent.kt（265 行，
 * analyzeContent）的移植；本文件对应 help/book/BookContent.kt（19 行数据类），不是同一个类。
 */
export class BookContent {
  readonly sameTitleRemoved: boolean;
  readonly textList: string[];
  /** 起效的替换规则 */
  readonly effectiveReplaceRules: ReplaceRule[] | null;
  readonly effectiveContentProcesses: BookContentProcess[];
  readonly presentation: ReaderLocalPresentation | null;

  constructor(sameTitleRemoved: boolean, textList: string[], effectiveReplaceRules: ReplaceRule[] | null,
    effectiveContentProcesses: BookContentProcess[] = [], presentation: ReaderLocalPresentation | null = null) {
    this.sameTitleRemoved = sameTitleRemoved;
    this.textList = textList;
    this.effectiveReplaceRules = effectiveReplaceRules;
    this.effectiveContentProcesses = effectiveContentProcesses;
    this.presentation = presentation;
  }

  /** 上游：override fun toString(): String = textList.joinToString("\\n") */
  toString(): string {
    return this.textList.join('\n');
  }
}
