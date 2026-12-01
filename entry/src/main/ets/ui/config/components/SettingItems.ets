import { ThemeColors } from '../../../view/Theme';
import { AppConfigStore } from '../../../help/config/AppConfigStore';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { ColorScheme } from '../../theme/ColorScheme';
import { GR_COLOR_SCHEME } from '../../theme/colorScheme/GRColorScheme';
import { ThemeEngine } from '../../theme/ThemeEngine';
import { ThemeResolver } from '../../theme/ThemeResolver';
import { AdaptivePadding } from '../../theme/AdaptivePadding';
import { LegadoTypography } from '../../theme/Typography';
import { common } from '@kit.AbilityKit';
import { hasText as hasSettingText, resolve as resolveSettingText } from '../../widget/WidgetText';



/** 字体梯度只建一次（上游 LegadoTheme 也是整棵树建一次） */
const TYPO: LegadoTypography = LegadoTypography.material3();

/**
 * 设置界面控件集 —— 上游 ui/widget/components/ 的 ArkUI 对应物。
 *
 * 对照表（构造参数语义与上游一致）：
 *   ui/widget/components/SplicedColumnGroup.kt               → SettingsGroup / SettingsPage
 *   ui/widget/components/settingItem/SettingItem.kt          → SettingRow（行骨架）
 *   ui/widget/components/settingItem/ClickableSettingItem.kt → ClickableSettingItem
 *   ui/widget/components/settingItem/SwitchSettingItem.kt    → SwitchSettingItem
 *   ui/widget/components/settingItem/InputSettingItem.kt     → InputSettingItem
 *   ui/widget/components/settingItem/SliderSettingItem.kt    → SliderSettingItem
 *   ui/widget/components/settingItem/ListSettingItem.kt      → DropdownSettingItem
 *   AppScaffold + GlassMediumFlexibleTopAppBar + LazyColumn  → SettingsPage
 *
 * 与上游的差异只有 ArkUI 适配，不含行为改进（理由写在各处）：
 * 1. 分隔线：上游 SplicedColumnDivider 只在主题项 enableItemDivider 打开时画线，而该键默认 false
 *    （domain/model/settings/ThemeSettings.kt:66）。这里默认也不画线；SettingsGroup 保留入参，
 *    等 ThemeSettings 落地后交给主题。
 * 2. 开关行：上游点击整行都会切换。ArkUI 中 Toggle 的点击会冒泡到父节点造成二次切换，
 *    所以把「点标题区切换」挂在左侧文本列上（点开关本体由 Toggle 自己处理），
 *    与上游 onCheckedChange 的两条触发路径等价，只是不再重复触发。
 * 3. 输入行：上游用 AlertDialog 收值；ArkUI 侧改为行内展开的 TextInput + 确定/取消，
 *    交互语义相同（点条目 → 改一个值 → 确认写入）。
 * 4. 滑杆行：上游点开在卡片内展开滑杆、收起时提交；这里同构展开，滑动结束（SliderChangeMode.End）提交，
 *    与上游 onValueChangeFinished 的提交时机一致。
 * 5. 下拉行：上游 RoundDropdownMenu；这里用 bindMenu，喂同一份 displayEntries/entryValues。
 * 6. 图标：本工程既有 view 一律用字符代替 Material Symbols（见 view/SettingsSheet.ets），
 *    这里沿用字符箭头，不引入图标资源。
 */

/**
 * 设置界面取色口。上游读 LegadoTheme.colorScheme（material3 的 47 个角色）。
 * 现在接的是 ui/theme/ 的 ThemeEngine：appTheme 选预设、isPureBlack 压黑、themeMode 决定明暗。
 * 主题设置缺失/未装配时退回 view/Theme.ets 的旧色板，保证界面永远有颜色。
 */
export class SettingsTheme {
  /** 系统是否深色（themeMode='0' 跟随系统时用；由 ConfigHost 从宿主 Context 的 colorMode 写入） */
  private static systemDark: boolean = false;

  static setSystemDark(dark: boolean): void {
    SettingsTheme.systemDark = dark;
  }

  /** 兼容旧调用（显式指定深色 = 覆盖为深色），保留原名避免动 10 个页面 */
  static setDark(dark: boolean): void {
    SettingsTheme.systemDark = dark;
  }

  static isDark(): boolean {
    if (!AppConfigStore.initialized) {
      return SettingsTheme.systemDark;
    }
    const themeMode: string = SettingsGateways.appShell.currentSettings.themeMode;
    return ThemeResolver.resolveDarkTheme(themeMode, SettingsTheme.systemDark);
  }

  /** 解析结果的缓存：build() 里 colors() 会被调很多次，不能每次都重建 47 角色对象 */
  private static cachedKey: string = '';
  private static cachedColors: ThemeColors | null = null;

