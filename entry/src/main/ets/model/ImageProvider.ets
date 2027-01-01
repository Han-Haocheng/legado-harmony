// 上游 app/src/main/java/io/legado/app/model/ImageProvider.kt（257 行）1:1 转写（M-3 / #664）。
//
// 结构：上游 `object ImageProvider` + 嵌套 `class BitmapLruCache : LruCache<String, Bitmap>`。
// ArkTS 没有 object：上游的 object 静态面写成 ImageProvider 的 static 方法/静态字段；
// BitmapLruCache 提为顶层 export class（访问序 LRU 替身，见下）。
//
// 平台替身（B 档，登记见 cases/model-m3-localbook/README.md 与 PR 正文）：
//   1) android.graphics.Bitmap -> 本文件 `Bitmap`（width/height/byteCount/isRecycled 数据面替身；
//      像素与编解码在 ImageBitmapPort 后的平台实现）。android.util.Size -> 本文件 `Size`。
//   2) androidx.collection.LruCache -> 本文件 `BitmapLruCache`：Map 访问序 + 容量淘汰 +
//      putCount/createCount/evictionCount/removeCount 计数（BitmapLruCache 覆写 entryRemoved 的
//      「!evicted 才 removeCount++」语义保留在 put 替换 / remove 路径）。
//   3) BitmapFactory.decodeResource / decodeFile(Options inJustDecodeBounds) / decodeFile(path,w,h)、
//      BitmapUtils.decodeBitmap、SvgUtils.getSize/createBitmap -> ImageBitmapPort（平台实现接 @kit.ImageKit）。
//   4) ParagraphBubbleRenderer（M-5 未落）-> ParagraphBubblePort；未注入时 isBubbleSrc 恒 false（不伪造气泡）。
//   5) BookHelp.getImage/isImageExist/saveImage/refreshImageCopies + File.exists/isFile/delete/写盘 +
//      toast/putDebug -> ImageFilePort；EpubFile.getImage（既有 EpubFile.ets 是目录算法切片，未含 getImage）
//      -> ImageFilePort.epubGetImage。
//   6) Koin GlobalContext 的 DownloadCacheSettingsGateway / OtherSettingsGateway -> ImageSettingsPort
//      （bitmapCacheSize / replaceEnableDefault 两个读口；默认 50 与上游越界兜底同值）。
//   7) kotlinx.coroutines withContext(IO) -> async/Promise；File -> string 路径。
//   8) 端口未注入时显式抛错（fail-closed），不伪造位图/文件行为。
import { Book } from '../data/entities/Book';
import { BookSource } from '../data/entities/BookSource';
import { PdfFile } from './localBook/PdfFile';
import { MobiFile } from './localBook/MobiFile';
import { kotlinIsBlank } from './localBook/LocalBookSemanticHtml';

/** 上游 android.util.Size 的替身（width/height 两个只读字段） */
export class Size {
  readonly width: number;
  readonly height: number;

  constructor(width: number, height: number) {
    this.width = width;
    this.height = height;
  }
}

/** 上游 android.graphics.Bitmap 的数据面替身（像素/编解码在 ImageBitmapPort 后的平台实现） */
export class Bitmap {
  readonly width: number;
  readonly height: number;
  readonly byteCount: number;
  isRecycled: boolean;

  constructor(width: number, height: number, byteCount: number = width * height * 4, isRecycled: boolean = false) {
    this.width = width;
    this.height = height;
    this.byteCount = byteCount;
    this.isRecycled = isRecycled;
  }
}

/** 平台图像能力端口（BitmapFactory / BitmapUtils / SvgUtils 的鸿蒙侧实现注入点） */
export interface ImageBitmapPort {
  decodeResourceErrorBitmap(): Bitmap;
  /** 等价 BitmapFactory.Options{inJustDecodeBounds=true} + decodeFile：读宽高；失败返回 null */
  decodeFileBounds(path: string): Size | null;
  decodeBitmap(path: string, width: number, height: number | null): Bitmap | null;
  svgGetSize(path: string): Size | null;
  svgCreateBitmap(path: string, width: number, height: number | null): Bitmap | null;
}

