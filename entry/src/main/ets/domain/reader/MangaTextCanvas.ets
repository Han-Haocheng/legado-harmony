/**
 * MangaTextCanvas —— 文字绘制能力层（窄接口）：把 Android `Canvas + Paint + drawText` 的落笔语义
 * 接到鸿蒙 **Graphics.Drawing**（`@kit.ArkGraphics2D` 的 `drawing`）上。全仓 30+ 个「只留签名 + TODO」
 * 的像素成员里，凡是「把字画到像素上」的那一类卡的都是这条缺口，本文件就是把它们接上来的那一层。
 *
 * ============================ 一页说明 ============================
 *
 * ## 0. 为什么放在 domain/reader/ 且与 MangaPixelBuffer 同目录
 * `domain/reader/MangaPixelBuffer.ets` 是**像素平台边界**（PixelMap <-> ARGB int）；本文件是**同一层的
 * 绘制平台边界**（画布 -> 像素）。两者都只依赖平台 API，不依赖 data 层，因此 data 层（MangaAiTypesetter /
 * MangaTextTypesetter / MangaOverlayTypesetter / MangaPageComposer）可以单向 import 过来，反向依赖不存在。
 *
 * ## 1. 能力通道：为什么必须是 `drawing.Canvas(pixelmap)`，而不是 ArkUI 的 OffscreenCanvas
 * 逐条读本机 SDK（`/opt/deveco-sdk/openharmony-sdk/26.0.0/ets/`，由 build-profile.json5 的
 * compileSdkVersion/compatibleSdkVersion = 26.0.0 定位）后的结论：
 *
 *  - `@ohos.multimedia.image.d.ts` **没有** `OffscreenCanvas`（全文 grep 只命中 createPixelMap*）。它的
 *    等价物是「建一张 PixelMap，再把它当作画布目标」——两条路：
 *      a) `new drawing.Canvas(pixelmap)`：`@ohos.graphics.drawing.d.ts:1678`，
 *         syscap **SystemCapability.Graphics.Drawing**（:1673），注释原文「Creates a Canvas object that uses
 *         a PixelMap as the drawing target」（:1668-1670）。这条通道不挂在 Ace/UI 上。
 *      b) ArkUI `OffscreenCanvas`（`ets/component/canvas.d.ts:3205`，ctor `:3285`）+
 *         `OffscreenCanvasRenderingContext2D`（`:3098`，ctor `:3153`）：syscap **SystemCapability.ArkUI.ArkUI.Full**
 *         （:3211），**默认单位 vp**（:3209/:3222），产物是 `ImageBitmap`（`transferToImageBitmap(): ImageBitmap` :3244），
 *         没有 PixelMap 桥。要用 UI 侧引擎 + vp 单位，且拿不到本仓通篇使用的 px 口径。
 *  => 结论：**非 UI 上下文下必须走 `drawing.Canvas(PixelMap)`**（本文件选它）。ArkUI 那条只在 UI 组件里可用，
 *     且单位是 vp，与本仓 px 口径（drawing 模块 d.ts:2630-2633「This module uses the physical pixel unit, px」）不一致。
 *
 *  - `@ohos.graphics.drawing.d.ts` **确实**有 TextBlob / Font（无 Typography；Typography 在 26.0.0 已不在
 *    `@ohos.graphics.text.d.ts` 里，只剩 `ParagraphBuilder`(class :3119) -> `Paragraph`(class :2427) ->
 *    `paint(canvas: drawing.Canvas, x, y)`(:2477)）。本文件用 **TextBlob + Font**（细粒度、逐字可控、
 *    与上游 `canvas.drawText(value, x, baseline, paint)` 一一对应）；段落级塑形（ParagraphBuilder）留作
 *    未来的整段排版通道，不在本层「窄」范围内。
 *
 * ## 2. 坐标系与旋转（回答「竖排逐字旋转用哪套 rotate」）
 *  - 两套 rotate 都存在，但**只有 drawing 这套能用**：
 *      drawing：`rotate(degrees: number, sx: number, sy: number)`（:2367，**3 参、必须显式给旋转中心**），
 *              文档「positive value indicates a clockwise rotation」（:2357-2358），单位 px；
 *      ArkUI：  `CanvasRenderingContext2D.rotate(angle)`（component/canvas.d.ts），单位 vp、需 UI 引擎。
 *  - 上游 `canvas.rotate(90f)` 是「绕当前原点（= 已 translate 到的字形中心）顺时针 90°」，
 *    在 drawing 上的等价写法就是 `rotate(90, 0, 0)`（绕当前坐标系原点）。
 *  - 两套坐标系都是 **y 向下、原点左上、角度顺时针为正**，所以角度符号**不需要**翻；
 *    但**角度单位不同**：drawing 是 degree（:2357「Angle to rotate, in degrees」），ArkUI 是 **radian**
 *    （component/canvas.d.ts:2476-2481「Clockwise rotation angle … Unit: radian」，`rotate(angle: number)` :2489）。
 *    再叠上 px vs vp 与「是否可脱离 UI」，所以本层只走 degree 的 drawing 那套。
 *
 * ## 3. 字体度量与本仓 `MangaTextMeasurer` 的对齐（回答第三问，差异见下）
 *  已落地的注入点是 `MangaTextTypesetter.ets:92` 的 `MangaTextMeasurer`（textBounds / measureText /
 *  staticLayout）与 `MangaAiTypesetter.ets:94` 的 `MangaAiTextMeasurer`（measureText / textBounds）。
 *  drawing 侧能对上两项、对不上第三项：
 *  | 注入点方法 | drawing 对应 | 对齐情况 |
 *  |---|---|---|
 *  | `measureText(text)` 前进宽度 | `Font.measureText(text, encoding)` :3100 | 同义（都返回前进宽度，px，float）。**未在真机对拍** |
 *  | `textBounds(text)` 墨迹包围盒 | `TextBlob.makeFromString(...).bounds()` :2656/:2697，或 `Font.getTextPath` :3377 + `Path.getBounds` :1177，或 `Font.getBounds(glyphs)` :3360 | 同义但**取整口径不同**：Android 返回 int Rect（float 边界按原实现取整），drawing 返回 **float** `common2D.Rect`；本文件 `Math.round` 逐边取整（见 `MangaDrawingFontMeasurer.bounds`），**舍入口径未验证** |
 *  | `staticLayout(text, paint, width)` StaticLayout | **无等价物**（`ParagraphBuilder` 能做断行/居中断行，但 API 面完全不同，且 `Paragraph.layout(width)` 是 async） | **缺口**：本层不做断行，断行仍由 `MangaShapeTextLayout`/`MangaAiTypesetter` 纯算层给出 columns/rows |
 *  | `Font.getMetrics()` em 度量 | `Font.getMetrics(): FontMetrics{top,ascent,descent,bottom,leading}` :3052/:3483(:3501/:3510/:3519/:3528/:3538) | **不是同一件事**：Android `getTextBounds` 是串级墨迹，`getMetrics` 是字体级 em 度量；别拿它冒充 textBounds |
 *  - 另外两点平台差异（都会影响一致性，必须登记）：
 *    1. **字体族名不可选**：`drawing.Typeface` 只有 `makeFromFile`(:2797) / `makeFromRawFile`(:2814) /
 *       `makeFromCurrent`(:2782)，**没有** `Typeface.create("sans-serif", ...)` 的等价物。上游
 *       `Typeface.create("sans-serif", NORMAL)` 在本端只能落到 `new drawing.Font()` 的**默认字形**，
 *       或显式加载 ttf/rawfile。这是 C 类平台替身，差异在「字形轮廓」上，不在度量 API 上。
 *    2. 反走样不在 Font 上：`drawing.Font` 没有 setAntiAlias，反走样在 `Pen.setAntiAlias`(:4702) /
 *       `Brush.setAntiAlias`(:5025) 上（上游 `Paint.ANTI_ALIAS_FLAG` 是画笔级，语义正好对上）。
 *
 * ## 4. API 台账（**签名逐个来自本机 SDK 26.0.0，不是凭记忆**）
 *  SDK 根：`/opt/deveco-sdk/openharmony-sdk/26.0.0/ets/`
 *  | 用途 | 声明 | 出处 |
 *  |---|---|---|
 *  | 绑定画布 | `constructor(pixelmap: image.PixelMap)` | `api/@ohos.graphics.drawing.d.ts:1678` |
 *  | 画布尺寸 | `getWidth(): number` / `getHeight(): number` | 同文件 :2295 / :2304 |
 *  | 保存/恢复 | `save(): number` / `restore(): void` / `restoreToCount(count)` | 同文件 :2218 / :2264 / :2277 |
 *  | 平移 | `translate(dx: number, dy: number): void` | 同文件 :2380 |
 *  | 旋转 | `rotate(degrees: number, sx: number, sy: number): void` | 同文件 :2367 |
 *  | 矩形裁剪 | `clipRect(rect: common2D.Rect, clipOp?: ClipOp, doAntiAlias?: boolean): void` | 同文件 :2408 |
 *  | 裁剪模式 | `enum ClipOp { DIFFERENCE = 0, INTERSECT = 1 }` | 同文件 :2530 / :2538 / :2546 |
 *  | 铺满一色 | `drawColor(color: number, blendMode?: BlendMode): void` | 同文件 :1933（`@since 18`） |
 *  | 画矩形 | `drawRect(left, top, right, bottom): void` | 同文件 :1708 |
 *  | 挂画笔/画刷 | `attachPen(pen: Pen)` / `attachBrush(brush: Brush)` / `detachPen()` / `detachBrush()` | 同文件 :2174 / :2191 / :2199 / :2208 |
 *  | 画字（blob） | `drawTextBlob(blob: TextBlob, x: number, y: number): void` | 同文件 :2084（x,y = **基线左端点**，:2074-2077） |
 *  | 画单字 | `drawSingleCharacter(text: string, font: Font, x: number, y: number): void` | 同文件 :2050（同为基线左端点，:2040-2043） |
 *  | 建 blob | `TextBlob.makeFromString(text: string, font: Font, encoding?: TextEncoding): TextBlob` | 同文件 :2656 |
 *  | blob 墨迹 | `TextBlob.bounds(): common2D.Rect` | 同文件 :2697 |
 *  | 编码枚举 | `enum TextEncoding { TEXT_ENCODING_UTF8 = 0, ... }` | 同文件 :2589 / :2598 |
 *  | 字体 | `class Font`（**无显式 constructor，用默认构造**） | 同文件 :2959（全类无 ctor 声明；构造器检索见 §6.6） |
 *  | 字号 | `Font.setSize(textSize: number): void` | 同文件 :3010（0 => 不显示，负数 => 0，:3001-3002） |
 *  | 度量 | `Font.measureText(text: string, encoding: TextEncoding): number` | 同文件 :3100 |
 *  | em 度量 | `Font.getMetrics(): FontMetrics` | 同文件 :3052；`interface FontMetrics` :3483 |
 *  | 画笔 | `class Pen`：`setColor(color: number)` :4625 / `setStrokeWidth(width)` :4681 / `setJoinStyle(style: JoinStyle)` :4842 / `setAntiAlias(aa)` :4702 / `setBlendMode(mode)` :4820 | 同文件 |
 *  | 画刷 | `class Brush`：`setColor(color: number)` :4970 / `setAntiAlias(aa)` :5025 / `setBlendMode(mode)` :5143 | 同文件 |
 *  | 连接样式 | `enum JoinStyle { MITER_JOIN = 0, ROUND_JOIN = 1, BEVEL_JOIN = 2 }` | 同文件 :4400 / :4409 / :4417 / :4425 |
 *  | 混合模式 | `enum BlendMode { CLEAR = 0, SRC = 1, SRC_OVER = 3, ... }` | 同文件 :59 / :67 / :75 / :81 |
 *  | 造矩形 | `RectUtils.makeLtrb(left, top, right, bottom): common2D.Rect` | 同文件 :6173（避免手写 common2D 对象字面量） |
 *  | 建 PixelMap | `createPixelMapSync(options: InitializationOptions): PixelMap` | `api/@ohos.multimedia.image.d.ts:3968`（`@since 12`；API 26 起推荐 `createEmptyPixelMap` :3954） |
 *  | 初始化选项 | `interface InitializationOptions`（size / srcPixelFormat / pixelFormat / editable / alphaType） | 同文件 :3412 |
 *  | 像素格式 | `PixelMapFormat { ARGB_8888 = 1, RGB_565 = 2, RGBA_8888 = 3, BGRA_8888 = 4 }` | 同文件 :124 / :142 / :153 / :165 / :176 |
 *  | 取尺寸 | `getImageInfoSync(): ImageInfo` | 同文件 :4952（`ImageInfo` :2801） |
 *  | 读回像素 | `readPixelsToBuffer(dst: ArrayBuffer): Promise<void>` | 同文件 :4570（本文件经 MangaPixelBuffer 复用） |
 *  | 释放 | `release(): Promise<void>` | 同文件 :5868 |
 *
 * ## 5. 本文件提供什么 / 不提供什么
 *  纯函数（**可在 Node 里对拍**，见 .tmp-work/text-canvas-oracle/）：
 *   - `mangaTextRectNormalize / mangaTextRectIntersect / mangaTextClipNormalize`：裁剪归一（顺序 + 画布边界交集 + 空判定）
 *   - `mangaTextStrokeWidth(size, ratio)`：`max(1, size * ratio)`，两个比例常数（.06 AI / .08 Overlay）
 *   - `mangaTextColorUnsigned(color)`：ARGB 有符号 int -> `setColor(number)` 要的 32 位无符号十六进制
 *   - `mangaTextJoinStyle(join)`：MangaTextJoinStyle(0/1/2) -> drawing.JoinStyle(0/1/2)，**恒等**，非法值抛错
 *   - `mangaTextAffineForGlyph / mangaTextAffineMapPoint / mangaTextGlyphDrawOffset / mangaTextGlyphAngle`：
 *     竖排逐字的仿射变换（translate + rotate + 墨迹中心抵消），可脱离画布验算
 *   - `mangaTextVerticalDisplay / mangaTextVerticalRotates`：上游 MangaVerticalGlyphs.kt:32/:41 的 … 合并与旋转标点集
 *   - `mangaTextVerticalCellCenters`：上游 MangaOverlayTypesetter.kt:88-89 的竖排格子中心
 *   - `mangaTextColumnLeft / mangaTextColumnTop / mangaTextColumnGlyphCenter`：上游 MangaTextTypesetter.kt:43-50 的列/行落笔
 *  画布类 `MangaTextCanvas`（**画布调用一律「未验证」**，见 §6）：
 *   - `create(width, height, background)` / `createFromPixelMap(pm)` / `getPixelMap()` / `toBuffer()`
 *   - `fill(color)` / `erase(rect, color)` / `eraseRects(rects, color)` / `clearRect(rect)` / `clip(rect)` / `save()` / `restore()`
 *   - `drawText(font, placements, style, clip)`：横排逐串落笔（上游 `canvas.drawText(value, x, baseline, paint)`）
 *   - `drawTextVertical(font, glyphs, style, clip)`：竖排逐字旋转（上游 `drawMangaVerticalGlyph`，MangaVerticalGlyphs.kt:43-53）
 *   - 描边+填充**两遍**（描边先、填充后；顺序反了字会糊，见 MangaOverlayTypesetter.ets 头注 8）
 *  度量适配 `MangaDrawingFontMeasurer`：把 drawing 的 measureText / TextBlob.bounds / getMetrics 投影成本仓
 *  两个 measurer 注入点能吃的形状（**未在真机对拍**，差异见 §3）。
 *  **不提供**（各自要独立 golden，不在这一层的「窄」范围内）：
 *   - 断行/塑形（StaticLayout / ParagraphBuilder 段落排版）、字形回退、竖排标点挤压（opening/closing 规则）
 *   - PNG/JPEG 编码、缩放（createScaledBitmap 滤波口径）、source-over 之外的合成策略
 *   - Bitmap -> Canvas 之外的生命周期管理（PixelMap 释放由调用方决定）
 *
 * ## 6. 未验证清单（读了本文件的人必须知道，别当成已验证）
 *  1. **画布上的任何绘制调用都未在设备上跑过**：Node 里没有 Graphics.Drawing，本文件只做了 ArkTS 语法解析
 *     与纯函数对拍。`drawText` / `drawTextVertical` / `clip` / `erase` / `fill` 全部**未验证**。
 *  2. **`drawing.Canvas` 写入是否立即落到 PixelMap、`toBuffer()` 前后是否需要同步**：`drawing.Canvas` 的 d.ts
 *     里**没有** flush/sync API（drawing.d.ts 全文无 flush）。「画完再 readPixelsToBuffer 能读到」是**假设**，
 *     必须真机验证；不成立时的退路是 `canvas.saveLayer`/重建画布或先 `toPixelMap()` 再读。
 *  3. **PixelMap 格式/editable/alphaType 的前置条件**：`new drawing.Canvas(pixelmap)` 的 d.ts 只写了
 *     「PixelMap used to create the object」，**没有**写必须是 RGBA_8888 / editable / 非预乘。本文件统一用
 *     RGBA_8888 + editable + UNPREMUL 建图（与 MangaPixelBuffer 写回口径一致），但该组合下画布是否可写**未验证**。
 *  4. **`TextBlob.bounds()` 与 Android `Paint.getTextBounds` 的等价性**：前者返回 float、后者返回 int；
 *     本文件 `Math.round` 逐边取整，舍入口径**未验证**（§3 表）。
 *  5. **竖排旋转方向**：`rotate(+90, 0, 0)` 依据 d.ts:2357-2358「正值为顺时针」与上游 `canvas.rotate(90f)`；
 *     但「横向字形转 90° 后是否与 Android 视觉一致」**未验证**（标点旋转集见 `mangaTextVerticalRotates`）。
 *  6. **`drawing.Font` 的默认构造**：d.ts:2959 的 `class Font` 全类**没有 constructor 声明**（构造器逐条检索：
 *     479/495 RoundRect、680/743/753 Path、1603/1614 SamplingOptions、4536/4547 Pen、4917/4928 Brush、
 *     5187/5196 Matrix、5712/5721/5741 Region，无 Font），因此按 TS 规则等价于默认构造；**未在真机验证**。
 *  7. **线程模型**：drawing 模块 d.ts:2634 原文「The module operates under a single-threaded model. The caller
 *     needs to manage thread safety and context state transitions.」——一个 `MangaTextCanvas` 实例**不得跨线程共享**。
 *  8. **`Typeface.create("sans-serif", NORMAL)` 无等价物**（§3.1），字形轮廓差异未评估。
 *
 * ## 7. 用法
 *  ```ts
 *  const canvas: MangaTextCanvas = MangaTextCanvas.create(area.width, area.height, background);
 *  canvas.clip(mangaTextRectOf(0, 0, area.width, area.height));
 *  const font: MangaTextFontSpec = mangaTextFontSpecOf('sans-serif', size,
 *    mangaTextStrokeWidth(size, MANGA_TEXT_STROKE_RATIO_OVERLAY), MangaTextJoinStyle.ROUND, true);
 *  const style: MangaTextDrawStyle = mangaTextDrawStyleOf(fillColor, outlineColor);
 *  canvas.drawText(font, [new MangaTextRowPlacement(text, x, baseline)], style, null);
 *  canvas.drawTextVertical(font, [new MangaTextVerticalGlyphPlacement(value, cx, cy)], style, null);
 *  const buffer: MangaPixelBuffer = await canvas.toBuffer();
 *  await mangaPixelBufferWriteToPixelMap(buffer, page);   // 需 page.isEditable === true
 *  ```
 */
