/**
 * MangaAiSafety —— 上游 MangaAiSafety.kt（18 行）逐项复刻。
 * 判据：AI 矩形只能收紧排版区，绝不能放大本地已校验过的内部或擦除区。
 *
 * 形态差异：
 *  - android.graphics.Bitmap -> image.PixelMap；上游 bitmap.width/height -> pixelMap.getImageInfoSync().size.width/height
 *    （PixelMap 没有同步宽高字段，这是 API 事实，不是替身；平台替身口径见 model/ReadSessionState.ets 文件头）；
 *  - 上游 `plan.copy(regions = ...)` / `region.copy(layoutBox = ...)` 是 Kotlin data class 的 copy：
 *    这里**不改规范类**，而是在调用点加私有助手 makePlanLike / makeRegionWithLayoutBox；
 *    助手逐字段搬运，localGeometryVersion 与 geometrySource 必须继承自 source ——
 *    丢成 0/'' 会让下游把已算过的几何当「从未算过」，要么重算要么按错版本用。
 *  - require(...) -> 抛 Error（消息与上游逐字一致）。
 */
import { image } from '@kit.ImageKit';
import { MangaTextBox, MangaTranslatedRegion, MangaTranslationPlan } from '../../../../domain/model/manga/MangaTranslation';
// MangaDialogueFlow 的出口在 MangaAiGeometry.ets（上游同属 MangaAiGeometry.kt），不在 MangaTranslation.ets；
// 已按 glob 自检报出的 NO_EXPORT 改指向，不猜。
import { MangaAiGeometry, MangaDialogueFlow } from '../../../../domain/model/manga/MangaAiGeometry';

/** 上游 plan.copy(regions = regions)：其余字段（含几何版本/来源）全部继承。 */
function makePlanLike(source: MangaTranslationPlan, regions: MangaTranslatedRegion[]): MangaTranslationPlan {
  return new MangaTranslationPlan(regions, source.terms, source.noText, source.localGeometryVersion,
    source.geometrySource, source.flows);
}

/** 上游 region.copy(layoutBox = layoutBox)：15 个字段逐项搬运，其余保持不变。 */
function makeRegionWithLayoutBox(region: MangaTranslatedRegion, layoutBox: MangaTextBox): MangaTranslatedRegion {
  return new MangaTranslatedRegion(region.id, region.original, region.translation, region.textBox,
    layoutBox, region.eraseBoxes, region.vertical, region.sourceFontSize, region.recognitionBox,
    region.bubbleShape, region.sourceLines, region.aiGeometry, region.fontMeasurement,
    region.typesetting, region.sourceColumnCount);
}

export function constrainMangaAiSafety(bitmap: image.PixelMap, plan: MangaTranslationPlan): MangaTranslationPlan {
  const size = bitmap.getImageInfoSync().size;
  const width = size.width;
  const height = size.height;
  const constrained: MangaTranslatedRegion[] = [];
  for (const region of plan.regions) {
    const geometry: MangaAiGeometry | null = region.aiGeometry;
    const safe = geometry === null ? null : geometry.safeBox;
    if (safe === null) {
      // 上游 `?: return@map region`：没有 AI 安全区就原样放行
      constrained.push(region);
      continue;
    }
    // 上游：x = minOf(1000f / bitmap.width, (safe.right - safe.left) / 10)，y 同理（内侧收缩，防贴边）
    const insetX = Math.min(1000 / width, (safe.right - safe.left) / 10);
    const insetY = Math.min(1000 / height, (safe.bottom - safe.top) / 10);
    const area = region.layoutBox;
    const left = Math.max(area.left, safe.left + insetX);
    const right = Math.min(area.right, safe.right - insetX);
    const top = Math.max(area.top, safe.top + insetY);
    const bottom = Math.min(area.bottom, safe.bottom - insetY);
    if (!(right > left && bottom > top)) {
      throw new Error('AI safe area conflicts with the local text area; recognize again');
    }
    constrained.push(makeRegionWithLayoutBox(region, new MangaTextBox(left, top, right, bottom)));
  }
  return makePlanLike(plan, constrained);
}

