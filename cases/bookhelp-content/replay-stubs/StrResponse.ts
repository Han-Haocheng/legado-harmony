// [case-glue] 边界替身：StrResponse 类型占位（BookHelp 只作为类型标注，运行时用 AnalyzeUrl 返回的对象）。
export class StrResponse {
  readonly raw: any;
  constructor(raw: any) {
    this.raw = raw;
  }
}
