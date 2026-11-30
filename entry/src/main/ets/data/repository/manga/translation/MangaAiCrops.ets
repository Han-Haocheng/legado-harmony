/**
 * MangaAiCrops —— 上游 data/repository/manga/translation/MangaAiCrops.kt（107 行）逐项复刻。
 * 判据：AI 裁剪框与「按原图测字号」。**纯计算真实现 + 不变量 oracle；解码/所有权/滤波缩放已接**。
 * 上游注释（语义要保留）：Unrotated crops in the decoder's displayed EXIF-corrected frame. No preview pixel rounding.
 *
 * 三层判类（docs/arkts-three-layer-spec.md §2 Q1：能脱离 UI 独立算 → 数据面 1:1 + oracle）：
 *  | 上游成员                                          | 判类                                  | 本文件状态                        |
 *  | MangaCropFrame（data class）                       | 值对象                                | 真实现（class + clone）            |
 *  | MangaCropFrame.hint(box)                           | 纯计算（1000 归一化双向映射 + 夹取）   | 真实现                            |
 *  | mangaCropFrame(region, width, height, index)       | 纯计算（外扩量 + 容器并集 + floor/ceil）| 真实现                           |
 *  | withMangaOriginalCrop(decoder, band, frame, block) | 像素/解码（decodeRegion + 缩放 + 回收） | 已接（解码/所有权/滤波缩放）      |
 *  | measureMangaOriginalFonts(decoder, band, plan)      | 像素（getPixel + background + sourceSize）| 已接线（owner 切片落地后）        |
 *
 * 接线状态（像素层 domain/reader/MangaPixelBuffer.ets 落地后，2026-11-30 接）：
 *  - withMangaOriginalCrop：**已接**「解码 -> 滤波缩放 -> 所有权」：
 *    ① 瓦片由注入的 MangaRegionDecoder<image.PixelMap>.decodeRegion 提供（本仓既有平台边界，不在此造）；
 *    ② 滤波缩放**已接**（2026-11-30，MangaImageCodec.mangaImageScaleToSize(..., true)）：
 *       尺寸不符时 prepared = createScaledBitmap(bitmap, size.width, size.height, true) 的语义位置，
 *       prepared 是新建 PixelMap（由内层 finally 释放），尺寸相等时 prepared === bitmap 只在外层释放一次。
 *       **未验证**：PixelMap.scale + AntiAliasingLevel.LOW 与 Skia 滤波不逐像素等价（见 MangaImageCodec §4）。
 *    ⑥ 采样尺寸来自 mangaTranslationPreview(bounds.width, bounds.height, 1024*1024, 2048)（不重写比例算式）；
 *    ⑧ NonCancellable / ensureActive 在 Promise 下没有取消面，等价物是「await 完成后才进消费者」；
 *       recycle 对应 PixelMap.release()：外层 finally 释放解码瓦片，尺寸相等时 prepared === bitmap 只释放一次。
 *  - measureMangaOriginalFonts：**已接线**（2026-11-30）。此前卡住它的两个外域依赖均已就位：
 *    MangaPageComposer.background / sourceSize（mask 批已接）与 MangaLetteringGeometry.mangaInkContrast
 *    （owner 切片导出，本文件不再复制第 5 份）；剩余是逐像素算术本身。
 * 纯几何（frame 构造 + hint 映射）已全部真实现，落地时本文件只补解码与逐像素动作。
 *
 * 静默数值差异（不报错只算错，审计先看这里）：
 *  1. hint 的四个夹取**上下界不同**：left/top 是 coerceIn(0f, 999f)，right/bottom 是 coerceIn(1f, 1000f)。
 *     四边都用 (0, 1000) 会让贴边框的左/上取到 1000（越界），反之会把右/下压到 0（空框）。
 *  2. hint 的算式是 `box.left * bandWidth / 1000`（先乘后除）再减 bounds.left，最后 `* 1000 / bounds.width`；
 *     改成先归一化再缩放会因 Float 精度差 1 个 unit（0..1000 的整数边界会被跨过）。
 *  3. mangaCropFrame 的 `x = maxOf((right - left) * .3f, 12_000f / width)`：12_000f / width 是 **Float 除法**，
 *     宽度超过 12000 时它 < 1，外扩量小于 1 单位；写成整数除法会直接变 0（再被 maxOf 取另一个分支）。
 *  4. `minOf(source.left - x, container?.left ?: source.left) * width / 1000` 是 **Float * Int / Int**；
 *     乘除顺序与 hint 相反（hint 是 * 1000 再 / bounds.width），两处不能统一。
 *  5. 容器并集用 min 取左上、max 取右下：容器可能完全包住源框，也可能只在一侧超出，两个方向都要并。
 *  6. 取整：左/上是 **floor**、右/下是 **ceil**（外扩取整，保证裁剪覆盖），随后分别 coerceIn(0, width-1)
 *     与 coerceIn(1, width)——右/下的下界是 1（MangaImageRegion 不能是空区间）。
 *  7. MangaImageRegion 是半开区间 [left, right) × [top, bottom)，width = right - left；把它当闭区间会让
 *     裁剪少/多一列像素，而 band 偏移 `top + band.top` 是按半开区间写的。
 *  8. band 偏移只加在 top/bottom 上（`bounds.copy(top = bounds.top + band.top, bottom = bounds.bottom + band.top)`），
 *     不是把整块 offset 平移：左右沿用解码器显示帧的绝对横坐标。
 *  9. measure 的归一化 `glyph * frame.bounds.height / bitmap.height * 1000 / frame.bandHeight` 依次是
 *     「局部像素 -> 裁剪高比 -> 带高比」，先除后乘会在整数像素上丢掉分数部分。
 * 10. `area > budget` 时整条跳过且**不扣减** budget（不是扣减后再退回）。
 * 11. samples 过滤是 `role == BODY && 不含小假名/小字 && 字母码点数 == 1`，ruby 与多字母样本都要排除。
 * 12. `reliable = ink >= 3 && ink < w*h*.65 && matching >= edge*.85f`：三个条件都要，且墨迹上限是**严格小于**。
 *
 * 形态差异：
 *  - data class MangaCropFrame -> class（readonly 字段 + clone()，沿用同目录 data class 口径）；
 *  - suspend fun <T> withMangaOriginalCrop(...) / suspend fun measureMangaOriginalFonts(...) -> Promise<T>；
 *  - android.graphics.Bitmap -> image.PixelMap（平台替身口径见同目录 MangaPageComposer.ets 文件头）；
 *    MangaRegionDecoder<Bitmap> -> MangaRegionDecoder<image.PixelMap>；
 *  - android.graphics.Rect -> MangaTextBox（归一化 0..1000）/ MangaImageRegion（像素，半开区间），上游本就两者混用；
 *  - 只在类型位置出现的 MangaAiGeometry / MangaSourceGlyph / MangaGlyphRole / MangaFontMeasurement /
 *    MangaFontEvidence 不 import（TODO 落地时再按需引入），避免把整张模型图拖进可达闭包。
 */
