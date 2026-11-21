import { ReadTheme } from '../../../common/Constants';
import { WidgetColors } from '../WidgetTheme';

/**
 * 图标。上游：ui/widget/components/icon/AppIcons.kt（47 个页面引用）+ icon/AppIcon.kt（41 个）
 *
 * 上游 AppIcons 是 ImageVector 常量表（Material Icons），AppIcon 负责 tint/尺寸/无障碍。
 * 鸿蒙侧没有 Material Icons 资源，本工程既有约定是「用字符代替 Material Symbols」
 * （见 ui/config/components/SettingItems.ets 的说明），所以这里给同一批图标的字符替身，
 * AppIcon 负责着色、尺寸与无障碍语义。
 *
 * 用法：AppIcon({ icon: AppIcons.SEARCH, contentDescription: '搜索' })
 * 等图标资源落地后：把 AppIcons 的常量换成 Resource（$r('app.media.xxx') 或 sys.symbol），
 * 组件签名不变（AppIcon 同时接收字符与资源两种来源时再加字段即可）。
 */
export class AppIcons {
  static readonly BACK: string = '‹';
  static readonly FORWARD: string = '›';
  static readonly CLOSE: string = '✕';
  static readonly MORE: string = '⋯';
  static readonly SEARCH: string = '⌕';
  static readonly SETTINGS: string = '⚙';
  static readonly ADD: string = '＋';
  static readonly REMOVE: string = '−';
  static readonly CHECK: string = '✓';
  static readonly EDIT: string = '✎';
  static readonly DELETE: string = '⌫';
  static readonly REFRESH: string = '↻';
  static readonly INFO: string = 'ⓘ';
  static readonly PLAY: string = '▶';
  static readonly PAUSE: string = '⏸';
  static readonly STAR: string = '★';
  static readonly STAR_OUTLINE: string = '☆';
  static readonly UP: string = '↑';
  static readonly DOWN: string = '↓';
  static readonly COPY: string = '⧉';
}

/** 上游 AppIcon：一个图标 + 无障碍描述 + 着色 + 尺寸 */
@Component
export struct AppIcon {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop icon: string = '';
  @Prop contentDescription: string = '';
  @Prop iconSize: number = 20;
  /** 空串表示跟随主题文字色（上游 Color.Unspecified） */
  @Prop tint: string = '';

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Text(this.icon)
      .fontSize(this.iconSize)
      .fontColor(this.tint.length > 0 ? this.tint : this.colors().text)
      .textAlign(TextAlign.Center)
      .accessibilityText(this.contentDescription)
  }
}
