import { ReadConfig } from '../model/ReadConfig';
import { ReadTheme } from '../common/Constants';
import { AppTheme, ThemeColors } from './Theme';

/**
 * 阅读设置面板：字号 / 行距 / 主题 / 显示章节标题。
 * 每次修改生成新的 ReadConfig 交给父组件持久化，避免直接改 prop 的嵌套字段。
 */
@Component
export struct SettingsSheet {
  @Prop config: ReadConfig;
  onChange: (config: ReadConfig) => void = () => {};
  onClose: () => void = () => {};

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.config.theme);
  }

  private commit(next: ReadConfig): void {
    this.config = next;
    this.onChange(next);
  }

  private updateFontSize(value: number): void {
    const size: number = Math.round(value);
    if (size === this.config.textSize) {
      return;
    }
    const next: ReadConfig = ReadConfig.copyOf(this.config);
    next.textSize = size;
    this.commit(next);
  }

  /** 上游把行距存成 1/10 倍数（12 = 1.2 倍）；Slider 仍按倍数 1.2~2.4 走，写入前 ×10 */
  private updateLineHeight(value: number): void {
    const extra: number = Math.round(value * 10);
    if (extra === this.config.lineSpacingExtra) {
      return;
    }
    const next: ReadConfig = ReadConfig.copyOf(this.config);
    next.lineSpacingExtra = extra;
    this.commit(next);
  }

  private updateTheme(theme: number): void {
    if (theme === this.config.theme) {
      return;
    }
    const next: ReadConfig = ReadConfig.copyOf(this.config);
    next.theme = theme;
    this.commit(next);
  }

  private updateShowTitle(isOn: boolean): void {
    if (isOn === (this.config.titleMode !== 2)) {
      return;
    }
    const next: ReadConfig = ReadConfig.copyOf(this.config);
    // 与旧 showChapterTitle setter 一致：关闭写 2（隐藏），打开写 0（居左）
    next.titleMode = isOn ? 0 : 2;
    this.commit(next);
  }

  @Builder
  themeOption(label: string, theme: number) {
    Text(label)
      .fontSize(13)
      .fontColor(this.config.theme === theme ? '#FFFFFF' : this.colors().text)
      .backgroundColor(this.config.theme === theme ? this.colors().accent : this.colors().background)
      .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      .borderRadius(16)
      .margin({ right: 10 })
      .accessibilityText('阅读主题' + label)
      .onClick(() => {
        this.updateTheme(theme);
      })
  }

  build() {
    Column() {
      Row() {
        Text('阅读设置')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.colors().text)
        Blank()
        Text('完成')
          .fontSize(14)
          .fontColor(this.colors().accent)
          .padding({ left: 12, right: 4, top: 6, bottom: 6 })
          .accessibilityText('关闭阅读设置')
          .onClick(() => {
            this.onClose();
          })
      }
      .width('100%')
      .height(48)
      .padding({ left: 16, right: 16 })

      Row() {
        Text('字号')
          .fontSize(13)
          .fontColor(this.colors().subText)
          .width(56)
        Slider({ value: this.config.textSize, min: 12, max: 36, step: 1 })
          .layoutWeight(1)
          .selectedColor(this.colors().accent)
          .onChange((value: number, mode: SliderChangeMode) => {
            this.updateFontSize(value);
          })
        Text(this.config.textSize.toString())
          .fontSize(13)
          .fontColor(this.colors().text)
          .width(40)
          .textAlign(TextAlign.End)
      }
      .width('100%')
      .height(52)
      .padding({ left: 16, right: 16 })

      Row() {
        Text('行距')
          .fontSize(13)
          .fontColor(this.colors().subText)
          .width(56)
        Slider({ value: this.config.lineSpacingExtra / 10, min: 1.2, max: 2.4, step: 0.1 })
          .layoutWeight(1)
          .selectedColor(this.colors().accent)
          .onChange((value: number, mode: SliderChangeMode) => {
            this.updateLineHeight(value);
          })
        Text((this.config.lineSpacingExtra / 10).toFixed(1))
          .fontSize(13)
          .fontColor(this.colors().text)
          .width(40)
          .textAlign(TextAlign.End)
      }
      .width('100%')
      .height(52)
      .padding({ left: 16, right: 16 })

      Row() {
        Text('主题')
          .fontSize(13)
          .fontColor(this.colors().subText)
          .width(56)
        Row() {
          this.themeOption('浅色', ReadTheme.LIGHT)
          this.themeOption('深色', ReadTheme.DARK)
          this.themeOption('护眼', ReadTheme.EYE)
        }
        .layoutWeight(1)
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })

      Row() {
        Text('显示章节标题')
          .fontSize(13)
          .fontColor(this.colors().subText)
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.config.titleMode !== 2 })
          .selectedColor(this.colors().accent)
          .accessibilityText('显示章节标题')
          .onChange((isOn: boolean) => {
            this.updateShowTitle(isOn);
          })
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(this.colors().surface)
  }
}
