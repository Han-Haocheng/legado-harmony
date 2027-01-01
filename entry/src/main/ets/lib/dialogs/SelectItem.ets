/**
 * SelectItem —— 上游 lib/dialogs/SelectItem.kt（13 行）1:1 落盘（#712，lib 批 A1）。
 *
 * 纯数据类：`title: String` / `value: T`（构造参数顺序 title, value）+ `toString()` 返回 `title`。
 * 上游 data class 由编译器生成的 equals/hashCode/copy/component1/component2 未在源码中显式声明；
 * 本端沿用 lib/mobi 既有口径（见 FdstHeader.ets 头注），只转写源码显式字段与 toString。
 * 本文件当前无产品 import 调用点（1:1 面待接线死码，见 cases/lib-a1-selectitem/README.md）。
 */
export class SelectItem<T> {
  readonly title: string;
  readonly value: T;

  constructor(title: string, value: T) {
    this.title = title;
    this.value = value;
  }

  toString(): string {
    return this.title;
  }
}
