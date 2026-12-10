import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetTypography } from '../WidgetTheme';
import { AppIcons } from './AppIcon';
import { hasText, a11yText } from '../WidgetText';
import { HosType } from '../../theme/HosTokens';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 悬浮操作按钮。上游：ui/widget/components/AppFloatingActionButton.kt（26 个页面引用）
 *
 * 上游是 Material3 浮动按钮：圆形/胶囊、主色容器、可选文字与 tooltip、三套引擎（Material/Miuix/Mochi）。
 * ArkTS 版保留「圆形主色按钮 + 图标 + 可选文字 + 无障碍描述」；材质与悬浮动画由调用方用
 * Stack 对齐 + 位置属性负责（组件不自带定位，避免和页面布局打架）。
 *
 * 用法（放在页面根 Stack 的右下角）：
 *   Stack({ alignContent: Alignment.BottomEnd }) {
 *     List() { ... }
 *     AppFloatingActionButton({ icon: AppIcons.ADD, description: '新建', onTap: () => {} })
 *       .margin({ right: 16, bottom: 24 })
 *   }
 */
@Component
export struct AppFloatingActionButton {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop icon: string = AppIcons.ADD;
  /** 空串 = 只显示图标（圆形）；非空 = 胶囊按钮 */
  @Prop text: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop isEnabled: boolean = true;
  onTap: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: KitTheme.spacing.sm }) {
      Text(this.icon)
        .fontSize(HosType.title3)
        .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
      if (hasText(this.text)) {
        Text(this.text)
          .fontSize(WidgetTypography.labelLarge)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
      }
    }
    .constraintSize({ minHeight: 56 })
    .padding({ left: hasText(this.text) ? 20 : 18, right: hasText(this.text) ? 20 : 18 })
    .borderRadius(hasText(this.text) ? 28 : 18)
    .backgroundColor(this.isEnabled ? this.colors().accent : this.colors().surfaceLow)
    .justifyContent(FlexAlign.Center)
    // ShadowOptions.color 的类型是 Color|string|Resource，不收 ResourceColor（含 number），故直接取系统资源
    .shadow({ radius: 12, color: $r('sys.color.ohos_id_shadow_default_md'), offsetY: 4 })
    .accessibilityText(a11yText(this.getUIContext(), hasText(this.description) ? this.description : this.text))
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
  }
}
