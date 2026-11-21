/**
 * 文案工具。组件库的文本入参一律用 ArkUI 的 ResourceStr（= string | Resource），
 * 这样调用方既能传普通字符串，也能直接传 $r('app.string.xxx')。
 *
 * 背景：agent-12 的字符串资源已全量落地（harmony/entry/src/main/resources/base/element/string.json，
 * 4,255 条，key 与上游 R.string.* 恒等映射）。组件库之前的 text 参数是 string 类型，
 * 传 $r(...) 会编译不过 —— 本轮统一改成 ResourceStr。
 *
 * 用法：
 *   @Prop title: ResourceStr = '';                  // 声明
 *   if (hasText(this.title)) { ... }                // 非空判断（Resource 视为非空）
 *   Text(this.title)                                // 直接渲染
 */

/** 是否有内容：字符串看长度，Resource 一律视为有内容 */
export function hasText(value: ResourceStr): boolean {
  if (typeof value === 'string') {
    return value.length > 0;
  }
  return true;
}

/** 无障碍文案：两段都是字符串时拼接，含 Resource 时只取主文案（Resource 无法拼接） */
export function combineText(primary: ResourceStr, secondary: ResourceStr): ResourceStr {
  if (typeof primary === 'string' && typeof secondary === 'string') {
    if (secondary.length === 0) {
      return primary;
    }
    return primary + ' ' + secondary;
  }
  return primary;
}

/**
 * 把 ResourceStr 解析成 string（语言切换时跟随当前语言）。
 *
 * 用在只收 string 的 ArkUI 属性上。注意 SDK 26 的 accessibilityText 同时有
 * string 与 Resource 两个重载（见 component/common.d.ts:22019 / 22087），
 * 传单个 Resource 可以直接传；但**拼接**（如 title + ' 已选中'）必须先把 Resource 解析成字符串。
 *
 * 解析失败（Context 拿不到 / 资源 id 不合法）时返回空串并打日志，不抛异常。
 */
export function resolve(ui: UIContext, value: ResourceStr): string {
  if (typeof value === 'string') {
    return value;
  }
  try {
    const host: Context | undefined = ui.getHostContext();
    if (host === undefined) {
      return '';
    }
    return host.resourceManager.getStringSync(value);
  } catch (err) {
    console.error('WidgetText.resolve failed: ' + (err as Error).message);
    return '';
  }
}

/**
 * 无障碍文案：两段都可能来自资源，先各自解析再拼接。
 * 用法：.accessibilityText(a11yText(this.getUIContext(), this.title, this.description))
 */
export function a11yText(ui: UIContext, primary: ResourceStr, secondary: ResourceStr = ''): string {
  const first: string = resolve(ui, primary);
  const second: string = resolve(ui, secondary);
  if (second.length === 0) {
    return first;
  }
  if (first.length === 0) {
    return second;
  }
  return first + ' ' + second;
}

/** 用普通字符串前缀拼一个 ResourceStr（例如菜单选中标记 '✓ '）：Resource 无法拼接，原样返回 */
export function prefixed(prefix: string, value: ResourceStr): ResourceStr {
  if (typeof value === 'string') {
    return prefix + value;
  }
  return value;
}
