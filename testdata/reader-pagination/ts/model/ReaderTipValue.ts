// Kotlin 源: .refs/pag-exp/src/model/ReaderTipValue.kt
//
// 约定同 ReaderPage.ts。Kotlin 的 String.replace(old, new) 是**替换全部**字面量，
// 这里用 split/join 保持同一语义（JS 的 String.replace(string, string) 只换第一处）。

export type ReaderTipValueTypeValue =
  | "NONE"
  | "CHAPTER_TITLE"
  | "TIME"
  | "BATTERY"
  | "PAGE"
  | "TOTAL_PROGRESS"
  | "PAGE_AND_TOTAL"
  | "BOOK_NAME"
  | "TIME_BATTERY"
  | "CHAPTER_INDEX_AND_TOTAL"
  | "CHAPTER_TITLE_ARROW"
  | "CUSTOM"
  | "WHOLE_BOOK_PAGE"
  | "WHOLE_BOOK_PAGE_AND_PROGRESS";

/** ReaderTipValueType 常量的声明类型：ArkTS 不接受 as const，改为显式 interface。 */
export interface ReaderTipValueTypeMap {
  readonly NONE: ReaderTipValueTypeValue;
  readonly CHAPTER_TITLE: ReaderTipValueTypeValue;
  readonly TIME: ReaderTipValueTypeValue;
  readonly BATTERY: ReaderTipValueTypeValue;
  readonly PAGE: ReaderTipValueTypeValue;
  readonly TOTAL_PROGRESS: ReaderTipValueTypeValue;
  readonly PAGE_AND_TOTAL: ReaderTipValueTypeValue;
  readonly BOOK_NAME: ReaderTipValueTypeValue;
  readonly TIME_BATTERY: ReaderTipValueTypeValue;
  readonly CHAPTER_INDEX_AND_TOTAL: ReaderTipValueTypeValue;
  readonly CHAPTER_TITLE_ARROW: ReaderTipValueTypeValue;
  readonly CUSTOM: ReaderTipValueTypeValue;
  readonly WHOLE_BOOK_PAGE: ReaderTipValueTypeValue;
  readonly WHOLE_BOOK_PAGE_AND_PROGRESS: ReaderTipValueTypeValue;
}

export const ReaderTipValueType: ReaderTipValueTypeMap = {
  NONE: "NONE",
  CHAPTER_TITLE: "CHAPTER_TITLE",
  TIME: "TIME",
  BATTERY: "BATTERY",
  PAGE: "PAGE",
  TOTAL_PROGRESS: "TOTAL_PROGRESS",
  PAGE_AND_TOTAL: "PAGE_AND_TOTAL",
  BOOK_NAME: "BOOK_NAME",
  TIME_BATTERY: "TIME_BATTERY",
  CHAPTER_INDEX_AND_TOTAL: "CHAPTER_INDEX_AND_TOTAL",
  CHAPTER_TITLE_ARROW: "CHAPTER_TITLE_ARROW",
  CUSTOM: "CUSTOM",
  WHOLE_BOOK_PAGE: "WHOLE_BOOK_PAGE",
  WHOLE_BOOK_PAGE_AND_PROGRESS: "WHOLE_BOOK_PAGE_AND_PROGRESS",
};

/** ReaderTipValueContext 的构造参数。 */
export interface ReaderTipValueContextOptions {
  bookName: string;
  chapterTitle: string;
  time: string;
  batteryPercent: number;
  chapterIndex: number;
  chapterCount: number;
  pageIndex: number;
  pageCount: number;
  readProgress: string;
  pageCountText?: string;
  wholeBookPageText?: string;
  wholeBookPageIndex?: number | null;
  wholeBookPageCount?: number | null;
}

