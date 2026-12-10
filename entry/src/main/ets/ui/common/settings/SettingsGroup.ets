import { HosFontScale } from '../../theme/HosTokens';
import { AdaptivePadding } from '../../theme/AdaptivePadding';
import { hasText as hasSettingText } from '../theme/HasText';
import { SettingsTheme } from '../theme/SettingsTheme';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

@Component
export struct SettingsGroup {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @Prop title: ResourceStr = '';
  /** 上游 LocalSplicedColumnGroupState.enableItemDivider（主题项，默认 false） */
  @Prop enableItemDivider: boolean = false;
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {
  }

  build() {
    Column() {
      if (hasSettingText(this.title)) {
        Text(this.title)
          .fontSize(HosFontScale.px(13))
          .fontColor(SettingsTheme.accent())
          .fontWeight(FontWeight.Medium)
          .width('100%')
          .padding({
            left: AdaptivePadding.horizontalPadding(),
            right: AdaptivePadding.horizontalPadding(),
            bottom: 8
          })
      }
      Column() {
        this.content()
      }
      .width('100%')
      .backgroundColor(SettingsTheme.container())
      // 2026-12-01（Lead 裁决 2）：卡片底色与页面底色在浅色档同为 #ffffff（都是系统令牌，
      // 同一资源 id 才能保证「状态栏底色 == 页面底色」这条恒等），所以靠 0.5vp 描边分块。
      // 描边色 = list_separator（浅色 #33182431 / 深色 #33ffffff），不用阴影（HDS 未查到阴影单位口径）。
      .border({ width: 0.5, color: SettingsTheme.outline() })
      .borderRadius(KitTheme.radius.lg)
      .clip(true)
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
  }
}

/** 上游 SettingItemDivider：默认主题不显示，保留组件以便主题项接管 */
@Component
export struct SettingsDivider {
  build() {
    Divider()
      .strokeWidth(1)
      .color(SettingsTheme.subText())
      .opacity(0.2)
      .margin({ left: AdaptivePadding.horizontalPadding(), right: AdaptivePadding.horizontalPadding() })
  }
}
