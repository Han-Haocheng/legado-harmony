import { Logger } from '../../../utils/AppLog';

/**
 * CastAvatarCache —— 上游 help/readaloud/cast/CastAvatarCache.kt（90 行，object）结构复刻。
 * 角色胶囊头像的位图缓存（多角色分配）。
 *
 * 这里**只裁成正方形、不打圆形蒙版**：头像的形状由胶囊自己的圆角设置决定。
 *
 * 平台替身（档 4）：android.graphics.Bitmap/BitmapFactory/LruCache/coil3 ImageLoader
 * -> AvatarDecoderPort（decode 返回已裁方形的像素句柄）+ 内存 LRU（键=uri）。
 * 可证 = 缓存命中/未命中/居中裁剪决策与预取次序；失效 = 位图像素本身（产品接线侧
  * 用 @kit.ImageKit 的 image.Image 落）。
 */

const CACHE_BYTES: number = 6 * 1024 * 1024;

/** 平台替身：解码 + 居中裁方。product 接线侧实现；null = 解码失败（首字符占位兜底）。 */
export interface AvatarDecoderPort {
  /** 解码 uri（http/content/file）为位图句柄；失败 null。 */
  decode(uri: string): string | null;
  /** 居中裁正方形（不缩放不裁形状）。 */
  centerSquareCrop(handle: string): string;
  /** 位图句柄的近似字节占用（LRU 记账用）。 */
  sizeOf(handle: string): number;
}

/** LRU 条目。 */
class CacheEntry {
  handle: string = '';
  bytes: number = 0;
  constructor(handle: string, bytes: number) { this.handle = handle; this.bytes = bytes; }
}

export class CastAvatarCache {
  private readonly decoder: AvatarDecoderPort;
  private readonly cache: Map<string, CacheEntry> = new Map();
  /** 插入序（LRU 淘汰用：Map 迭代序即插入序，命中后重插即移到最新）。 */
  private order: string[] = [];

  constructor(decoder: AvatarDecoderPort) {
    this.decoder = decoder;
  }

  /** 上游 cached(uri)：绘制层同步读；未命中 null。 */
  cached(uri: string): string | null {
    if (uri === '') return null;
    const entry = this.cache.get(uri);
    return entry !== undefined ? entry.handle : null;
  }

  /** 上游 load(uri)：加载并缓存方形头像；失败返回 null（首字符占位兜底）。 */
  async load(uri: string): Promise<string | null> {
    if (uri === '') return null;
    const hit = this.cached(uri);
    if (hit !== null) {
      this.touch(uri);
      return hit;
    }
    try {
      const decoded = this.decoder.decode(uri);
      if (decoded === null) return null;
      const square = this.decoder.centerSquareCrop(decoded);
      this.put(uri, square);
      return square;
    } catch (error) {
      Logger.debug('CastAvatarCache.load failed: ' + (error as Error).message);
      return null;
    }
  }

  /** 上游 cache.put(uri, square) 的 LRU 语义：put 后超 6MB 从最旧开始淘汰。 */
  private put(uri: string, handle: string): void {
    const bytes = this.decoder.sizeOf(handle);
    this.cache.set(uri, new CacheEntry(handle, bytes));
    this.touch(uri);
    let totalBytes = 0;
    for (const entry of this.cache.values()) { totalBytes += entry.bytes; }
    while (totalBytes > CACHE_BYTES && this.order.length > 1) {
      const oldest = this.order[0];
      const evicted = this.cache.get(oldest);
      if (evicted !== undefined) { totalBytes -= evicted.bytes; }
      this.cache.delete(oldest);
      this.order.shift();
    }
  }

  /** 上游 LruCache 的内部 LRU 序：put 新条目或命中旧条目都移到最新。 */
  private touch(uri: string): void {
    const i = this.order.indexOf(uri);
    if (i >= 0) {
      this.order.splice(i, 1);
    }
    this.order.push(uri);
  }
}