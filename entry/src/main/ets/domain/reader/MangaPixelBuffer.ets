/**
 * MangaPixelBuffer —— 像素能力层（窄接口）：把 Android `Bitmap.getPixels / setPixels / getPixel` 的
 * **整块 ARGB int** 语义接到鸿蒙 `image.PixelMap` 上。全仓 30+ 个「只留签名 + TODO」的像素成员
 * （MangaPageComposer / MangaOcrPreprocessor / MangaInpaintPixels / MangaPngWriter / MangaContainerGeometry /
 * MangaAiCrops …）卡的是同一条平台缺口，本文件就是把它们接上来的那一层。
 *
 * ============================ 一页说明 ============================
 *
 * ## 0. 为什么放在 domain/reader/
 * `domain/reader/MangaRegionDecoder.ets` 是本仓既有的**解码平台边界**（泛型 Tile，契约里不含任何平台句柄）；
 * 本文件是同一层的**像素平台边界**（PixelMap <-> ARGB int 数组）。放这里而不是 data/repository：
 *  - 30+ 个消费者里有 data 层也有 domain/gateway 的模型注入点，边界文件放 domain 才不会被 data 层非法反向依赖；
 *  - 与 MangaRegionDecoder 同目录后，后续「区域解码 -> 读像素」是一条 import 直线。
 *
 * ## 1. 像素布局（本文件的三条硬约定）
 *  1. `pixels[i] = 0xAARRGGBB` 的 32 位整数，**行优先、紧排**（index = y * width + x），无 stride、无 padding。
 *     与 Android `Bitmap.getPixels(int[], ...)` 的输出逐位一致：A 在最高字节、B 在最低字节。
 *  2. 每个值都按 **有符号 32 位 int** 归一（内部写入统一 `| 0`，等价 Android `int`）。
 *     所以 0xFFFFFFFF 存成 -1，与 Android 的 `Color.WHITE`（-1）相等比较仍然成立。
 *  3. width/height 是**像素**，不是字节；`byteLength = width * height * 4`。
 *
 * ## 2. 与 Android `Color` 的对应（本文件导出的纯函数，公式逐位照抄 android.graphics.Color）
 *  | Android | 本文件 | 实现 |
 *  |---|---|---|
 *  | `Color.argb(a, r, g, b)` | `mangaColorArgb(a, r, g, b)` | `(a << 24) \| (r << 16) \| (g << 8) \| b`，再 `\| 0` |
 *  | `Color.rgb(r, g, b)`    | `mangaColorRgb(r, g, b)`   | alpha 固定 0xFF |
 *  | `Color.alpha(c)`        | `mangaColorAlpha(c)`       | `(c >>> 24) & 0xFF`（无符号右移，负色值才是 255） |
 *  | `Color.red(c)`          | `mangaColorRed(c)`         | `(c >>> 16) & 0xFF` |
 *  | `Color.green(c)`        | `mangaColorGreen(c)`       | `(c >>> 8) & 0xFF` |
 *  | `Color.blue(c)`         | `mangaColorBlue(c)`        | `c & 0xFF` |
 *  通道取值一律 0..255（不做 clamp，与 Android 一致：越界位被掩码截断，不抛错）。
 *
 * ## 3. alpha 处理（最容易静默出错的一段，先读这里）
 *  - Android `Bitmap.getPixels` 返回的是**非预乘（straight / unpremultiplied）** ARGB。
 *  - 鸿蒙 `PixelMap` 的 `ImageInfo.alphaType` 可能是 `PREMUL(2)`（`InitializationOptions.alphaType`
 *    默认值就是 PREMUL，见 image.d.ts L3450/L3460），此时 `readPixelsToBuffer` 拿到的是**预乘**字节。
 *  - 因此 `mangaPixelBufferFromPixelMap` 在 `alphaType === PREMUL` 时**反预乘**（`mangaPixelBufferUnpremultiply`），
 *    返回的 buffer 一律是 `MANGA_ALPHA_TYPE_UNPREMUL`，与 Android 口径对齐：
 *      `c = a == 0 ? 0 : min(255, round(c * 255 / a))`。
 *  - **可证范围**：a == 255 时反预乘是恒等（全部通道不变）；a == 0 时归零。
 *    **未验证**：0 < a < 255 的舍入（Android/Skia 走 unpremultiply 查表，舍入口径未在真机对拍）。
 *    透明像素对漫画/OCR 业务基本不参与亮度统计，但**不许**把这句舍入写成「已验证等价」。
 *  - 写回方向：`mangaPixelBufferToPixelMap` 建 PixelMap 时显式给 `alphaType: UNPREMUL` +
 *    `srcPixelFormat/pixelFormat: RGBA_8888` + `editable: true`（`editable` 是后续 `writeBufferToPixels`
 *    能落盘的硬前提，见 image.d.ts L4873 的 7600201 错误码）。
 *
 * ## 4. PixelMap 通道（**签名全部来自本机 SDK 26.0.0，不是凭记忆**）
 *  SDK 根：`/opt/deveco-sdk/openharmony-sdk/26.0.0/ets/api/`（由 build-profile.json5 的
 *  `compileSdkVersion/compatibleSdkVersion = 26.0.0` 定位；`OHOS_BASE_SDK_HOME` 在本机未设置）。
 *  | 用途 | 声明 | 出处 |
 *  |---|---|---|
 *  | 读整块像素 | `readPixelsToBuffer(dst: ArrayBuffer): Promise<void>` | `@ohos.multimedia.image.d.ts:4570` |
 *  | 读整块（同步） | `readPixelsToBufferSync(dst: ArrayBuffer): void` | 同文件 :4605 |
 *  | 写回整块 | `writeBufferToPixels(src: ArrayBuffer): Promise<void>` | 同文件 :4873 |
 *  | 写回（同步） | `writeBufferToPixelsSync(src: ArrayBuffer): void` | 同文件 :4907 |
 *  | 取尺寸/格式/alpha | `getImageInfo(): Promise<ImageInfo>` | 同文件 :4927（`ImageInfo` :2801） |
 *  | 行字节数 | `getBytesNumberPerRow(): number` | 同文件 :4963 |
 *  | 总字节数 | `getPixelBytesNumber(): number` | 同文件 :4974 |
 *  | 可编辑标记 | `readonly isEditable: boolean` | 同文件 :4515 |
 *  | 由像素建图 | `createPixelMapFromPixels(pixels: ArrayBuffer, param: InitializationOptions): Promise<PixelMap>` | 同文件 :3809（`@since 26.0.0`） |
 *  | 由像素建图（旧） | `createPixelMap(colors: ArrayBuffer, options: InitializationOptions): Promise<PixelMap>` | 同文件 :3884（`@since 8/10`） |
 *  | 初始化选项 | `InitializationOptions`（size / srcPixelFormat / pixelFormat / editable / alphaType） | 同文件 :3412 |
 *  | 像素格式枚举 | `PixelMapFormat`（RGBA_8888=3、BGRA_8888=4） | 同文件 :124（成员 :165 / :176） |
 *  | alpha 枚举 | `AlphaType`（OPAQUE=1、PREMUL=2、UNPREMUL=3） | 同文件 :2388（成员 :2408/:2418/:2428） |
 *  | 区域读写（**本文件不采用**） | `readPixels(area: PositionArea)` / `readPixelsToArea` | 同文件 :4668 / :4626 |
 *
 *  ### 4.1 为什么只接受 RGBA_8888 / BGRA_8888
 *  `readPixelsToBuffer` 返回 **本图自己的像素格式**（image.d.ts :4518「in the same pixel format as the PixelMap」），
 *  所以调用方必须先知道内存布局。本文件只认 4 字节/像素、且**字节序**在 d.ts 里写明的两种：
 *   - `RGBA_8888`：字节 R,G,B,A；
 *   - `BGRA_8888`：字节 B,G,R,A（`readPixels` 那条 BGRA-only 的旧路径就是它）。
 *  **明确拒绝**（抛错，不做猜测）：
 *   - `RGB_565`(2)/`RGB_888`(5)/`RGBA_F16`(7)/YUV 系列：位宽/布局不同，静默按 4 字节读会错位且**不报错**；
 *   - `ARGB_8888`(1)：d.ts :142 的注释写的是「R,G,B,A 从高位到低位依次存储」，与 Android 的 ARGB_8888
 *     (=0xAARRGGBB) **不是同一件事**，语义存在歧义，未经真机验证前不纳入（见 §6）。
 *  调用方遇到被拒绝的格式时，先 `await pm.convertPixelFormat(image.PixelMapFormat.RGBA_8888)`
 *  （image.d.ts :5825，注意它**原地改**这张 PixelMap，会破坏调用方的原图格式）或自己按格式转换。
 *
 *  ### 4.2 API 26 的替代对
 *  API 26 新增了 `readAllPixelsToBuffer`（:4535）/ `writeAllPixelsFromBuffer`（:4837）/
 *  `readPixelsToArea`（:4626）/ `readPixelsToAreaSync`（:4646），异常语义更细（7600104/7600105/7600106/
 *  7600206/7600302）。本文件仍用 `since 7` 的 `readPixelsToBuffer`/`writeBufferToPixels`，理由是它们在
 *  鸿蒙 5/6 设备上覆盖最广；要收紧错误处理可直接替换这两处调用，其余代码不受影响。
 *
 * ## 5. 本文件提供什么 / 不提供什么
 *  纯内存算子（**全部真实现，可在 Node 里对拍**，见 .tmp-work/pixel-cap/）：
 *   - `mangaPixelBufferCreate / Clone` 建块 / 深拷贝
 *   - `mangaPixelBufferGetPixels` / `mangaPixelBufferSetPixels`：Android 8 参签名，含 offset/stride/区域裁剪与
 *     IllegalArgumentException 同文案校验（这是 30+ 成员最常用的入口）
 *   - `mangaPixelBufferGetPixel` / `SetPixel`
 *   - `mangaPixelBufferClip`：等价 `Bitmap.createBitmap(src, x, y, w, h)`（严格越界校验）
 *   - `mangaPixelBufferFill` / `mangaPixelBufferFillRect`：等价 `eraseColor` / 裁剪后 `drawRect` 纯色填充
 *   - `mangaPixelBufferCopyInto`：块拷贝（**replace 语义，不做 source-over 混合**，与 Canvas.drawBitmap 不同）
 *   - `mangaPixelBufferUnpremultiply`：预乘 -> 直通（`mangaPixelBufferFromPixelMap` 内部复用）
 *  PixelMap 通道（**未在设备上验证**，见 §6）：
 *   - `mangaPixelBufferFromPixelMap(pm)` / `mangaPixelBufferToPixelMap(buf)` / `mangaPixelBufferWriteToPixelMap(buf, pm)`
 *   - 同步孪生 `mangaPixelBufferFromPixelMapSync(pm)` / `mangaPixelBufferWriteToPixelMapSync(buf, pm)`：
 *     逐行口径、字节序、反预乘、三条写回前置与异步版完全一致，只把 await 换成 SDK 的 *Sync 通道；
 *     给 `MangaPageComposer` 这类同步成员用（上游 Bitmap.getPixels/setPixels 是同步）。
 *  **不提供**（各自需要独立 golden，不在这层的「窄」范围内）：
 *   - 缩放（`createScaledBitmap` 的滤波口径）、Canvas 画字/旋转、source-over 混合、PNG/JPEG 编码、
 *     流式 deflate。消费方仍需各自的车道去接。
 *
 * ## 6. 未验证清单（读了本文件的人必须知道，别当成已验证）
 *  1. **PixelMap 往返（read -> write -> read）未验证**：Node 里没有 ImageKit，本文件只做了 ArkTS 语法解析与
 *     纯算子对拍，往返一致性与真机字节序**没有**任何自动化证据。
 *  2. **`stride > width * 4` 分支未验证**：按 `getBytesNumberPerRow()` 逐行去 padding 的逻辑已写（不是省略），
 *     但现有设备上 32 位格式的 stride 通常 == width*4，该分支从未被真实触发。
 *  3. **ARGB_8888 语义未验证**（所以直接拒绝，见 §4.1）。
 *  4. **预乘反解舍入未验证**（见 §3）。
 *  5. **`createPixelMapFromPixels`（API 26）未在真机验证**：见 §4.2，失败时可换 `createPixelMap`（同一份 options）。
 *  6. `getPixelBytesNumber()` 是否含行 padding 未在设备上确认：实现里取
 *     `max(rowBytes*height, getPixelBytesNumber(), width*4*height)` 申请缓冲，两种口径都不会越界。
 *
 * ## 7. 用法
 *  ```ts
 *  const buf: MangaPixelBuffer = await mangaPixelBufferFromPixelMap(page);
 *  const patch: MangaPixelBuffer = mangaPixelBufferClip(buf, x, y, w, h);
 *  const out: number[] = new Array<number>(w * h).fill(0);
 *  mangaPixelBufferGetPixels(patch, out, 0, w, 0, 0, w, h);   // == patch.pixels
 *  mangaPixelBufferFillRect(patch, 2, 2, 4, 4, mangaColorRgb(255, 255, 255));
 *  await mangaPixelBufferWriteToPixelMap(patch, page);        // 需 page.isEditable === true
 *  ```
 */
