import { image } from '@kit.ImageKit';
import { Logger } from '../common/Logger';

/** 已解码的正文图片：渲染用 PixelMap + 原始像素尺寸（分页用，解码目标尺寸会缩小，不能反推）。 */
export class ReaderLoadedImage {
  readonly pixelMap: image.PixelMap;
  readonly widthPx: number;
  readonly heightPx: number;

  constructor(pixelMap: image.PixelMap, widthPx: number, heightPx: number) {
    this.pixelMap = pixelMap;
    this.widthPx = widthPx;
    this.heightPx = heightPx;
  }
}

/**
 * 单章正文图片解码缓存上限。图片型 EPUB（每页一张图）通常一章 1 张，超限按最旧淘汰；
 * 被淘汰的 PixelMap **不调用 release()**：上一帧的 Image 节点可能还持有它，
 * 提前释放会拿到已释放对象。内存交给 GC，宁可多占一帧也不要崩。
 */
const CACHE_LIMIT: number = 6;

/**
 * 正文图片解码：EPUB 包内路径 → PixelMap。
 *
 * 为什么不在 EpubBookParser 里解码：解析器只负责取字节（ArrayBuffer），解码是渲染层能力
 * （ImageKit），放这里才能让解析器保持平台无关、可离线验证。
 *
 * 为什么用 PixelMap 而不是 Image('file://...')：字节来自 zip（解压目录），
 * 需求口径是「从 zip 读出 ArrayBuffer 再渲染」；Image 组件接受 PixelMap / ResourceStr，
 * 不接受 ArrayBuffer，所以 ArrayBuffer 必须先经 ImageKit 解码成 PixelMap。
 */
export class ReaderImageLoader {
  private cache: Map<string, ReaderLoadedImage> = new Map<string, ReaderLoadedImage>();
  /** 插入顺序，用于超限淘汰（Map 迭代顺序不可依赖，单独维护） */
  private order: string[] = [];

  /** 取已解码图片；未加载返回 null。 */
  get(source: string): ReaderLoadedImage | null {
    const hit: ReaderLoadedImage | undefined = this.cache.get(source);
    return hit !== undefined ? hit : null;
  }

  /**
   * 清空缓存（换章时调用）。只丢引用，不 release：节点可能还在上一帧渲染树里。
   */
  clear(): void {
    this.cache.clear();
    this.order = [];
  }

  /**
   * 解码一张正文图片。
   *
   * @param maxWidthPx / maxHeightPx 内容区上限（px）。按原图比例内接缩到上限内，不放大：
   *        desiredSize 会把图**拉伸**到给定尺寸，所以必须先自己算等比目标尺寸。
   * @returns 解码成功返回 PixelMap + 原始尺寸；格式不支持 / 数据损坏返回 null（调用方降级占位）。
   */
  async decode(
    source: string,
    bytes: ArrayBuffer,
    maxWidthPx: number,
    maxHeightPx: number
  ): Promise<ReaderLoadedImage | null> {
    let imageSource: image.ImageSource | null = null;
    try {
      imageSource = image.createImageSource(bytes);
      const info: image.ImageInfo = await imageSource.getImageInfo();
      const width: number = info.size.width;
      const height: number = info.size.height;
      if (width <= 0 || height <= 0) {
        Logger.warn('正文图片尺寸非法: ' + source);
        return null;
      }
      const scale: number = Math.min(Math.min(maxWidthPx / width, maxHeightPx / height), 1);
      const targetWidth: number = Math.max(Math.round(width * scale), 1);
      const targetHeight: number = Math.max(Math.round(height * scale), 1);
      const options: image.DecodingOptions = {
        desiredSize: { width: targetWidth, height: targetHeight }
      };
      const pixelMap: image.PixelMap = await imageSource.createPixelMap(options);
      const loaded = new ReaderLoadedImage(pixelMap, width, height);
      this.put(source, loaded);
      return loaded;
    } catch (err) {
      Logger.warn('正文图片解码失败: ' + source + ' ' + (err as Error).message);
      return null;
    } finally {
      if (imageSource !== null) {
        try {
          await imageSource.release();
        } catch (err) {
          Logger.warn('ImageSource 释放失败: ' + source);
        }
      }
    }
  }

  private put(source: string, loaded: ReaderLoadedImage): void {
    if (this.cache.has(source)) {
      this.cache.set(source, loaded);
      return;
    }
    if (this.order.length >= CACHE_LIMIT) {
      const oldest: string | undefined = this.order.shift();
      if (oldest !== undefined) {
        this.cache.delete(oldest);
      }
    }
    this.cache.set(source, loaded);
    this.order.push(source);
  }
}