import { image } from '@kit.ImageKit';
import {
  MangaTextBox, MangaTranslatedRegion, MangaTranslationBand, MangaTranslationPlan, MangaTranslationPreview,
  mangaTranslationPreview
} from '../../../../domain/model/manga/MangaTranslation';
import { MangaImageRegion, MangaRegionDecoder } from '../../../../domain/reader/MangaRegionDecoder';
import {
  MangaPixelBuffer, mangaPixelBufferFromPixelMap, mangaPixelBufferFromPixelMapSync,
  mangaPixelBufferGetPixel, mangaPixelBufferToPixelMap
} from '../../../../domain/reader/MangaPixelBuffer';
import { mangaImageScaleToSize } from '../../../../domain/reader/MangaImageCodec';
import {
  MangaFontEvidence, MangaFontMeasurement, MangaGlyphRole
} from '../../../../domain/model/manga/MangaAiGeometry';
import { MangaPageComposer, mangaTextBoxPixels } from './MangaPageComposer';
import { MangaShapeRect } from './MangaShapeGeometry';
import { mangaInkContrast } from './MangaLetteringGeometry';

/** 上游 kotlin.math.floor 后接 toInt()：正数截断与 floor 同值，负数按 flo 语义（本处坐标非负）。 */
function mangaFloorToInt(value: number): number {
  return Math.trunc(Math.floor(value));
}