import { image } from '@kit.ImageKit';

// ==== ORACLE-PURE-BEGIN（此区间不得引用 ImageKit：对拍脚本整段拷进 Node 跑）====

/** 32 位 4 字节/像素（本文件支持的格式全部是它）。 */
export const MANGA_PIXEL_BYTES_PER_PIXEL: number = 4;

/** 与 ImageKit 的 AlphaType 数值一一对应（d.ts :2388）。存成 number 是为了让纯算子在 Node 里零依赖可跑。 */
export const MANGA_ALPHA_TYPE_UNKNOWN: number = 0;
export const MANGA_ALPHA_TYPE_OPAQUE: number = 1;
export const MANGA_ALPHA_TYPE_PREMUL: number = 2;
export const MANGA_ALPHA_TYPE_UNPREMUL: number = 3;

/** 整数且 > 0（ArkTS 没有 Number.isInteger 的稳定绑定，用 Math.floor 判）。 */
function mangaIsPositiveInteger(value: number): boolean {
  return value > 0 && Math.floor(value) === value && value <= 0x7fffffff;
}

/**
 * 整块像素缓冲：width/height + **行优先紧排**的 ARGB int 数组（0xAARRGGBB，有符号 32 位）。
 * 对应 Android `Bitmap` 的可编辑像素映射；不持有任何平台句柄。
 */