import { drawing } from '@kit.ArkGraphics2D';
import { image } from '@kit.ImageKit';
import { MangaPixelBuffer, mangaPixelBufferFromPixelMap } from './MangaPixelBuffer';

/** 上游 MangaAiTypesetter.kt 的 `size * .06f`（MangaAiTypesetter.ets:201）。 */
export const MANGA_TEXT_STROKE_RATIO_AI: number = 0.06;
/** 上游 MangaOverlayTypesetter.kt:68 的 `paint.textSize * .08f`。 */
export const MANGA_TEXT_STROKE_RATIO_OVERLAY: number = 0.08;
/** 上游 `maxOf(1f, ...)`，也是 `Pen.setStrokeWidth` 的自身下限（drawing.d.ts:4673-4674）。 */
export const MANGA_TEXT_MIN_STROKE_WIDTH: number = 1;

/** 上游 android.graphics.Paint.Join 的 ordinal（与 drawing.JoinStyle 数值一致，见 drawing.d.ts:4409/4417/4425）。 */
export enum MangaTextJoinStyle {
  MITER = 0,
  ROUND = 1,
  BEVEL = 2,
}

// ============================================================================
// 纯计算层（不触碰任何平台句柄，可在 Node 对拍）
// ============================================================================

/** 纯几何矩形：与上游 Rect 同形（left/top/right/bottom），不带平台句柄。 */
export class MangaTextRect {
  readonly left: number;
  readonly top: number;
  readonly right: number;
  readonly bottom: number;

