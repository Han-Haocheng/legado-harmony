/**
 * 思考步骤列表：上游 `ui/ai/chat/AiThinkingStepsCard.kt`（267 行）的等价实现。
 * 每个步骤是「推理文本」或「一次工具调用」；工具调用显示名称 + 输入摘要 + 状态。
 * 上游有分步折叠/图标/耗时；本端先做等价的纵向列表（可折叠由外层 AiThinkingCard 统一控制）。
 */
import { ReadTheme } from '../../../common/Constants';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import { AiThinkingStep } from './AiChatMessageParts';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

@Component
export struct AiThinkingStepsCard {
  @Prop steps: AiThinkingStep[] = [];
  @Prop theme: number = ReadTheme.LIGHT;

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  private stepTitle(step: AiThinkingStep): string {
    if (step.kind === 'tool' && step.tool !== null) {
      return '调用工具 ' + step.tool.toolName;
    }
    return '思考';
  }

  private stepBody(step: AiThinkingStep): string {
    if (step.kind === 'tool' && step.tool !== null) {
      if (step.tool.output.length > 0) {
        return step.tool.output;
      }
      return step.tool.input;
    }
    return step.text;
  }

  build() {
    Column({ space: 6 }) {
      ForEach(this.steps, (step: AiThinkingStep, index: number) => {
        Row({ space: 8 }) {
          Text(this.stepTitle(step))
            .fontSize(11)
            .fontColor(this.colors().accent)
            .width(76)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.stepBody(step))
            .fontSize(12)
            .fontColor(this.colors().subText)
            .layoutWeight(1)
            .maxLines(4)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
        .padding({ top: 2, bottom: 2 })
        .accessibilityText(this.stepTitle(step) + ' ' + this.stepBody(step))
      }, (step: AiThinkingStep, index: number) => index.toString() + step.kind)
    }
    .width('100%')
    .padding({ top: 4 })
  }
}