export class MangaPixelBuffer {
  readonly width: number;
  readonly height: number;
  readonly pixels: number[];
  /** 当前像素值的 alpha 口径（MANGA_ALPHA_TYPE_*）。fromPixelMap 归一为 UNPREMUL；unpremultiply 会改写它。 */
  alphaType: number;

  constructor(width: number, height: number, pixels: number[], alphaType: number) {
    if (!mangaIsPositiveInteger(width) || !mangaIsPositiveInteger(height)) {
      throw new Error('MangaPixelBuffer 尺寸非法: ' + width + 'x' + height + '（必须都是正整数）');
    }
    if (width * height > 0x7fffffff) {
      throw new Error('MangaPixelBuffer 尺寸过大: ' + width + 'x' + height);
    }
    if (pixels.length !== width * height) {
      throw new Error('MangaPixelBuffer 像素数不匹配: pixels.length=' + pixels.length +
        '，期望 ' + width + '*' + height + '=' + (width * height));
    }
    if (alphaType !== MANGA_ALPHA_TYPE_UNKNOWN && alphaType !== MANGA_ALPHA_TYPE_OPAQUE &&
      alphaType !== MANGA_ALPHA_TYPE_PREMUL && alphaType !== MANGA_ALPHA_TYPE_UNPREMUL) {
      throw new Error('MangaPixelBuffer alphaType 非法: ' + alphaType);
    }
    this.width = width;
    this.height = height;
    this.pixels = pixels;
    this.alphaType = alphaType;
  }

