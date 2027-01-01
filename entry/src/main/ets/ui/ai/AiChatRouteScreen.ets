/**
 * AI 对话页宿主：上游 `ui/ai/chat/AiChatRouteScreen`（Compose 里的 RouteScreen 包装）的等价实现。
 *
 * 两件事：
 *  1. 造模型：注入 chatPort / profilePort / generation（默认实现由宿主组好；数据层 DAO 由 agent-10 提供，
 *     AI 运行时在 data/repository/ai/，生成端口由宿主用 AiChatGenerationUseCase + AiProviderRegistry 装配）；
 *  2. 把模型状态快照成 @State（ArkUI 换引用才刷新），并把效果转成 toast。
 *
 * 没注入 chatPort 时显示「AI 数据层未就绪」占位而不是崩溃 —— 探针/预览/首次启动都能跑。
 */
import { ReadTheme } from '../../common/Constants';
import { Logger } from '../../utils/AppLog';
import { AppTheme, ThemeColors } from '../../view/Theme';
import {
  AiChatEffect, AiChatIntent, AiChatUiState, DeleteConversationIntent, NewConversationIntent,
  SelectConversationIntent, SendMessageIntent, SetConversationsVisibleIntent, ShowMessageEffect,
  StopGeneratingIntent, UpdateDraftIntent, UpdateReasoningLevelIntent
} from './chat/AiChatContract';
import { AiChatPort, AiGenerationPort, AiProfilePort } from '../../domain/gateway/ai/AiChatPorts';
import { AppModule } from '../../di/AppModule';
import { AiChatModel } from './chat/AiChatModel';
import { AiChatScreen } from './chat/AiChatScreen';
import { HosColors, HosSpacing, HosType } from '../theme/HosTokens';

@Component
export struct AiChatRouteScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State ui: AiChatUiState = new AiChatUiState();
  @State modelLabel: string = '';
  @State ready: boolean = false;

  /** 宿主注入：三个端口（缺 chatPort 时页面只显示未就绪占位） */
  chatPort: AiChatPort | null = null;
  profilePort: AiProfilePort | null = null;
  generation: AiGenerationPort | null = null;

  onBack: () => void = () => {};
  onOpenBook: (bookUrl: string, name: string, author: string) => void = () => {};
  onOpenAiSettings: () => void = () => {};

  private model: AiChatModel | null = null;

  aboutToAppear(): void {
    // 宿主没显式注入时用 AppModule 装配的 AiChatRepositoryPort（首个真实实现）；
    // 数据层未初始化时仍返回 null，页面照旧显示未就绪占位。
    const chatPort: AiChatPort | null = this.chatPort !== null ? this.chatPort : AppModule.aiChatPortOrNull;
    if (chatPort === null) {
      this.ready = false;
      return;
    }
    // 批 4d：宿主未显式传 generation 时回落到 AppModule 装配的 AiGenerationPort（未配置模型时生成报可读错误）
    const generation: AiGenerationPort | null = this.generation !== null
      ? this.generation : AppModule.aiChatGenerationOrNull;
    const model = new AiChatModel(chatPort, this.profilePort, generation);
    this.model = model;
    model.bind(() => {
      this.ui = model.snapshot();
      this.modelLabel = model.label();
    }, (effect: AiChatEffect) => {
      this.handleEffect(effect);
    });
    this.ready = true;
    model.initialize().catch((err: Error) => {
      Logger.error('AI chat initialize failed: ' + err.message);
    });
  }

  aboutToDisappear(): void {
    if (this.model !== null) {
      this.model.onIntent(new StopGeneratingIntent());
    }
  }

  private handleEffect(effect: AiChatEffect): void {
    if (effect instanceof ShowMessageEffect) {
      const message: string = (effect as ShowMessageEffect).message;
      this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
    }
  }

  private dispatch(intent: AiChatIntent): void {
    if (this.model !== null) {
      this.model.onIntent(intent);
    }
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  @Builder
  notReady() {
    Column({ space: HosSpacing.md }) {
      Text('AI 数据层未就绪')
        .fontSize(HosType.subtitle1)
        .fontColor(this.colors().text)
      Text('对话需要 AiChatPort（会话/消息存储）。请确认数据层已初始化，或检查「AI 设置」里的模型配置。')
        .fontSize(HosType.body3)
        .fontColor(this.colors().subText)
        .textAlign(TextAlign.Center)
        .padding({ left: 32, right: 32 })
      Row({ space: HosSpacing.md }) {
        Button('AI 设置')
          .constraintSize({ minHeight: 38 })
          .fontSize(HosType.body2)
          .backgroundColor(this.colors().surface)
          .fontColor(this.colors().text)
          .borderRadius(19)
          .onClick(() => {
            this.onOpenAiSettings();
          })
        Button('返回')
          .constraintSize({ minHeight: 38 })
          .fontSize(HosType.body2)
          .backgroundColor(this.colors().accent)
          .fontColor(HosColors.onEmphasize)
          .borderRadius(19)
          .onClick(() => {
            this.onBack();
          })
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.colors().background)
  }

  build() {
    if (!this.ready) {
      this.notReady()
    } else {
      AiChatScreen({
        ui: this.ui,
        theme: this.theme,
        modelLabel: this.modelLabel,
        onBack: () => {
          this.onBack();
        },
        onNewConversation: () => {
          this.dispatch(new NewConversationIntent());
        },
        onSelectConversation: (id: string) => {
          this.dispatch(new SelectConversationIntent(id));
        },
        onDeleteConversation: (id: string) => {
          this.dispatch(new DeleteConversationIntent(id));
        },
        onToggleConversations: (visible: boolean) => {
          this.dispatch(new SetConversationsVisibleIntent(visible));
        },
        onDraftChange: (draft: string) => {
          this.dispatch(new UpdateDraftIntent(draft));
        },
        onSend: () => {
          this.dispatch(new SendMessageIntent(this.ui.draft));
        },
        onStop: () => {
          this.dispatch(new StopGeneratingIntent());
        },
        onLevelChange: (level: string) => {
          this.dispatch(new UpdateReasoningLevelIntent(level));
        },
        onOpenBook: (bookUrl: string, name: string, author: string) => {
          this.onOpenBook(bookUrl, name, author);
        }
      })
    }
  }
}
