/**
 * 阅读菜单面板（bindContentCover 全屏覆盖层）：顶栏 + 底部菜单条 + 亮度/自动翻页滑杆 + 朗读行 + 更多行。
 *
 * 上游对照：ui/book/read/ReadBookScreen.kt（menuBar 顶栏）+ ReadBookMenuBarBottom.kt（滑杆与按钮行）。
 * 纯展示组件：数据全部由 @Prop 传入，动作只回调 onAction(actionId)，不 import AppModule（预览可挂 mock）。
 * 几何/字号只取 HosTokens 档位与 ReaderMenuDefs 常量（视图纪律②：不自算数值）。
 */
import { HosSpacing, HosRadius } from '../theme/HosTokens';
import { ReadTheme } from '../../common/Constants';
import { AppTheme, ThemeColors } from '../../view/Theme';
import {
  ReaderMenuActionId, MENU_LABELS, MENU_BAR_ROW_HEIGHT, MENU_BAR_SIDE, MENU_ICON_SIZE,
  MENU_TOUCH_TARGET, MENU_BRIGHTNESS_MIN, MENU_BRIGHTNESS_MAX,
  MENU_BRIGHTNESS_AUTO_ON, MENU_BRIGHTNESS_AUTO_OFF, MENU_AUTO_READ_MIN, MENU_AUTO_READ_MAX,
  MENU_AUTO_READ_ACTIVE, MENU_AUTO_READ_INACTIVE, MENU_ALOUD_STATUS_PLAYING,
  MENU_ALOUD_STATUS_PAUSED, MENU_ALOUD_STATUS_IDLE,
} from './ReaderMenuDefs';

@Component
export struct ReaderMenuPanel {
  @Prop bookName: string = '';
  @Prop chapterTitle: string = '';
  @Prop progressText: string = '';
  @Prop nightMode: boolean = false;
  @Prop brightnessValue: number = 100;
  @Prop brightnessAuto: boolean = true;
  @Prop autoReadSpeed: number = 10;
  @Prop autoReadActive: boolean = false;
  @Prop aloudRunning: boolean = false;
  @Prop aloudPaused: boolean = false;
  @Prop aloudAvailable: boolean = false;
  @Prop aloudUnavailableReason: string = '';
  @Prop refreshTocRunning: boolean = false;
  onAction: (actionId: string) => void = (_actionId: string) => {};
  onClose: () => void = () => {};
  onBrightnessChange: (value: number) => void = (_value: number) => {};
  onBrightnessAutoToggle: (auto: boolean) => void = (_auto: boolean) => {};
  onAutoReadSpeedChange: (speed: number) => void = (_speed: number) => {};
  onAutoReadToggle: (active: boolean) => void = (_active: boolean) => {};

  private colors(): ThemeColors {
    if (this.nightMode) {
      return AppTheme.colorsOf(ReadTheme.DARK);
    }
    return AppTheme.colorsOf(ReadTheme.LIGHT);
  }

  private labelOf(actionId: string): string {
    const label: string | undefined = MENU_LABELS.get(actionId);
    return label !== undefined ? label : actionId;
  }

  private aloudStatusText(): string {
    if (!this.aloudAvailable) {
      return MENU_ALOUD_STATUS_IDLE;
    }
    if (this.aloudPaused) {
      return MENU_ALOUD_STATUS_PAUSED;
    }
    return this.aloudRunning ? MENU_ALOUD_STATUS_PLAYING : MENU_ALOUD_STATUS_IDLE;
  }

  /** 底部四动作（顺序 = 上游 MenuBottomBar：目录 / 界面 / 亮度 / 朗读）。 */
  private bottomActions(): string[] {
    return [ReaderMenuActionId.TOC, ReaderMenuActionId.INTERFACE,
      ReaderMenuActionId.BRIGHTNESS, ReaderMenuActionId.READ_ALOUD];
  }

  /** 更多行（刷新目录 / 替换净化 / 编辑书源 / 夜间 / 更多设置）。 */
  private moreActions(): string[] {
    return [ReaderMenuActionId.REFRESH_TOC, ReaderMenuActionId.REPLACE,
      ReaderMenuActionId.SOURCE_EDIT, ReaderMenuActionId.NIGHT, ReaderMenuActionId.SETTINGS];
  }

  @Builder
  menuButton(actionId: string) {
    Text(this.labelOf(actionId))
      .fontSize(14)
      .fontColor(this.colors().text)
      .maxLines(1)
      .padding({ left: 12, right: 12, top: 10, bottom: 10 })
      .constraintSize({ minWidth: MENU_TOUCH_TARGET })
      .onClick(() => {
        this.onAction(actionId);
      })
  }