/** 段评气泡能力端口（上游 ParagraphBubbleRenderer，M-5 未落） */
export interface ParagraphBubblePort {
  isBubbleSrc(src: string): boolean;
  getSize(src: string): Size;
  cacheKey(src: string, width: number, height: number | null): string;
  render(src: string, width: number, height: number | null): Bitmap;
}

/** 文件/图片缓存与通知端口（BookHelp 图片面 + File 操作 + toast/putDebug） */
export interface ImageFilePort {
  /** 上游 BookHelp.getImage(book, src) 的 File -> 本端路径 string */
  getImagePath(book: Book, src: string): string;
  isImageExist(book: Book, src: string): boolean;
  saveImage(bookSource: BookSource | null, book: Book, src: string): Promise<void>;
  refreshImageCopies(bookSource: BookSource | null, book: Book, src: string): Promise<string[]>;
  /** 既有 EpubFile.ets 未含 getImage：EPUB 图片字节走端口（待 epub 图片链落地接线） */
  epubGetImage(book: Book, src: string): Promise<Uint8Array | null>;
  exists(path: string): boolean;
  isFile(path: string): boolean;
  delete(path: string): void;
  writeBytes(path: string, bytes: Uint8Array): boolean;
  toastEmptyImageUrl(): void;
  putDebug(message: string): void;
}

/** 设置读口（上游 DownloadCacheSettingsGateway / OtherSettingsGateway 两跳） */
export interface ImageSettingsPort {
  bitmapCacheSize(): number;
  replaceEnableDefault(): boolean;
}

/** 上游 BitmapLruCache : LruCache<String, Bitmap>（访问序 LRU + 容量淘汰 + 计数） */
export class BitmapLruCache {
  private readonly map: Map<string, Bitmap> = new Map<string, Bitmap>();
  private maxSizeValue: number;
  private sizeValue: number = 0;
  private putCountValue: number = 0;
  private createCountValue: number = 0;
  private evictionCountValue: number = 0;
  private removeCountValue: number = 0;

  constructor(maxSize: number) {
    this.maxSizeValue = maxSize;
  }

  /** 上游 `val count get() = putCount() + createCount() - evictionCount() - removeCount` */
  get count(): number {
    return this.putCountValue + this.createCountValue - this.evictionCountValue - this.removeCountValue;
  }

  maxSize(): number {
    return this.maxSizeValue;
  }

  size(): number {
    return this.sizeValue;
  }

  putCount(): number {
    return this.putCountValue;
  }

  createCount(): number {
    return this.createCountValue;
  }

  evictionCount(): number {
    return this.evictionCountValue;
  }

  /** 上游 `override fun sizeOf(key, value) = value.byteCount` */
  sizeOf(_key: string, value: Bitmap): number {
    return value.byteCount;
  }

  resize(maxSize: number): void {
    this.maxSizeValue = maxSize;
    this.trimToSize(maxSize);
  }

  get(key: string): Bitmap | null {
    const value: Bitmap | undefined = this.map.get(key);
    if (value === undefined) {
      return null;
    }
    this.map.delete(key);
    this.map.set(key, value);
    return value;
  }

  put(key: string, value: Bitmap): Bitmap | null {
    const previous: Bitmap | undefined = this.map.get(key);
    if (previous !== undefined) {
      this.sizeValue -= this.safeSizeOf(key, previous);
      // 上游 put 命中旧值 -> entryRemoved(false, key, previous, value) -> removeCount++
      this.removeCountValue += 1;
    } else {
      this.putCountValue += 1;
    }
    this.map.delete(key);
    this.map.set(key, value);
    this.sizeValue += this.safeSizeOf(key, value);
    this.trimToSize(this.maxSizeValue);
    return previous === undefined ? null : previous;
  }

  remove(key: string): Bitmap | null {
    const previous: Bitmap | undefined = this.map.get(key);
    if (previous !== undefined) {
      this.map.delete(key);
      this.sizeValue -= this.safeSizeOf(key, previous);
      this.removeCountValue += 1;
      return previous;
    }
    return null;
  }

  evictAll(): void {
    this.trimToSize(-1);
  }