  /** 像素总数（= width * height）。 */
  get pixelCount(): number {
    return this.width * this.height;
  }

  /** 紧排字节数（= pixelCount * 4）。 */
  get byteLength(): number {
    return this.width * this.height * MANGA_PIXEL_BYTES_PER_PIXEL;
  }
}

/** Android `Color.argb(alpha, red, green, blue)`：越界通道被掩码截断（不 clamp），结果按有符号 int 归一。 */
export function mangaColorArgb(alpha: number, red: number, green: number, blue: number): number {
  return (((alpha & 0xff) << 24) | ((red & 0xff) << 16) | ((green & 0xff) << 8) | (blue & 0xff)) | 0;
}

/** Android `Color.rgb(red, green, blue)`：alpha 固定 0xFF。 */
export function mangaColorRgb(red: number, green: number, blue: number): number {
  return mangaColorArgb(0xff, red, green, blue);
}

/** Android `Color.alpha(color)`。 */
export function mangaColorAlpha(color: number): number {
  return (color >>> 24) & 0xff;
}

/** Android `Color.red(color)`。 */
export function mangaColorRed(color: number): number {
  return (color >>> 16) & 0xff;
}

/** Android `Color.green(color)`。 */
export function mangaColorGreen(color: number): number {
  return (color >>> 8) & 0xff;
}

/** Android `Color.blue(color)`。 */
export function mangaColorBlue(color: number): number {
  return color & 0xff;
}

/** 新建整块缓冲；fillColor 默认由调用方显式给出（上游 eraseColor 的等价起点）。 */
export function mangaPixelBufferCreate(width: number, height: number, fillColor: number): MangaPixelBuffer {
  const pixels: number[] = new Array<number>(width * height).fill(0);
  const buffer: MangaPixelBuffer = new MangaPixelBuffer(width, height, pixels, MANGA_ALPHA_TYPE_OPAQUE);
  mangaPixelBufferFill(buffer, fillColor);
  return buffer;
}

/** 深拷贝（等价 `Bitmap.copy(Config.ARGB_8888, true)`）。 */
export function mangaPixelBufferClone(source: MangaPixelBuffer): MangaPixelBuffer {
  return new MangaPixelBuffer(source.width, source.height, source.pixels.slice(), source.alphaType);
}

/** 整块填充（等价 `Bitmap.eraseColor(color)`）。 */
export function mangaPixelBufferFill(buffer: MangaPixelBuffer, color: number): void {
  buffer.pixels.fill(color | 0);
}

/** Android `Bitmap.getPixel(x, y)`。越界抛错（Android 抛 ArrayIndexOutOfBoundsException）。 */
export function mangaPixelBufferGetPixel(buffer: MangaPixelBuffer, x: number, y: number): number {
  if (x < 0 || x >= buffer.width || y < 0 || y >= buffer.height) {
    throw new Error('getPixel 越界: (' + x + ',' + y + ') 不在 ' + buffer.width + 'x' + buffer.height + ' 内');
  }
  return buffer.pixels[y * buffer.width + x];
}

/** Android `Bitmap.setPixel(x, y, color)`。越界抛错。 */
export function mangaPixelBufferSetPixel(buffer: MangaPixelBuffer, x: number, y: number, color: number): void {
  if (x < 0 || x >= buffer.width || y < 0 || y >= buffer.height) {
    throw new Error('setPixel 越界: (' + x + ',' + y + ') 不在 ' + buffer.width + 'x' + buffer.height + ' 内');
  }
  buffer.pixels[y * buffer.width + x] = color | 0;
}

/**
 * 纯色矩形填充，越界部分**静默裁剪**（等价 Canvas 已裁剪后 drawRect，而不是 createBitmap 的严格校验）。
 * width/height <= 0 视为无操作。
 */
export function mangaPixelBufferFillRect(buffer: MangaPixelBuffer, x: number, y: number,
  width: number, height: number, color: number): void {
  const left: number = Math.max(0, Math.min(buffer.width, x));
  const top: number = Math.max(0, Math.min(buffer.height, y));
  const right: number = Math.max(left, Math.min(buffer.width, x + width));
  const bottom: number = Math.max(top, Math.min(buffer.height, y + height));
  if (right <= left || bottom <= top) {
    return;
  }
  const packed: number = color | 0;
  for (let row = top; row < bottom; row++) {
    const base: number = row * buffer.width;
    for (let col = left; col < right; col++) {
      buffer.pixels[base + col] = packed;
    }
  }
}