/** ReaderTipValueContext 的 copy 补丁（语义等同 Partial<ReaderTipValueContext>，全部字段可选）。 */
export interface ReaderTipValueContextPatch {
  bookName?: string;
  chapterTitle?: string;
  time?: string;
  batteryPercent?: number;
  chapterIndex?: number;
  chapterCount?: number;
  pageIndex?: number;
  pageCount?: number;
  readProgress?: string;
  pageCountText?: string;
  wholeBookPageText?: string;
  wholeBookPageIndex?: number | null;
  wholeBookPageCount?: number | null;
}

export class ReaderTipValueContext {
  readonly bookName: string;
  readonly chapterTitle: string;
  readonly time: string;
  readonly batteryPercent: number;
  readonly chapterIndex: number;
  readonly chapterCount: number;
  readonly pageIndex: number;
  readonly pageCount: number;
  readonly readProgress: string;
  /** 页数文案：章还没排出任何页时是 "-"。 */
  readonly pageCountText: string;
  /** 整书页数文案，已按旧 whole_book_page_* 字符串本地化并带 "- / -" 兜底。 */
  readonly wholeBookPageText: string;
  readonly wholeBookPageIndex: number | null;
  readonly wholeBookPageCount: number | null;

  constructor(options: ReaderTipValueContextOptions) {
    this.bookName = options.bookName;
    this.chapterTitle = options.chapterTitle;
    this.time = options.time;
    this.batteryPercent = options.batteryPercent;
    this.chapterIndex = options.chapterIndex;
    this.chapterCount = options.chapterCount;
    this.pageIndex = options.pageIndex;
    this.pageCount = options.pageCount;
    this.readProgress = options.readProgress;
    this.pageCountText = options.pageCountText !== undefined
      ? options.pageCountText
      : options.pageCount.toString();
    this.wholeBookPageText = options.wholeBookPageText ?? "";
    this.wholeBookPageIndex = options.wholeBookPageIndex !== undefined ? options.wholeBookPageIndex : null;
    this.wholeBookPageCount = options.wholeBookPageCount !== undefined ? options.wholeBookPageCount : null;
  }

  copy(patch: ReaderTipValueContextPatch): ReaderTipValueContext {
    return new ReaderTipValueContext({
      bookName: patch.bookName ?? this.bookName,
      chapterTitle: patch.chapterTitle ?? this.chapterTitle,
      time: patch.time ?? this.time,
      batteryPercent: patch.batteryPercent ?? this.batteryPercent,
      chapterIndex: patch.chapterIndex ?? this.chapterIndex,
      chapterCount: patch.chapterCount ?? this.chapterCount,
      pageIndex: patch.pageIndex ?? this.pageIndex,
      pageCount: patch.pageCount ?? this.pageCount,
      readProgress: patch.readProgress ?? this.readProgress,
      pageCountText: patch.pageCountText ?? this.pageCountText,
      wholeBookPageText: patch.wholeBookPageText ?? this.wholeBookPageText,
      wholeBookPageIndex: patch.wholeBookPageIndex !== undefined
        ? patch.wholeBookPageIndex
        : this.wholeBookPageIndex,
      wholeBookPageCount: patch.wholeBookPageCount !== undefined
        ? patch.wholeBookPageCount
        : this.wholeBookPageCount,
    });
  }
}

export class ReaderTipValueFormatter {
  static readonly UNKNOWN_PAGE_COUNT: string = "-";

