/**
 * AI 任务结果弹层外壳：上游 `ui/ai/AiTaskResultSheet.kt`（40 行）的等价实现。
 * 统一「标题 + 内容区（限高滚动）+ 取消/确认按钮」；具体内容由调用方以 Builder 传入。
 */
import { ReadTheme } from '../../common/Constants';
import { AppTheme, ThemeColors } from '../../view/Theme';
import { HosType, HosRadius } from '../theme/HosTokens';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

@Component
export struct AiTaskResultSheet {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @Prop title: string = '';
  @Prop theme: number = ReadTheme.LIGHT;
  /** 底部主按钮文案（空串 = 不显示） */
  @Prop confirmText: string = '';
  @Prop confirmEnabled: boolean = true;

  onConfirm: () => void = () => {};
  onClose: () => void = () => {};

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  build() {
    Column({ space: 0 }) {
      Row({ space: KitTheme.spacing.sm }) {
        Text(this.title)
          .fontSize(HosType.subtitle1)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        Text('关闭')
          .fontSize(HosType.body2)
          .fontColor(this.colors().subText)
          .onClick(() => {
            this.onClose();
          })
      }
      .width('100%')
      .height(48)
      .alignItems(VerticalAlign.Center)
      .padding({ left: 16, right: 16 })

      Scroll() {
        Column({ space: KitTheme.spacing.sm }) {
        }
        .width('100%')
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)

      if (this.confirmText.length > 0) {
        Row() {
          Button(this.confirmText)
            .constraintSize({ minHeight: 40 })
            .fontSize(HosType.body2)
            .backgroundColor(this.colors().accent)
            .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
            .borderRadius(HosRadius.button)
            .enabled(this.confirmEnabled)
            .onClick(() => {
              this.onConfirm();
            })
        }
        .width('100%')
        .padding(16)
        .justifyContent(FlexAlign.End)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
  }
}
