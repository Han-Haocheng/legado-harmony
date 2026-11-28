// 转写自 modules/book/src/main/java/me/ag2s/epublib/domain/MediaTypes.java 与同目录 MediaType.java
// （闭包 3 文件 = MediaTypes.java / MediaType.java / util/StringUtil.java；includeLoc=480、coupledLoc=0、stub=0）。
// 三层判定（arkts-three-layer-spec §2）：Q1 无「画像素 / 算位置」→ 非第三层；Q2 定义类型表与值对象 = 数据 →
// 第一层（功能侧），常量名 / 类名 / 字段名 / 方法名逐字对齐上游；允许不同的只有内部实现（见 README「偏差与未转面」）。

/** util/StringUtil.isEmpty 逐行转写：null 与空串都算空。 */
export function isEmpty(text: string | null): boolean {
  return text === null || text.length === 0;
}

/**
 * util/StringUtil.endsWithIgnoreCase 逐行转写，判断顺序照抄上游。
 * 顺序是关键：先判 suffix 是否为空——所以 suffix="" 时 source 为 null 也返回 true。
 * MediaTypes.UNKNOWN 的扩展名正是 ""，于是 determineMediaType(null) 返回 UNKNOWN 而不是 null；
 * 上游 Javadoc 写「Null of no matching extension found」与实现不符，照抄实现（PIPELINE 硬性规则 7）。
 */
export function endsWithIgnoreCase(source: string | null, suffix: string | null): boolean {
  if (isEmpty(suffix)) {
    return true;
  }
  if (isEmpty(source)) {
    return false;
  }
  const sourceText: string = source === null ? "" : source;
  const suffixText: string = suffix === null ? "" : suffix;
  if (suffixText.length > sourceText.length) {
    return false;
  }
  return sourceText.slice(sourceText.length - suffixText.length).toLowerCase().endsWith(suffixText.toLowerCase());
}

/** Java String.hashCode()：h = 31h + char，32 位有符号。 */
export function javaStringHashCode(text: string): number {
  let hash: number = 0;
  for (let index: number = 0; index < text.length; index++) {
    hash = (Math.imul(31, hash) + text.charCodeAt(index)) | 0;
  }
  return hash;
}

/**
 * 与 java.lang.NullPointerException 对齐的异常载体：Java 侧抛的就是这个类、且没有自定义消息，
 * 所以消息为空串、类名写进 name（harness 侧按类名比对 "throws:NullPointerException"）。
 */
export class NullPointerException extends Error {
  constructor() {
    super("");
    this.name = "NullPointerException";
  }
}

/** 与 MediaType.java 逐项对应：name / defaultExtension / extensions + 5 个公开方法。 */
export class MediaType {
  private readonly name: string | null;
  private readonly defaultExtension: string;
  private readonly extensions: string[];

  /**
   * 上游有 3 个构造器（2 参 / String[] / Collection）；ArkTS 不支持重载，合并为一个：
   * 第 3 参缺省等价 2 参构造器（extensions = [defaultExtension]），传入数组则等价 String[] 构造器
   * （上游 Collection 构造器直接存引用、不复制）。
   */
  constructor(name: string | null, defaultExtension: string, extensions: string[] | null = null) {
    this.name = name;
    this.defaultExtension = defaultExtension;
    this.extensions = extensions === null ? [defaultExtension] : extensions;
  }

  public getName(): string | null {
    return this.name;
  }

  public getDefaultExtension(): string {
    return this.defaultExtension;
  }

  public getExtensions(): string[] {
    return this.extensions;
  }

  /** 上游 MediaType.hashCode()：name 为 null 时返回 0。 */
  public hashCode(): number {
    if (this.name === null) {
      return 0;
    }
    return javaStringHashCode(this.name);
  }

  /**
   * 上游 equals(Object)：非 MediaType 一律 false；同类型再比 name。
   * this.name 为 null 时上游 name.equals(...) 直接 NPE，照抄：抛 NullPointerException（同名类、空消息，
   * 与 Java 的 java.lang.NullPointerException 形态一致；见 README「偏差与未转面」）。
   */
  public equals(other: Object | null): boolean {
    if (!(other instanceof MediaType)) {
      return false;
    }
    const otherType: MediaType = other;
    if (this.name === null) {
      throw new NullPointerException();
    }
    return this.name === otherType.getName();
  }

  /** 上游 toString() 直接返回 name：name 为 null 时返回 null（不是字符串 "null"）。 */
  public toString(): string | null {
    return this.name;
  }
}

