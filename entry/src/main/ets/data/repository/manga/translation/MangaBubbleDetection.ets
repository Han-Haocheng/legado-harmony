/**
 * MangaBubbleDetection —— 上游 MangaBubbleDetection.kt（7 行）逐项复刻。
 * 一个检测到的容器区域；几何重组、锚点提示与排版都消费它，无运行时依赖所以留在共享层。
 * 形态差异：data class -> class；Float/Int -> number。
 */
import { MangaShapeRect } from './MangaShapeGeometry';

export class MangaBubbleDetection {
  readonly bounds: MangaShapeRect;
  readonly confidence: number;
  readonly kind: number;

  constructor(bounds: MangaShapeRect, confidence: number, kind: number) {
    this.bounds = bounds;
    this.confidence = confidence;
    this.kind = kind;
  }
}
