/**
 * 推理卡片：上游 `ui/ai/chat/AiReasoningCard.kt`（250 行）的等价实现。
 * 单独展示一段思考文本（当消息只有 reasoning 分片而没有合并进思考块时使用）。
 */
import { ReadTheme } from '../../../common/Constants';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

@Component
export struct AiReasoningCard {
  @Prop text: string = '';
  @Prop theme: number = ReadTheme.LIGHT;
  @State expanded: boolean = false;

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  build() {
    Column({ space: 2 }) {
      Row({ space: 6 }) {
        Text('思考过程')
          .fontSize(12)
          .fontColor(this.colors().subText)
          .layoutWeight(1)
        Text(this.expanded ? '收起' : '展开')
          .fontSize(12)
          .fontColor(this.colors().accent)
          .onClick(() => {
            this.expanded = !this.expanded;
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.expanded) {
        Text(this.text)
          .fontSize(12)
          .fontColor(this.colors().subText)
          .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .borderRadius(10)
    .border({ width: 0.5, color: this.colors().subText })
    .padding(10)
  }
}
