import { ReadTheme } from '../../common/Constants';
import { HosColors, HosFontPx, HosFontScale, HosRadius, HosSizes } from '../theme/HosTokens';

/**
 * 组件库设计令牌 —— **HosTokens 的适配层**（不是第二套令牌）。
 *
 * 上游：ui/theme/（LegadoTheme.colorScheme / typography / shape）
 *
 * 历史：本文件原来自带一套 hex（#F5F5F3 / #C0633F / #D33A3A…）并按 AppStorage 'readTheme'
 * 分 LIGHT/DARK/EYE 三档。审计（docs/ui-theme-audit.md，2026-12-01）判定这是「第三套并行令牌」：
 * 页面侧不读它、它不读系统色、深色靠手写 hex 硬撑。
 *
 * 现在：取值一律委托 `ui/theme/HosTokens`（HosColors/HosType/HosRadius/HosSizes），
 *   - LIGHT/DARK 两档**删除手写 hex**，直接给系统资源：同一资源 id 在 dark 分区被覆盖，
 *     所以系统切深色时组件自动跟随，不需要 ReadTheme.DARK 分支；
 *   - EYE 护眼档系统色板没有对应值（显式例外），仍给绿色常量，见 `of()`；
 *   - 类型从 `string` 放宽为 `ResourceColor`（`Resource | string | number | Color`）：
 *     系统令牌是 Resource，写死 hex 是 string，两者都必须能被 `.backgroundColor()/.fontColor()` 接受。
 *   - WidgetTypography / WidgetMetrics 保留 number：组件里有 `size / 2`（Buttons.ets 圆形按钮）与
 *     `fontSize() * 1.5`（AppText 行高）这类算术语，Resource 不能参与运算；
 *     数值 = HosTokens 对应令牌 base 分区的数值镜像，逐条注释标注对应令牌。
 *
 * 上游对应关系：
 *   colorScheme.background      → background   = sys.color.ohos_id_color_background
 *   colorScheme.surface         → surface      = sys.color.ohos_id_color_card_bg
 *   colorScheme.surfaceContainerLow → surfaceLow = sys.color.ohos_id_color_sub_background
 *   colorScheme.onSurface       → text         = sys.color.ohos_id_color_text_primary
 *   colorScheme.onSurfaceVariant→ subText      = sys.color.ohos_id_color_text_secondary
 *   colorScheme.primary         → accent       = sys.color.ohos_id_color_emphasize
 *   colorScheme.outlineVariant  → outline      = sys.color.ohos_id_color_list_separator
 *   colorScheme.error           → danger       = sys.color.ohos_id_color_warning（SDK 的 warning 才是红）
 */
export class WidgetColors {
  background: ResourceColor = HosColors.background;
  surface: ResourceColor = HosColors.surface;
  surfaceLow: ResourceColor = HosColors.surfaceContainerLow;
  text: ResourceColor = HosColors.textPrimary;
  subText: ResourceColor = HosColors.textSecondary;
  accent: ResourceColor = HosColors.emphasize;
  outline: ResourceColor = HosColors.separator;
  danger: ResourceColor = HosColors.warning;

  static of(theme: number): WidgetColors {
    const colors: WidgetColors = new WidgetColors();
    if (theme === ReadTheme.EYE) {
      // 显式例外：系统色板没有「护眼」档，绿色底/绿色字是本端自有语义，不接系统令牌。
      colors.background = '#CCE8CF';
      colors.surface = '#DBEFDE';
      colors.surfaceLow = '#C9E3CC';
      colors.text = '#2B3A2B';
      colors.subText = '#5F6E5F';
      colors.accent = '#4C7A4C';
      colors.outline = '#B6CFB9';
      colors.danger = '#B23A3A';
    }
    // LIGHT/DARK 不再分支：系统资源自带 dark 分区，跟随系统深浅色。
    return colors;
  }
}

/**
 * 上游 LegadoTheme.typography 的最小集（单位 sp→number fp）。
 * 数值 = HosFontPx 基准值 × HosFontScale 当前倍数（与 HosType 同一个乘算层，不另存一份基准）：
 *   titleLarge 24 = headline7 / titleMedium 18 = headline9 / titleSmall 16 = sub_title2
 *   bodyLarge 16 = body1 / bodyMedium 14 = body2 / bodySmall 12 = body3
 *   labelLarge 14 = sub_title3 / labelMedium 12 = body3 / labelSmall 10 = caption1
 * 用 getter：应用内「字体大小」改倍数后，组件重绘即取到新值（static readonly 会在类初始化时冻住 1.0）。
 */
export class WidgetTypography {
  static get bodyLarge(): number {
    return HosFontScale.px(HosFontPx.body1);
  }
  static get bodyMedium(): number {
    return HosFontScale.px(HosFontPx.body2);
  }
  static get bodySmall(): number {
    return HosFontScale.px(HosFontPx.body3);
  }
  static get titleLarge(): number {
    return HosFontScale.px(HosFontPx.title2);
  }
  static get titleMedium(): number {
    return HosFontScale.px(HosFontPx.title4);
  }
  static get titleSmall(): number {
    return HosFontScale.px(HosFontPx.subtitle1);
  }
  static get labelLarge(): number {
    return HosFontScale.px(HosFontPx.subtitle2);
  }
  static get labelMedium(): number {
    return HosFontScale.px(HosFontPx.body3);
  }
  static get labelSmall(): number {
    return HosFontScale.px(HosFontPx.caption);
  }
}

/**
 * 上游 shape / 尺寸令牌。数值镜像对应系统令牌（base 分区），保留 number 以便组件内做除法/减法。
 *   cardRadius 24 = sys.float.ohos_id_corner_radius_card
 *   itemRadius 12 = sys.float.ohos_id_corner_radius_grid
 *   sheetRadius 24 = sys.float.ohos_id_corner_radius_dialog
 *   topBarHeight 56 = sys.float.ohos_id_navigation_bar_height
 *   smallButtonSize 32 / mediumButtonHeight 40 见 HDS §2.3 触控热区
 */
export class WidgetMetrics {
  /** 上游 MiuixCardDefaults.CornerRadius 与 SplicedColumnGroup 的 16.dp（本端改卡片 24vp） */
  static readonly cardRadius: number = 24;
  static readonly itemRadius: number = 12;
  static readonly sheetRadius: number = 24;
  /** 上游 TopBar 高度（详情页等页面统一 52 → 本端按系统导航栏 56vp） */
  static readonly topBarHeight: number = HosSizes.topBarHeight;
  static readonly smallButtonSize: number = HosSizes.smallButton;
  static readonly mediumButtonHeight: number = HosSizes.mediumButton;
  static readonly sheetHeaderHeight: number = 56;
}

/** 卡片/弹层阴影（系统 md 档）。组件直接 `.shadow(WidgetShadow.card)`。 */
export class WidgetShadow {
  static readonly card: ShadowOptions = { radius: 20, color: $r('sys.color.ohos_id_shadow_default_md'), offsetX: 0, offsetY: 2 };
  static readonly sheet: ShadowOptions = { radius: 30, color: $r('sys.color.ohos_id_shadow_default_md'), offsetX: 0, offsetY: -2 };
}

/** 供需要 Resource 形态圆角的调用方使用（HosRadius 的语义别名，避免组件层再写 $r 字面量）。 */
export class WidgetRadius {
  static readonly card: Resource = HosRadius.card;
  static readonly button: Resource = HosRadius.button;
  static readonly dialog: Resource = HosRadius.dialog;
}
