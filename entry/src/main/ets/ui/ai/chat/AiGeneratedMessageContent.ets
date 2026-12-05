/**
 * assistant 消息渲染：上游 `ui/ai/chat/AiGeneratedMessageContent.kt`（411 行）的等价实现。
 *
 * 把 parts 折成块后逐块渲染：
 *  - 思考块 -> AiThinkingCard（含工具步骤）；
 *  - 文本块 -> Text（保留换行）；
 *  - 书卡块 -> 可点的书卡（书名/作者/最新章）；
 *  - 工具块（单独出现时）-> 名称 + 输入/输出摘要。
 * 流式中传 streaming=true，思考卡保持展开。
 */
import { ReadTheme } from '../../../common/Constants';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import {
  AiBookResultPart, AiMessagePart, AiTextPart, AiToolPart
} from '../../../domain/model/AiMessageParts';
import { AiMessagePartBlock, groupMessageParts } from './AiChatMessageParts';
import { AiThinkingCard } from './AiThinkingCard';
import { AiReasoningCard } from './AiReasoningCard';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

@Component
export struct AiGeneratedMessageContent {
  @Prop parts: AiMessagePart[] = [];
  @Prop thinkingDuration: number = 0;
  @Prop streaming: boolean = false;
  @Prop theme: number = ReadTheme.LIGHT;

  onOpenBook: (bookUrl: string, name: string, author: string) => void = () => {};

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  private blocks(): AiMessagePartBlock[] {
    return groupMessageParts(this.parts, this.thinkingDuration);
  }

  build() {
    Column({ space: 8 }) {
      ForEach(this.blocks(), (block: AiMessagePartBlock, index: number) => {
        if (block.kind === 'thinking') {
          AiThinkingCard({
            steps: block.steps,
            durationSeconds: block.durationSeconds,
            streaming: this.streaming,
            theme: this.theme
          })
        } else if (block.part instanceof AiTextPart) {
          Text((block.part as AiTextPart).text)
            .fontSize(15)
            .lineHeight(22)
            .fontColor(this.colors().text)
            .width('100%')
            .copyOption(CopyOptions.LocalDevice)
        } else if (block.part instanceof AiBookResultPart) {
          this.bookCard(block.part as AiBookResultPart)
        } else if (block.part instanceof AiToolPart) {
          this.toolCard(block.part as AiToolPart)
        }
      }, (block: AiMessagePartBlock, index: number) => block.kind + index.toString())
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  bookCard(part: AiBookResultPart) {
    Column({ space: 2 }) {
      Text(part.name)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.colors().text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(part.author)
        .fontSize(12)
        .fontColor(this.colors().subText)
        .maxLines(1)
      if (part.latestChapterTitle !== null && part.latestChapterTitle.length > 0) {
        Text('最新：' + part.latestChapterTitle)
          .fontSize(11)
          .fontColor(this.colors().subText)
          .maxLines(1)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(10)
    .borderRadius(10)
    .backgroundColor(this.colors().surface)
    .accessibilityText('书籍 ' + part.name + ' ' + part.author)
    .onClick(() => {
      this.onOpenBook(part.bookUrl, part.name, part.author);
    })
  }

  @Builder
  toolCard(part: AiToolPart) {
    Column({ space: 2 }) {
      Text('工具 ' + part.toolName)
        .fontSize(12)
        .fontColor(this.colors().accent)
      if (part.output.length > 0) {
        Text(part.output)
          .fontSize(12)
          .fontColor(this.colors().subText)
          .maxLines(6)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      } else if (part.input.length > 0) {
        Text(part.input)
          .fontSize(12)
          .fontColor(this.colors().subText)
          .maxLines(4)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(10)
    .borderRadius(10)
    .border({ width: 0.5, color: this.colors().subText })
  }
}
