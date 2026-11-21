import { ClickableSettingItem, DropdownSettingItem, SettingsGroup, SettingsPage, SettingsTheme, SwitchSettingItem } from '../components/SettingItems';
import { SettingSpec } from '../search/SettingSpec';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { ThemeSettings } from '../../../help/config/settings/ThemeSettings';
import { ColorHex, ColorPickerSheet } from '../../theme/ColorPickerSheet';

/**
 * 自定义颜色页。
 * Kotlin 源: ui/config/customTheme/CustomThemeScreen.kt(282) + CustomThemeContract.kt(62) + CustomThemeViewModel.kt(118)
 *
 * 结构与上游一致（两态）：
 *   1) 顶部开关「使用色板生成颜色」（theme_manage_use_palette_colors），checked = !enableDeepPersonalization
 *      —— 注意是**反的**：打开开关 = 用色板生成（关掉深度个性化），关掉 = 手动 12 个颜色；
 *   2) 开关打开（!enableDeepPersonalization）：种子色（白天/夜间）+ 调色板样式 + 偏好对比度 + 颜色规格；
 *   3) 开关关掉（enableDeepPersonalization）：白天 6 个颜色 + 夜间 6 个颜色，共 12 行，全接取色器。
 *
 * 落库字段与上游逐项对应（ThemeSettings）：themeColor / secondaryThemeColor / primaryTextColor /
 *   secondaryTextColor / themeBackgroundColor / labelContainerColor（+ 各自 *Night）、customPrimary /
 *   customNightPrimary、paletteStyle、customContrast、materialVersion、enableDeepPersonalization。
 *
 * 与上游的差异（ArkUI 适配 + 既有 bug，均已登记）：
 *   1) 上游用两个 ColorPickerSheet 区分「深度颜色」与「种子色」；本端用**同一个**取色器实例 + pickerKind 区分，
 *      行为等价（show/initialColor/onColorSelected 三条路径一样）。
 *   2) 上游颜色值为 0 时显示「点击选择」并且不画色块（formatColorOption → null）；本端照抄这个 0 = 未设置的语义。
 *   3) **颜色规格下拉：上游数组长度不匹配（既有 bug）**。displayEntries = R.array.materialVersion（5 项：
 *      Material 3 (2021) / Material 3 Expressive (2025) / Material Design / Miuix / Mochi），
 *      entryValues = R.array.materialVersion_value（只有 2 项：material3 / material3Expressive）；
 *      而 Material 分支是 displayEntries.forEachIndexed { index -> entryValues[index] }，点开下拉就会
 *      IndexOutOfBounds。本端不复刻崩溃：只列 2 个有取值的档位（与 value 数组一致），另 3 项不列。
 *   4) 种子色改完上游还会发 ApplyLegacyPrimarySeed 效果（写旧 View 主题库 ThemeStore），
 *      本端旧 View 主题库未移植，故只在 ThemeSettings 落库（customPrimary/customNightPrimary）。
 *   5) 深度颜色是否真的生效取决于 appTheme = '12'（Custom）；而 Custom 模式在 ThemeEngine 里因缺 MaterialKolor
 *      回落 GR（见 ThemeEngine.degradationOf），所以颜色会存下来、但当前不会生成 47 角色方案。
 */

/** 12 个颜色槽位（上游 enum CustomThemeColorSlot，顺序照抄） */
export class CustomThemeColorSlot {
  static readonly PRIMARY: number = 0;
  static readonly SECONDARY: number = 1;
  static readonly PRIMARY_TEXT: number = 2;
  static readonly SECONDARY_TEXT: number = 3;
  static readonly BACKGROUND: number = 4;
  static readonly LABEL_CONTAINER: number = 5;
  static readonly PRIMARY_NIGHT: number = 6;
  static readonly SECONDARY_NIGHT: number = 7;
  static readonly PRIMARY_TEXT_NIGHT: number = 8;
  static readonly SECONDARY_TEXT_NIGHT: number = 9;
  static readonly BACKGROUND_NIGHT: number = 10;
  static readonly LABEL_CONTAINER_NIGHT: number = 11;
}

