import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetMetrics, WidgetTypography } from '../WidgetTheme';
import { hasText } from '../WidgetText';
import { HosColors } from '../../theme/HosTokens';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 底部面板。上游：ui/widget/components/modalBottomSheet/AppModalBottomSheet.kt（88 个页面引用，
 * 组件库引用数第二）+ OptionSheet.kt + MarkdownSheet.kt（未移植）。
 *
 * 上游是 Material3 ModalBottomSheet：可拖拽、可动画、标题行带 start/end 动作、内容随高度动画。
 * ArkTS 版用「页面根 Stack 内的浮层」实现：半透明遮罩 + 底部圆角面板 + 标题行 + 内容槽。
 *
 * 为什么不直接 bindSheet：bindSheet 必须挂在页面里的某个锚点组件上，做成可复用组件时锚点
 * 尺寸为 0、且多个面板同时存在时行为不可控；浮层版对调用方只有一个约束（见下），更好预测。
 *
 * ⚠ 约束：本组件必须放在**页面根 Stack 的最后一个子节点**（它自己会撑满并盖住内容）。
 * show=false 时不占空间、不拦事件。
 *
 * 用法：
 *   Stack() {
 *     Column() { ...页面内容... }
 *     AppModalBottomSheet({
 *       show: this.sheetVisible,
 *       title: '选择分组',
 *       onDismiss: () => { this.sheetVisible = false },
 *       content: () => { List() { ... } }
 *     })
 *   }
 */
@Component
export struct AppModalBottomSheet {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop show: boolean = false;
  @Prop title: ResourceStr = '';
  /** 面板最大高度占屏比例（上游默认半屏） */
  @Prop heightRatio: number = 0.6;
  @Prop showDragBar: boolean = true;
  onDismiss: () => void = () => {};

  @BuilderParam startAction: () => void = this.emptySlot;
  @BuilderParam endAction: () => void = this.emptySlot;
  @BuilderParam content: () => void = this.emptySlot;

  @Builder
  emptySlot() {
    Column()
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.show) {
        // 遮罩：点击关闭（上游 scrimColor + onDismissRequest）
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(HosColors.maskLight)
          .onClick(() => {
            this.onDismiss();
          })

        Column() {
          if (this.showDragBar) {
            Row()
              .width(36)
              .height(4)
              .borderRadius(2)
              .backgroundColor(this.colors().outline)
              .margin({ top: 8, bottom: 4 })
          }

          Row({ space: KitTheme.spacing.sm }) {
            if (hasText(this.title)) {
              Text(this.title)
                .fontSize(WidgetTypography.titleMedium)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.colors().text)
                .layoutWeight(1)
                .textAlign(TextAlign.Start)
            } else {
              Blank()
            }
            this.startAction()
            this.endAction()
          }
          .width('100%')
          .height(WidgetMetrics.sheetHeaderHeight)
          .padding({ left: 20, right: 12 })
          .alignItems(VerticalAlign.Center)

          Scroll() {
            Column() {
              this.content()
            }
            .width('100%')
          }
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .align(Alignment.Top)
        }
        .width('100%')
        .height((this.heightRatio * 100).toString() + '%')
        .borderRadius({ topLeft: WidgetMetrics.sheetRadius, topRight: WidgetMetrics.sheetRadius })
        .backgroundColor(this.colors().surface)
        .onClick(() => {
          // 吞掉面板内部点击，避免穿透到遮罩
        })
      }
    }
    .width(this.show ? '100%' : 0)
    .height(this.show ? '100%' : 0)
  }
}