  private static currentKey(): string {
    if (!AppConfigStore.initialized) {
      return 'uninit|' + (SettingsTheme.isDark() ? '1' : '0');
    }
    const theme = SettingsGateways.theme.currentSettings;
    return theme.appTheme + '|' + (theme.isPureBlack ? '1' : '0') + '|' + (SettingsTheme.isDark() ? '1' : '0');
  }

  /** 当前生效的 Material 3 配色方案 */
  static scheme(): ColorScheme {
    if (!AppConfigStore.initialized) {
      return GR_COLOR_SCHEME.getColorScheme(SettingsTheme.isDark());
    }
    const theme = SettingsGateways.theme.currentSettings;
    return ThemeEngine.getColorScheme(theme.appTheme, SettingsTheme.isDark(), theme.isPureBlack);
  }

  static colors(): ThemeColors {
    const key: string = SettingsTheme.currentKey();
    const cached: ThemeColors | null = SettingsTheme.cachedColors;
    if (cached !== null && SettingsTheme.cachedKey === key) {
      return cached;
    }
    const scheme: ColorScheme = SettingsTheme.scheme();
    const colors: ThemeColors = new ThemeColors();
    colors.background = scheme.background;
    colors.surface = scheme.surfaceContainer;
    colors.text = scheme.onSurface;
    colors.subText = scheme.onSurfaceVariant;
    colors.accent = scheme.primary;
    SettingsTheme.cachedColors = colors;
    SettingsTheme.cachedKey = key;
    return colors;
  }

  /** 卡片容器色（上游 surfaceContainerLow） */
  static container(): string {
    return SettingsTheme.colors().surface;
  }

  static text(): string {
    return SettingsTheme.colors().text;
  }

  static subText(): string {
    return SettingsTheme.colors().subText;
  }

  static accent(): string {
    return SettingsTheme.colors().accent;
  }

  static background(): string {
    return SettingsTheme.colors().background;
  }
}

/**
 * 上游 SplicedColumnGroup：纵向 8dp 外边距 + 可选组标题 + 16dp 圆角卡片内放条目。
 * items 用尾随闭包传入，等价上游 ColumnScope.() -> Unit。
 */
@Component
export struct SettingsGroup {
  @Prop title: ResourceStr = '';
  /** 上游 LocalSplicedColumnGroupState.enableItemDivider（主题项，默认 false） */
  @Prop enableItemDivider: boolean = false;
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {
  }

  build() {
    Column() {
      if (hasSettingText(this.title)) {
        Text(this.title)
          .fontSize(13)
          .fontColor(SettingsTheme.accent())
          .fontWeight(FontWeight.Medium)
          .width('100%')
          .padding({
            left: AdaptivePadding.horizontalPadding(),
            right: AdaptivePadding.horizontalPadding(),
            bottom: 8
          })
      }
      Column() {
        this.content()
      }
      .width('100%')
      .backgroundColor(SettingsTheme.container())
      .borderRadius(16)
      .clip(true)
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
  }
}

/** 上游 SettingItemDivider：默认主题不显示，保留组件以便主题项接管 */
@Component
export struct SettingsDivider {
  build() {
    Divider()
      .strokeWidth(1)
      .color(SettingsTheme.subText())
      .opacity(0.2)
      .margin({ left: AdaptivePadding.horizontalPadding(), right: AdaptivePadding.horizontalPadding() })
  }
}

/** 卡片内单行条目的通用骨架：标题 / 说明 / 选项文字（上游 SettingItem 的 ListItem 布局） */
@Component
struct SettingRow {
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop option: ResourceStr = '';
  @Prop showChevron: boolean = false;
  @Prop arrowDown: boolean = false;
  @Prop arrowExpanded: boolean = false;
  onTap: () => void = () => {};
  @BuilderParam trailing: () => void = this.emptyTrailing;

  @Builder
  emptyTrailing() {
  }

