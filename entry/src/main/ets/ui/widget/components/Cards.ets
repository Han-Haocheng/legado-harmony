import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetMetrics, WidgetTypography } from '../WidgetTheme';
import { a11yText } from '../WidgetText';

/**
 * 卡片族。上游：
 *   card/GlassCard.kt（82 个页面引用）：GlassCard / NormalCard / BaseCard
 *   card/TextCard.kt（32 个）：TextCard —— 一行小字标签
 *   card/InfoCard.kt：InfoCard —— 提示条（可带关闭按钮）
 *
 * 上游 BaseCard 还带 Miuix/Mochi 两套材质与全局边框覆盖（forcedBorderColor 等），
 * 鸿蒙侧没有材质引擎，这里只保留「圆角 + 底色 + 可选边框 + 点击/长按」。
 */

/**
 * 本文件各组件的一行用法：
 *   GlassCard({ content: () => { AppText({ text: '内容' }) } })
 *   NormalCard({ clickable: true, onTap: () => {}, content: () => { ... } })
 *   TextCard({ text: '一行小字', icon: AppIcons.INFO, onTap: () => {} })
 *   InfoCard({ text: '提示', actionIcon: AppIcons.CLOSE, onAction: () => {} })
 */

/** 上游 GlassCard：玻璃卡片。本端无玻璃材质，「glass」与 NormalCard 的差别只在底色层级 */
@Component
export struct GlassCard {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop cornerRadius: number = WidgetMetrics.cardRadius;
  @Prop containerColor: string = '';
  @Prop clickable: boolean = false;
  onTap: () => void = () => {};
  @BuilderParam content: () => void = this.emptySlot;

  @Builder
  emptySlot() {
    Column()
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Column() {
      this.content()
    }
    .width('100%')
    .padding(12)
    .borderRadius(this.cornerRadius)
    .backgroundColor(this.containerColor.length > 0 ? this.containerColor : this.colors().surface)
    .onClick(() => {
      if (this.clickable) {
        this.onTap();
      }
    })
  }
}

/** 上游 NormalCard：普通表面卡片 */
@Component
export struct NormalCard {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop cornerRadius: number = WidgetMetrics.cardRadius;
  @Prop containerColor: string = '';
  @Prop clickable: boolean = false;
  @Prop strokeColor: string = '';
  onTap: () => void = () => {};
  @BuilderParam content: () => void = this.emptySlot;

  @Builder
  emptySlot() {
    Column()
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Column() {
      this.content()
    }
    .width('100%')
    .padding(12)
    .borderRadius(this.cornerRadius)
    .backgroundColor(this.containerColor.length > 0 ? this.containerColor : this.colors().surface)
    .border(this.strokeColor.length > 0 ? { width: 1, color: this.strokeColor } : { width: 0 })
    .onClick(() => {
      if (this.clickable) {
        this.onTap();
      }
    })
  }
}

/** 上游 TextCard：一行小字（可带图标），点击可选 */
@Component
export struct TextCard {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop text: ResourceStr = '';
  @Prop icon: string = '';
  @Prop isEnabled: boolean = true;
  onTap: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: 4 }) {
      if (this.icon.length > 0) {
        Text(this.icon)
          .fontSize(WidgetTypography.labelSmall)
          .fontColor(this.colors().subText)
      }
      Text(this.text)
        .fontSize(WidgetTypography.labelSmall)
        .fontColor(this.colors().subText)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
    .borderRadius(8)
    .backgroundColor(this.colors().surfaceLow)
    .accessibilityText(a11yText(this.getUIContext(), this.text))
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
  }
}

/** 上游 InfoCard：提示条，右侧可带关闭/操作按钮 */
@Component
export struct InfoCard {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop text: ResourceStr = '';
  @Prop actionIcon: string = '';
  @Prop actionDescription: string = '';
  @Prop cornerRadius: number = WidgetMetrics.cardRadius;
  onAction: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: 8 }) {
      Text(this.text)
        .fontSize(WidgetTypography.bodySmall)
        .fontColor(this.colors().text)
        .layoutWeight(1)
        .textAlign(TextAlign.Start)
      if (this.actionIcon.length > 0) {
        Text(this.actionIcon)
          .fontSize(16)
          .fontColor(this.colors().subText)
          .accessibilityText(this.actionDescription)
          .onClick(() => {
            this.onAction();
          })
      }
    }
    .width('100%')
    .padding(14)
    .borderRadius(this.cornerRadius)
    .backgroundColor(this.colors().surfaceLow)
    .alignItems(VerticalAlign.Center)
  }
}