  /** 上游 snapshot().keys（refreshImage 用来清掉气泡前缀缓存） */
  snapshotKeys(): string[] {
    return Array.from(this.map.keys());
  }

  private safeSizeOf(key: string, value: Bitmap): number {
    const result: number = this.sizeOf(key, value);
    if (result < 0) {
      throw new Error('Negative size: ' + key + '=' + value.toString());
    }
    return result;
  }

  private trimToSize(maxSize: number): void {
    while (this.sizeValue > maxSize && this.map.size > 0) {
      const oldest: string | undefined = this.firstKey();
      if (oldest === undefined) {
        break;
      }
      const value: Bitmap | undefined = this.map.get(oldest);
      this.map.delete(oldest);
      if (value !== undefined) {
        this.sizeValue -= this.safeSizeOf(oldest, value);
      }
      this.evictionCountValue += 1;
    }
  }

  private firstKey(): string | undefined {
    for (const key of this.map.keys()) {
      return key;
    }
    return undefined;
  }
}

const M: number = 1024 * 1024;
const DEFAULT_CACHE_SIZE_MB: number = 50;

export class ImageProvider {
  private static bitmapPort: ImageBitmapPort | null = null;
  private static bubblePort: ParagraphBubblePort | null = null;
  private static filePort: ImageFilePort | null = null;
  private static settingsPort: ImageSettingsPort | null = null;

  private static errorBitmapValue: Bitmap | null = null;
  private static bitmapLruCacheValue: BitmapLruCache | null = null;

  /** 平台端口注入（上游 Koin GlobalContext + appCtx 的组合根等价物；M-3 无产品消费者，装配由后续接线卡做） */
  static install(bitmapPort: ImageBitmapPort, bubblePort: ParagraphBubblePort,
    filePort: ImageFilePort, settingsPort: ImageSettingsPort): void {
    ImageProvider.bitmapPort = bitmapPort;
    ImageProvider.bubblePort = bubblePort;
    ImageProvider.filePort = filePort;
    ImageProvider.settingsPort = settingsPort;
    ImageProvider.errorBitmapValue = null;
    ImageProvider.bitmapLruCacheValue = null;
  }

  private static requireBitmapPort(): ImageBitmapPort {
    if (ImageProvider.bitmapPort === null) {
      throw new Error('ImageProvider: ImageBitmapPort 未注入（install 未调用）');
    }
    return ImageProvider.bitmapPort;
  }

  private static requireBubblePort(): ParagraphBubblePort {
    if (ImageProvider.bubblePort === null) {
      throw new Error('ImageProvider: ParagraphBubblePort 未注入（install 未调用）');
    }
    return ImageProvider.bubblePort;
  }

  private static requireFilePort(): ImageFilePort {
    if (ImageProvider.filePort === null) {
      throw new Error('ImageProvider: ImageFilePort 未注入（install 未调用）');
    }
    return ImageProvider.filePort;
  }

  private static requireSettingsPort(): ImageSettingsPort {
    if (ImageProvider.settingsPort === null) {
      throw new Error('ImageProvider: ImageSettingsPort 未注入（install 未调用）');
    }
    return ImageProvider.settingsPort;
  }

  /** 上游 `private val errorBitmap by lazy { BitmapFactory.decodeResource(...) }` */
  private static get errorBitmap(): Bitmap {
    if (ImageProvider.errorBitmapValue === null) {
      ImageProvider.errorBitmapValue = ImageProvider.requireBitmapPort().decodeResourceErrorBitmap();
    }
    return ImageProvider.errorBitmapValue;
  }

  /** Lets renderers keep the last good frame when a refreshed file cannot be decoded. */
  static isErrorBitmap(bitmap: Bitmap): boolean {
    return bitmap === ImageProvider.errorBitmap;
  }

  /** 上游 cacheSize = bitmapCacheSize.takeIf { it in 1..<2048 } * M ?: 50M */
  static get cacheSize(): number {
    const configured: number = ImageProvider.settingsPort === null
      ? DEFAULT_CACHE_SIZE_MB : ImageProvider.requireSettingsPort().bitmapCacheSize();
    if (configured >= 1 && configured < 2048) {
      return configured * M;
    }
    return DEFAULT_CACHE_SIZE_MB * M;
  }