  @Builder
  brightnessRow() {
    Row({ space: HosSpacing.sm }) {
      Text('亮度' + (this.brightnessAuto ? '（' + MENU_BRIGHTNESS_AUTO_ON + '）' : '（' + MENU_BRIGHTNESS_AUTO_OFF + '）'))
        .fontSize(14)
        .fontColor(this.colors().text)
        .width(140)
      Slider({
        value: this.brightnessValue,
        min: MENU_BRIGHTNESS_MIN,
        max: MENU_BRIGHTNESS_MAX,
        step: 1
      })
        .layoutWeight(1)
        .enabled(!this.brightnessAuto)
        .accessibilityText('亮度，当前 ' + this.brightnessValue.toString())
        .onChange((value: number, mode: SliderChangeMode) => {
          if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
            this.onBrightnessChange(Math.round(value));
          }
        })
      Toggle({ type: ToggleType.Checkbox, isOn: this.brightnessAuto })
        .selectedColor(this.colors().accent)
        .accessibilityText('自动亮度')
        .onChange((isOn: boolean) => {
          this.onBrightnessAutoToggle(isOn);
        })
    }
    .width('100%')
    .height(MENU_BAR_ROW_HEIGHT)
    .padding({ left: MENU_BAR_SIDE, right: MENU_BAR_SIDE })
  }

  @Builder
  autoReadRow() {
    Row({ space: HosSpacing.sm }) {
      Text(this.autoReadActive ? MENU_AUTO_READ_ACTIVE : MENU_AUTO_READ_INACTIVE)
        .fontSize(14)
        .fontColor(this.colors().text)
        .width(140)
      Slider({
        value: this.autoReadSpeed,
        min: MENU_AUTO_READ_MIN,
        max: MENU_AUTO_READ_MAX,
        step: 1
      })
        .layoutWeight(1)
        .accessibilityText('自动翻页速度，当前 ' + this.autoReadSpeed.toString())
        .onChange((value: number, mode: SliderChangeMode) => {
          if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
            this.onAutoReadSpeedChange(Math.round(value));
          }
        })
      Toggle({ type: ToggleType.Checkbox, isOn: this.autoReadActive })
        .selectedColor(this.colors().accent)
        .accessibilityText('自动翻页开关')
        .onChange((isOn: boolean) => {
          this.onAutoReadToggle(isOn);
        })
    }
    .width('100%')
    .height(MENU_BAR_ROW_HEIGHT)
    .padding({ left: MENU_BAR_SIDE, right: MENU_BAR_SIDE })
  }

  @Builder
  aloudRow() {
    Row() {
      Text(this.aloudStatusText())
        .fontSize(14)
        .fontColor(this.aloudAvailable ? this.colors().text : this.colors().subText)
        .layoutWeight(1)
      if (this.aloudAvailable) {
        Text(this.aloudPaused ? '继续' : '暂停')
          .fontSize(14)
          .fontColor(this.colors().accent)
          .padding({ left: 12, right: 12, top: 10, bottom: 10 })
          .onClick(() => {
            this.onAction(ReaderMenuActionId.READ_ALOUD);
          })
      } else {
        Text(this.aloudUnavailableReason)
          .fontSize(12)
          .fontColor(this.colors().subText)
          .maxLines(2)
          .textAlign(TextAlign.End)
          .layoutWeight(2)
      }
    }
    .width('100%')
    .height(MENU_BAR_ROW_HEIGHT)
    .padding({ left: MENU_BAR_SIDE, right: MENU_BAR_SIDE })
  }

  @Builder
  headerBar() {
    Row({ space: HosSpacing.sm }) {
      Text(this.bookName)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.colors().text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text(this.progressText)
        .fontSize(12)
        .fontColor(this.colors().subText)
      Text('收起')
        .fontSize(14)
        .fontColor(this.colors().accent)
        .padding({ left: 12, right: 4, top: 10, bottom: 10 })
        .accessibilityText('收起阅读菜单')
        .onClick(() => {
          this.onClose();
        })
    }
    .width('100%')
    .height(MENU_BAR_ROW_HEIGHT)
    .padding({ left: MENU_BAR_SIDE, right: MENU_BAR_SIDE })
  }

  build() {
    Column() {
      this.headerBar()
      Divider()
        .strokeWidth(0.5)
        .color(this.colors().subText)
      Row({ space: HosSpacing.lg }) {
        ForEach(this.bottomActions(), (actionId: string) => {
          this.menuButton(actionId)
        }, (actionId: string) => actionId)
      }
      .width('100%')
      .height(MENU_BAR_ROW_HEIGHT)
      .padding({ left: MENU_BAR_SIDE, right: MENU_BAR_SIDE })
      this.aloudRow()
      this.brightnessRow()
      this.autoReadRow()
      Divider()
        .strokeWidth(0.5)
        .color(this.colors().subText)
      Row({ space: HosSpacing.xs }) {
        ForEach(this.moreActions(), (actionId: string) => {
          this.menuButton(actionId)
        }, (actionId: string) => actionId)
        if (this.refreshTocRunning) {
          LoadingProgress()
            .width(16)
            .height(16)
        }
      }
      .width('100%')
      .height(MENU_BAR_ROW_HEIGHT)
      .padding({ left: MENU_BAR_SIDE, right: MENU_BAR_SIDE })
      Text(this.chapterTitle)
        .fontSize(12)
        .fontColor(this.colors().subText)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .padding({ left: MENU_BAR_SIDE, right: MENU_BAR_SIDE, bottom: HosSpacing.sm })
    }
    .width('100%')
    .backgroundColor(this.colors().surface)
    .borderRadius({ topLeft: HosRadius.lg, topRight: HosRadius.lg })
  }
}

// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------

@Preview({ title: 'ReaderMenuPanel', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct ReaderMenuPanelPreview {
  build() {
    Column() {
      ReaderMenuPanel({
        bookName: '预览书名',
        chapterTitle: '第一章 预览章节标题',
        progressText: '3/120 · 2%',
        nightMode: false,
        brightnessValue: 60,
        brightnessAuto: false,
        autoReadSpeed: 3,
        autoReadActive: false,
        aloudRunning: false,
        aloudPaused: false,
        aloudAvailable: true,
        aloudUnavailableReason: '',
        refreshTocRunning: false,
        onAction: (_actionId: string) => {},
        onClose: () => {},
        onBrightnessChange: (_value: number) => {},
        onBrightnessAutoToggle: (_auto: boolean) => {},
        onAutoReadSpeedChange: (_speed: number) => {},
        onAutoReadToggle: (_active: boolean) => {}
      })
    }
    .width('100%')
    .height(360)
    .justifyContent(FlexAlign.End)
  }
}
