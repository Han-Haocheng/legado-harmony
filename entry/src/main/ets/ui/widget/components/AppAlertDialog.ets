import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetTypography } from '../WidgetTheme';
import { MediumPlainButton, MediumTonalButton } from './Buttons';
import { hasText, a11yText } from '../WidgetText';
import { HosColors, HosRadius } from '../../theme/HosTokens';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 对话框。上游：ui/widget/components/alert/AppAlertDialog.kt（77 个页面引用）
 *
 * 上游是 Material3 AlertDialog：title / text / 自定义 content / confirm + dismiss 两个按钮，
 * 支持 confirmEnabled（表单不合法时置灰而不是点了再提示）与 data 版（带载荷的通用弹窗）。
 *
 * ArkTS 版同样是「页面根 Stack 内的浮层」：居中卡片 + 标题 + 正文 + 内容槽 + 两个按钮。
 * ⚠ 约束：必须放在页面根 Stack 的最后一个子节点；show=false 时不占空间。
 *
 * 用法：
 *   AppAlertDialog({
 *     show: this.confirmVisible,
 *     title: '删除书籍',
 *     text: '确定删除《X》吗？',
 *     confirmText: '删除',
 *     onConfirm: () => { this.remove() },
 *     onDismiss: () => { this.confirmVisible = false }
 *   })
 */
@Component
export struct AppAlertDialog {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop show: boolean = false;
  @Prop title: ResourceStr = '';
  @Prop text: ResourceStr = '';
  @Prop confirmText: string = '确定';
  @Prop dismissText: string = '取消';
  @Prop confirmEnabled: boolean = true;
  @Prop danger: boolean = false;
  onConfirm: () => void = () => {};
  onDismiss: () => void = () => {};

  @BuilderParam content: () => void = this.emptySlot;

  @Builder
  emptySlot() {
    Column()
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.show) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(HosColors.maskLight)
          .onClick(() => {
            this.onDismiss();
          })

        Column({ space: KitTheme.spacing.md }) {
          if (hasText(this.title)) {
            Text(this.title)
              .fontSize(WidgetTypography.titleMedium)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.colors().text)
              .width('100%')
              .textAlign(TextAlign.Start)
          }
          if (hasText(this.text)) {
            Text(this.text)
              .fontSize(WidgetTypography.bodyMedium)
              .fontColor(this.colors().subText)
              .width('100%')
              .textAlign(TextAlign.Start)
          }
          this.content()

          Row({ space: KitTheme.spacing.md }) {
            Blank()
            MediumPlainButton({
              text: this.dismissText,
              onTap: () => {
                this.onDismiss();
              }
            })
            if (this.danger) {
              Row() {
                Text(this.confirmText)
                  .fontSize(WidgetTypography.labelLarge)
                  .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
              }
              .constraintSize({ minHeight: 40 })
              .padding({ left: 18, right: 18 })
              .borderRadius(HosRadius.button)
              .backgroundColor(this.confirmEnabled ? this.colors().danger : this.colors().surfaceLow)
              .accessibilityText(a11yText(this.getUIContext(), this.confirmText))
              .onClick(() => {
                if (this.confirmEnabled) {
                  this.onConfirm();
                }
              })
            } else {
              MediumTonalButton({
                text: this.confirmText,
                isEnabled: this.confirmEnabled,
                onTap: () => {
                  this.onConfirm();
                }
              })
            }
          }
          .width('100%')
        }
        .width('86%')
        .padding(20)
        .borderRadius(HosRadius.button)
        .backgroundColor(this.colors().surface)
        .onClick(() => {
          // 吞掉卡片内部点击
        })
      }
    }
    .width(this.show ? '100%' : 0)
    .height(this.show ? '100%' : 0)
  }
}
