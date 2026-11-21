/**
 * 上游 help/http/RequestMethod.kt 逐行对应：
 *
 *   enum class RequestMethod { GET, POST, HEAD }
 *
 * ArkTS 支持 enum，但这里用「静态只读常量 + 同名类」表示：
 *  - 与 ArkTS 严格模式不冲突（arkts-no-obj-literals-as-types / unique-names 都不会被触发）；
 *  - 值仍是字符串常量，可直接喂给 HttpEngine 的 method 字段，等价于上游 name。
 * 判断一律用 === RequestMethod.POST，与上游 when(method) 分支一一对应。
 */
export class RequestMethod {
  static readonly GET: string = 'GET';
  static readonly POST: string = 'POST';
  static readonly HEAD: string = 'HEAD';

  /** 上游 method 只有这三个值（AnalyzeUrl 只认 POST/HEAD，其余按 GET） */
  static values(): string[] {
    return [RequestMethod.GET, RequestMethod.POST, RequestMethod.HEAD];
  }
}
