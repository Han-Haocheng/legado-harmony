/**
 * 上游 domain/model/TranslationResultPreviewParser.kt（80 行）的 1:1 落地。
 *
 * 流式翻译的「边出边预览」：正文只在 `[result]` 标记之后才算翻译结果；
 * 每遇到一个换行边界就尝试出一次快照，但**只有在已发布位置之后积累了 >= 1024 字符**才真的发布，
 * 且快照必须与上次不同才推送（避免重复）。`finish()` 再兜一次尾部快照。
 *
 * 自检（输入 → 期望，手算自上游代码）：
 *  A. feed("[result]Hello")            → []（无换行边界）
 *  B. feed("[result]abc\n")            → []（边界处只积累 3 字符 < 1024）
 *  C. 同上后 finish()                  → ["abc"]（finalSnapshot 兜底，trim 掉尾部换行）
 *  D. feed("no marker") + finish()     → []（未找到 [result]）
 *  E. feed("[RESULT]x\r\ny")          → 标记大小写不敏感；\r\n 视作一个边界（仍 < 1024，不发布）
 *  F. 累计 >= 1024 字符后遇 "\n"       → 发布一次 trim 后的快照；后续相同快照不再重复推送
 */
export class TranslationResultPreviewParser {
  static readonly RESULT_MARKER: string = '[result]';
  static readonly MIN_PREVIEW_BATCH_CHARS: number = 1024;

  private raw: string = '';
  private resultStart: number = -1;
  private scanIndex: number = 0;
  private lastPublishedBoundaryEnd: number = 0;
  private lastSnapshot: string | null = null;

  feed(delta: string): string[] {
    if (delta.length === 0) {
      return [];
    }
    this.raw += delta;
    this.findResultMarker();
    if (this.resultStart < 0) {
      return [];
    }
    return this.consumeBoundaries(false);
  }

  finish(): string[] {
    this.findResultMarker();
    if (this.resultStart < 0) {
      return [];
    }
    const snapshots: string[] = this.consumeBoundaries(true);
    const finalSnapshot: string = TranslationResultPreviewParser.normalizeSnapshot(
      this.raw.substring(this.resultStart));
    if (finalSnapshot.length > 0 && finalSnapshot !== this.lastSnapshot) {
      this.lastSnapshot = finalSnapshot;
      snapshots.push(finalSnapshot);
    }
    return snapshots;
  }

  private findResultMarker(): void {
    if (this.resultStart >= 0) {
      return;
    }
    const markerIndex: number = this.raw.toLowerCase()
      .indexOf(TranslationResultPreviewParser.RESULT_MARKER);
    if (markerIndex >= 0) {
      this.resultStart = markerIndex + TranslationResultPreviewParser.RESULT_MARKER.length;
      this.scanIndex = this.resultStart;
      this.lastPublishedBoundaryEnd = this.resultStart;
    }
  }

  private consumeBoundaries(isFinal: boolean): string[] {
    const snapshots: string[] = [];
    while (this.scanIndex < this.raw.length) {
      const current: string = this.raw.charAt(this.scanIndex);
      let boundaryEnd: number = -1;
      if (current === '\n') {
        boundaryEnd = this.scanIndex + 1;
      } else if (current === '\r') {
        if (this.scanIndex + 1 < this.raw.length && this.raw.charAt(this.scanIndex + 1) === '\n') {
          boundaryEnd = this.scanIndex + 2;
        } else if (this.scanIndex + 1 < this.raw.length || isFinal) {
          boundaryEnd = this.scanIndex + 1;
        } else {
          break;
        }
      } else {
        this.scanIndex++;
        continue;
      }
      const pendingCharCount: number = this.scanIndex - this.lastPublishedBoundaryEnd;
      let snapshot: string | null = null;
      if (pendingCharCount >= TranslationResultPreviewParser.MIN_PREVIEW_BATCH_CHARS) {
        snapshot = TranslationResultPreviewParser.normalizeSnapshot(
          this.raw.substring(this.resultStart, this.scanIndex));
      }
      this.scanIndex = boundaryEnd;
      if (snapshot !== null && snapshot.length > 0 && snapshot !== this.lastSnapshot) {
        this.lastSnapshot = snapshot;
        this.lastPublishedBoundaryEnd = boundaryEnd;
        snapshots.push(snapshot);
      }
    }
    return snapshots;
  }

  /** 上游 normalizeSnapshot：\r\n 与 \r 统一成 \n，再 trim。 */
  private static normalizeSnapshot(value: string): string {
    return value.split('\r\n').join('\n').split('\r').join('\n').trim();
  }
}
