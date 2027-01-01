// 转写自 modules/book/src/main/java/me/ag2s/epublib/domain/Manifest{,Item,ItemRef}Properties.java
// 闭包 3 文件 / 45 行 / stubs 0；逐项对应：接口 getName + 两个枚举的常量表与 getName。

/** Java IllegalArgumentException（valueOf 未命中用）。 */
export class IllegalArgumentException extends Error {
  public constructor(message: string) {
    super(message);
    this.name = "IllegalArgumentException";
  }
}

/** 接口 ManifestProperties：唯一声明 String getName()。 */
export interface ManifestProperties {
  getName(): string;
}

export class ManifestItemProperties implements ManifestProperties {
  public static readonly COVER_IMAGE = new ManifestItemProperties("COVER_IMAGE", "cover-image");
  public static readonly MATHML = new ManifestItemProperties("MATHML", "mathml");
  public static readonly NAV = new ManifestItemProperties("NAV", "nav");
  public static readonly REMOTE_RESOURCES = new ManifestItemProperties("REMOTE_RESOURCES", "remote-resources");
  public static readonly SCRIPTED = new ManifestItemProperties("SCRIPTED", "scripted");
  public static readonly SVG = new ManifestItemProperties("SVG", "svg");
  public static readonly SWITCH = new ManifestItemProperties("SWITCH", "switch");

  private static readonly ALL_VALUES: ManifestItemProperties[] = [
    ManifestItemProperties.COVER_IMAGE,
    ManifestItemProperties.MATHML,
    ManifestItemProperties.NAV,
    ManifestItemProperties.REMOTE_RESOURCES,
    ManifestItemProperties.SCRIPTED,
    ManifestItemProperties.SVG,
    ManifestItemProperties.SWITCH,
  ];

  public ordinal: number = 0;
  private readonly enumName: string;
  private readonly nameValue: string;

  private constructor(enumName: string, name: string) {
    this.enumName = enumName;
    this.nameValue = name;
  }

  public name(): string {
    return this.enumName;
  }

  public getName(): string {
    return this.nameValue;
  }

  public static values(): ManifestItemProperties[] {
    return ManifestItemProperties.ALL_VALUES.slice();
  }

// 声明序 ordinal（Java enum ordinal 语义：values() 下标）。
static {
  const vals = ManifestItemProperties.ALL_VALUES;
  for (let i = 0; i < vals.length; i++) { vals[i].ordinal = i; }
}

  public static valueOf(enumName: string): ManifestItemProperties {
    for (const v of ManifestItemProperties.ALL_VALUES) {
      if (v.name() === enumName) {
        return v;
      }
    }
    throw new IllegalArgumentException("No enum constant " + enumName);
  }
}

export class ManifestItemRefProperties implements ManifestProperties {
  public static readonly PAGE_SPREAD_LEFT = new ManifestItemRefProperties("PAGE_SPREAD_LEFT", "page-spread-left");
  public static readonly PAGE_SPREAD_RIGHT = new ManifestItemRefProperties("PAGE_SPREAD_RIGHT", "page-spread-right");

  private static readonly ALL_VALUES: ManifestItemRefProperties[] = [
    ManifestItemRefProperties.PAGE_SPREAD_LEFT,
    ManifestItemRefProperties.PAGE_SPREAD_RIGHT,
  ];

  public ordinal: number = 0;
  private readonly enumName: string;
  private readonly nameValue: string;

  private constructor(enumName: string, name: string) {
    this.enumName = enumName;
    this.nameValue = name;
  }

  public name(): string {
    return this.enumName;
  }

  public getName(): string {
    return this.nameValue;
  }

  public static values(): ManifestItemRefProperties[] {
    return ManifestItemRefProperties.ALL_VALUES.slice();
  }

static {
  const vals = ManifestItemRefProperties.ALL_VALUES;
  for (let i = 0; i < vals.length; i++) { vals[i].ordinal = i; }
}

  public static valueOf(enumName: string): ManifestItemRefProperties {
    for (const v of ManifestItemRefProperties.ALL_VALUES) {
      if (v.name() === enumName) {
        return v;
      }
    }
    throw new IllegalArgumentException("No enum constant " + enumName);
  }
}