/** 取色器目标（上游 CustomThemePicker：DeepColor(slot) / DaySeed / NightSeed） */
class PickerTarget {
  /** 0 = 未打开，1 = 深度颜色，2 = 白天种子色，3 = 夜间种子色 */
  kind: number = 0;
  slot: number = 0;

  constructor(kind: number, slot: number) {
    this.kind = kind;
    this.slot = slot;
  }
}

@Component
export struct CustomThemeScreen {
  onBack: () => void = () => {};

  @State private settings: ThemeSettings = SettingsGateways.theme.currentSettings;
  @State private pickerVisible: boolean = false;
  @State private pickerKind: number = 0;
  @State private pickerSlot: number = 0;
  @State private pickerInitial: number = 0;

  /** 上游 paletteStyle / customContrast / materialVersion 的显示名（取自 values-zh-rCN 的 array） */
  private static readonly PALETTE_LABELS: string[] =
    ['柔和', '中性', '鲜艳', '表现力', '彩虹', '水果拼盘', '单色', '仿真', '内容'];
  private static readonly PALETTE_VALUES: string[] =
    ['tonalSpot', 'neutral', 'vibrant', 'expressive', 'rainbow', 'fruitSalad', 'monochrome',
      'fidelity', 'content'];
  private static readonly CONTRAST_LABELS: string[] = ['默认', '较强', '最强'];
  private static readonly CONTRAST_VALUES: string[] = ['Default', 'Medium', 'High'];
  /** 只列与 value 数组对齐的 2 项（另 3 项上游会越界，见文件头差异 3） */
  private static readonly MATERIAL_LABELS: string[] =
    ['Material 3 (2021)', 'Material 3 Expressive (2025)'];
  private static readonly MATERIAL_VALUES: string[] = ['material3', 'material3Expressive'];

  private reload(): void {
    this.settings = SettingsGateways.theme.currentSettings;
  }

  private save(transform: (settings: ThemeSettings) => ThemeSettings): void {
    SettingsGateways.theme.update(transform);
    this.reload();
  }

  /** 上游 formatColorOption：0 表示未设置 → 返回空串，由界面显示「点击选择」 */
  private colorOption(argb: number): string {
    return argb === 0 ? '点击选择' : ColorHex.format(argb);
  }

  /** 上游 colorForPicker()：按当前选中的 target 取初始色 */
  private colorForSlot(slot: number): number {
    const s: ThemeSettings = this.settings;
    if (slot === CustomThemeColorSlot.PRIMARY) {
      return s.themeColor;
    } else if (slot === CustomThemeColorSlot.SECONDARY) {
      return s.secondaryThemeColor;
    } else if (slot === CustomThemeColorSlot.PRIMARY_TEXT) {
      return s.primaryTextColor;
    } else if (slot === CustomThemeColorSlot.SECONDARY_TEXT) {
      return s.secondaryTextColor;
    } else if (slot === CustomThemeColorSlot.BACKGROUND) {
      return s.themeBackgroundColor;
    } else if (slot === CustomThemeColorSlot.LABEL_CONTAINER) {
      return s.labelContainerColor;
    } else if (slot === CustomThemeColorSlot.PRIMARY_NIGHT) {
      return s.themeColorNight;
    } else if (slot === CustomThemeColorSlot.SECONDARY_NIGHT) {
      return s.secondaryThemeColorNight;
    } else if (slot === CustomThemeColorSlot.PRIMARY_TEXT_NIGHT) {
      return s.primaryTextColorNight;
    } else if (slot === CustomThemeColorSlot.SECONDARY_TEXT_NIGHT) {
      return s.secondaryTextColorNight;
    } else if (slot === CustomThemeColorSlot.BACKGROUND_NIGHT) {
      return s.themeBackgroundColorNight;
    }
    return s.labelContainerColorNight;
  }

