import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetMetrics, WidgetTypography } from '../WidgetTheme';
import { HosRadius } from '../../theme/HosTokens';
import { AppIcons } from './AppIcon';
import { hasText, a11yText } from '../WidgetText';
/**
 * 顶栏组件族。上游：
 *   ui/widget/components/topbar/TopBarButton.kt（68 个页面引用）
 *     TopBarNavigationButton / TopBarActionButton / TopBarTextActionButton
 *   ui/widget/components/topbar/GlassMediumFlexibleTopAppBar.kt（64 个页面引用）
 *
 * 上游这些按钮是「玻璃底 + 图标 + 无障碍描述」的 Material3 Expressive 组件；ArkTS 版用
 * 字符图标（AppIcons）+ 主题色实现同样的可点区域与语义，玻璃材质未移植。
 */

/** 上游 TopBarNavigationButton：返回键（默认图标 AppIcons.Back） */
@Component
export struct TopBarNavigationButton {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop icon: string = AppIcons.BACK;
  @Prop contentDescription: string = '';
  onTap: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Text(this.icon)
      .fontSize(22)
      .fontColor(this.colors().text)
      .width(44)
      .constraintSize({ minHeight: 44 })
      .textAlign(TextAlign.Center)
      .borderRadius(HosRadius.button)
      .accessibilityText(this.contentDescription)
      .onClick(() => {
        this.onTap();
      })
  }
}

/** 上游 TopBarActionButton：顶栏右侧图标按钮 */
@Component
export struct TopBarActionButton {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop icon: string = '';
  @Prop contentDescription: string = '';
  @Prop isEnabled: boolean = true;
  onTap: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Text(this.icon)
      .fontSize(18)
      .fontColor(this.isEnabled ? this.colors().text : this.colors().subText)
      .width(40)
      .constraintSize({ minHeight: 40 })
      .textAlign(TextAlign.Center)
      .borderRadius(HosRadius.button)
      .accessibilityText(this.contentDescription)
      .onClick(() => {
        if (this.isEnabled) {
          this.onTap();
        }
      })
  }
}

/** 上游 TopBarTextActionButton：顶栏文字动作（如「保存」） */
@Component
export struct TopBarTextActionButton {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop text: ResourceStr = '';
  @Prop contentDescription: string = '';
  @Prop isEnabled: boolean = true;
  onTap: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Text(this.text)
      .fontSize(WidgetTypography.labelLarge)
      .fontColor(this.isEnabled ? this.colors().accent : this.colors().subText)
      .padding({ left: 12, right: 12 })
      .height(40)
      .textAlign(TextAlign.Center)
      .accessibilityText(a11yText(this.getUIContext(),
        this.contentDescription.length > 0 ? this.contentDescription : this.text))
      .onClick(() => {
        if (this.isEnabled) {
          this.onTap();
        }
      })
  }
}

/**
 * 上游 GlassMediumFlexibleTopAppBar：标题 + 可选副标题 + 导航按钮 + 动作区 + 底部附加内容。
 *
 * 用法：
 *   GlassMediumFlexibleTopAppBar({
 *     title: '书籍详情',
 *     onNavigationTap: () => { ... },
 *     actions: () => { TopBarActionButton({ icon: AppIcons.MORE, ... }) }
 *   })
 */
@Component
export struct GlassMediumFlexibleTopAppBar {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';
  @Prop subtitle: ResourceStr = '';
  /** 空串表示不显示返回键（上游 navigationIcon 默认空） */
  @Prop navigationIcon: string = AppIcons.BACK;
  @Prop navigationDescription: string = '返回';
  @Prop showNavigation: boolean = true;
  onNavigationTap: () => void = () => {};

  @BuilderParam actions: () => void = this.emptySlot;

  @Builder
  emptySlot() {
    Column()
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row() {
      if (this.showNavigation) {
        TopBarNavigationButton({
          icon: this.navigationIcon,
          contentDescription: this.navigationDescription,
          onTap: () => {
            this.onNavigationTap();
          }
        })
      }

      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(WidgetTypography.titleMedium)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .textAlign(TextAlign.Start)
        if (hasText(this.subtitle)) {
          Text(this.subtitle)
            .fontSize(WidgetTypography.labelSmall)
            .fontColor(this.colors().subText)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .textAlign(TextAlign.Start)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 4, right: 8 })

      this.actions()
    }
    .width('100%')
    .height(WidgetMetrics.topBarHeight)
    .padding({ left: 4, right: 4 })
    .backgroundColor(this.colors().background)
    .alignItems(VerticalAlign.Center)
  }
}