  constructor(left: number, top: number, right: number, bottom: number) {
    this.left = left;
    this.top = top;
    this.right = right;
    this.bottom = bottom;
  }

  get width(): number {
    return this.right - this.left;
  }

  get height(): number {
    return this.bottom - this.top;
  }

  /** 等价 Android `Rect.exactCenterX()` = (left + right) / 2f（浮点，不取整）。 */
  get centerX(): number {
    return (this.left + this.right) / 2;
  }

  /** 等价 Android `Rect.exactCenterY()`。 */
  get centerY(): number {
    return (this.top + this.bottom) / 2;
  }

  get isEmpty(): boolean {
    return !(this.width > 0 && this.height > 0);
  }
}

/** 造矩形（便于调用点不必关心构造参数顺序之外的事）。 */
export function mangaTextRectOf(left: number, top: number, right: number, bottom: number): MangaTextRect {
  return new MangaTextRect(left, top, right, bottom);
}

/**
 * 归一化：交换反向边，使 left <= right、top <= bottom。
 * 上游 `Canvas.clipRect(Rect)` 对反向矩形不做插值（等价空裁剪），本函数只做「显式归一」，
 * 由调用方决定要不要接受反向输入——`mangaTextRectIntersect` 之后仍为空就跳过绘制。
 */
