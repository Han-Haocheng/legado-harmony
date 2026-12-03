/**
 * 胶囊底图的位图缓存（数据面 1:1，卡 B）。
 * 上游：app/src/main/java/io/legado/app/help/readaloud/cast/CastCapsuleStyleStore.kt:119-180 的
 *       object CastCapsuleImageCache（cached / load / decode / coverRects + LruCache 上限）。
 *
 * 结构映射（语言/平台差异，不是语义差异）：
 *   object                                   → 静态成员类
 *   suspend load(uri): Bitmap?               → async load(uri): Promise<image.PixelMap | null>
 *   Bitmap / BitmapFactory.decodeFile 两趟    → image.PixelMap / createImageSource + getImageInfoSync + createPixelMap({desiredSize})
 *   Rect(0,0,w,h) + RectF(…)                 → 本文件导出的 CastCapsuleRect / CastCapsuleRectF（平台侧无同名类型）
 *   private fun decode                       → private static async decode（本端 createPixelMap 只有 Promise 形态，同 MangaImageCodec 选型）
 *   Uri.parse(uri).path                      → 直接截掉 "file://"（落盘值恒为 file:// + 绝对路径，见 CastCapsuleStyleStore.saveImage）
 *
 * 测试接缝（非上游类成员，故不放类上）：上游 decode 内部的整数采样算术（Store.kt:146-148）被抽成本文件的
 *   模块级纯函数 capsuleSampleSide，decode 内部调用它；上游的 1024 / 8 MB 字面量同理抽成模块级常量。
 *   目的：让 golden 能对拍「inSampleSize 这个整数」，同时不给 CastCapsuleImageCache 添上游没有的成员。
 *
 * C 类替身（与上游语义分开说，登记见 case README「C 类替身」与「桩中介断言」）：
 *   - 上游上限 = maxOf(8MB, Runtime.maxMemory()/16)，按 Bitmap 字节计量 + androidx LruCache 淘汰；
 *     本端固定 8 MB、按 width*height*4 估算、自管 Map + 访问序数组。
 *     可证范围：同一 URI 命中同一实例；空串/未命中返回 null；decode 次数受控（命中后不再解码）。
 *     失效范围：Bitmap.sizeOf / maxMemory 的字节计量与 LRU 淘汰顺序在鸿蒙侧不可等价，
 *     不得声称「8 MB 上限已等价」；淘汰行为只作本端自定策略登记，不进 golden。
 *   - 上游 takeIf { !it.isRecycled }；本端用「getImageInfoSync 抛错即视为已释放」（PixelMap 无 isRecycled 对应物）。
 */
import { image } from '@kit.ImageKit';

/** 上游 decode 的夹取边长（Store.kt:148，上游是内联字面量 1024）。 */
const CAPSULE_MAX_SIDE: number = 1024;

/** 上游 LruCache 的下限 8 MB（Store.kt:128）；上限里的 maxMemory/16 是平台面，见文件头 C 类。 */
const CAPSULE_MAX_BYTES: number = 8 * 1024 * 1024;

/**
 * 上游 decode 的采样算术（Store.kt:146-148）：sample = (maxOf(w, h) / 1024).coerceAtLeast(1)，
 * 整除口径（Int division）。模块级纯函数 = 抽出的测试接缝，不是上游成员。
 */
export function capsuleSampleSide(width: number, height: number): number {
    const side: number = Math.max(width, height);
    return Math.max(1, Math.floor(side / CAPSULE_MAX_SIDE));
}

/** 上游 android.graphics.Rect（整数矩形）：coverRects 的 src 侧。 */
export class CastCapsuleRect {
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
}

/** 上游 android.graphics.RectF（浮点矩形）：coverRects 的 dst 侧。 */
export class CastCapsuleRectF {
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
}

/** 上游 kotlin.Pair<Rect, RectF>：整图源矩形 + 居中裁切后的目标矩形。 */
export class CoverRects {
    readonly src: CastCapsuleRect;
    readonly dst: CastCapsuleRectF;

    constructor(src: CastCapsuleRect, dst: CastCapsuleRectF) {
        this.src = src;
        this.dst = dst;
    }
}

export class CastCapsuleImageCache {
    /** 上游 LruCache<String, Bitmap>（本端 Map + 访问序数组，见文件头）。 */
    private static cache: Map<string, image.PixelMap> = new Map<string, image.PixelMap>();
    private static order: string[] = [];
    private static sizeBytes: number = 0;

    /** 上游 fun cached(uri): Bitmap?（Store.kt:131-132）：同步取，绘制侧每颗胶囊都调。 */
    static cached(uri: string): image.PixelMap | null {
        if (uri.length === 0) {
            return null;
        }
        const hit: image.PixelMap | undefined = CastCapsuleImageCache.cache.get(uri);
        if (hit === undefined) {
            return null;
        }
        try {
            // 上游 takeIf { !it.isRecycled }：本端拿不到 isRecycled，释放后再取信息会抛错
            hit.getImageInfoSync();
        } catch (error) {
            CastCapsuleImageCache.drop(uri);
            return null;
        }
        CastCapsuleImageCache.touch(uri);
        return hit;
    }

