/**
 * 上游：app/src/main/java/io/legado/app/help/config/PackageSvgResourceResolver.kt（101 行）
 *
 * 包内 SVG 资源引用解析器（上游继承 com.caverock.androidsvg.SVGExternalFileResolver）：
 * resolveImage 经 PackageResourcePolicy 解析 image 资源（递归同文件守卫 + svg 走 SvgUtils.createBitmap、
 * 位图走 inSampleSize 二分降采样），resolveFont 先找包内字体文件、失败按 NORMAL/BOLD/ITALIC/BOLD_ITALIC
 * 回落 fallbackTypeface，再回落 Typeface.create(fontName.ifBlank{sans-serif}, style)；isFormatSupported
 * 只认 image/ 前缀（忽略大小写）。
 *
 * 平台替换（平台替身，档 4；登记见 docs/known-deviations.md「help 批 H3」）：
 *  - android.graphics.Bitmap / Typeface → 本文件数据面替身 SvgBitmap(width/height/tag) /
 *    SvgTypeface(family/style)；
 *  - SVGExternalFileResolver / BitmapFactory.decodeFile+Options / SvgUtils.createBitmap /
 *    Typeface.createFromFile → 可注入 `PackageSvgPlatformPort`（未注入时图片解码返回 null、字体文件不加载，
 *    纯描述符回落仍照上游执行）；
 *  - `file.canonicalPath`（符号链接规范化）→ 本文件 canonicalize 只做 '/' 段规范化（同 PackageResource.ets
 *    的既有口径）；
 *  - `ThreadLocal<HashSet<String>>` → 实例级 Set（产品单线程事件循环；失效范围：多线程并发解析共享同一守卫）；
 *  - `Typeface.create(preferred, style)` / `Typeface.create(name, style)` → 本地描述符（family + style），
 *    真实字体渲染由 ArkUI 文本侧负责。
 */
import { PackageResource, PackageResourcePolicy } from './PackageResource';

/** 上游 android.util.Size / BitmapFactory.Options bounds 的数据面 */
export class SvgSize {
  readonly width: number;
  readonly height: number;

  constructor(width: number, height: number) {
    this.width = width;
    this.height = height;
  }
}

/** 上游 android.graphics.Bitmap 的数据面替身（tag 仅供同形替身对拍可观察） */
export class SvgBitmap {
  readonly width: number;
  readonly height: number;
  readonly tag: string;

  constructor(width: number, height: number, tag: string) {
    this.width = width;
    this.height = height;
    this.tag = tag;
  }
}

/** 上游 android.graphics.Typeface 的数据面替身 */
export class SvgTypeface {
  readonly family: string;
  readonly style: number;

  constructor(family: string, style: number) {
    this.family = family;
    this.style = style;
  }
}

/** 上游 android.graphics.Typeface 样式常量 */
export class SvgTypefaceStyle {
  static readonly NORMAL: number = 0;
  static readonly BOLD: number = 1;
  static readonly ITALIC: number = 2;
  static readonly BOLD_ITALIC: number = 3;
}

/** 上游 BitmapFactory / SvgUtils / Typeface.createFromFile 的平台能力注入点 */
export interface PackageSvgPlatformPort {
  /** 上游 SvgUtils.createBitmap(input, targetWidth, targetHeight)（路径版） */
  svgCreateBitmap(path: string, width: number, height: number): SvgBitmap | null;
  /** 上游 BitmapFactory.Options{inJustDecodeBounds=true} + decodeFile(path, bounds) 读宽高 */
  decodeBounds(path: string): SvgSize | null;
  /** 上游 BitmapFactory.decodeFile(path, Options{inSampleSize=sampleSize}) */
  decodeRaster(path: string, sampleSize: number): SvgBitmap | null;
  /** 上游 Typeface.createFromFile(fontFile) */
  typefaceFromFile(path: string): SvgTypeface | null;
}

/** 上游 File.canonicalPath 的段规范化替身（'/' 分隔、去空段/./..） */
function canonicalize(path: string): string {
  const parts: string[] = path.replace(/\\/g, '/').split('/');
  const stack: string[] = [];
  for (let i: number = 0; i < parts.length; i++) {
    const part: string = parts[i];
    if (part.length === 0 || part === '.') {
      continue;
    }
    if (part === '..') {
      if (stack.length > 0) {
        stack.pop();
      }
      continue;
    }
    stack.push(part);
  }
  return '/' + stack.join('/');
}

function fileExtension(path: string): string {
  const slash: number = path.lastIndexOf('/');
  const name: string = slash < 0 ? path : path.substring(slash + 1);
  const dot: number = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot + 1);
}

export class PackageSvgResourceResolver {
  private static platformPort: PackageSvgPlatformPort | null = null;

  /** 平台能力注入点（BitmapFactory/SvgUtils/Typeface.createFromFile 替身） */
  static configurePlatformPort(port: PackageSvgPlatformPort | null): void {
    PackageSvgResourceResolver.platformPort = port;
  }

