// Kotlin 源: .refs/pag-exp/src/layout/ReaderColumnMode.kt
//
// Kotlin enum 带实例方法，这里用「类 + 静态实例」保持 ReaderColumnMode.SINGLE 的用法与
// .columnCount(...) 调用点不变（enum 不是可擦除语法，不能用它）。

export class ReaderColumnMode {
  static readonly SINGLE: ReaderColumnMode = new ReaderColumnMode("SINGLE");
  static readonly DOUBLE: ReaderColumnMode = new ReaderColumnMode("DOUBLE");
  static readonly LANDSCAPE: ReaderColumnMode = new ReaderColumnMode("LANDSCAPE");
  static readonly LANDSCAPE_OR_TABLET: ReaderColumnMode = new ReaderColumnMode("LANDSCAPE_OR_TABLET");

  readonly name: string;

  private constructor(name: string) {
    this.name = name;
  }

  columnCount(widthPx: number, heightPx: number, isTablet: boolean, isScroll: boolean): number {
    let double: boolean;
    if (this === ReaderColumnMode.SINGLE) {
      double = false;
    } else if (this === ReaderColumnMode.DOUBLE) {
      // Explicit double-page mode also applies to scroll, as in the View reader.
      double = true;
    } else if (this === ReaderColumnMode.LANDSCAPE) {
      double = widthPx > heightPx && !isScroll;
    } else {
      double = (widthPx > heightPx || isTablet) && !isScroll;
    }
    return double ? 2 : 1;
  }

  static fromPreference(value: string): ReaderColumnMode {
    if (value === "1") return ReaderColumnMode.DOUBLE;
    if (value === "2") return ReaderColumnMode.LANDSCAPE;
    if (value === "3") return ReaderColumnMode.LANDSCAPE_OR_TABLET;
    return ReaderColumnMode.SINGLE;
  }
}
