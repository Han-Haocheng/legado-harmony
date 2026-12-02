import { AppConfigStore } from '../../../help/config/AppConfigStore';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { ThemeResolver } from '../../theme/ThemeResolver';
import { HosColors, HosFontScale } from '../../theme/HosTokens';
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
 * 设置界面取色口。
 *
 * 2026-12-01 统一色板：不再接 ui/theme/ 的 M3 预设（ThemeEngine.getColorScheme：GR/Mochi 等绿系预设 + 纯黑压暗），
 * 改为与书架、底栏同一套系统令牌 —— 直接取 ui/theme/HosTokens 的 HosColors（元素全是 $r('sys.color.*')）。
 * 动机（设备实测）：设置类页面深色底 #1E201B（GR 预设）、书架与底栏 #000000（系统色），同一屏肉眼可辨两套色板。
 * 同一资源 id 在 dark 分区被覆盖，所以深浅色自动跟随，不再需要 appTheme / isPureBlack / 明暗三分支。
 * 类名与同名方法保持不变：10 个设置页与全部设置组件不用改调用点。
 *
 * 仍然保留 isDark()：它现在只服务「要不要按深色取背景图」（ReadConfigScreen → AppBackground）
 * 与 ConfigHost 的宿主通知，不再参与取色。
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

  /**
   * 页面底色 —— HosColors.background（app.color.page_background；base #ffffff / dark #18181a）。
   * 与书架页 Navigation、以及系统状态栏（entryability/SystemBarTheme）解析的是**同一个资源 id**，
   * 所以「页面底色 == 状态栏底色」在构造上成立，不再靠两处人工对齐。
   */
  static background(): ResourceColor {
    return HosColors.background;
  }

  /** 卡片/分组块底 —— sys.color.ohos_id_color_card_bg（base #ffffff / dark #2e3033） */
  static container(): ResourceColor {
    return HosColors.surface;
  }

  /** 页面内次级面 / 取色器面板底 —— sys.color.ohos_id_color_sub_background（base #f1f3f5 / dark #000000） */
  static surfaceLow(): ResourceColor {
    return HosColors.surfaceContainerLow;
  }

  /** 描边/分隔线 —— sys.color.ohos_id_color_list_separator */
  static outline(): ResourceColor {
    return HosColors.separator;
  }

  /** 错误/危险 —— sys.color.ohos_id_color_warning（SDK 里 warning 才是红，alert 是橙） */
  static danger(): ResourceColor {
    return HosColors.warning;
  }

  /** 主文字 —— sys.color.ohos_id_color_text_primary */
  static text(): ResourceColor {
    return HosColors.textPrimary;
  }

  /** 次文字 —— sys.color.ohos_id_color_text_secondary */
  static subText(): ResourceColor {
    return HosColors.textSecondary;
  }

  /** 强调色/选中态 —— HosColors.emphasize（app.color.accent；base #007dff / dark #006cde，蓝系） */
  static accent(): ResourceColor {
    return HosColors.emphasize;
  }
}

/**
 * 上游 SplicedColumnGroup：纵向 8dp 外边距 + 可选组标题 + 16dp 圆角卡片内放条目。
 * items 用尾随闭包传入，等价上游 ColumnScope.() -> Unit。
 */
@Component
export struct SettingsGroup {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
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
          .fontSize(HosFontScale.px(13))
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
      // 2026-12-01（Lead 裁决 2）：卡片底色与页面底色在浅色档同为 #ffffff（都是系统令牌，
      // 同一资源 id 才能保证「状态栏底色 == 页面底色」这条恒等），所以靠 0.5vp 描边分块。
      // 描边色 = list_separator（浅色 #33182431 / 深色 #33ffffff），不用阴影（HDS 未查到阴影单位口径）。
      .border({ width: 0.5, color: SettingsTheme.outline() })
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
          .fontSize(HosFontScale.px(TYPO.titleMedium.fontSize))
          .fontWeight(TYPO.titleMedium.fontWeight)
          .fontColor(SettingsTheme.text())
          .width('100%')
          .textAlign(TextAlign.Start)
        if (hasSettingText(this.description)) {
          Text(this.description)
            .fontSize(HosFontScale.px(TYPO.bodySmall.fontSize))
            .fontColor(SettingsTheme.subText())
            .width('100%')
            .textAlign(TextAlign.Start)
            .margin({ top: 2 })
        }
        if (hasSettingText(this.option)) {
          Text(this.option)
            .fontSize(HosFontScale.px(TYPO.labelMediumEmphasized.fontSize))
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
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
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
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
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
          .fontSize(HosFontScale.px(16))
          .fontColor(SettingsTheme.text())
          .width('100%')
          .textAlign(TextAlign.Start)
        if (hasSettingText(this.description)) {
          Text(this.description)
            .fontSize(HosFontScale.px(12))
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
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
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
          TextInput({ text: $$this.draft })
            .type(this.numeric ? InputType.Number : (this.password ? InputType.Password : InputType.Normal))
            .layoutWeight(1)
            .constraintSize({ minHeight: 40 })
            .fontSize(HosFontScale.px(14))
            // 光标也走统一强调色：不显式给就会吃系统默认（深色实测为 #317af7，不是 #006cde）
            .caretColor(SettingsTheme.accent())
            .backgroundColor(SettingsTheme.background())
            .onChange((value: string) => {
              this.draft = value;
            })
          Button('取消')
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .fontSize(HosFontScale.px(14))
            .constraintSize({ minHeight: 40 })
            .margin({ left: 4 })
            .onClick(() => {
              this.cancel();
            })
          Button('确定')
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .fontSize(HosFontScale.px(14))
            .constraintSize({ minHeight: 40 })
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
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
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
            .fontSize(HosFontScale.px(13))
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
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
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
          .fontSize(HosFontScale.px(16))
          .fontColor(SettingsTheme.text())
          .width('100%')
          .textAlign(TextAlign.Start)
        if (hasSettingText(this.description)) {
          Text(this.description)
            .fontSize(HosFontScale.px(12))
            .fontColor(SettingsTheme.subText())
            .width('100%')
            .textAlign(TextAlign.Start)
            .margin({ top: 2 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text(this.displayText())
        .fontSize(HosFontScale.px(14))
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
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @Prop text: ResourceStr = '';

  build() {
    Text(this.text)
      .fontSize(HosFontScale.px(12))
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
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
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
          .fontSize(HosFontScale.px(20))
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