  private openDeepColor(slot: number): void {
    this.pickerKind = 1;
    this.pickerSlot = slot;
    this.pickerInitial = this.colorForSlot(slot);
    this.pickerVisible = true;
  }

  private openSeed(day: boolean): void {
    this.pickerKind = day ? 2 : 3;
    this.pickerInitial = day ? this.settings.customPrimary : this.settings.customNightPrimary;
    this.pickerVisible = true;
  }

  /** 上游 selectColor：写对应槽位 */
  private onColorSelected(argb: number): void {
    const kind: number = this.pickerKind;
    const slot: number = this.pickerSlot;
    this.save((current: ThemeSettings): ThemeSettings => {
      const next: ThemeSettings = current.clone();
      if (kind === 2) {
        next.customPrimary = argb;
      } else if (kind === 3) {
        next.customNightPrimary = argb;
      } else if (slot === CustomThemeColorSlot.PRIMARY) {
        next.themeColor = argb;
      } else if (slot === CustomThemeColorSlot.SECONDARY) {
        next.secondaryThemeColor = argb;
      } else if (slot === CustomThemeColorSlot.PRIMARY_TEXT) {
        next.primaryTextColor = argb;
      } else if (slot === CustomThemeColorSlot.SECONDARY_TEXT) {
        next.secondaryTextColor = argb;
      } else if (slot === CustomThemeColorSlot.BACKGROUND) {
        next.themeBackgroundColor = argb;
      } else if (slot === CustomThemeColorSlot.LABEL_CONTAINER) {
        next.labelContainerColor = argb;
      } else if (slot === CustomThemeColorSlot.PRIMARY_NIGHT) {
        next.themeColorNight = argb;
      } else if (slot === CustomThemeColorSlot.SECONDARY_NIGHT) {
        next.secondaryThemeColorNight = argb;
      } else if (slot === CustomThemeColorSlot.PRIMARY_TEXT_NIGHT) {
        next.primaryTextColorNight = argb;
      } else if (slot === CustomThemeColorSlot.SECONDARY_TEXT_NIGHT) {
        next.secondaryTextColorNight = argb;
      } else if (slot === CustomThemeColorSlot.BACKGROUND_NIGHT) {
        next.themeBackgroundColorNight = argb;
      } else {
        next.labelContainerColorNight = argb;
      }
      return next;
    });
  }

  /** 上游 CustomColorSettingItem：标题 + 色值文字 + 圆形色块 */
  @Builder
  colorRow(title: string, slot: number) {
    ClickableSettingItem({
      title: title,
      option: this.colorOption(this.colorForSlot(slot)),
      onClickAction: () => {
        this.openDeepColor(slot);
      }
    })
  }

  @Builder
  colorPickerOverlay() {
    ColorPickerSheet({
      show: this.pickerVisible,
      initialColor: this.pickerInitial,
      surfaceColor: SettingsTheme.scheme().surfaceContainerLow,
      onSurfaceColor: SettingsTheme.text(),
      accentColor: SettingsTheme.accent(),
      containerColor: SettingsTheme.container(),
      outlineVariantColor: SettingsTheme.scheme().outlineVariant,
      errorColor: SettingsTheme.scheme().error,
      onDismiss: () => {
        this.pickerVisible = false;
      },
      onColorSelected: (argb: number) => {
        this.onColorSelected(argb);
      }
    })
  }

