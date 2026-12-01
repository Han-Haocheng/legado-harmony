/**
 * MangaSourceGeometry —— 上游 MangaSourceGeometry.kt（23 行）逐项复刻。
 * 0..1000 归一化坐标与像素坐标互转：四角顺序 (0,1,2,3)，X 用图宽、Y 用图高两个不同分母。
 * 形态差异：FloatArray -> number[]；Pair<Float,Float> -> number[]（长度 2）；kotlin.math.hypot -> Math.hypot；
 * coerceIn(0f,1000f) -> Math.min(Math.max(v,0),1000)；`runCatching { validate() }.isSuccess` -> try/catch（validate 抛错即非法）。
 * 注意：pixelCorners 里 `points[i / 2]` 是 Kotlin 整数除法，落到本端必须 Math.floor（/ 是浮点除法）。
 */
import { MangaTextPoint, MangaTextQuad } from '../../../../domain/model/manga/MangaTranslation';

export function mangaTextQuadPixelCorners(quad: MangaTextQuad, width: number, height: number): number[] {
  const corners: number[] = [];
  for (let i = 0; i < 8; i++) {
    const point = quad.points[Math.floor(i / 2)];
    corners.push(i % 2 === 0 ? point.x * width / 1000 : point.y * height / 1000);
  }
  return corners;
}

export function mangaSourceQuad(corners: number[], width: number, height: number): MangaTextQuad | null {
  if (corners.length !== 8) {
    return null;
  }
  for (const corner of corners) {
    if (!Number.isFinite(corner)) {
      return null;
    }
  }
  const points: MangaTextPoint[] = [];
  for (let i = 0; i < 4; i++) {
    const x = Math.min(Math.max(corners[i * 2] * 1000 / width, 0), 1000);
    const y = Math.min(Math.max(corners[i * 2 + 1] * 1000 / height, 0), 1000);
    points.push(new MangaTextPoint(x, y));
  }
  const quad = new MangaTextQuad(points);
  try {
    quad.validate();
  } catch (error) {
    return null;
  }
  return quad;
}

/** 返回 [横向平均边长, 纵向平均边长]（上游 Pair<Float, Float>）。 */
export function mangaTextQuadEdgeLengths(quad: MangaTextQuad, width: number, height: number): number[] {
  const p = mangaTextQuadPixelCorners(quad, width, height);
  const distance = (a: number, b: number): number =>
    Math.hypot(p[a * 2] - p[b * 2], p[a * 2 + 1] - p[b * 2 + 1]);
  return [(distance(0, 1) + distance(3, 2)) / 2, (distance(0, 3) + distance(1, 2)) / 2];
}