export function mangaTextRectNormalize(rect: MangaTextRect): MangaTextRect {
  const left: number = Math.min(rect.left, rect.right);
  const right: number = Math.max(rect.left, rect.right);
  const top: number = Math.min(rect.top, rect.bottom);
  const bottom: number = Math.max(rect.top, rect.bottom);
  return new MangaTextRect(left, top, right, bottom);
}

/** 交集；结果为空（宽或高 <= 0）返回 null。 */
export function mangaTextRectIntersect(a: MangaTextRect, b: MangaTextRect): MangaTextRect | null {
  const left: number = Math.max(a.left, b.left);
  const top: number = Math.max(a.top, b.top);
  const right: number = Math.min(a.right, b.right);
  const bottom: number = Math.min(a.bottom, b.bottom);
  if (!(right > left && bottom > top)) {
    return null;
  }
  return new MangaTextRect(left, top, right, bottom);
}

/**
 * 裁剪归一：先归一化，再与画布 [0,0,width,height] 求交，空则 null（调用方跳过整段绘制）。
 * 这是 `canvas.clipRect` 之前唯一需要算的东西——绘制本身不做任何越界判断。
 */
export function mangaTextClipNormalize(rect: MangaTextRect, canvasWidth: number,
  canvasHeight: number): MangaTextRect | null {
  if (!(canvasWidth > 0 && canvasHeight > 0)) {
    return null;
  }
  const normalized: MangaTextRect = mangaTextRectNormalize(rect);
  return mangaTextRectIntersect(normalized, new MangaTextRect(0, 0, canvasWidth, canvasHeight));
}

/**
 * 描边宽度：上游 `maxOf(1f, size * ratio)`（MangaAiTypesetter.kt .06 / MangaOverlayTypesetter.kt .08）。
 * `Pen.setStrokeWidth` 自身也把 <1 夹到 1（drawing.d.ts:4673-4674），两层夹取结果一致。
 */
export function mangaTextStrokeWidth(textSize: number, ratio: number): number {
  const raw: number = textSize * ratio;
  return raw > MANGA_TEXT_MIN_STROKE_WIDTH ? raw : MANGA_TEXT_MIN_STROKE_WIDTH;
}