  build() {
    Column() {
      SettingsPage({ title: '自定义颜色', onBack: () => { this.onBack(); } }) {
        SettingsGroup() {
          SwitchSettingItem({
            title: '使用色板生成颜色',
            checked: !this.settings.enableDeepPersonalization,
            onCheckedChange: (value: boolean) => {
              this.save((current: ThemeSettings): ThemeSettings => {
                const next: ThemeSettings = current.clone();
                next.enableDeepPersonalization = !value;
                return next;
              });
            }
          })
        }

        if (this.settings.enableDeepPersonalization) {
          SettingsGroup({ title: '白天' }) {
            this.colorRow('主题色', CustomThemeColorSlot.PRIMARY);
            this.colorRow('次要主题色', CustomThemeColorSlot.SECONDARY);
            this.colorRow('主要字体色', CustomThemeColorSlot.PRIMARY_TEXT);
            this.colorRow('次要字体色', CustomThemeColorSlot.SECONDARY_TEXT);
            this.colorRow('背景色', CustomThemeColorSlot.BACKGROUND);
            this.colorRow('标签容器色', CustomThemeColorSlot.LABEL_CONTAINER);
          }
          SettingsGroup({ title: '夜间' }) {
            this.colorRow('主题色', CustomThemeColorSlot.PRIMARY_NIGHT);
            this.colorRow('次要主题色', CustomThemeColorSlot.SECONDARY_NIGHT);
            this.colorRow('主要字体色', CustomThemeColorSlot.PRIMARY_TEXT_NIGHT);
            this.colorRow('次要字体色', CustomThemeColorSlot.SECONDARY_TEXT_NIGHT);
            this.colorRow('背景色', CustomThemeColorSlot.BACKGROUND_NIGHT);
            this.colorRow('标签容器色', CustomThemeColorSlot.LABEL_CONTAINER_NIGHT);
          }
        } else {
          SettingsGroup({ title: '自定义颜色' }) {
            ClickableSettingItem({
              title: '种子色',
              description: '白天',
              option: this.colorOption(this.settings.customPrimary),
              onClickAction: () => {
                this.openSeed(true);
              }
            })
            ClickableSettingItem({
              title: '种子色',
              description: '夜间',
              option: this.colorOption(this.settings.customNightPrimary),
              onClickAction: () => {
                this.openSeed(false);
              }
            })
            DropdownSettingItem({
              title: '调色板样式',
              selectedValue: this.settings.paletteStyle,
              displayEntries: CustomThemeScreen.PALETTE_LABELS,
              entryValues: CustomThemeScreen.PALETTE_VALUES,
              onValueChange: (value: string) => {
                this.save((current: ThemeSettings): ThemeSettings => {
                  const next: ThemeSettings = current.clone();
                  next.paletteStyle = value;
                  return next;
                });
              }
            })
            DropdownSettingItem({
              title: '偏好对比度',
              selectedValue: this.settings.customContrast,
              displayEntries: CustomThemeScreen.CONTRAST_LABELS,
              entryValues: CustomThemeScreen.CONTRAST_VALUES,
              onValueChange: (value: string) => {
                this.save((current: ThemeSettings): ThemeSettings => {
                  const next: ThemeSettings = current.clone();
                  next.customContrast = value;
                  return next;
                });
              }
            })
            DropdownSettingItem({
              title: '颜色规格',
              selectedValue: this.settings.materialVersion,
              displayEntries: CustomThemeScreen.MATERIAL_LABELS,
              entryValues: CustomThemeScreen.MATERIAL_VALUES,
              onValueChange: (value: string) => {
                this.save((current: ThemeSettings): ThemeSettings => {
                  const next: ThemeSettings = current.clone();
                  next.materialVersion = value;
                  return next;
                });
              }
            })
          }
        }
      }
    }
    .width('100%')
    .height('100%')
    .overlay(this.colorPickerOverlay())
  }
}

/** 本页设置项清单（搜索索引的唯一来源：新增/删除设置项必须同步这里，否则搜不到） */
export const CUSTOM_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('custom.theme_manage_use_palette_colors', '使用色板生成颜色', '', ''),
  new SettingSpec('custom.seed_color.day', '种子色', '自定义颜色', '白天'),
  new SettingSpec('custom.seed_color.night', '种子色', '自定义颜色', '夜间'),
  new SettingSpec('custom.palette_style', '调色板样式', '自定义颜色', ''),
  new SettingSpec('custom.preferred_contrast', '偏好对比度', '自定义颜色', ''),
  new SettingSpec('custom.material_version', '颜色规格', '自定义颜色', ''),
];
