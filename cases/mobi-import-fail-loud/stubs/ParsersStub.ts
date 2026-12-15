// 解析器重放替身：ImportService 字段初始化 new 四个解析器、构造器里调两个静态 setCacheRoot。
// 拒识场景不触发任何解析。可证范围=可实例化 + setCacheRoot 可调；失效范围=各解析器真实解析行为。
export class BookParser {}
export class TxtBookParser {}
export class EpubBookParser {
  static setCacheRoot(_cacheDir: string): void {}
}
export class UmdBookParser {
  static setCacheRoot(_cacheDir: string): void {}
}
export class PdfBookParser {}
