import { hasText as hasSettingText } from '../theme/HasText';
import { AdaptivePadding } from '../../theme/AdaptivePadding';
import { HosColors, HosSizes, HosSpacing, HosStroke, HosType } from '../../theme/HosTokens';
import { ColorUtils } from '../theme/ColorUtils';
import { AppIcons } from '../theme/icons/AppIcons';
import { HosIcon } from '../theme/icons/HosIcon';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * ColorRow —— 色块设置行（替代 ui/book/readaloud/cast/CastCapsuleStyleScreen.ets:800-853 手拼的 StyleColorRow，54 行）。
 *
 * 布局照抄上游 StyleColorRow（L433-468）：文字在左、色块在右、已设色时最右一颗「✕」清空。
 * 点击范围 = 文字列 + 色块（不含 ✕），与上游「整行点开取色、点 ✕ 清空」的两条路径一致且互不冒泡。
 *
 * argb === 0 表示「跟随正文」：色块画成透明 + 细描边；此时不显示 ✕（上游同分支），
 * 「跟随正文颜色」这行文案由调用方放进 description（本屏 slotColor 判 0 时传 COLOR_FOLLOW）。
 *
 * 弹层不进 kit：胶囊样式屏的 CapsuleColorSheet 只服务本屏（裁⑥：kit 只收 >=2 处使用或跨屏通用的组件）。
 */
@Component
export struct ColorRow {
  @StorageProp('md3.revision') kitRevision: number = 0;
  /** 订阅应用内字号倍数：HosTokens 的 getter 读同一个 AppStorage 键，本字段只负责「值变了重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  /** 0 = 未设置 / 跟随正文 */
  @Prop argb: number = 0;
  /** 行 id 后缀：生成 setting.row.<rowKey> 与 setting.row.<rowKey>.clear */
  @Prop rowKey: string = '';
  @Prop rowEnabled: boolean = true;
  /** string：透传给 HosIcon.label（accessibilityText 只收 string） */
  @Prop clearLabel: string = '清除';
  onTap: () => void = () => {};
  onClear: () => void = () => {};

  private idOf(suffix: string): string {
    return this.rowKey.length > 0 ? 'setting.row.' + this.rowKey + suffix : '';
  }

  /** 色块颜色：#AARRGGBB 字符串（唯一实现走 ColorUtils.toHex）；0 用透明 + 细描边（判据「色块变为透明」） */
  private swatchColor(): ResourceColor {
    return this.argb === 0 ? HosColors.transparent : ColorUtils.toHex(this.argb);
  }

  build() {
    Row() {
      Column() {
        Text(this.title)
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .width('100%')
          .textAlign(TextAlign.Start)
        if (hasSettingText(this.description)) {
          Text(this.description)
            .fontSize(HosType.body3)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
            .width('100%')
            .textAlign(TextAlign.Start)
            .margin({ top: KitTheme.spacing.xs })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Row() {
        Row()
          .width(HosSizes.icon)
          .height(HosSizes.icon)
          .borderRadius(KitTheme.radius.sm)
          .backgroundColor(this.swatchColor())
          .border({ width: HosStroke.hairline, color: KitTheme.scheme(this.kitRevision).outlineVariant })
      }
      .width(HosSizes.icon)
      .height(HosSizes.touchTarget)
      .alignItems(VerticalAlign.Center)
      .justifyContent(FlexAlign.Center)

      if (this.argb !== 0) {
        Row() {
          HosIcon({ name: AppIcons.CLOSE, label: this.clearLabel, iconSize: HosType.body2, tint: KitTheme.scheme(this.kitRevision).onSurfaceVariant })
        }
        .width(HosSizes.touchTarget)
        .height(HosSizes.touchTarget)
        .alignItems(VerticalAlign.Center)
        .justifyContent(FlexAlign.Center)
        .accessibilityText(this.clearLabel)
        .onClick(() => {
          if (this.rowEnabled) {
            this.onClear();
          }
        })
        .id(this.idOf('.clear'))
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({
      left: AdaptivePadding.horizontalPadding(),
      right: AdaptivePadding.horizontalPadding(),
      top: HosSpacing.rowVertical,
      bottom: HosSpacing.rowVertical
    })
    .constraintSize({ minHeight: HosSizes.settingRowMinHeight })
    .accessibilityGroup(true)
    .id(this.idOf(''))
  }
}