/**
 * `Pen.setColor(number)` / `Brush.setColor(number)` 要的是「hexadecimal ARGB」32 位值
 * （drawing.d.ts:4620 / :4963）；本仓色值是按**有符号 32 位 int** 归一的口径（MangaPixelBuffer 头注 §1.2），
 * 例如 Color.WHITE 是 -1。传负值给 setColor 语义未在 d.ts 定义，故统一转无符号。
 */
export function mangaTextColorUnsigned(color: number): number {
  return color >>> 0;
}

/**
 * MangaTextJoinStyle -> drawing.JoinStyle 的数值。两者都是 MITER=0 / ROUND=1 / BEVEL=2
 * （drawing.d.ts:4409/4417/4425），所以是**恒等映射**；这里保留函数是为了让「恒等」成为可对拍的不变量，
 * 而不是散落的字面量。非法值抛错（不静默退化到 MITER）。
 */
export function mangaTextJoinStyle(join: number): number {
  if (join === MangaTextJoinStyle.MITER) {
    return drawing.JoinStyle.MITER_JOIN;
  }
  if (join === MangaTextJoinStyle.ROUND) {
    return drawing.JoinStyle.ROUND_JOIN;
  }
  if (join === MangaTextJoinStyle.BEVEL) {
    return drawing.JoinStyle.BEVEL_JOIN;
  }
  throw new Error('MangaTextJoinStyle 非法: ' + join);
}

/** 竖排是否整体旋转 90°（上游 `if (mangaVerticalRotates(value)) canvas.rotate(90f)`）。 */
export function mangaTextGlyphAngle(rotates: boolean): number {
  return rotates ? 90 : 0;
}

/**
 * 竖排逐字的仿射矩阵（与 Android 等价的三步：translate(center) -> rotate(angle) -> drawText(-inkCenter)）。
 * 返回 6 元组 [a, b, c, d, tx, ty]，映射
 *   x' = a * x + c * y + tx
 *   y' = b * x + d * y + ty
 * 角度按顺时针为正（y 向下坐标系的同一约定，drawing.d.ts:2357-2358）。
 */
export function mangaTextAffineForGlyph(centerX: number, centerY: number, degrees: number): number[] {
  const radians: number = degrees * Math.PI / 180;
  const cos: number = Math.cos(radians);
  const sin: number = Math.sin(radians);
  return [cos, sin, -sin, cos, centerX, centerY];
}

/** 用 `mangaTextAffineForGlyph` 的矩阵映射一个点，返回 [x', y']。 */
export function mangaTextAffineMapPoint(matrix: number[], x: number, y: number): number[] {
  return [matrix[0] * x + matrix[2] * y + matrix[4], matrix[1] * x + matrix[3] * y + matrix[5]];
}

/**
 * 竖排列笔偏移：上游 `canvas.drawText(display, -ink.exactCenterX(), -ink.exactCenterY(), paint)`
 * （MangaVerticalGlyphs.kt:51）——把墨迹中心挪到当前坐标系原点，再由 translate 送回字形中心。
 */
export function mangaTextGlyphDrawOffset(inkCenterX: number, inkCenterY: number): number[] {
  return [-inkCenterX, -inkCenterY];
}

/** 上游 `mangaVerticalDisplay`：三段点合并成省略号（MangaVerticalGlyphs.kt:32-35）。 */
export function mangaTextVerticalDisplay(value: string): string {
  if (value === '...' || value === '．．．') {
    return '…';
  }
  return value;
}

/** 上游 `rotatedPunctuation`（MangaVerticalGlyphs.kt:38-39），逐字照抄。 */
const MANGA_TEXT_ROTATED_PUNCTUATION: string[] = [
  '…', '⋯', '‥', '—', '―', '–', 'ー', '（', '）', '(', ')',
  '「', '」', '『', '』', '【', '】', '〈', '〉', '《', '》', '［', '］', '｛', '｝'
];

/** 上游 `mangaVerticalRotates(value) = mangaVerticalDisplay(value) in rotatedPunctuation`（:41）。 */
export function mangaTextVerticalRotates(value: string): boolean {
  return MANGA_TEXT_ROTATED_PUNCTUATION.indexOf(mangaTextVerticalDisplay(value)) >= 0;
}

/**
 * 竖排格子中心（上游 MangaOverlayTypesetter.kt:88-89）：
 * `cell = r.height / characters.size`，第 i 个中心 = `r.top + (i + .5) * cell`。
 * count <= 0 时上游 `forEachIndexed` 不执行（且 cell 为 Infinity），本端返回空数组，调用方不画。
 */
export function mangaTextVerticalCellCenters(top: number, height: number, count: number): number[] {
  const centers: number[] = [];
  if (!(count > 0)) {
    return centers;
  }
  const cell: number = height / count;
  for (let index = 0; index < count; index++) {
    centers.push(top + (index + 0.5) * cell);
  }
  return centers;
}

/**
 * 竖排列的左端（上游 MangaTextTypesetter.kt:43）：
 * `left = area.exactCenterX() - columns.size * cellWidth / 2`。
 */
export function mangaTextColumnLeft(area: MangaTextRect, columnCount: number, cellWidth: number): number {
  return area.centerX - columnCount * cellWidth / 2;
}

/**
 * 竖排版块顶端（MangaTextTypesetter.kt:44）：
 * `top = area.exactCenterY() - columns.maxOf { it.size } * cellHeight / 2`。
 * `maxOf` 的空集合语义在上游抛 NoSuchElementException；本端要求调用方传入已算好的 maxColumnSize。
 */
export function mangaTextColumnTop(area: MangaTextRect, maxColumnSize: number, cellHeight: number): number {
  return area.centerY - maxColumnSize * cellHeight / 2;
}

/**
 * 第 column 列、第 row 行的格子中心（MangaTextTypesetter.kt:49-50 里两个 (…) 之前的部分）：
 * `x = left + (columns.size - column - .5) * cellWidth`，`y = top + (row + .5) * cellHeight`。
 * 列号从 0（最右列）递增，与上游「列从右往左」一致。
 */
