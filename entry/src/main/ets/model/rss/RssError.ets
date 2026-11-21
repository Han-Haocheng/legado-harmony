/**
 * RSS 链路的平台边界异常。
 *
 * 上游这块能力依赖 Android 专用的宿主对象（StrResponse / Rhino 可写 Java 对象），
 * 鸿蒙端当前没有等价物。按项目纪律「平台能力不可用时显式建模为 unsupported，不得用静默空实现
 * 伪造跨平台支持」：这里抛出可识别类型的错误，而不是假装成功。
 */
export class RssUnsupportedError extends Error {
  /** 触发的规则 / 能力名，便于上层统计与提示 */
  readonly feature: string;

  constructor(feature: string, message: string) {
    super(message);
    this.name = 'RssUnsupportedError';
    this.feature = feature;
  }
}
