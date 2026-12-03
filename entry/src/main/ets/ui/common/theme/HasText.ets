/**
 * ResourceStr 判空 —— ui/common 的唯一实现（2026-12-03 从 ui/widget/WidgetText.ets:16-21 迁入）。
 *
 * 为什么要搬：kit 组件原先反向依赖旧组件层（ui/common/settings → ui/widget/WidgetText），
 * 层级是反的。搬过来后依赖方向变成 ui/widget → ui/common，旧调用点一个字都不用改（WidgetText 只做转发）。
 *
 * 语义（与搬迁前逐字一致）：字符串看长度；Resource 一律视为有内容（拿不到 id 对应文案，不做解析）。
 * 注意：Resource 恒真 —— 所以「可选说明文字」不能用 $r('') 之类的空资源来占位，要传空串或干脆不传。
 */
export function hasText(value: ResourceStr): boolean {
  if (typeof value === 'string') {
    return value.length > 0;
  }
  return true;
}