/** 上游 kotlin.math.ceil 后接 toInt()。 */
function mangaCeilToInt(value: number): number {
  return Math.trunc(Math.ceil(value));
}

/** 上游 coerceIn(min, max)（Int）。 */
function mangaClampInt(value: number, minimum: number, maximum: number): number {
  return Math.min(Math.max(value, minimum), maximum);
}

/** 上游 coerceIn(min, max)（Float）。 */
function mangaClampFloat(value: number, minimum: number, maximum: number): number {
  return Math.min(Math.max(value, minimum), maximum);
}

/**
 * 上游 data class MangaCropFrame：解码器**显示帧（EXIF 已校正）**里的未旋转裁剪框，
 * bandWidth/bandHeight 是该帧的整幅尺寸（不是裁剪框自身尺寸）。
 */
export class MangaCropFrame {
  readonly id: string;
  readonly regionId: string;
  readonly bounds: MangaImageRegion;
  readonly bandWidth: number;
  readonly bandHeight: number;

  constructor(id: string, regionId: string, bounds: MangaImageRegion, bandWidth: number, bandHeight: number) {
    this.id = id;
    this.regionId = regionId;
    this.bounds = bounds;
    this.bandWidth = bandWidth;
    this.bandHeight = bandHeight;
  }

  /** 上游 data class copy()：本端只做整实例重建（同目录 data class 口径）。 */
  clone(): MangaCropFrame {
    return new MangaCropFrame(this.id, this.regionId,
      new MangaImageRegion(this.bounds.left, this.bounds.top, this.bounds.right, this.bounds.bottom),
      this.bandWidth, this.bandHeight);
  }

  /**
   * 上游 fun hint(box)：把整幅归一化框（0..1000）映射到**裁剪框自己的**归一化坐标，并夹进 0..999 / 1..1000。
   * 先乘后除，四个夹取上下界不同（见静默数值差异 1、2）。
   */
  hint(box: MangaTextBox): MangaTextBox {
    return new MangaTextBox(
      mangaClampFloat((box.left * this.bandWidth / 1000 - this.bounds.left) * 1000 / this.bounds.width, 0, 999),
      mangaClampFloat((box.top * this.bandHeight / 1000 - this.bounds.top) * 1000 / this.bounds.height, 0, 999),
      mangaClampFloat((box.right * this.bandWidth / 1000 - this.bounds.left) * 1000 / this.bounds.width, 1, 1000),
      mangaClampFloat((box.bottom * this.bandHeight / 1000 - this.bounds.top) * 1000 / this.bounds.height, 1, 1000));
  }
}

/**
 * 上游 fun mangaCropFrame(region, width, height, index)：按源框相对外扩（横 30% / 竖 20%，且不小于
 * 12000/边长）与 AI 容器框的并集，得到外扩裁剪框；左/上 floor、右/下 ceil（裁剪必须覆盖源框）。
 */
export function mangaCropFrame(region: MangaTranslatedRegion, width: number, height: number,
  index: number): MangaCropFrame {
  const source = region.textBox;
  const padX = Math.max((source.right - source.left) * 0.3, 12000 / width);
  const padY = Math.max((source.bottom - source.top) * 0.2, 12000 / height);
  const geometry = region.aiGeometry;
  const container = geometry === null ? null : geometry.containerBox;
  const left = Math.min(source.left - padX, container === null ? source.left : container.left) * width / 1000;
  const top = Math.min(source.top - padY, container === null ? source.top : container.top) * height / 1000;
  const right = Math.max(source.right + padX, container === null ? source.right : container.right) * width / 1000;
  const bottom = Math.max(source.bottom + padY, container === null ? source.bottom : container.bottom) * height / 1000;
  return new MangaCropFrame('crop-' + index, region.id,
    new MangaImageRegion(mangaClampInt(mangaFloorToInt(left), 0, width - 1),
      mangaClampInt(mangaFloorToInt(top), 0, height - 1),
      mangaClampInt(mangaCeilToInt(right), 1, width),
      mangaClampInt(mangaCeilToInt(bottom), 1, height)),
    width, height);
}