  build() {
    Row() {
      Column() {
        // 上游 SettingItem：title=titleMedium、description=bodySmall、option=labelMediumEmphasized
        Text(this.title)
          .fontSize(TYPO.titleMedium.fontSize)
          .fontWeight(TYPO.titleMedium.fontWeight)
          .fontColor(SettingsTheme.text())
          .width('100%')
          .textAlign(TextAlign.Start)
        if (hasSettingText(this.description)) {
          Text(this.description)
            .fontSize(TYPO.bodySmall.fontSize)
            .fontColor(SettingsTheme.subText())
            .width('100%')
            .textAlign(TextAlign.Start)
            .margin({ top: 2 })
        }
        if (hasSettingText(this.option)) {
          Text(this.option)
            .fontSize(TYPO.labelMediumEmphasized.fontSize)
            .fontWeight(TYPO.labelMediumEmphasized.fontWeight)
            .fontColor(SettingsTheme.accent())
            .width('100%')
            .textAlign(TextAlign.Start)
            .margin({ top: 2 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.showChevron) {
        Text('›')
          .fontSize(20)
          .fontColor(SettingsTheme.subText())
          .margin({ left: 8 })
      }
      if (this.arrowDown) {
        Text(this.arrowExpanded ? '⌃' : '⌄')
          .fontSize(16)
          .fontColor(SettingsTheme.subText())
          .margin({ left: 8 })
      }
      this.trailing()
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({
      left: AdaptivePadding.horizontalPadding(),
      right: AdaptivePadding.horizontalPadding(),
      top: 14,
      bottom: 14
    })
    .accessibilityGroup(true)
    .onClick(() => {
      this.onTap();
    })
  }
}

/** 上游 ClickableSettingItem：点击跳转/执行，尾部 chevron */
@Component
export struct ClickableSettingItem {
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop option: ResourceStr = '';
  onClickAction: () => void = () => {};

  build() {
    SettingRow({
      title: this.title,
      description: this.description,
      option: this.option,
      showChevron: true,
      onTap: () => {
        this.onClickAction();
      }
    })
  }
}

/** 上游 SwitchSettingItem */
@Component
export struct SwitchSettingItem {
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop checked: boolean = false;
  /** ArkUI 的 CustomComponent 基类已有 enabled 属性，这里必须换名，不能覆盖基类 */
  @Prop switchEnabled: boolean = true;
  onCheckedChange: (value: boolean) => void = () => {};

  build() {
    Row() {
      Column() {
        Text(this.title)
          .fontSize(16)
          .fontColor(SettingsTheme.text())
          .width('100%')
          .textAlign(TextAlign.Start)
        if (hasSettingText(this.description)) {
          Text(this.description)
            .fontSize(12)
            .fontColor(SettingsTheme.subText())
            .width('100%')
            .textAlign(TextAlign.Start)
            .margin({ top: 2 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick(() => {
        if (this.switchEnabled) {
          this.onCheckedChange(!this.checked);
        }
      })

      Toggle({ type: ToggleType.Switch, isOn: this.checked })
        .selectedColor(SettingsTheme.accent())
        .enabled(this.switchEnabled)
        .margin({ left: 8 })
        .onChange((isOn: boolean) => {
          if (this.switchEnabled) {
            this.onCheckedChange(isOn);
          }
        })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .accessibilityGroup(true)
  }
}

/** 上游 InputSettingItem：点条目改一个字符串/数字（行内展开，见文件头差异 3） */
@Component
export struct InputSettingItem {
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop value: string = '';
  /** 上游 keyboardOptions = KeyboardType.Number 的等价开关 */
  @Prop numeric: boolean = false;
  /** 上游 PasswordVisualTransformation（WebDAV 密码等） */
  @Prop password: boolean = false;
  onConfirm: (value: string) => void = () => {};
  @State private expanded: boolean = false;
  @State private draft: string = '';

  private open(): void {
    this.draft = this.value;
    this.expanded = true;
  }

  private cancel(): void {
    this.expanded = false;
  }

  private confirm(): void {
    this.onConfirm(this.draft);
    this.expanded = false;
  }

  build() {
    Column() {
      SettingRow({
        title: this.title,
        description: this.description,
        option: this.expanded ? '' : this.value,
        showChevron: false,
        arrowDown: true,
        arrowExpanded: this.expanded,
        onTap: () => {
          if (this.expanded) {
            this.cancel();
          } else {
            this.open();
          }
        }
      })

      if (this.expanded) {
        Row() {
          TextInput({ text: this.draft })
            .type(this.numeric ? InputType.Number : (this.password ? InputType.Password : InputType.Normal))
            .layoutWeight(1)
            .height(40)
            .fontSize(14)
            .backgroundColor(SettingsTheme.background())
            .onChange((value: string) => {
              this.draft = value;
            })
          Button('取消')
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .fontSize(14)
            .height(40)
            .margin({ left: 4 })
            .onClick(() => {
              this.cancel();
            })
          Button('确定')
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .fontSize(14)
            .height(40)
            .onClick(() => {
              this.confirm();
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: 16, right: 8, bottom: 12 })
      }
    }
    .width('100%')
  }
}

/** 上游 SliderSettingItem：点开在条目内展开滑杆（见文件头差异 4） */
@Component
export struct SliderSettingItem {
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop value: number = 0;
  @Prop defaultValue: number = 0;
  @Prop min: number = 0;
  @Prop max: number = 100;
  @Prop step: number = 1;
  /** 上游 valueLabel / format：条目上显示的数值文字 */
  formatValue: (value: number) => string = (value: number) => value.toString();
  onValueChange: (value: number) => void = () => {};
  @State private expanded: boolean = false;

  build() {
    Column() {
      SettingRow({
        title: this.title,
        description: this.description,
        option: this.formatValue(this.value),
        showChevron: false,
        arrowDown: true,
        arrowExpanded: this.expanded,
        onTap: () => {
          this.expanded = !this.expanded;
        }
      })

      if (this.expanded) {
        Row() {
          Slider({
            value: this.value,
            min: this.min,
            max: this.max,
            step: this.step,
            style: SliderStyle.OutSet
          })
            .layoutWeight(1)
            .selectedColor(SettingsTheme.accent())
            .onChange((value: number, mode: SliderChangeMode) => {
              if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                this.onValueChange(value);
              }
            })
          Text(this.formatValue(this.value))
            .fontSize(13)
            .fontColor(SettingsTheme.accent())
            .width(64)
            .textAlign(TextAlign.End)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: 16, right: 16, bottom: 12 })
      }
    }
    .width('100%')
  }
}

/** 上游 DropdownListSettingItem（displayEntries 显示、entryValues 落库） */
@Component
export struct DropdownSettingItem {
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  /** 当前值（entryValues 中的一项） */
  @Prop selectedValue: string = '';
  /** 显示名（可翻译，逐项 $r）；entryValues 是落库值，绝不翻译 */
  displayEntries: ResourceStr[] = [];
  entryValues: string[] = [];
  onValueChange: (value: string) => void = () => {};

  /** 上游把 selectedValue 映射回显示文字 */
  /** 显示名列表（strarray 优先，否则逐项 ResourceStr） */
  private displayList(): string[] {
    const list: string[] = [];
    for (let i = 0; i < this.displayEntries.length; i++) {
      list.push(resolveSettingText(this.getUIContext(), this.displayEntries[i]));
    }
    return list;
  }

  /** 当前值对应的显示文案（displayEntries 可翻译，entryValues 不可翻译） */
  private displayText(): string {
    const list: string[] = this.displayList();
    for (let i = 0; i < this.entryValues.length; i++) {
      if (this.entryValues[i] === this.selectedValue) {
        return i < list.length ? list[i] : this.selectedValue;
      }
    }
    return this.selectedValue;
  }

  private menuItems(): MenuElement[] {
    const items: MenuElement[] = [];
    // bindMenu 的 MenuElement.value 只收 string，所以这里必须解析成文本（Resource 走 WidgetText）
    const list: string[] = this.displayList();
    for (let i = 0; i < this.entryValues.length; i++) {
      const value: string = this.entryValues[i];
      const label: string = i < list.length ? list[i] : value;
      const element: MenuElement = {
        value: label,
        action: () => {
          this.onValueChange(value);
        }
      };
      items.push(element);
    }
    return items;
  }

  build() {
    Row() {
      Column() {
        Text(this.title)
          .fontSize(16)
          .fontColor(SettingsTheme.text())
          .width('100%')
          .textAlign(TextAlign.Start)
        if (hasSettingText(this.description)) {
          Text(this.description)
            .fontSize(12)
            .fontColor(SettingsTheme.subText())
            .width('100%')
            .textAlign(TextAlign.Start)
            .margin({ top: 2 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text(this.displayText())
        .fontSize(14)
        .fontColor(SettingsTheme.accent())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: '45%' })
      Text('⌄')
        .fontSize(14)
        .fontColor(SettingsTheme.subText())
        .margin({ left: 4 })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .accessibilityGroup(true)
    .bindMenu(this.menuItems())
  }
}

/** 上游 LabConfigScreen 的 HintText：小号强调色提示 */
@Component
export struct SettingsHintText {
  @Prop text: ResourceStr = '';

  build() {
    Text(this.text)
      .fontSize(12)
      .fontColor(SettingsTheme.accent())
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 8 })
  }
}

/**
 * 子页外壳：上游 AppScaffold + GlassMediumFlexibleTopAppBar（返回键 + 标题）+ LazyColumn。
 * content 里直接摆 SettingsGroup（尾随闭包）。
 */
@Component
export struct SettingsPage {
  @Prop title: ResourceStr = '';
  onBack: () => void = () => {};
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {
  }

  build() {
    Column() {
      Row() {
        Text('‹')
          .fontSize(28)
          .fontColor(SettingsTheme.text())
          .width(48)
          .height(48)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.onBack();
          })
        Text(this.title)
          .fontSize(20)
          .fontWeight(FontWeight.Medium)
          .fontColor(SettingsTheme.text())
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        // 与左侧返回键等宽，保证标题居中
        Row()
          .width(48)
          .height(48)
      }
      .width('100%')
      .constraintSize({ minHeight: 56 })
      .alignItems(VerticalAlign.Center)
      .padding({ left: 4, right: 4 })

      Scroll() {
        Column() {
          this.content()
        }
        .width('100%')
        // 上游 contentPadding bottom = 120.dp
        .padding({ bottom: 120 })
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(SettingsTheme.background())
  }
}