  static format(
    type: ReaderTipValueTypeValue,
    context: ReaderTipValueContext,
    customTemplate: string = "",
  ): string {
    if (type === ReaderTipValueType.NONE) return "";
    if (type === ReaderTipValueType.CHAPTER_TITLE) return context.chapterTitle;
    if (type === ReaderTipValueType.TIME) return context.time;
    if (type === ReaderTipValueType.BATTERY) return context.batteryPercent.toString() + "%";
    if (type === ReaderTipValueType.PAGE) {
      return (context.pageIndex + 1).toString() + "/" + context.pageCountText;
    }
    if (type === ReaderTipValueType.TOTAL_PROGRESS) return context.readProgress;
    if (type === ReaderTipValueType.PAGE_AND_TOTAL) {
      return (context.pageIndex + 1).toString() + "/" + context.pageCountText + "  " + context.readProgress;
    }
    if (type === ReaderTipValueType.BOOK_NAME) return context.bookName;
    if (type === ReaderTipValueType.TIME_BATTERY) {
      return context.time + " " + context.batteryPercent.toString() + "%";
    }
    if (type === ReaderTipValueType.CHAPTER_INDEX_AND_TOTAL) {
      return (context.chapterIndex + 1).toString() + "/" + context.chapterCount.toString();
    }
    if (type === ReaderTipValueType.CHAPTER_TITLE_ARROW) return context.chapterTitle;
    if (type === ReaderTipValueType.CUSTOM) return ReaderTipValueFormatter.resolveCustom(customTemplate, context);
    if (type === ReaderTipValueType.WHOLE_BOOK_PAGE) return wholeBookPage(context);
    return wholeBookPage(context) + "  " + context.readProgress;
  }

  /**
   * 整书页数文案。生产路径由宿主本地化后传入；未提供时退回旧行为，只给页码，
   * 绝不让该槽位变成空字符串。
   */
  private static resolveCustom(template: string, context: ReaderTipValueContext): string {
    const wholeIndex = context.wholeBookPageIndex !== null
      ? context.wholeBookPageIndex
      : context.pageIndex + 1;
    const wholeCount = context.wholeBookPageCount !== null
      ? context.wholeBookPageCount
      : context.pageCount;
    let result = template;
    result = replaceAllLiteral(result, "{BookName}", context.bookName);
    result = replaceAllLiteral(result, "{ChapterTitle}", context.chapterTitle);
    result = replaceAllLiteral(result, "{Time}", context.time);
    result = replaceAllLiteral(result, "{BatteryPercent}", context.batteryPercent.toString() + "%");
    result = replaceAllLiteral(result, "{ChapterIndex}", (context.chapterIndex + 1).toString());
    result = replaceAllLiteral(result, "{ChapterSize}", context.chapterCount.toString());
    result = replaceAllLiteral(result, "{PageIndex}", (context.pageIndex + 1).toString());
    result = replaceAllLiteral(result, "{PageSize}", context.pageCountText);
    result = replaceAllLiteral(result, "{PageRemaining}", pageRemainingText(context));
    result = replaceAllLiteral(result, "{ReadProgress}", context.readProgress);
    result = replaceAllLiteral(result, "{FullPageIndex}", wholeIndex.toString());
    result = replaceAllLiteral(result, "{FullPageSize}", wholeCount.toString());
    return result;
  }
}

/** Kotlin String.replace(oldValue: String, newValue: String)：替换全部字面量。 */
function replaceAllLiteral(value: string, oldValue: string, newValue: string): string {
  return value.split(oldValue).join(newValue);
}

function wholeBookPage(context: ReaderTipValueContext): string {
  if (!isBlank(context.wholeBookPageText)) return context.wholeBookPageText;
  const index = context.wholeBookPageIndex !== null
    ? context.wholeBookPageIndex
    : context.pageIndex + 1;
  const count = context.wholeBookPageCount !== null
    ? context.wholeBookPageCount
    : context.pageCount;
  return index.toString() + "/" + count.toString();
}

/** 只有"章还没排出页、余量无从算起"时给 "-"，其余都给数字。 */
function pageRemainingText(context: ReaderTipValueContext): string {
  if (context.pageCountText === ReaderTipValueFormatter.UNKNOWN_PAGE_COUNT) {
    return ReaderTipValueFormatter.UNKNOWN_PAGE_COUNT;
  }
  return Math.max(context.pageCount - context.pageIndex - 1, 0).toString();
}

/** Kotlin String.isBlank()：全部是空白才为 true。 */
function isBlank(value: string): boolean {
  return value.trim().length === 0;
}