    /** 上游 suspend fun load(uri): Bitmap?（Store.kt:134-140）：空串/命中直接回，否则解码后入缓存。 */
    static async load(uri: string): Promise<image.PixelMap | null> {
        if (uri.length === 0) {
            return null;
        }
        const hit: image.PixelMap | null = CastCapsuleImageCache.cached(uri);
        if (hit !== null) {
            return hit;
        }
        try {
            const decoded: image.PixelMap | null = await CastCapsuleImageCache.decode(uri);
            if (decoded !== null) {
                CastCapsuleImageCache.put(uri, decoded);
            }
            return decoded;
        } catch (error) {
            return null;
        }
    }

    /**
     * 上游 private fun decode(uri): Bitmap?（Store.kt:142-156）：
     * 先量边（inJustDecodeBounds），边长 ≤0 返回 null；再按采样解码到 ARGB_8888。
     * 本端：createImageSource(path) → getImageInfoSync() 量边 → createPixelMap({desiredSize})。
     */
    private static async decode(uri: string): Promise<image.PixelMap | null> {
        const path: string = uri.startsWith('file://') ? uri.substring('file://'.length) : uri;
        if (path.length === 0) {
            return null;
        }
        const source: image.ImageSource = image.createImageSource(path);
        try {
            const info: image.ImageInfo = source.getImageInfoSync();
            const width: number = info.size.width;
            const height: number = info.size.height;
            if (width <= 0 || height <= 0) {
                return null;
            }
            const sample: number = capsuleSampleSide(width, height);
            const desired: image.Size = {
                width: Math.ceil(width / sample),
                height: Math.ceil(height / sample),
            };
            const options: image.DecodingOptions = {
                desiredSize: desired,
                desiredPixelFormat: image.PixelMapFormat.RGBA_8888,
            };
            return await source.createPixelMap(options);
        } catch (error) {
            return null;
        } finally {
            source.release();
        }
    }

    /**
     * 上游 fun coverRects(bitmap, left, top, right, bottom): Pair<Rect, RectF>?（Store.kt:159-179）：
     * 等比铺满目标框后居中裁掉多余部分；框或图任一维 ≤0 返回 null。
     */
    static coverRects(
        pixelMap: image.PixelMap,
        left: number,
        top: number,
        right: number,
        bottom: number,
    ): CoverRects | null {
        const boxW: number = right - left;
        const boxH: number = bottom - top;
        const width: number = CastCapsuleImageCache.widthOf(pixelMap);
        const height: number = CastCapsuleImageCache.heightOf(pixelMap);
        if (boxW <= 0 || boxH <= 0 || width <= 0 || height <= 0) {
            return null;
        }
        const scale: number = Math.max(boxW / width, boxH / height);
        const drawW: number = width * scale;
        const drawH: number = height * scale;
        const dst: CastCapsuleRectF = new CastCapsuleRectF(
            left + (boxW - drawW) / 2,
            top + (boxH - drawH) / 2,
            left + (boxW + drawW) / 2,
            top + (boxH + drawH) / 2,
        );
        return new CoverRects(new CastCapsuleRect(0, 0, width, height), dst);
    }

    private static widthOf(pixelMap: image.PixelMap): number {
        try {
            return pixelMap.getImageInfoSync().size.width;
        } catch (error) {
            return 0;
        }
    }

    private static heightOf(pixelMap: image.PixelMap): number {
        try {
            return pixelMap.getImageInfoSync().size.height;
        } catch (error) {
            return 0;
        }
    }

    /** 上游 LruCache.put（本端额外记字节数与访问序，见文件头 C 类）。 */
    private static put(uri: string, pixelMap: image.PixelMap): void {
        CastCapsuleImageCache.drop(uri);
        CastCapsuleImageCache.cache.set(uri, pixelMap);
        CastCapsuleImageCache.sizeBytes += CastCapsuleImageCache.bytesOf(pixelMap);
        CastCapsuleImageCache.touch(uri);
        CastCapsuleImageCache.evictIfNeeded();
    }

    private static drop(uri: string): void {
        const existing: image.PixelMap | undefined = CastCapsuleImageCache.cache.get(uri);
        if (existing === undefined) {
            return;
        }
        CastCapsuleImageCache.sizeBytes -= CastCapsuleImageCache.bytesOf(existing);
        CastCapsuleImageCache.cache.delete(uri);
        const at: number = CastCapsuleImageCache.order.indexOf(uri);
        if (at >= 0) {
            CastCapsuleImageCache.order.splice(at, 1);
        }
    }

    /** LruCache 语义：命中即续到队尾。 */
    private static touch(uri: string): void {
        const at: number = CastCapsuleImageCache.order.indexOf(uri);
        if (at >= 0) {
            CastCapsuleImageCache.order.splice(at, 1);
        }
        CastCapsuleImageCache.order.push(uri);
    }

    private static bytesOf(pixelMap: image.PixelMap): number {
        try {
            const info: image.ImageInfo = pixelMap.getImageInfoSync();
            return info.size.width * info.size.height * 4; // ARGB_8888，上游 Bitmap.sizeOf 的等价估算
        } catch (error) {
            return 0;
        }
    }

    private static evictIfNeeded(): void {
        while (CastCapsuleImageCache.sizeBytes > CAPSULE_MAX_BYTES
            && CastCapsuleImageCache.order.length > 0) {
            const oldest: string = CastCapsuleImageCache.order[0];
            CastCapsuleImageCache.drop(oldest);
        }
    }
}
