/**
 * MangaTextGeometry —— 上游 MangaTextGeometry.kt（7 行）逐项复刻。
 * 判据：一列又高又窄的横向行不是竖排文字。
 * 形态差异：android.graphics.Rect -> MangaShapeRect（同目录 MangaShapeGeometry.ets，宽高以 width/height 取值器提供，
 * 与 Rect.width()/height() 同名同义；本仓 Bitmap->PixelMap 的同款替身口径见 model/ReadSessionState.ets 文件头）；
 * List<Rect> -> MangaShapeRect[]；`it.height() > it.width() * 1.4f` 保持 float 单精度语义（* 1.4 与 Kotlin 一致）。
 */
import { MangaShapeRect } from './MangaShapeGeometry';

export function mangaVerticalText(lines: MangaShapeRect[]): boolean {
  if (lines.length === 0) {
    return false;
  }
  let tall = 0;
  for (const line of lines) {
    if (line.height > line.width * 1.4) {
      tall++;
    }
  }
  // 上游 lines.size / 2 是整数除法：> 严格大于一半
  return tall > Math.floor(lines.length / 2);
}
