import { HosColors, HosRadius, HosType } from '../../../../theme/HosTokens';

/**
 * 详情屏 HDS 壳的令牌过渡层（issue #172 UI 重设计 W2-D）。
 *
 * 口径（issue #172 用户裁决 4）：HDS 组件自带样式优先；sys.* 键集合在 26.0.1 实测定死前，
 * 由 HosTokens 现值先行过渡，映射定死后在同 Goal 内替换收口。本文件是 HosTokens 的
 * 别名视图，不是第二套令牌：每项标注 HosTokens 出处，新增取值先落 HosTokens 再来这里。
 */
export class DetailTheme {
  /** 页面底 —— HosColors.background（app.color.page_background，深色走 dark 目录） */
  static readonly bg: ResourceColor = HosColors.background;
  /** 卡片/元信息块底 —— HosColors.surface（sys.color.ohos_id_color_card_bg） */
  static readonly card: ResourceColor = HosColors.surface;
  /** 主文字 —— HosColors.textPrimary */
  static readonly text: ResourceColor = HosColors.textPrimary;
  /** 次文字 —— HosColors.textSecondary */
  static readonly subText: ResourceColor = HosColors.textSecondary;
  /** 强调色（进度/动作文字） —— HosColors.emphasize（app.color.accent，设备实测修正值） */
  static readonly accent: ResourceColor = HosColors.emphasize;
  /** 警示（删除按钮/本地文件缺失） —— HosColors.warning */
  static readonly danger: ResourceColor = HosColors.warning;
  /** 分隔线 —— HosColors.separator */
  static readonly separator: ResourceColor = HosColors.separator;
  /** 页内浮层遮罩 —— HosColors.maskRegular */
  static readonly mask: ResourceColor = HosColors.maskRegular;

  /** 头部块/元信息卡圆角 —— HosRadius.lg（16vp） */
  static readonly cardRadius: number = HosRadius.lg;
  /** 浮层卡圆角 —— HosRadius.dialog（sys.float，24vp） */
  static readonly overlayRadius: Resource = HosRadius.dialog;

  /** 面板/浮层标题 —— HosType.title4（18fp） */
  static get sheetTitle(): number {
    return HosType.title4;
  }
  /** 头部书名 —— HosType.title3（20fp） */
  static get headTitle(): number {
    return HosType.title3;
  }
  /** 头部次行 —— HosType.body2（14fp） */
  static get headSub(): number {
    return HosType.body2;
  }
  /** 元信息行标题 —— HosType.body2 */
  static get rowTitle(): number {
    return HosType.body2;
  }
  /** 元信息行值/说明 —— HosType.caption（10fp） */
  static get rowCaption(): number {
    return HosType.caption;
  }
}