/**
 * 等价 `Bitmap.createBitmap(source, x, y, width, height)`：严格校验（与 Android 同样的抛错顺序与文案），
 * 越界一律抛错、不静默裁剪。
 */
export function mangaPixelBufferClip(source: MangaPixelBuffer, x: number, y: number,
  width: number, height: number): MangaPixelBuffer {
  if (x < 0) {
    throw new Error('x must be >= 0');
  }
  if (y < 0) {
    throw new Error('y must be >= 0');
  }
  if (width <= 0) {
    throw new Error('width must be > 0');
  }
  if (height <= 0) {
    throw new Error('height must be > 0');
  }
  if (x + width > source.width) {
    throw new Error('x + width must be <= bitmap.width()');
  }
  if (y + height > source.height) {
    throw new Error('y + height must be <= bitmap.height()');
  }
  const pixels: number[] = new Array<number>(width * height).fill(0);
  for (let row = 0; row < height; row++) {
    const sourceBase: number = (y + row) * source.width + x;
    const targetBase: number = row * width;
    for (let col = 0; col < width; col++) {
      pixels[targetBase + col] = source.pixels[sourceBase + col];
    }
  }
  return new MangaPixelBuffer(width, height, pixels, source.alphaType);
}

/**
 * 块拷贝：把 source 整块按 **replace** 语义写到 dest 的 (destX, destY)，越界部分裁剪。
 * 注意：**不做 source-over 混合**（Canvas.drawBitmap 会混合，本函数不是它的等价物）。
 */
export function mangaPixelBufferCopyInto(source: MangaPixelBuffer, dest: MangaPixelBuffer,
  destX: number, destY: number): void {
  const left: number = Math.max(0, -destX);
  const top: number = Math.max(0, -destY);
  const right: number = Math.min(source.width, dest.width - destX);
  const bottom: number = Math.min(source.height, dest.height - destY);
  if (right <= left || bottom <= top) {
    return;
  }
  for (let row = top; row < bottom; row++) {
    const sourceBase: number = row * source.width + left;
    const targetBase: number = (destY + row) * dest.width + (destX + left);
    const runLength: number = right - left;
    for (let col = 0; col < runLength; col++) {
      dest.pixels[targetBase + col] = source.pixels[sourceBase + col];
    }
  }
}

/**
 * Android `Bitmap.getPixels(pixels, offset, stride, x, y, width, height)`：
 * 每行写 width 个 int，行距由 stride 决定；**stride 之外的目标槽位保持原值不动**（Android 行为）。
 * 校验顺序与文案照抄 Android `checkPixelsAccess`。
 */
export function mangaPixelBufferGetPixels(buffer: MangaPixelBuffer, pixels: number[],
  offset: number, stride: number, x: number, y: number, width: number, height: number): void {
  mangaCheckPixelsAccess(buffer, offset, stride, x, y, width, height, pixels.length);
  for (let row = 0; row < height; row++) {
    const sourceBase: number = (y + row) * buffer.width + x;
    const targetBase: number = offset + row * stride;
    for (let col = 0; col < width; col++) {
      pixels[targetBase + col] = buffer.pixels[sourceBase + col];
    }
  }
}

/**
 * Android `Bitmap.setPixels(pixels, offset, stride, x, y, width, height)`：与 getPixels 对称。
 * 同样只写每行 width 个槽位，源数组 stride 之外的槽位不会被读。
 */
export function mangaPixelBufferSetPixels(buffer: MangaPixelBuffer, pixels: number[],
  offset: number, stride: number, x: number, y: number, width: number, height: number): void {
  mangaCheckPixelsAccess(buffer, offset, stride, x, y, width, height, pixels.length);
  for (let row = 0; row < height; row++) {
    const targetBase: number = (y + row) * buffer.width + x;
    const sourceBase: number = offset + row * stride;
    for (let col = 0; col < width; col++) {
      buffer.pixels[targetBase + col] = pixels[sourceBase + col] | 0;
    }
  }
}

/** Android `Bitmap.checkPixelsAccess` 的逐条复刻（判据与错误文案一致，顺序也一致）。 */
function mangaCheckPixelsAccess(buffer: MangaPixelBuffer, offset: number, stride: number,
  x: number, y: number, width: number, height: number, length: number): void {
  if (x < 0) {
    throw new Error('left must be >= 0');
  }
  if (y < 0) {
    throw new Error('top must be >= 0');
  }
  if (width < 0) {
    throw new Error('width must be >= 0');
  }
  if (height < 0) {
    throw new Error('height must be >= 0');
  }
  if (x + width > buffer.width) {
    throw new Error('x + width must be <= bitmap.width()');
  }
  if (y + height > buffer.height) {
    throw new Error('y + height must be <= bitmap.height()');
  }
  if (offset < 0) {
    throw new Error('offset must be >= 0');
  }
  if (stride < width) {
    throw new Error('stride must be >= width');
  }
  if (offset + (height - 1) * stride + width > length) {
    throw new Error('offset + (height - 1) * stride + width must be <= pixels.length');
  }
}

