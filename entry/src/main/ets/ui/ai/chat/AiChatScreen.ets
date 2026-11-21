/**
 * AI 对话页 UI：上游 `ui/ai/chat/AiChatScreen.kt`（1045 行）的本批子集。
 *
 * 结构对齐上游：顶栏（返回 / 标题 / 历史会话）→ 消息列表（用户气泡 / assistant 结构化内容 /
 * 分支角标）→ 阅读上下文条 → 输入栏（输入 + 思考强度 + 发送/停止）→ 空态提示；
 * 历史会话以覆盖层展示（上游是 Drawer，语义等价）。
 *
 * 纯组件：状态与回调由 AiChatRouteScreen 注入，不碰任何 data/、不持有模型。
 */
import { ReadTheme } from '../../../common/Constants';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import {
  AiChatConversationUi, AiChatMessageUi, AiChatUiState, AiReadingContext, AiReasoningLevel
} from './AiChatContract';
import { AiGeneratedMessageContent } from './AiGeneratedMessageContent';
import { AiReasoningModeButton } from '../AiReasoningModeButton';

@Component
export struct AiChatScreen {
  @Prop ui: AiChatUiState = new AiChatUiState();
  @Prop theme: number = ReadTheme.LIGHT;
  /** 对话模型标签（provider / model），没有配置时为空串 */
  @Prop modelLabel: string = '';

  onBack: () => void = () => {};
  onNewConversation: () => void = () => {};
  onSelectConversation: (id: string) => void = () => {};
  onDeleteConversation: (id: string) => void = () => {};
  onToggleConversations: (visible: boolean) => void = () => {};
  onDraftChange: (draft: string) => void = () => {};
  onSend: () => void = () => {};
  onStop: () => void = () => {};
  onLevelChange: (level: string) => void = () => {};
  onOpenBook: (bookUrl: string, name: string, author: string) => void = () => {};

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  private currentTitle(): string {
    for (const conversation of this.ui.conversations) {
      if (conversation.isSelected) {
        return conversation.title;
      }
    }
    return 'AI 对话';
  }

  private canSend(): boolean {
    return !this.ui.isSending && this.ui.draft.trim().length > 0;
  }