export function mangaTextColumnGlyphCenter(left: number, top: number, column: number, row: number,
  columnCount: number, cellWidth: number, cellHeight: number): number[] {
  return [left + (columnCount - column - 0.5) * cellWidth, top + (row + 0.5) * cellHeight];
}

// ============================================================================
// 传参结构（纯数据类，避免 ArkTS 对无类型对象字面量的限制）
// ============================================================================

/** 横排一串字的落笔点：x = 左端、baseline = 基线（上游 `canvas.drawText(value, x, baseline, paint)`）。 */
export class MangaTextRowPlacement {
  readonly text: string;
  readonly x: number;
  readonly baseline: number;

  constructor(text: string, x: number, baseline: number) {
    this.text = text;
    this.x = x;
    this.baseline = baseline;
  }
}

/** 竖排一个字形的中心点（上游 drawMangaVerticalGlyph 的 centerX/centerY，不是基线）。 */
export class MangaTextVerticalGlyphPlacement {
  readonly value: string;
  readonly centerX: number;
  readonly centerY: number;

  constructor(value: string, centerX: number, centerY: number) {
    this.value = value;
    this.centerX = centerX;
    this.centerY = centerY;
  }
}

/** 一次绘制用的字体取值（对应上游 TextPaint 的可绘制子集）。 */
export class MangaTextFontSpec {
  /** 字体族名：**仅作记录**，drawing 没有按族名选字形的 API（§3.1），当前一律落到默认字形。 */
  readonly typeface: string;
  readonly textSize: number;
  /** 已含 `max(1, ...)` 口径的描边宽度（px）。 */
  readonly strokeWidth: number;
  readonly join: MangaTextJoinStyle;
  readonly antiAlias: boolean;

  constructor(typeface: string, textSize: number, strokeWidth: number, join: MangaTextJoinStyle,
    antiAlias: boolean) {
    this.typeface = typeface;
    this.textSize = textSize;
    this.strokeWidth = strokeWidth;
    this.join = join;
    this.antiAlias = antiAlias;
  }
}

/** 造字体取值；描边宽度按上游比例常数算好再传入，避免调用点各自算错。 */
export function mangaTextFontSpecOf(typeface: string, textSize: number, strokeWidth: number,
  join: MangaTextJoinStyle, antiAlias: boolean): MangaTextFontSpec {
  return new MangaTextFontSpec(typeface, textSize, strokeWidth, join, antiAlias);
}

/** 描边/填充两遍绘制用的两个颜色（上游 `outlined {}`：先 STROKE 描边色、后 FILL 填充色）。 */
export class MangaTextDrawStyle {
  readonly fillColor: number;
  readonly outlineColor: number;

  constructor(fillColor: number, outlineColor: number) {
    this.fillColor = fillColor;
    this.outlineColor = outlineColor;
  }
}

/** 造两遍绘制的颜色组：顺序固定「描边先、填充后」，这里不提供交换入口（顺序反了字会糊）。 */
export function mangaTextDrawStyleOf(fillColor: number, outlineColor: number): MangaTextDrawStyle {
  return new MangaTextDrawStyle(fillColor, outlineColor);
}

/** drawing `Font.getMetrics()` 的取值投影（em 度量，**不是**串级墨迹）。 */
export class MangaTextFontMetricsSnapshot {
  readonly top: number;
  readonly ascent: number;
  readonly descent: number;
  readonly bottom: number;
  readonly leading: number;

  constructor(top: number, ascent: number, descent: number, bottom: number, leading: number) {
    this.top = top;
    this.ascent = ascent;
    this.descent = descent;
    this.bottom = bottom;
    this.leading = leading;
  }
}

// ============================================================================
// 度量适配层（§3 的 c 问；**未在真机对拍**）
// ============================================================================

/**
 * 把 drawing 的度量能力投影成本仓两个 measurer 注入点能吃的形状
 * （`MangaTextMeasurer.textBounds/measureText`、`MangaAiTextMeasurer.textBounds/measureText` 的同名同参）。
 * 调用点用 `MangaAiTextMeasurerOf(measure, bounds)` 之类的一行适配接上，不需要在 data 层再写平台代码。
 *
 * **差异（必须登记）**：
 *  1. `bounds` 返回 float 边界按 `Math.round` 逐边取整（Android 是 int Rect，取整实现不在 d.ts 里）——未验证；
 *  2. 没有 `staticLayout` 等价物（断行仍在纯算层）；
 *  3. 字体族不可选（`new drawing.Font()` 用默认字形，见 §3.1）。
 */
export class MangaDrawingFontMeasurer {
  private readonly font: drawing.Font;

  constructor() {
    // drawing.Font 无显式构造声明（§6.6），按默认构造。
    this.font = new drawing.Font();
    this.font.setSize(1);
  }

  /** 前进宽度（px，float）：`Font.measureText(text, TEXT_ENCODING_UTF8)`。 */
  measure(text: string, textSize: number): number {
    this.font.setSize(textSize);
    return this.font.measureText(text, drawing.TextEncoding.TEXT_ENCODING_UTF8);
  }

  /** 墨迹包围盒（取整）：`TextBlob.makeFromString(text, font).bounds()`。 */
  bounds(text: string, textSize: number): MangaTextRect {
    this.font.setSize(textSize);
    const blob: drawing.TextBlob =
      drawing.TextBlob.makeFromString(text, this.font, drawing.TextEncoding.TEXT_ENCODING_UTF8);
    const ink = blob.bounds();
    return new MangaTextRect(Math.round(ink.left), Math.round(ink.top),
      Math.round(ink.right), Math.round(ink.bottom));
  }

  /** em 度量（px，float）：`Font.getMetrics()`。与 Android `Paint.getFontMetrics` 同义，**不是** getTextBounds。 */
  metrics(textSize: number): MangaTextFontMetricsSnapshot {
    this.font.setSize(textSize);
    const metrics = this.font.getMetrics();
    return new MangaTextFontMetricsSnapshot(metrics.top, metrics.ascent, metrics.descent,
      metrics.bottom, metrics.leading);
  }
}

// ============================================================================
// 画布层（绘制调用一律「未验证」，见 §6.1）
// ============================================================================