/** 预乘通道反解：a==0 归零、a==255 恒等，其余 round(c*255/a) 并夹到 0..255。 */
function mangaUnpremultiplyChannel(value: number, alpha: number): number {
  if (alpha === 0) {
    return 0;
  }
  if (alpha === 255) {
    return value & 0xff;
  }
  const scaled: number = Math.round(((value & 0xff) * 255) / alpha);
  return scaled > 255 ? 255 : scaled;
}

/**
 * 原地把**预乘** ARGB 反解成**直通** ARGB（Android `Bitmap.getPixels` 的口径），并把 alphaType 标成 UNPREMUL。
 * 对已经不透明（a==255）的像素是恒等变换；a==0 的像素归零。
 */
export function mangaPixelBufferUnpremultiply(buffer: MangaPixelBuffer): void {
  for (let index = 0; index < buffer.pixels.length; index++) {
    const color: number = buffer.pixels[index];
    const alpha: number = mangaColorAlpha(color);
    if (alpha === 255) {
      continue;
    }
    if (alpha === 0) {
      buffer.pixels[index] = 0;
      continue;
    }
    buffer.pixels[index] = mangaColorArgb(alpha,
      mangaUnpremultiplyChannel(mangaColorRed(color), alpha),
      mangaUnpremultiplyChannel(mangaColorGreen(color), alpha),
      mangaUnpremultiplyChannel(mangaColorBlue(color), alpha));
  }
  buffer.alphaType = MANGA_ALPHA_TYPE_UNPREMUL;
}

// ==== ORACLE-PURE-END ====

/** 只用于错误信息：把 PixelMapFormat 数值翻成名字（不参与像素运算）。 */
function mangaPixelFormatName(format: number): string {
  if (format === image.PixelMapFormat.UNKNOWN) {
    return 'UNKNOWN';
  }
  if (format === image.PixelMapFormat.ARGB_8888) {
    return 'ARGB_8888';
  }
  if (format === image.PixelMapFormat.RGB_565) {
    return 'RGB_565';
  }
  if (format === image.PixelMapFormat.RGBA_8888) {
    return 'RGBA_8888';
  }
  if (format === image.PixelMapFormat.BGRA_8888) {
    return 'BGRA_8888';
  }
  if (format === image.PixelMapFormat.RGB_888) {
    return 'RGB_888';
  }
  if (format === image.PixelMapFormat.RGBA_F16) {
    return 'RGBA_F16';
  }
  if (format === image.PixelMapFormat.NV21) {
    return 'NV21';
  }
  if (format === image.PixelMapFormat.NV12) {
    return 'NV12';
  }
  return 'PixelMapFormat(' + format + ')';
}

/** 该格式能否按「4 字节/像素、RGBA 或 BGRA 字节序」解释。 */
function mangaPixelFormatIsSupported(format: number): boolean {
  return format === image.PixelMapFormat.RGBA_8888 || format === image.PixelMapFormat.BGRA_8888;
}

function mangaPixelFormatError(format: number): Error {
  return new Error('MangaPixelBuffer 不支持该 PixelMap 像素格式: ' + mangaPixelFormatName(format) +
    '；只支持 RGBA_8888/BGRA_8888（4 字节/像素、字节序在 d.ts 中写明）。' +
    '请先 convertPixelFormat(RGBA_8888)（会原地改图）或按格式自行转换。');
}

/**
 * 读出整块像素 -> ARGB int 缓冲。
 * 语义对齐 Android `Bitmap.getPixels`：行优先、无 padding、**直通 alpha**（预乘时反解）。
 * 逐行按 `getBytesNumberPerRow()` 去 padding（stride == width*4 时等价整块拷贝）。
 */
export async function mangaPixelBufferFromPixelMap(pixelMap: image.PixelMap): Promise<MangaPixelBuffer> {
  const info: image.ImageInfo = await pixelMap.getImageInfo();
  const width: number = info.size.width;
  const height: number = info.size.height;
  if (width <= 0 || height <= 0) {
    throw new Error('PixelMap 尺寸非法: ' + width + 'x' + height);
  }
  const format: number = info.pixelFormat;
  if (!mangaPixelFormatIsSupported(format)) {
    throw mangaPixelFormatError(format);
  }
  const bgra: boolean = format === image.PixelMapFormat.BGRA_8888;
  const minRowBytes: number = width * MANGA_PIXEL_BYTES_PER_PIXEL;
  const rowBytes: number = pixelMap.getBytesNumberPerRow();
  if (rowBytes < minRowBytes) {
    throw new Error('getBytesNumberPerRow()=' + rowBytes + ' 小于 width*4=' + minRowBytes +
      '：像素格式与尺寸不自洽（' + mangaPixelFormatName(format) + '）');
  }
  const byteLength: number = Math.max(rowBytes * height, pixelMap.getPixelBytesNumber(), minRowBytes * height);
  const raw: ArrayBuffer = new ArrayBuffer(byteLength);
  const bytes: Uint8Array = new Uint8Array(raw);
  await pixelMap.readPixelsToBuffer(raw);
  const pixels: number[] = new Array<number>(width * height).fill(0);
  for (let row = 0; row < height; row++) {
    const sourceBase: number = row * rowBytes;
    const targetBase: number = row * width;
    for (let col = 0; col < width; col++) {
      const at: number = sourceBase + col * MANGA_PIXEL_BYTES_PER_PIXEL;
      if (bgra) {
        pixels[targetBase + col] = mangaColorArgb(bytes[at + 3], bytes[at + 2], bytes[at + 1], bytes[at]);
      } else {
        pixels[targetBase + col] = mangaColorArgb(bytes[at + 3], bytes[at], bytes[at + 1], bytes[at + 2]);
      }
    }
  }
  const buffer: MangaPixelBuffer = new MangaPixelBuffer(width, height, pixels, MANGA_ALPHA_TYPE_UNPREMUL);
  if (info.alphaType === image.AlphaType.PREMUL) {
    mangaPixelBufferUnpremultiply(buffer);
  }
  return buffer;
}