/** 与 MediaTypes.java 逐项对应：20 个常量 + mediaTypes 数组 + mediaTypesByName 映射 + 4 个静态方法。 */
export class MediaTypes {
  public static readonly XHTML: MediaType = new MediaType("application/xhtml+xml", ".xhtml", [".htm", ".html", ".xhtml"]);
  public static readonly EPUB: MediaType = new MediaType("application/epub+zip", ".epub");
  public static readonly NCX: MediaType = new MediaType("application/x-dtbncx+xml", ".ncx");
  public static readonly JAVASCRIPT: MediaType = new MediaType("text/javascript", ".js");
  public static readonly CSS: MediaType = new MediaType("text/css", ".css");
  public static readonly JPG: MediaType = new MediaType("image/jpeg", ".jpg", [".jpg", ".jpeg"]);
  public static readonly PNG: MediaType = new MediaType("image/png", ".png");
  public static readonly GIF: MediaType = new MediaType("image/gif", ".gif");
  public static readonly SVG: MediaType = new MediaType("image/svg+xml", ".svg");
  public static readonly WEBP: MediaType = new MediaType("image/webp", ".webp");
  public static readonly TTF: MediaType = new MediaType("application/x-truetype-font", ".ttf");
  public static readonly OPENTYPE: MediaType = new MediaType("application/vnd.ms-opentype", ".otf");
  public static readonly WOFF: MediaType = new MediaType("application/font-woff", ".woff");
  public static readonly MP3: MediaType = new MediaType("audio/mpeg", ".mp3");
  public static readonly OGG: MediaType = new MediaType("audio/ogg", ".ogg");
  public static readonly MP4: MediaType = new MediaType("video/mp4", ".mp4");
  public static readonly SMIL: MediaType = new MediaType("application/smil+xml", ".smil");
  public static readonly XPGT: MediaType = new MediaType("application/adobe-page-template+xml", ".xpgt");
  public static readonly PLS: MediaType = new MediaType("application/pls+xml", ".pls");
  public static readonly UNKNOWN: MediaType = new MediaType("application/octet-stream", "");

  /** 上游数组顺序 = 注册顺序；静态初始化块按此顺序把条目写进 LinkedHashMap。 */
  public static readonly mediaTypes: MediaType[] = [
    MediaTypes.XHTML, MediaTypes.EPUB, MediaTypes.JPG, MediaTypes.PNG, MediaTypes.GIF, MediaTypes.WEBP,
    MediaTypes.CSS, MediaTypes.SVG, MediaTypes.TTF, MediaTypes.NCX, MediaTypes.XPGT, MediaTypes.OPENTYPE,
    MediaTypes.WOFF, MediaTypes.SMIL, MediaTypes.PLS, MediaTypes.JAVASCRIPT, MediaTypes.MP3, MediaTypes.MP4,
    MediaTypes.OGG, MediaTypes.UNKNOWN,
  ];

  public static readonly mediaTypesByName: Map<string, MediaType> = MediaTypes.buildNameIndex();

  private static buildNameIndex(): Map<string, MediaType> {
    const index: Map<string, MediaType> = new Map<string, MediaType>();
    for (const mediaType of MediaTypes.mediaTypes) {
      const typeName: string | null = mediaType.getName();
      if (typeName !== null) {
        index.set(typeName, mediaType);
      }
    }
    return index;
  }

  public static isBitmapImage(mediaType: MediaType | null): boolean {
    return mediaType === MediaTypes.JPG || mediaType === MediaTypes.PNG
      || mediaType === MediaTypes.GIF || mediaType === MediaTypes.WEBP;
  }

  public static isImage(mediaType: MediaType | null): boolean {
    return mediaType === MediaTypes.JPG || mediaType === MediaTypes.PNG || mediaType === MediaTypes.GIF
      || mediaType === MediaTypes.SVG || mediaType === MediaTypes.WEBP;
  }

  /**
   * 扩展名 → 类型：首个命中即返回；非 null 的未命中输入会落到扩展名为 "" 的 UNKNOWN。
   * 内部实现差异：上游遍历 mediaTypesByName.values()，这里遍历 mediaTypes 数组——两者在本静态表下
   * 顺序与内容一致（README「偏差与未转面」登记）。
   */
  public static determineMediaType(filename: string | null): MediaType | null {
    for (const mediaType of MediaTypes.mediaTypes) {
      for (const extension of mediaType.getExtensions()) {
        if (endsWithIgnoreCase(filename, extension)) {
          return mediaType;
        }
      }
    }
    return null;
  }

  public static getMediaTypeByName(mediaTypeName: string | null): MediaType | null {
    if (mediaTypeName === null) {
      return null;
    }
    const found: MediaType | undefined = MediaTypes.mediaTypesByName.get(mediaTypeName);
    return found === undefined ? null : found;
  }
}
