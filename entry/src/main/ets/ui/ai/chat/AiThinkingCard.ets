/**
 * 思考卡片：上游 `ui/ai/chat/AiThinkingCard.kt`（250 行）的等价实现。
 * 折叠态显示「思考了 N 秒」；展开显示 AiThinkingStepsCard。流式中自动展开。
 */
import { ReadTheme } from '../../../common/Constants';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import { AiThinkingStep } from './AiChatMessageParts';
import { AiThinkingStepsCard } from './AiThinkingStepsCard';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

@Component
export struct AiThinkingCard {
  @Prop steps: AiThinkingStep[] = [];
  @Prop durationSeconds: number = 0;
  @Prop streaming: boolean = false;
  @Prop theme: number = ReadTheme.LIGHT;
  @State expanded: boolean = false;

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  private title(): string {
    if (this.streaming) {
      return '思考中…';
    }
    if (this.durationSeconds > 0) {
      return '思考了 ' + this.durationSeconds.toString() + ' 秒';
    }
    return '思考过程';
  }

  build() {
    Column({ space: 2 }) {
      Row({ space: 6 }) {
        Text(this.title())
          .fontSize(12)
          .fontColor(this.colors().subText)
          .layoutWeight(1)
        Text(this.expanded || this.streaming ? '收起' : '展开')
          .fontSize(12)
          .fontColor(this.colors().accent)
          .onClick(() => {
            this.expanded = !this.expanded;
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .accessibilityText(this.title() + '，点击展开或收起')

      if (this.expanded || this.streaming) {
        AiThinkingStepsCard({ steps: this.steps, theme: this.theme })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .borderRadius(10)
    .border({ width: 0.5, color: this.colors().subText })
    .padding(10)
  }
}