/**
 * 上游 suspend fun <T> withMangaOriginalCrop(decoder, band, frame, block)：按预览采样解码**原图**裁剪
 * （top/bottom 加 band 偏移），尺寸不符时缩放到预览尺寸，并在消费者退出后只回收自己创建的副本。
 * 现状：解码（注入端口）/ band 偏移 / 所有权（finally 里 release）/ 等尺寸直通 / 尺寸不符的滤波缩放均已接
 * （见文件头 ② 与内层 finally）。纯几何仍由 MangaCropFrame.hint 提供，本函数不重算。
 */
export async function withMangaOriginalCrop<T>(decoder: MangaRegionDecoder<image.PixelMap>,
  band: MangaTranslationBand, frame: MangaCropFrame, block: (tile: image.PixelMap) => Promise<T>): Promise<T> {
  const bounds: MangaImageRegion = frame.bounds;
  const preview: MangaTranslationPreview = mangaTranslationPreview(bounds.width, bounds.height,
    1024 * 1024, 2048);
  // 上游 bounds.copy(top = bounds.top + band.top, bottom = bounds.bottom + band.top)：band 偏移只加在上下两边。
  const region: MangaImageRegion = new MangaImageRegion(bounds.left, bounds.top + band.top,
    bounds.right, bounds.bottom + band.top);
  // 上游 withContext(NonCancellable) { decodeRegion(...) }：Promise 无取消面，await 中途不会被打断。
  const bitmap: image.PixelMap = await decoder.decodeRegion(region, preview.sampleSize);
  try {
    const info: image.ImageInfo = bitmap.getImageInfoSync();
    // 上游：prepared = if (尺寸相等) bitmap else createScaledBitmap(bitmap, size.width, size.height, true)
    let prepared: image.PixelMap = bitmap;
    if (info.size.width !== preview.width || info.size.height !== preview.height) {
      // 滤波缩放走能力层（见文件头 ②）；入参瓦片不被改写，返回新建的 PixelMap 作为 prepared。
      const scaled: MangaPixelBuffer = await mangaImageScaleToSize(
        await mangaPixelBufferFromPixelMap(bitmap), preview.width, preview.height, true);
      prepared = await mangaPixelBufferToPixelMap(scaled);
    }
    try {
      return await block(prepared);
    } finally {
      // 上游 finally { if (prepared !== bitmap) prepared.recycle() }：缩放副本只在这里释放一次。
      if (prepared !== bitmap) {
        await prepared.release();
      }
    }
  } finally {
    // 上游 finally { bitmap.recycle() }：消费者抛错也要释放解码瓦片（瓦片归本函数，source 归解码器）。
    await bitmap.release();
  }
}

/** 上游小假名/小字排除集（`character in "..."`）：带任一个就不当字形样本。 */
const MANGA_SMALL_KANA = 'ぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮヵヶｧｨｩｪｫｯｬｭｮ';

/** 上游 `it.text.none { character -> character in MANGA_SMALL_KANA }`。 */
function mangaHasSmallKana(text: string): boolean {
  for (const character of text) {
    if (MANGA_SMALL_KANA.indexOf(character) >= 0) {
      return true;
    }
  }
  return false;
}

/**
 * 上游 `codePoints().filter { Character.isLetter(it) }.count()`：只数**字母**（不含数字，
 * 与 MangaLetteringGeometry.refineMangaLettering 用的 isLetterOrDigit 不是同一判据）。
 */
function mangaLetterCount(text: string): number {
  let count = 0;
  for (const character of text) {
    if (/[\p{L}]/u.test(character)) {
      count++;
    }
  }
  return count;
}

/**
 * android.graphics.Rect 的可变替身（本文件私有，只服务 outer 环）。
 * 上游 `Rect(source).apply { inset(-2, -2); intersect(0, 0, bitmap.width, bitmap.height) }`：
 * inset 负值即外扩；intersect 失败时 AOSP 当前实现**不改动**原矩形。
 */
class MangaCropRing {
  left: number;
  top: number;
  right: number;
  bottom: number;

  constructor(left: number, top: number, right: number, bottom: number) {
    this.left = left;
    this.top = top;
    this.right = right;
    this.bottom = bottom;
  }

  intersect(left: number, top: number, right: number, bottom: number): boolean {
    if (this.left < right && left < this.right && this.top < bottom && top < this.bottom) {
      this.left = Math.max(this.left, left);
      this.top = Math.max(this.top, top);
      this.right = Math.min(this.right, right);
      this.bottom = Math.min(this.bottom, bottom);
      return true;
    }
    return false;
  }
}

