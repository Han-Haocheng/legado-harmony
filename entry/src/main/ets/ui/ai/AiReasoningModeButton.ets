/**
 * 思考强度按钮：上游 `ui/ai/AiReasoningModeButton.kt`（97 行）的等价实现。
 * 点一下按上游枚举顺序循环（OFF -> AUTO -> LOW -> ... -> MAX -> OFF）。
 */
import { ReadTheme } from '../../common/Constants';
import { AppTheme, ThemeColors } from '../../view/Theme';
import { AiReasoningLevel } from '../../domain/model/AiModels';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

@Component
export struct AiReasoningModeButton {
  @Prop level: string = AiReasoningLevel.AUTO;
  @Prop theme: number = ReadTheme.LIGHT;

  onLevelChange: (level: string) => void = () => {};

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  build() {
    Text(AiReasoningLevel.displayName(this.level))
      .fontSize(12)
      .fontColor(this.level === AiReasoningLevel.OFF
        ? this.colors().subText : this.colors().accent)
      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
      .borderRadius(14)
      .backgroundColor(this.colors().surface)
      .accessibilityText('思考强度 ' + AiReasoningLevel.displayName(this.level) + '，点击切换')
      .onClick(() => {
        this.onLevelChange(AiReasoningLevel.next(this.level));
      })
  }
}