/**
 * 一张 PixelMap 上的绘制画布：等价 Android `new Canvas(bitmap)`。
 *
 * 生命周期：`create` 建画布（附带底色），绘制，`toBuffer()` 读回 ARGB int 块或 `getPixelMap()` 直接取图。
 * 单线程使用（drawing 模块单线程模型，§6.7）。
 */
export class MangaTextCanvas {
  private readonly pixelMap: image.PixelMap;
  private readonly canvas: drawing.Canvas;
  private readonly pen: drawing.Pen;
  private readonly brush: drawing.Brush;
  private readonly font: drawing.Font;
  readonly width: number;
  readonly height: number;

  private constructor(pixelMap: image.PixelMap, width: number, height: number) {
    this.pixelMap = pixelMap;
    this.width = width;
    this.height = height;
    // 画布以 PixelMap 为绘制目标（drawing.d.ts:1668-1678）。
    this.canvas = new drawing.Canvas(pixelMap);
    this.pen = new drawing.Pen();
    this.brush = new drawing.Brush();
    this.font = new drawing.Font();
  }

  /**
   * 建一张 RGBA_8888 / editable / 非预乘的 PixelMap（与 MangaPixelBuffer 写回口径一致，其头注 §3）
   * 并绑成画布。`background` 非 null 时立刻整幅铺一次（等价 Android `canvas.drawColor`）。
   *
   * 用 `image.createPixelMapSync(options)`（image.d.ts:3968，`@since 12`）而不是 API 26 的
   * `createEmptyPixelMap`（:3954），理由是前者在鸿蒙 5/6 上覆盖更广；要收紧错误处理可直接换。
   */
  static create(width: number, height: number, background: number | null): MangaTextCanvas {
    if (!(width > 0 && height > 0)) {
      throw new Error('MangaTextCanvas 尺寸非法: ' + width + 'x' + height + '（必须都是正整数）');
    }
    const size: image.Size = { width: width, height: height };
    const options: image.InitializationOptions = {
      size: size,
      srcPixelFormat: image.PixelMapFormat.RGBA_8888,
      pixelFormat: image.PixelMapFormat.RGBA_8888,
      editable: true,
      alphaType: image.AlphaType.UNPREMUL
    };
    const pixelMap: image.PixelMap = image.createPixelMapSync(options);
    const instance: MangaTextCanvas = new MangaTextCanvas(pixelMap, width, height);
    if (background !== null) {
      instance.fill(background);
    }
    return instance;
  }

  /** 绑定一张**已存在**的 PixelMap（等价 Android `new Canvas(bitmap)`；editable 与否由调用方保证）。 */
  static createFromPixelMap(pixelMap: image.PixelMap): MangaTextCanvas {
    const info: image.ImageInfo = pixelMap.getImageInfoSync();
    const width: number = info.size.width;
    const height: number = info.size.height;
    if (!(width > 0 && height > 0)) {
      throw new Error('PixelMap 尺寸非法: ' + width + 'x' + height);
    }
    return new MangaTextCanvas(pixelMap, width, height);
  }

  getWidth(): number {
    return this.width;
  }

  getHeight(): number {
    return this.height;
  }

  /** 取画布背后的 PixelMap（同一对象，不是副本）。 */
  getPixelMap(): image.PixelMap {
    return this.pixelMap;
  }

  /**
   * 读回整块像素（ARGB int，行优先、非预乘），复用 MangaPixelBuffer 的读通道。
   * **未验证**：画布绘制是否已落到 PixelMap 内存（§6.2）。
   */
  async toBuffer(): Promise<MangaPixelBuffer> {
    return await mangaPixelBufferFromPixelMap(this.pixelMap);
  }

  /** 保存画布状态（矩阵 + 裁剪栈）。与 `restore()` 必须成对；嵌套深度由调用方保证。 */
  save(): void {
    this.canvas.save();
  }

  /** 恢复画布状态。 */
  restore(): void {
    this.canvas.restore();
  }

  /** 整幅铺一色（等价 Android `canvas.drawColor(color)`）。默认 SRC_OVER。 */
  fill(color: number): void {
    this.canvas.drawColor(mangaTextColorUnsigned(color));
  }

  /**
   * 用纯色覆盖一个矩形（等价 `canvas.drawRect(rect, fillPaint)`，SRC_OVER）。
   * 只做**绘制**，不做 MangaPageComposer 那种「采样背景色再擦除」的产品策略（那是另一条车道）。
   * 矩形先归一化再与画布求交，空则跳过。
   */
  erase(rect: MangaTextRect, color: number): void {
    const clipped: MangaTextRect | null = mangaTextClipNormalize(rect, this.width, this.height);
    if (clipped === null) {
      return;
    }
    this.brush.setColor(mangaTextColorUnsigned(color));
    this.brush.setAntiAlias(false);
    this.canvas.attachBrush(this.brush);
    this.canvas.drawRect(clipped.left, clipped.top, clipped.right, clipped.bottom);
    this.canvas.detachBrush();
  }

  /** 批量纯色覆盖（逐矩形走 `erase`；重叠区按顺序覆盖，等价顺序 drawRect）。 */
  eraseRects(rects: MangaTextRect[], color: number): void {
    for (let index = 0; index < rects.length; index++) {
      this.erase(rects[index], color);
    }
  }

  /**
   * 把矩形清成全透明（`BlendMode.CLEAR`，drawing.d.ts:67），等价 Android `PorterDuff.Mode.CLEAR`。
   * 与 `erase` 的区别是「清零」而不是「盖色」。
   */
  clearRect(rect: MangaTextRect): void {
    const clipped: MangaTextRect | null = mangaTextClipNormalize(rect, this.width, this.height);
    if (clipped === null) {
      return;
    }
    this.brush.setColor(0);
    this.brush.setBlendMode(drawing.BlendMode.CLEAR);
    this.canvas.attachBrush(this.brush);
    this.canvas.drawRect(clipped.left, clipped.top, clipped.right, clipped.bottom);
    this.canvas.detachBrush();
    this.brush.setBlendMode(drawing.BlendMode.SRC_OVER);
  }