/**
 * 同步版 `mangaPixelBufferFromPixelMap`（`readPixelsToBufferSync`）：逐行口径、字节序、反预乘与异步版
 * **完全一致**，供 `MangaPageComposer` 这类同步成员使用（上游 `Bitmap.getPixels` 是同步调用）。
 * 未验证项与异步版同（见文件头 §6），不因为多了一个入口而获得新证据。
 */
export function mangaPixelBufferFromPixelMapSync(pixelMap: image.PixelMap): MangaPixelBuffer {
  const info: image.ImageInfo = pixelMap.getImageInfoSync();
  const width: number = info.size.width;
  const height: number = info.size.height;
  if (width <= 0 || height <= 0) {
    throw new Error('PixelMap 尺寸非法: ' + width + 'x' + height);
  }
  const format: number = info.pixelFormat;
  if (!mangaPixelFormatIsSupported(format)) {
    throw mangaPixelFormatError(format);
  }
  const bgra: boolean = format === image.PixelMapFormat.BGRA_8888;
  const minRowBytes: number = width * MANGA_PIXEL_BYTES_PER_PIXEL;
  const rowBytes: number = pixelMap.getBytesNumberPerRow();
  if (rowBytes < minRowBytes) {
    throw new Error('getBytesNumberPerRow()=' + rowBytes + ' 小于 width*4=' + minRowBytes +
      '：像素格式与尺寸不自洽（' + mangaPixelFormatName(format) + '）');
  }
  const byteLength: number = Math.max(rowBytes * height, pixelMap.getPixelBytesNumber(), minRowBytes * height);
  const raw: ArrayBuffer = new ArrayBuffer(byteLength);
  const bytes: Uint8Array = new Uint8Array(raw);
  pixelMap.readPixelsToBufferSync(raw);
  const pixels: number[] = new Array<number>(width * height).fill(0);
  for (let row = 0; row < height; row++) {
    const sourceBase: number = row * rowBytes;
    const targetBase: number = row * width;
    for (let col = 0; col < width; col++) {
      const at: number = sourceBase + col * MANGA_PIXEL_BYTES_PER_PIXEL;
      if (bgra) {
        pixels[targetBase + col] = mangaColorArgb(bytes[at + 3], bytes[at + 2], bytes[at + 1], bytes[at]);
      } else {
        pixels[targetBase + col] = mangaColorArgb(bytes[at + 3], bytes[at], bytes[at + 1], bytes[at + 2]);
      }
    }
  }
  const buffer: MangaPixelBuffer = new MangaPixelBuffer(width, height, pixels, MANGA_ALPHA_TYPE_UNPREMUL);
  if (info.alphaType === image.AlphaType.PREMUL) {
    mangaPixelBufferUnpremultiply(buffer);
  }
  return buffer;
}

/** 把 buffer 的 ARGB int 逐行写成 RGBA 字节（紧排，无 padding）。 */
function mangaPixelBufferWriteRgbaBytes(buffer: MangaPixelBuffer, bytes: Uint8Array,
  rowBytes: number, bgra: boolean): void {
  for (let row = 0; row < buffer.height; row++) {
    const targetBase: number = row * rowBytes;
    const sourceBase: number = row * buffer.width;
    for (let col = 0; col < buffer.width; col++) {
      const color: number = buffer.pixels[sourceBase + col];
      const at: number = targetBase + col * MANGA_PIXEL_BYTES_PER_PIXEL;
      const red: number = mangaColorRed(color);
      const green: number = mangaColorGreen(color);
      const blue: number = mangaColorBlue(color);
      const alpha: number = mangaColorAlpha(color);
      if (bgra) {
        bytes[at] = blue;
        bytes[at + 1] = green;
        bytes[at + 2] = red;
        bytes[at + 3] = alpha;
      } else {
        bytes[at] = red;
        bytes[at + 1] = green;
        bytes[at + 2] = blue;
        bytes[at + 3] = alpha;
      }
    }
  }
}