  @Builder
  topBar() {
    Row({ space: 8 }) {
      Text('‹')
        .fontSize(30)
        .fontColor(this.colors().text)
        .width(48)
        .height(52)
        .textAlign(TextAlign.Center)
        .accessibilityText('返回')
        .onClick(() => {
          this.onBack();
        })
      Column({ space: 0 }) {
        Text(this.currentTitle())
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.modelLabel.length > 0) {
          Text(this.modelLabel)
            .fontSize(11)
            .fontColor(this.colors().subText)
            .maxLines(1)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)

      Text('新建')
        .fontSize(13)
        .fontColor(this.colors().accent)
        .width(48)
        .height(52)
        .textAlign(TextAlign.Center)
        .accessibilityText('新建对话')
        .onClick(() => {
          this.onNewConversation();
        })
      Text('记录')
        .fontSize(13)
        .fontColor(this.colors().subText)
        .width(48)
        .height(52)
        .textAlign(TextAlign.Center)
        .accessibilityText('对话记录')
        .onClick(() => {
          this.onToggleConversations(true);
        })
    }
    .width('100%')
    .height(52)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  messageBubble(message: AiChatMessageUi) {
    Row() {
      if (message.isUser()) {
        Column() {
          Text(message.content)
            .fontSize(15)
            .lineHeight(22)
            .fontColor('#FFFFFF')
            .width('100%')
            .copyOption(CopyOptions.LocalDevice)
        }
        .constraintSize({ maxWidth: '78%' })
        .padding(12)
        .borderRadius(14)
        .backgroundColor(this.colors().accent)
      } else {
        Column({ space: 4 }) {
          AiGeneratedMessageContent({
            parts: message.parts,
            thinkingDuration: message.thinkingDuration,
            streaming: false,
            theme: this.theme,
            onOpenBook: (bookUrl: string, name: string, author: string) => {
              this.onOpenBook(bookUrl, name, author);
            }
          })
          if (message.totalBranches > 1) {
            Text('分支 ' + message.branchIndex.toString() + ' / '
              + message.totalBranches.toString())
              .fontSize(11)
              .fontColor(this.colors().subText)
          }
        }
        .constraintSize({ maxWidth: '92%' })
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width('100%')
    .justifyContent(message.isUser() ? FlexAlign.End : FlexAlign.Start)
    .padding({ left: 14, right: 14, top: 6, bottom: 6 })
    .accessibilityText((message.isUser() ? '你说：' : 'AI 说：') + message.content)
  }

  @Builder
  streamingBubble(message: AiChatMessageUi) {
    Row() {
      Column({ space: 6 }) {
        if (message.reasoning !== null && message.reasoning.length > 0) {
          Text(message.reasoning)
            .fontSize(12)
            .fontColor(this.colors().subText)
            .maxLines(8)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        if (message.content.length > 0) {
          Text(message.content)
            .fontSize(15)
            .lineHeight(22)
            .fontColor(this.colors().text)
            .width('100%')
        } else {
          Row({ space: 6 }) {
            LoadingProgress()
              .width(16)
              .height(16)
              .color(this.colors().accent)
            Text('正在生成…')
              .fontSize(12)
              .fontColor(this.colors().subText)
          }
          .alignItems(VerticalAlign.Center)
        }
      }
      .constraintSize({ maxWidth: '92%' })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .justifyContent(FlexAlign.Start)
    .padding({ left: 14, right: 14, top: 6, bottom: 6 })
  }

  @Builder
  readingContextBar() {
    if (this.ui.readingContext !== null) {
      Row({ space: 6 }) {
        Text('上下文：' + (this.ui.readingContext as AiReadingContext).bookName
          + ((this.ui.readingContext as AiReadingContext).chapterTitle.length > 0
            ? ' / ' + (this.ui.readingContext as AiReadingContext).chapterTitle : ''))
          .fontSize(11)
          .fontColor(this.colors().subText)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 2, bottom: 2 })
    }
  }

  @Builder
  inputBar() {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        TextInput({ text: this.ui.draft, placeholder: '问点什么…' })
          .layoutWeight(1)
          .height(42)
          .fontSize(14)
          .fontColor(this.colors().text)
          .backgroundColor(this.colors().surface)
          .borderRadius(21)
          .padding({ left: 14, right: 14 })
          .onChange((value: string) => {
            this.onDraftChange(value);
          })
          .onSubmit(() => {
            if (this.canSend()) {
              this.onSend();
            }
          })
        Button(this.ui.isSending ? '停止' : '发送')
          .height(42)
          .fontSize(14)
          .backgroundColor(this.ui.isSending ? this.colors().surface : this.colors().accent)
          .fontColor(this.ui.isSending ? this.colors().text : '#FFFFFF')
          .borderRadius(21)
          .padding({ left: 16, right: 16 })
          .enabled(this.ui.isSending || this.canSend())
          .onClick(() => {
            if (this.ui.isSending) {
              this.onStop();
            } else if (this.canSend()) {
              this.onSend();
            }
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 8 }) {
        AiReasoningModeButton({
          level: this.ui.reasoningLevel,
          theme: this.theme,
          onLevelChange: (level: string) => {
            this.onLevelChange(level);
          }
        })
        Text('思考强度')
          .fontSize(11)
          .fontColor(this.colors().subText)
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 8, bottom: 10 })
    .backgroundColor(this.colors().background)
  }

  @Builder
  conversationsPanel() {
    Column({ space: 0 }) {
      Row({ space: 8 }) {
        Text('对话记录')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        Text('关闭')
          .fontSize(13)
          .fontColor(this.colors().accent)
          .onClick(() => {
            this.onToggleConversations(false);
          })
      }
      .width('100%')
      .height(48)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      List() {
        ForEach(this.ui.conversations, (conversation: AiChatConversationUi) => {
          ListItem() {
            Row({ space: 8 }) {
              Column({ space: 2 }) {
                Text(conversation.title)
                  .fontSize(14)
                  .fontColor(conversation.isSelected ? this.colors().accent : this.colors().text)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(AiChatScreen.formatTime(conversation.updatedAt))
                  .fontSize(11)
                  .fontColor(this.colors().subText)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              Text('删除')
                .fontSize(12)
                .fontColor(this.colors().subText)
                .padding({ left: 8, right: 4 })
                .accessibilityText('删除对话 ' + conversation.title)
                .onClick(() => {
                  this.onDeleteConversation(conversation.id);
                })
            }
            .width('100%')
            .padding({ left: 16, right: 12, top: 10, bottom: 10 })
            .accessibilityText('对话 ' + conversation.title)
            .onClick(() => {
              this.onSelectConversation(conversation.id);
            })
          }
        }, (conversation: AiChatConversationUi) => conversation.id)

        if (this.ui.conversations.length === 0) {
          ListItem() {
            Text('还没有对话记录')
              .fontSize(13)
              .fontColor(this.colors().subText)
              .width('100%')
              .padding({ left: 16, top: 24 })
          }
        }
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column({ space: 0 }) {
        this.topBar()
        Divider().color(this.colors().surface)
        List({ space: 0 }) {
          ForEach(this.ui.messages, (message: AiChatMessageUi) => {
            ListItem() {
              this.messageBubble(message)
            }
          }, (message: AiChatMessageUi) => message.id)

          if (this.ui.streamingMessage !== null) {
            ListItem() {
              this.streamingBubble(this.ui.streamingMessage as AiChatMessageUi)
            }
          }

          if (this.ui.messages.length === 0 && this.ui.streamingMessage === null) {
            ListItem() {
              Column({ space: 8 }) {
                Text('AI 对话')
                  .fontSize(16)
                  .fontColor(this.colors().text)
                Text('问书籍相关的问题，或让 AI 帮你梳理人物、情节。')
                  .fontSize(12)
                  .fontColor(this.colors().subText)
                  .textAlign(TextAlign.Center)
                if (this.modelLabel.length === 0) {
                  Text('还没有可用的模型：请先到「AI 设置」添加 provider 与模型')
                    .fontSize(12)
                    .fontColor(this.colors().accent)
                    .textAlign(TextAlign.Center)
                }
              }
              .width('100%')
              .padding({ top: 80, left: 24, right: 24 })
              .alignItems(HorizontalAlign.Center)
            }
          }
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)

        this.readingContextBar()
        this.inputBar()
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.colors().background)

      if (this.ui.showConversations) {
        Column() {
          this.conversationsPanel()
        }
        .width('78%')
        .height('100%')
        .backgroundColor(this.colors().surface)
      }
    }
    .width('100%')
    .height('100%')
  }

  static formatTime(timestamp: number): string {
    if (timestamp <= 0) {
      return '';
    }
    const date: Date = new Date(timestamp);
    const month: number = date.getMonth() + 1;
    const day: number = date.getDate();
    const hour: number = date.getHours();
    const minute: number = date.getMinutes();
    return month.toString() + '-' + day.toString() + ' '
      + (hour < 10 ? '0' : '') + hour.toString() + ':'
      + (minute < 10 ? '0' : '') + minute.toString();
  }
}