/** 上游 `Rect(source).apply { inset(-2, -2); intersect(0, 0, w, h) }`：外扩 2 px 后夹进图内。 */
function mangaCropOuterRing(source: MangaShapeRect, width: number, height: number): MangaCropRing {
  const ring = new MangaCropRing(source.left - 2, source.top - 2, source.right + 2, source.bottom + 2);
  ring.intersect(0, 0, width, height);
  return ring;
}

/** 上游 `region.copy(aiGeometry = null)`：容器框不参与裁剪框外扩。 */
function regionWithoutGeometry(region: MangaTranslatedRegion): MangaTranslatedRegion {
  return new MangaTranslatedRegion(region.id, region.original, region.translation, region.textBox,
    region.layoutBox, region.eraseBoxes, region.vertical, region.sourceFontSize, region.recognitionBox,
    region.bubbleShape, region.sourceLines, null, region.fontMeasurement, region.typesetting,
    region.sourceColumnCount);
}

/** 上游 `region.copy(textBox=..., layoutBox=..., eraseBoxes=..., sourceLines=emptyList())`。 */
function regionWithLocalBoxes(region: MangaTranslatedRegion, textBox: MangaTextBox,
  eraseBoxes: MangaTextBox[]): MangaTranslatedRegion {
  return new MangaTranslatedRegion(region.id, region.original, region.translation, textBox,
    textBox, eraseBoxes, region.vertical, region.sourceFontSize, region.recognitionBox,
    region.bubbleShape, [], region.aiGeometry, region.fontMeasurement, region.typesetting,
    region.sourceColumnCount);
}

/** 上游 `region.copy(sourceFontSize=..., fontMeasurement=...)`。 */
function regionWithMeasurement(region: MangaTranslatedRegion, sourceFontSize: number,
  fontMeasurement: MangaFontMeasurement): MangaTranslatedRegion {
  return new MangaTranslatedRegion(region.id, region.original, region.translation, region.textBox,
    region.layoutBox, region.eraseBoxes, region.vertical, sourceFontSize, region.recognitionBox,
    region.bubbleShape, region.sourceLines, region.aiGeometry, fontMeasurement, region.typesetting,
    region.sourceColumnCount);
}

/** 上游 `plan.copy(regions = regions)`。 */
function withRegions(source: MangaTranslationPlan, regions: MangaTranslatedRegion[]): MangaTranslationPlan {
  return new MangaTranslationPlan(regions, source.terms, source.noText, source.localGeometryVersion,
    source.geometrySource, source.flows);
}

/**
 * 上游 suspend fun measureMangaOriginalFonts(decoder, band, plan)：在**原图**裁剪的像素上测字形高
 * （BODY 且单字母码点样本取中位数；否则用 sourceSize 墨迹高度），只有可靠才写入 fontMeasurement。
 * 判据：Measured on original ROI pixels, not the downsampled page preview or repaired image.
 * 预算 8 MB 按**预测预览面积**扣减；`area > budget` 时整条跳过且不扣减（不是扣减后再退回）。
 */