  /** 上游 `val bitmapLruCache = BitmapLruCache()`（懒建：容量取首次访问时的 cacheSize） */
  static get bitmapLruCache(): BitmapLruCache {
    if (ImageProvider.bitmapLruCacheValue === null) {
      ImageProvider.bitmapLruCacheValue = new BitmapLruCache(ImageProvider.cacheSize);
    }
    return ImageProvider.bitmapLruCacheValue;
  }

  static put(key: string, bitmap: Bitmap): void {
    ImageProvider.ensureLruCacheSize(bitmap);
    ImageProvider.bitmapLruCache.put(key, bitmap);
  }

  static get(key: string): Bitmap | null {
    const bitmap: Bitmap | null = ImageProvider.bitmapLruCache.get(key);
    if (bitmap === null) {
      return null;
    }
    if (bitmap.isRecycled) {
      ImageProvider.bitmapLruCache.remove(key);
      return null;
    }
    return bitmap;
  }

  static remove(key: string): Bitmap | null {
    return ImageProvider.bitmapLruCache.remove(key);
  }

  private static getNotRecycled(key: string): Bitmap | null {
    const bitmap: Bitmap | null = ImageProvider.bitmapLruCache.get(key);
    if (bitmap === null) {
      return null;
    }
    if (bitmap.isRecycled) {
      ImageProvider.bitmapLruCache.remove(key);
      return null;
    }
    return bitmap;
  }

  private static ensureLruCacheSize(bitmap: Bitmap): void {
    const lruMaxSize: number = ImageProvider.bitmapLruCache.maxSize();
    const lruSize: number = ImageProvider.bitmapLruCache.size();
    const byteCount: number = bitmap.byteCount;
    let size: number;
    if (byteCount > lruMaxSize) {
      size = Math.min(256 * M, Math.floor(byteCount * 1.3));
    } else if (lruSize + byteCount > lruMaxSize && ImageProvider.bitmapLruCache.count < 5) {
      size = Math.min(256 * M, Math.floor(lruSize + byteCount * 1.3));
    } else {
      size = lruMaxSize;
    }
    if (size > lruMaxSize) {
      ImageProvider.bitmapLruCache.resize(size);
    }
  }

  /**
   * 缓存网络图片和epub图片
   */
  static async cacheImage(book: Book, src: string, bookSource: BookSource | null): Promise<string> {
    const filePort: ImageFilePort = ImageProvider.requireFilePort();
    const vFile: string = filePort.getImagePath(book, src);
    if (!filePort.isImageExist(book, src)) {
      let inputStream: Uint8Array | null = null;
      if (Book.isEpub(book)) {
        inputStream = await filePort.epubGetImage(book, src);
      } else if (Book.isPdf(book)) {
        inputStream = await PdfFile.getImage(book, src);
      } else if (Book.isMobi(book)) {
        inputStream = await MobiFile.getImage(book, src);
      } else {
        await filePort.saveImage(bookSource, book, src);
        inputStream = null;
      }
      if (inputStream !== null) {
        filePort.writeBytes(vFile, inputStream);
      }
    }
    return vFile;
  }

  /** 显式刷新必须绕过 URL 查找复用；每份已更新原图的位图都需要重新解码。 */
  static async refreshImage(book: Book, src: string, bookSource: BookSource | null): Promise<boolean> {
    const filePort: ImageFilePort = ImageProvider.requireFilePort();
    if (ImageProvider.requireBubblePort().isBubbleSrc(src)) {
      const prefix: string = src + '#';
      const keys: string[] = ImageProvider.bitmapLruCache.snapshotKeys();
      for (let i = 0; i < keys.length; i++) {
        if (keys[i].startsWith(prefix)) {
          ImageProvider.bitmapLruCache.remove(keys[i]);
        }
      }
      return true;
    }
    if (Book.isEpub(book) || Book.isPdf(book) || Book.isMobi(book)) {
      const file: string = filePort.getImagePath(book, src);
      ImageProvider.bitmapLruCache.remove(file);
      filePort.delete(file);
      await ImageProvider.cacheImage(book, src, bookSource);
      return filePort.isFile(file);
    } else {
      const refreshed: string[] = await filePort.refreshImageCopies(bookSource, book, src);
      for (let i = 0; i < refreshed.length; i++) {
        ImageProvider.bitmapLruCache.remove(refreshed[i]);
      }
      return refreshed.length > 0;
    }
  }