/**
 * ARGB int 缓冲 -> 新 PixelMap（RGBA_8888 / 非预乘 / editable）。
 * 用 API 26 的 `createPixelMapFromPixels`（image.d.ts :3809，异常语义更细）；
 * 失败可等价换成 `createPixelMap`（:3884）——options 不用改。
 */
export async function mangaPixelBufferToPixelMap(buffer: MangaPixelBuffer): Promise<image.PixelMap> {
  const rowBytes: number = buffer.width * MANGA_PIXEL_BYTES_PER_PIXEL;
  const raw: ArrayBuffer = new ArrayBuffer(rowBytes * buffer.height);
  const bytes: Uint8Array = new Uint8Array(raw);
  mangaPixelBufferWriteRgbaBytes(buffer, bytes, rowBytes, false);
  const size: image.Size = { width: buffer.width, height: buffer.height };
  const options: image.InitializationOptions = {
    size: size,
    srcPixelFormat: image.PixelMapFormat.RGBA_8888,
    pixelFormat: image.PixelMapFormat.RGBA_8888,
    editable: true,
    alphaType: image.AlphaType.UNPREMUL
  };
  return await image.createPixelMapFromPixels(raw, options);
}

/**
 * 把 buffer 写回**已存在**的 PixelMap（等价 Android 的 `setPixels` 落盘）。
 * 硬前提：尺寸一致、格式是 RGBA_8888/BGRA_8888、且 `isEditable === true`（否则 writeBufferToPixels 报 7600201）。
 */
export async function mangaPixelBufferWriteToPixelMap(buffer: MangaPixelBuffer,
  pixelMap: image.PixelMap): Promise<void> {
  const info: image.ImageInfo = await pixelMap.getImageInfo();
  const width: number = info.size.width;
  const height: number = info.size.height;
  if (width !== buffer.width || height !== buffer.height) {
    throw new Error('写回尺寸不一致: PixelMap ' + width + 'x' + height +
      '，buffer ' + buffer.width + 'x' + buffer.height);
  }
  const format: number = info.pixelFormat;
  if (!mangaPixelFormatIsSupported(format)) {
    throw mangaPixelFormatError(format);
  }
  if (!pixelMap.isEditable) {
    throw new Error('PixelMap.editable=false，无法写回；请用 mangaPixelBufferToPixelMap 新建（其 editable=true）');
  }
  const bgra: boolean = format === image.PixelMapFormat.BGRA_8888;
  const minRowBytes: number = width * MANGA_PIXEL_BYTES_PER_PIXEL;
  const rowBytes: number = pixelMap.getBytesNumberPerRow();
  if (rowBytes < minRowBytes) {
    throw new Error('getBytesNumberPerRow()=' + rowBytes + ' 小于 width*4=' + minRowBytes);
  }
  const byteLength: number = Math.max(rowBytes * height, pixelMap.getPixelBytesNumber(), minRowBytes * height);
  const raw: ArrayBuffer = new ArrayBuffer(byteLength);
  const bytes: Uint8Array = new Uint8Array(raw);
  mangaPixelBufferWriteRgbaBytes(buffer, bytes, rowBytes, bgra);
  await pixelMap.writeBufferToPixels(raw);
}

/**
 * 同步版 `mangaPixelBufferWriteToPixelMap`（`writeBufferToPixelsSync`）：尺寸/格式/editable 三条前置与
 * 异步版逐字一致，字节序也一致。`MangaPageComposer.erase` 这类同步成员靠它落盘。
 */
export function mangaPixelBufferWriteToPixelMapSync(buffer: MangaPixelBuffer,
  pixelMap: image.PixelMap): void {
  const info: image.ImageInfo = pixelMap.getImageInfoSync();
  const width: number = info.size.width;
  const height: number = info.size.height;
  if (width !== buffer.width || height !== buffer.height) {
    throw new Error('写回尺寸不一致: PixelMap ' + width + 'x' + height +
      '，buffer ' + buffer.width + 'x' + buffer.height);
  }
  const format: number = info.pixelFormat;
  if (!mangaPixelFormatIsSupported(format)) {
    throw mangaPixelFormatError(format);
  }
  if (!pixelMap.isEditable) {
    throw new Error('PixelMap.editable=false，无法写回；请用 mangaPixelBufferToPixelMap 新建（其 editable=true）');
  }
  const bgra: boolean = format === image.PixelMapFormat.BGRA_8888;
  const minRowBytes: number = width * MANGA_PIXEL_BYTES_PER_PIXEL;
  const rowBytes: number = pixelMap.getBytesNumberPerRow();
  if (rowBytes < minRowBytes) {
    throw new Error('getBytesNumberPerRow()=' + rowBytes + ' 小于 width*4=' + minRowBytes);
  }
  const byteLength: number = Math.max(rowBytes * height, pixelMap.getPixelBytesNumber(), minRowBytes * height);
  const raw: ArrayBuffer = new ArrayBuffer(byteLength);
  const bytes: Uint8Array = new Uint8Array(raw);
  mangaPixelBufferWriteRgbaBytes(buffer, bytes, rowBytes, bgra);
  pixelMap.writeBufferToPixelsSync(raw);
}