  private readonly root: string | null;
  private readonly resources: PackageResource[];
  private readonly targetWidth: number;
  private readonly targetHeight: number;
  private readonly fallbackTypeface: () => SvgTypeface | null;
  private readonly resolvingImages: Set<string> = new Set<string>();

  constructor(root: string | null, resources: PackageResource[], targetWidth: number, targetHeight: number,
    fallbackTypeface: () => SvgTypeface | null = (): SvgTypeface | null => null) {
    this.root = root;
    this.resources = resources;
    this.targetWidth = targetWidth;
    this.targetHeight = targetHeight;
    this.fallbackTypeface = fallbackTypeface;
  }

  /** 上游 override fun resolveImage(filename: String): Bitmap? */
  resolveImage(filename: string): SvgBitmap | null {
    const resourceRoot: string | null = this.root;
    if (resourceRoot === null) {
      return null;
    }
    let file: string | null = null;
    try {
      file = PackageResourcePolicy.resolve(resourceRoot, this.resources, filename,
        PackageResourcePolicy.TYPE_IMAGE);
    } catch (err) {
      file = null;
    }
    if (file === null) {
      return null;
    }
    const identity: string = canonicalize(file);
    if (this.resolvingImages.has(identity)) {
      return null;
    }
    this.resolvingImages.add(identity);
    try {
      const port: PackageSvgPlatformPort | null = PackageSvgResourceResolver.platformPort;
      if (port === null) {
        return null;
      }
      if (fileExtension(file).toLowerCase() === 'svg') {
        return port.svgCreateBitmap(file, this.targetWidth > 1 ? this.targetWidth : 1,
          this.targetHeight > 1 ? this.targetHeight : 1);
      }
      return this.decodeRaster(file);
    } finally {
      this.resolvingImages.delete(identity);
    }
  }

  /** 上游 private fun decodeRaster(file): Bitmap? */
  private decodeRaster(file: string): SvgBitmap | null {
    const port: PackageSvgPlatformPort | null = PackageSvgResourceResolver.platformPort;
    if (port === null) {
      return null;
    }
    const bounds: SvgSize | null = port.decodeBounds(file);
    if (bounds === null || bounds.width <= 0 || bounds.height <= 0) {
      return null;
    }
    const width: number = this.targetWidth > 1 ? this.targetWidth : 1;
    const height: number = this.targetHeight > 1 ? this.targetHeight : 1;
    let sampleSize: number = 1;
    while (Math.floor(bounds.width / (sampleSize * 2)) >= width
      && Math.floor(bounds.height / (sampleSize * 2)) >= height) {
      sampleSize *= 2;
    }
    return port.decodeRaster(file, sampleSize);
  }

  /** 上游 override fun resolveFont(fontName, fontWeight, fontStyle): Typeface? */
  resolveFont(fontName: string, fontWeight: number, fontStyle: string): SvgTypeface | null {
    let fontFile: string | null = null;
    const resourceRoot: string | null = this.root;
    if (resourceRoot !== null) {
      try {
        fontFile = PackageResourcePolicy.resolve(resourceRoot, this.resources, fontName,
          PackageResourcePolicy.TYPE_FONT);
      } catch (err) {
        fontFile = null;
      }
    }
    if (fontFile !== null) {
      const port: PackageSvgPlatformPort | null = PackageSvgResourceResolver.platformPort;
      if (port !== null) {
        let fromPackage: SvgTypeface | null = null;
        try {
          fromPackage = port.typefaceFromFile(fontFile);
        } catch (err) {
          fromPackage = null;
        }
        if (fromPackage !== null) {
          return fromPackage;
        }
      }
    }
    const bold: boolean = fontWeight >= 600;
    const styleLower: string = fontStyle.toLowerCase();
    const italic: boolean = styleLower.indexOf('italic') >= 0 || styleLower.indexOf('oblique') >= 0;
    let style: number = SvgTypefaceStyle.NORMAL;
    if (bold && italic) {
      style = SvgTypefaceStyle.BOLD_ITALIC;
    } else if (bold) {
      style = SvgTypefaceStyle.BOLD;
    } else if (italic) {
      style = SvgTypefaceStyle.ITALIC;
    }
    let preferred: SvgTypeface | null = null;
    try {
      preferred = this.fallbackTypeface();
    } catch (err) {
      preferred = null;
    }
    if (preferred !== null) {
      return new SvgTypeface(preferred.family, style);
    }
    const name: string = fontName.trim().length === 0 ? 'sans-serif' : fontName;
    return new SvgTypeface(name, style);
  }

  /** 上游 override fun isFormatSupported(mimeType: String): Boolean */
  isFormatSupported(mimeType: string): boolean {
    return mimeType.toLowerCase().startsWith('image/');
  }
}