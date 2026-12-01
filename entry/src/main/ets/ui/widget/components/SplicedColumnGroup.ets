import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetMetrics, WidgetTypography } from '../WidgetTheme';
import { hasText } from '../WidgetText';
import { HosColors } from '../../theme/HosTokens';

/**
 * 分组容器。上游：ui/widget/components/SplicedColumnGroup.kt（30 个页面引用）
 *
 * 上游：可选的组标题 + 一张圆角卡片把若干设置项「拼接」成一组，组内项之间可插分隔线
 * （enableItemDivider），圆角 16dp，可被主题覆盖。ArkTS 版保留标题 + 圆角容器 + 内边距，
 * 分隔线由设置项自己（SettingItemDivider）决定，与上游「组内序号」机制等价但更直白
 * （ArkUI 的 @BuilderParam 拿不到子项序号，改成显式插线）。
 *
 * 用法：
 *   SplicedColumnGroup({ title: '规则', items: () => { ClickableSettingItem({...}); SettingItemDivider() } })
 */
@Component
export struct SplicedColumnGroup {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';
  @Prop showCard: boolean = true;
  onTap: () => void = () => {};
  @BuilderParam items: () => void = this.emptySlot;

  @Builder
  emptySlot() {
    Column()
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Column() {
      if (hasText(this.title)) {
        Text(this.title)
          .fontSize(WidgetTypography.labelMedium)
          .fontColor(this.colors().subText)
          .width('100%')
          .padding({ left: 16, right: 16, top: 12, bottom: 6 })
          .textAlign(TextAlign.Start)
      }
      Column() {
        this.items()
      }
      .width('100%')
      .backgroundColor(this.showCard ? this.colors().surface : HosColors.transparent)
      .borderRadius(this.showCard ? WidgetMetrics.cardRadius : 0)
    }
    .width('100%')
  }
}

/** 上游 divider/SettingItemDivider.kt：组内两项之间的细分隔线（不占满整行，左侧留白） */
@Component
export struct SettingItemDivider {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop leftPadding: number = 16;

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row() {
      Divider()
        .strokeWidth(0.5)
        .color(this.colors().outline)
        .width('100%')
    }
    .width('100%')
    .padding({ left: this.leftPadding, right: 0 })
  }
}
