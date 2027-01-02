// [case-glue] 边界替身：ContentProcessor.invalidateSemanticContent（记录调用；修订号表不在本 case 覆盖）。
export const __cpState: { invalidations: string[] } = { invalidations: [] };

export class ContentProcessor {
  static invalidateSemanticContent(bookUrl: string, chapterIndex: number | null = null): void {
    __cpState.invalidations.push(bookUrl + '#' + String(chapterIndex));
  }
}