export async function measureMangaOriginalFonts(decoder: MangaRegionDecoder<image.PixelMap>,
  band: MangaTranslationBand, plan: MangaTranslationPlan): Promise<MangaTranslationPlan> {
  let budget = 8 * 1024 * 1024;
  const regions: MangaTranslatedRegion[] = [];
  const bandHeight = band.bottom - band.top;
  for (let index = 0; index < plan.regions.length; index++) {
    const region: MangaTranslatedRegion = plan.regions[index];
    // 已有排版结果 / 已有字号测量 / 预算耗尽：三种都原样保留，不重测。
    if (region.typesetting !== null || region.fontMeasurement !== null || budget <= 0) {
      regions.push(region);
      continue;
    }
    const frame: MangaCropFrame = mangaCropFrame(regionWithoutGeometry(region),
      decoder.imageSize.width, bandHeight, index);
    const predicted: MangaTranslationPreview =
      mangaTranslationPreview(frame.bounds.width, frame.bounds.height, 1024 * 1024, 2048);
    const area = predicted.width * predicted.height;
    if (area > budget) {
      regions.push(region);
      continue;
    }
    budget -= area;
    regions.push(await withMangaOriginalCrop(decoder, band, frame,
      async (bitmap: image.PixelMap): Promise<MangaTranslatedRegion> => {
        // 上游每次 getPixel 都是同步 Bitmap 调用；解码一次后逐点读同一份缓冲。
        const buffer: MangaPixelBuffer = mangaPixelBufferFromPixelMapSync(bitmap);
        const width = buffer.width;
        const height = buffer.height;
        const hint: MangaTextBox = frame.hint(region.textBox);
        const eraseBoxes: MangaTextBox[] = [];
        for (const box of region.eraseBoxes) {
          eraseBoxes.push(frame.hint(box));
        }
        const local = regionWithLocalBoxes(region, hint, eraseBoxes);
        // 样本过滤：BODY + 不含小假名 + 字母码点数恰好 1（数字不算字母）。
        const samples: number[] = [];
        const geometry = region.aiGeometry;
        const glyphs = geometry === null ? [] : geometry.glyphSamples;
        for (const glyph of glyphs) {
          if (glyph.role !== MangaGlyphRole.BODY || mangaHasSmallKana(glyph.text) ||
            mangaLetterCount(glyph.text) !== 1) {
            continue;
          }
          const box: MangaShapeRect = mangaTextBoxPixels(frame.hint(glyph.bounds), width, height);
          const bg = MangaPageComposer.background(bitmap, box);
          let top = box.bottom;
          let bottom = box.top;
          let count = 0;
          for (let y = box.top; y < box.bottom; y++) {
            for (let x = box.left; x < box.right; x++) {
              if (mangaInkContrast(mangaPixelBufferGetPixel(buffer, x, y), bg, 48)) {
                top = Math.min(top, y);
                bottom = Math.max(bottom, y + 1);
                count++;
              }
            }
          }
          // 墨迹太少 / 上下压不成高度 / 墨迹超过框面积 80%（有纹理）都丢弃这个样本。
          if (count < 3 || bottom <= top || count > box.width * box.height * 0.8) {
            continue;
          }
          samples.push(bottom - top);
        }
        samples.sort((a: number, b: number): number => a - b);
        const source: MangaShapeRect = mangaTextBoxPixels(local.textBox, width, height);
        const bg = MangaPageComposer.background(bitmap, source);
        let ink = 0;
        let matching = 0;
        let edge = 0;
        for (let y = source.top; y < source.bottom; y++) {
          for (let x = source.left; x < source.right; x++) {
            if (mangaInkContrast(mangaPixelBufferGetPixel(buffer, x, y), bg, 48)) {
              ink++;
            }
          }
        }
        // Reject texture and blank ROIs instead of recording a heuristic as measured evidence.
        const outer = mangaCropOuterRing(source, width, height);
        for (let x = outer.left; x < outer.right; x++) {
          const columnYs: number[] = [outer.top, outer.bottom - 1];
          for (const y of columnYs) {
            edge++;
            if (!mangaInkContrast(mangaPixelBufferGetPixel(buffer, x, y), bg, 32)) {
              matching++;
            }
          }
        }
        for (let y = outer.top; y < outer.bottom; y++) {
          const rowXs: number[] = [outer.left, outer.right - 1];
          for (const x of rowXs) {
            edge++;
            if (!mangaInkContrast(mangaPixelBufferGetPixel(buffer, x, y), bg, 32)) {
              matching++;
            }
          }
        }
        const reliable = ink >= 3 && ink < source.width * source.height * 0.65 && matching >= edge * 0.85;
        if (samples.length === 0 && !reliable) {
          return region;
        }
        const glyph = samples.length > 0 ? samples[Math.trunc(samples.length / 2)]
          : MangaPageComposer.sourceSize(bitmap, local);
        // 归一化：「局部像素 -> 裁剪高比 -> 带高比」，先除后乘会丢掉整数像素的分数部分。
        const normalized = glyph * frame.bounds.height / height * 1000 / frame.bandHeight;
        return regionWithMeasurement(region, normalized,
          new MangaFontMeasurement(normalized, Math.max(samples.length, 1),
            samples.length > 0 ? MangaFontEvidence.ORIGINAL_GLYPHS : MangaFontEvidence.ORIGINAL_INK));
      }));
  }
  return withRegions(plan, regions);
}