  /**
   * 获取图片宽度高度信息
   */
  static async getImageSize(book: Book, src: string, bookSource: BookSource | null): Promise<Size> {
    const bubblePort: ParagraphBubblePort = ImageProvider.requireBubblePort();
    const bitmapPort: ImageBitmapPort = ImageProvider.requireBitmapPort();
    const filePort: ImageFilePort = ImageProvider.requireFilePort();
    if (bubblePort.isBubbleSrc(src)) {
      return bubblePort.getSize(src);
    }
    const file: string = await ImageProvider.cacheImage(book, src, bookSource);
    const op: Size | null = bitmapPort.decodeFileBounds(file);
    const outWidth: number = op === null ? 0 : op.width;
    const outHeight: number = op === null ? 0 : op.height;
    if (outWidth < 1 && outHeight < 1) {
      const size: Size | null = bitmapPort.svgGetSize(file);
      if (size !== null) {
        return size;
      }
      filePort.putDebug('ImageProvider: ' + src + ' Unsupported image type');
      return new Size(ImageProvider.errorBitmap.width, ImageProvider.errorBitmap.height);
    }
    return new Size(outWidth, outHeight);
  }

  /**
   * 获取bitmap 使用LruCache缓存
   */
  static getImage(book: Book, src: string, width: number, height: number | null = null): Bitmap {
    const filePort: ImageFilePort = ImageProvider.requireFilePort();
    const bubblePort: ParagraphBubblePort = ImageProvider.requireBubblePort();
    const bitmapPort: ImageBitmapPort = ImageProvider.requireBitmapPort();
    const replaceEnableDefault: boolean = ImageProvider.requireSettingsPort().replaceEnableDefault();
    // src为空白时 可能被净化替换掉了 或者规则失效
    if (book.getUseReplaceRule(replaceEnableDefault) && kotlinIsBlank(src)) {
      book.setUseReplaceRule(false);
      filePort.toastEmptyImageUrl();
    }
    if (bubblePort.isBubbleSrc(src)) {
      const bubbleKey: string = bubblePort.cacheKey(src, width, height);
      const hit: Bitmap | null = ImageProvider.getNotRecycled(bubbleKey);
      if (hit !== null) {
        return hit;
      }
      let bubbleBitmap: Bitmap;
      try {
        bubbleBitmap = bubblePort.render(src, width, height);
      } catch (err) {
        return ImageProvider.errorBitmap;
      }
      ImageProvider.put(bubbleKey, bubbleBitmap);
      return bubbleBitmap;
    }
    const vFile: string = filePort.getImagePath(book, src);
    if (!filePort.exists(vFile)) {
      return ImageProvider.errorBitmap;
    }
    // epub文件提供图片链接是相对链接，同时阅读多个epub文件，缓存命中错误
    // bitmapLruCache的key同一改成缓存文件的路径
    const cacheBitmap: Bitmap | null = ImageProvider.getNotRecycled(vFile);
    if (cacheBitmap !== null) {
      return cacheBitmap;
    }
    try {
      let bitmap: Bitmap | null = bitmapPort.decodeBitmap(vFile, width, height);
      if (bitmap === null) {
        bitmap = bitmapPort.svgCreateBitmap(vFile, width, height);
      }
      if (bitmap === null) {
        throw new Error('error_decode_bitmap');
      }
      ImageProvider.put(vFile, bitmap);
      return bitmap;
    } catch (err) {
      // 错误图片占位,防止重复获取
      ImageProvider.put(vFile, ImageProvider.errorBitmap);
      return ImageProvider.errorBitmap;
    }
  }

  static async clear(): Promise<void> {
    ImageProvider.bitmapLruCache.evictAll();
  }
}