  /** 叠加一块裁剪区（INTERSECT；AA 关闭以对齐 Android `clipRect` 默认）。空矩形不调用底层。 */
  clip(rect: MangaTextRect): void {
    const clipped: MangaTextRect | null = mangaTextClipNormalize(rect, this.width, this.height);
    if (clipped === null) {
      return;
    }
    this.canvas.clipRect(drawing.RectUtils.makeLtrb(clipped.left, clipped.top, clipped.right, clipped.bottom),
      drawing.ClipOp.INTERSECT, false);
  }

  /**
   * 横排逐串落笔：上游 `canvas.drawText(value, x, baseline, paint)` 的落笔语义，两遍（描边先、填充后）。
   * `clipRect` 非 null 时整批用一次 save/clip/restore 包住（对齐 MangaTextTypesetter.kt:36-38 的
   * `save { clipRect(area) ... }`）；逐 run 裁剪的用法（MangaOverlayTypesetter.kt:83-91）由调用方多次调用。
   */
  drawText(font: MangaTextFontSpec, placements: MangaTextRowPlacement[], style: MangaTextDrawStyle,
    clipRect: MangaTextRect | null): void {
    if (placements.length === 0) {
      return;
    }
    const clipped: MangaTextRect | null = clipRect === null ? null
      : mangaTextClipNormalize(clipRect, this.width, this.height);
    if (clipRect !== null && clipped === null) {
      return;
    }
    this.applyFont(font);
    this.preparePens(font, style);
    const blobs: drawing.TextBlob[] = [];
    for (let index = 0; index < placements.length; index++) {
      blobs.push(drawing.TextBlob.makeFromString(placements[index].text, this.font,
        drawing.TextEncoding.TEXT_ENCODING_UTF8));
    }
    if (clipped !== null) {
      this.canvas.save();
      this.canvas.clipRect(drawing.RectUtils.makeLtrb(clipped.left, clipped.top, clipped.right, clipped.bottom),
        drawing.ClipOp.INTERSECT, false);
    }
    // 第一遍：描边（attachPen 只挂画笔 => 只描边）。
    this.canvas.attachPen(this.pen);
    for (let index = 0; index < blobs.length; index++) {
      this.canvas.drawTextBlob(blobs[index], placements[index].x, placements[index].baseline);
    }
    this.canvas.detachPen();
    // 第二遍：填充（attachBrush 只挂画刷 => 只填充）。顺序固定，不可交换。
    this.canvas.attachBrush(this.brush);
    for (let index = 0; index < blobs.length; index++) {
      this.canvas.drawTextBlob(blobs[index], placements[index].x, placements[index].baseline);
    }
    this.canvas.detachBrush();
    if (clipped !== null) {
      this.canvas.restore();
    }
  }

  /**
   * 竖排逐字旋转：上游 `drawMangaVerticalGlyph(canvas, paint, value, centerX, centerY)`
   * （MangaVerticalGlyphs.kt:43-53）的等价实现：
   *   save(); translate(centerX, centerY); if (rotates) rotate(90f); drawText(display, -inkCenterX, -inkCenterY); restore()
   * 每个字形独立 save/restore（矩阵不串联），两遍绘制（描边先、填充后）也在 save 内完成。
   * `clipRect` 语义同 `drawText`。
   */
  drawTextVertical(font: MangaTextFontSpec, glyphs: MangaTextVerticalGlyphPlacement[],
    style: MangaTextDrawStyle, clipRect: MangaTextRect | null): void {
    if (glyphs.length === 0) {
      return;
    }
    const clipped: MangaTextRect | null = clipRect === null ? null
      : mangaTextClipNormalize(clipRect, this.width, this.height);
    if (clipRect !== null && clipped === null) {
      return;
    }
    this.applyFont(font);
    this.preparePens(font, style);
    if (clipped !== null) {
      this.canvas.save();
      this.canvas.clipRect(drawing.RectUtils.makeLtrb(clipped.left, clipped.top, clipped.right, clipped.bottom),
        drawing.ClipOp.INTERSECT, false);
    }
    for (let index = 0; index < glyphs.length; index++) {
      const glyph: MangaTextVerticalGlyphPlacement = glyphs[index];
      const display: string = mangaTextVerticalDisplay(glyph.value);
      if (display.length === 0) {
        continue;
      }
      const blob: drawing.TextBlob =
        drawing.TextBlob.makeFromString(display, this.font, drawing.TextEncoding.TEXT_ENCODING_UTF8);
      // 墨迹中心：上游 paint.getTextBounds(display) -> ink.exactCenterX/Y。
      const ink = blob.bounds();
      const offset: number[] = mangaTextGlyphDrawOffset((ink.left + ink.right) / 2, (ink.top + ink.bottom) / 2);
      this.canvas.save();
      this.canvas.translate(glyph.centerX, glyph.centerY);
      const angle: number = mangaTextGlyphAngle(mangaTextVerticalRotates(glyph.value));
      if (angle !== 0) {
        // rotate(degrees, sx, sy)：绕当前坐标系原点（= 字形中心）旋转，等价上游 canvas.rotate(90f)。
        this.canvas.rotate(angle, 0, 0);
      }
      this.canvas.attachPen(this.pen);
      this.canvas.drawTextBlob(blob, offset[0], offset[1]);
      this.canvas.detachPen();
      this.canvas.attachBrush(this.brush);
      this.canvas.drawTextBlob(blob, offset[0], offset[1]);
      this.canvas.detachBrush();
      this.canvas.restore();
    }
    if (clipped !== null) {
      this.canvas.restore();
    }
  }

  /** 字号落到 drawing.Font（setSize 的 0/负数语义见 drawing.d.ts:3001-3002）。 */
  private applyFont(font: MangaTextFontSpec): void {
    this.font.setSize(font.textSize);
  }

  /** 画笔/画刷的固定取值：反走样、描边宽度、连接样式、两个颜色（描边色进 pen、填充色进 brush）。 */
  private preparePens(font: MangaTextFontSpec, style: MangaTextDrawStyle): void {
    this.pen.setAntiAlias(font.antiAlias);
    this.pen.setStrokeWidth(font.strokeWidth);
    this.pen.setJoinStyle(mangaTextJoinStyle(font.join));
    this.pen.setColor(mangaTextColorUnsigned(style.outlineColor));
    this.brush.setAntiAlias(font.antiAlias);
    this.brush.setColor(mangaTextColorUnsigned(style.fillColor));
  }
}
