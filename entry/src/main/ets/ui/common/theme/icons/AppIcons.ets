/**
 * AppIcons —— 图标语义集（字符替身）。收敛来源：ui/widget/components/AppIcon.ets:16-37（20 个字符常量）。
 *
 * 为什么仍是字符（2026-12-03 实测）：
 *   系统 SymbolGlyph 需要 sys.symbol.* 资源名，而 SDK 26.0.0 的 sysResource.js 里 symbol: 表
 *   没有可读名字清单（只命中 search_symbol_icon_* 与 female_symbols 等零星条目），无法静态核对
 *   「sys.symbol.chevron_left 是否存在」——写错名字直接编译不过。既有约定是「用字符代替 Material
 *   Symbols」（ui/config/components/SettingItems.ets 文件头差异 6），本轮沿用；换 Resource 单独立项。
 *
 * 使用约束（裁③）：
 *   页面不许再写字面量 '‹' / '⌕' / '⌄' / '›' / '✕'，一律 AppIcons.XXX + HosIcon。
 *   门禁 M2（backCharBars）守 Text('‹') 的出现数，白名单为空（AppBar 也不写字符，它调 HosIcon）。
 */
export class AppIcons {
  /** 返回 */
  static readonly BACK: string = '‹';
  /** 前进 / 行尾箭头 */
  static readonly FORWARD: string = '›';
  /** 关闭 / 清空 */
  static readonly CLOSE: string = '✕';
  /** 更多 */
  static readonly MORE: string = '⋯';
  /** 搜索 */
  static readonly SEARCH: string = '⌕';
  /** 设置 */
  static readonly SETTINGS: string = '⚙';
  /** 新增 */
  static readonly ADD: string = '＋';
  /** 删除 / 减 */
  static readonly REMOVE: string = '−';
  /** 勾选 */
  static readonly CHECK: string = '✓';
  /** 编辑 */
  static readonly EDIT: string = '✎';
  /** 展开指示 */
  static readonly CHEVRON_DOWN: string = '⌄';
  /** 收起指示 */
  static readonly CHEVRON_UP: string = '⌃';
  /** 刷新 */
  static readonly REFRESH: string = '↻';
  /** 信息 */
  static readonly INFO: string = 'ⓘ';
  /** 播放 */
  static readonly PLAY: string = '▶';
  /** 暂停 */
  static readonly PAUSE: string = '⏸';
  /** 收藏 */
  static readonly STAR: string = '★';
  /** 取消收藏 */
  static readonly STAR_OUTLINE: string = '☆';
  /** 复制 */
  static readonly COPY: string = '⧉';
}
