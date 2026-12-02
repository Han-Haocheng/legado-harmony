/**
 * 自定义主题颜色。上游：ui/config/customTheme/CustomThemeScreen.kt（282 行）
 *   + CustomThemeViewModel.kt（118 行） + CustomThemeContract.kt
 *   + CustomThemeRouteScreen.kt（38 行，效果通道并入本文件：上游只做 ApplyLegacyPrimarySeed / 失败 toast，
 *     本端没有 ThemeStore 可写，见文件末「不可用」）。
 *
 * 组件映射（docs/ui-baseline.md §4）：
 *   AppScaffold + GlassMediumFlexibleTopAppBar → SettingsPage
 *   SplicedColumnGroup（白天/夜间各 1 组）       → SettingsGroup
 *   SearchableSetting（搜索索引）               → 不登记（避免与并行车道的 SettingsSearchCatalog 冲突，见文件末）
 *   SwitchSettingItem（使用调色板颜色）         → SwitchSettingItem（取反语义与上游一致）
 *   ClickableSettingItem + ColorSwatch          → ClickableSettingItem（option 显示 #AARRGGBB 文本；无 trailing 插槽）
 *   DropdownListSettingItem                     → DropdownSettingItem
 *   ColorPickerSheet                            → ui/theme/ColorPickerSheet（同一组件）
 *   Snackbar / Toast                            → promptAction.showToast
 *
 * 功能点清单：
 *   [x] 1. 总开关「使用调色板颜色」（= 上游 enableDeepPersonalization 取反）
 *   [x] 2. 白天主色            [x] 3. 白天次色
 *   [x] 4. 白天主文字色        [x] 5. 白天次文字色
 *   [x] 6. 白天背景色          [x] 7. 白天标签容器色
 *   [x] 8. 夜间主色            [x] 9. 夜间次色
 *   [x] 10. 夜间主文字色       [x] 11. 夜间次文字色
 *   [x] 12. 夜间背景色         [x] 13. 夜间标签容器色
 *   [x] 14. 白天种子色（customPrimary）
 *   [x] 15. 夜间种子色（customNightPrimary）
 *   [x] 16. 调色板风格 paletteStyle（9 值）
 *   [x] 17. 对比度 customContrast（3 值）
 *   [x] 18. Material 版本 materialVersion（2 值）
 *   [x] 19. 取色器（同一浮层服务 14 个入口，选中即写盘并收起）
 *   [ ] 20. 槽位颜色参与界面渲染：**不可用**，见下
 *
 * 不可用（如实标注，不在页面里假装生效）：
 *   · 12 个槽位色 + 2 个种子色写入 ThemeSettings 后，**当前 UI 不读取**——UI 颜色全部取系统色板
 *     （$r('sys.color.*') / HosTokens），这是已登记的 C 类偏差（docs/known-deviations.md「UI 配色走系统色板」，
 *     ui/config/PORTING.md §5 ⑥）。本页因此只能保证「存得住、能被主题包导出带走」，改完看不到颜色变化；
 *     页面顶部与每行选项都可核对（改完重进页面值仍在、界面不变）。
 *   · 上游 RouteScreen 的 ApplyLegacyPrimarySeed 效果（写 ThemeStore.primaryColor）本端无 ThemeStore，**不可用**。
 *
 * 数据：help/config/settings/SettingsGateways.theme（ConfigGateway<ThemeSettings>，真实读写 Preferences；
 *   ThemeSettings 的 12 槽位 + customPrimary/customNightPrimary/paletteStyle/customContrast/materialVersion 字段
 *   均为数据面既有字段，本页不新造数据层、不新加键）。
 */
import {
  ClickableSettingItem,
  DropdownSettingItem,
  SettingsGroup,
  SettingsHintText,
  SettingsPage,
  SettingsTheme,
  SwitchSettingItem
} from '../components/SettingItems';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { ThemeSettings } from '../../../help/config/settings/ThemeSettings';
import { ColorPickerSheet } from '../../theme/ColorPickerSheet';
import { Logger } from '../../../utils/AppLog';

const PICKER_NONE: number = 0;
/** 1..12 = 12 个槽位；13 = 白天种子；14 = 夜间种子（与上游 CustomThemeColorSlot 顺序一致） */
const PICKER_DAY_SEED: number = 13;
const PICKER_NIGHT_SEED: number = 14;

const PALETTE_STYLE_NAMES: string[] = ['TonalSpot', 'Neutral', 'Vibrant', 'Expressive', 'Rainbow',
  'FruitSalad', 'Monochrome', 'Fidelity', 'Content'];
const PALETTE_STYLE_VALUES: string[] = ['tonalSpot', 'neutral', 'vibrant', 'expressive', 'rainbow',
  'fruitSalad', 'monochrome', 'fidelity', 'content'];
const CONTRAST_NAMES: string[] = ['Default', 'High', 'Maximum'];
const CONTRAST_VALUES: string[] = ['Default', 'High', 'Maximum'];
const MATERIAL_VERSION_NAMES: string[] = ['Material 3 (2021)', 'Material 3 Expressive (2025)'];
const MATERIAL_VERSION_VALUES: string[] = ['material3', 'material3Expressive'];

class ColorSlotRow {
  readonly slot: number;
  readonly title: string;

  constructor(slot: number, title: string) {
    this.slot = slot;
    this.title = title;
  }
}

const DAY_SLOTS: ColorSlotRow[] = [
  new ColorSlotRow(1, '主色'),
  new ColorSlotRow(2, '次色'),
  new ColorSlotRow(3, '主文字色'),
  new ColorSlotRow(4, '次文字色'),
  new ColorSlotRow(5, '背景色'),
  new ColorSlotRow(6, '标签容器色')
];

const NIGHT_SLOTS: ColorSlotRow[] = [
  new ColorSlotRow(7, '主色'),
  new ColorSlotRow(8, '次色'),
  new ColorSlotRow(9, '主文字色'),
  new ColorSlotRow(10, '次文字色'),
  new ColorSlotRow(11, '背景色'),
  new ColorSlotRow(12, '标签容器色')
];

@Component
export struct CustomThemeScreen {
  onBack: () => void = () => {};
  @State private settings: ThemeSettings = new ThemeSettings();
  @State private activePicker: number = PICKER_NONE;
  @State private pickerVisible: boolean = false;
  @State private pickerInitial: number = 0xFF000000;

  aboutToAppear(): void {
    this.reload();
  }

  private reload(): void {
    this.settings = SettingsGateways.theme.currentSettings;
  }

  private save(transform: (current: ThemeSettings) => ThemeSettings): void {
    try {
      SettingsGateways.theme.update(transform);
      this.reload();
    } catch (error) {
      Logger.error('CustomThemeScreen.save failed: ' + (error as Error).message);
      this.toast('保存失败：' + (error as Error).message);
    }
  }

  private updateFlag(apply: (next: ThemeSettings) => void): void {
    this.save((current: ThemeSettings): ThemeSettings => {
      const next: ThemeSettings = current.clone();
      apply(next);
      return next;
    });
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  // ------------------------------------------------------------ 取色

  private colorOfSlot(slot: number): number {
    const s: ThemeSettings = this.settings;
    if (slot === 1) { return s.themeColor; }
    if (slot === 2) { return s.secondaryThemeColor; }
    if (slot === 3) { return s.primaryTextColor; }
    if (slot === 4) { return s.secondaryTextColor; }
    if (slot === 5) { return s.themeBackgroundColor; }
    if (slot === 6) { return s.labelContainerColor; }
    if (slot === 7) { return s.themeColorNight; }
    if (slot === 8) { return s.secondaryThemeColorNight; }
    if (slot === 9) { return s.primaryTextColorNight; }
    if (slot === 10) { return s.secondaryTextColorNight; }
    if (slot === 11) { return s.themeBackgroundColorNight; }
    if (slot === 12) { return s.labelContainerColorNight; }
    if (slot === PICKER_DAY_SEED) { return s.customPrimary; }
    if (slot === PICKER_NIGHT_SEED) { return s.customNightPrimary; }
    return 0;
  }

  private openPicker(slot: number): void {
    this.activePicker = slot;
    this.pickerInitial = this.colorOfSlot(slot) === 0 ? 0xFF000000 : this.colorOfSlot(slot);
    this.pickerVisible = true;
  }

  private onColorPicked(argb: number): void {
    this.pickerVisible = false;
    const slot: number = this.activePicker;
    this.activePicker = PICKER_NONE;
    if (slot === PICKER_NONE) {
      return;
    }
    this.updateFlag((next: ThemeSettings): void => {
      if (slot === 1) { next.themeColor = argb; }
      else if (slot === 2) { next.secondaryThemeColor = argb; }
      else if (slot === 3) { next.primaryTextColor = argb; }
      else if (slot === 4) { next.secondaryTextColor = argb; }
      else if (slot === 5) { next.themeBackgroundColor = argb; }
      else if (slot === 6) { next.labelContainerColor = argb; }
      else if (slot === 7) { next.themeColorNight = argb; }
      else if (slot === 8) { next.secondaryThemeColorNight = argb; }
      else if (slot === 9) { next.primaryTextColorNight = argb; }
      else if (slot === 10) { next.secondaryTextColorNight = argb; }
      else if (slot === 11) { next.themeBackgroundColorNight = argb; }
      else if (slot === 12) { next.labelContainerColorNight = argb; }
      else if (slot === PICKER_DAY_SEED) { next.customPrimary = argb; }
      else if (slot === PICKER_NIGHT_SEED) { next.customNightPrimary = argb; }
    });
  }

  /** 上游 formatColorOption：Integer.toHexString(colorValue).uppercase()，0 视为未选 */
  private colorText(color: number): string {
    if (color === 0) {
      return '点击选择';
    }
    const unsigned: number = color >>> 0;
    let hex: string = unsigned.toString(16).toUpperCase();
    while (hex.length < 8) {
      hex = '0' + hex;
    }
    return '#' + hex;
  }

  // ------------------------------------------------------------ 视图

  @Builder
  deepColorRow(row: ColorSlotRow) {
    ClickableSettingItem({
      title: row.title,
      option: this.colorText(this.colorOfSlot(row.slot)),
      onClickAction: () => {
        this.openPicker(row.slot);
      }
    })
  }

  @Builder
  pickerOverlay() {
    ColorPickerSheet({
      show: this.pickerVisible,
      initialColor: this.pickerInitial,
      surfaceColor: SettingsTheme.surfaceLow(),
      onSurfaceColor: SettingsTheme.text(),
      accentColor: SettingsTheme.accent(),
      containerColor: SettingsTheme.container(),
      outlineVariantColor: SettingsTheme.outline(),
      errorColor: SettingsTheme.danger(),
      onDismiss: () => {
        this.pickerVisible = false;
        this.activePicker = PICKER_NONE;
      },
      onColorSelected: (argb: number) => {
        this.onColorPicked(argb);
      }
    })
  }

  build() {
    Column() {
      SettingsPage({ title: '自定义主题颜色', onBack: () => { this.onBack(); } }) {
        SettingsHintText({
          text: '这里保存 12 个颜色槽位 + 种子色/风格/对比度/Material 版本（写 ThemeSettings，'
            + '可随主题包导出）。注意：当前界面颜色全部取系统色板，槽位色不参与渲染——'
            + '保存后不会改变界面外观（已登记 C 类偏差：docs/known-deviations.md「UI 配色走系统色板」）。'
        })

        SettingsGroup() {
          SwitchSettingItem({
            title: '使用调色板颜色',
            description: '开启时按种子色生成整套色板；关闭时改用下面的 12 个槽位颜色覆盖',
            checked: !this.settings.enableDeepPersonalization,
            onCheckedChange: (value: boolean) => {
              this.updateFlag((next: ThemeSettings): void => {
                next.enableDeepPersonalization = !value;
              });
            }
          })
        }

        if (this.settings.enableDeepPersonalization) {
          SettingsGroup({ title: '白天' }) {
            ForEach(DAY_SLOTS, (row: ColorSlotRow) => {
              this.deepColorRow(row)
            }, (row: ColorSlotRow) => row.slot.toString())
          }
          SettingsGroup({ title: '夜间' }) {
            ForEach(NIGHT_SLOTS, (row: ColorSlotRow) => {
              this.deepColorRow(row)
            }, (row: ColorSlotRow) => row.slot.toString())
          }
        } else {
          SettingsGroup({ title: '种子色' }) {
            ClickableSettingItem({
              title: '白天种子色',
              description: '生成白天色板的主色种子（customPrimary）',
              option: this.colorText(this.settings.customPrimary),
              onClickAction: () => {
                this.openPicker(PICKER_DAY_SEED);
              }
            })
            ClickableSettingItem({
              title: '夜间种子色',
              description: '生成夜间色板的主色种子（customNightPrimary）',
              option: this.colorText(this.settings.customNightPrimary),
              onClickAction: () => {
                this.openPicker(PICKER_NIGHT_SEED);
              }
            })
          }

          SettingsGroup({ title: '色板生成' }) {
            DropdownSettingItem({
              title: '调色板风格',
              selectedValue: this.settings.paletteStyle,
              displayEntries: PALETTE_STYLE_NAMES,
              entryValues: PALETTE_STYLE_VALUES,
              onValueChange: (value: string) => {
                this.updateFlag((next: ThemeSettings): void => {
                  next.paletteStyle = value;
                });
              }
            })
            DropdownSettingItem({
              title: '对比度',
              selectedValue: this.settings.customContrast,
              displayEntries: CONTRAST_NAMES,
              entryValues: CONTRAST_VALUES,
              onValueChange: (value: string) => {
                this.updateFlag((next: ThemeSettings): void => {
                  next.customContrast = value;
                });
              }
            })
            DropdownSettingItem({
              title: 'Material 版本',
              selectedValue: this.settings.materialVersion,
              displayEntries: MATERIAL_VERSION_NAMES,
              entryValues: MATERIAL_VERSION_VALUES,
              onValueChange: (value: string) => {
                this.updateFlag((next: ThemeSettings): void => {
                  next.materialVersion = value;
                });
              }
            })
          }
        }

        SettingsHintText({
          text: '不可用：上游保存种子色时还会写 ThemeStore.primaryColor（旧版主色），本端没有 ThemeStore；'
            + '「槽位色生效于界面」同样不可用（见页顶说明）。数据本身读写正常，可被主题包导出带走。'
        })
      }
    }
    .width('100%')
    .height('100%')
    .overlay(this.pickerOverlay())
  }
}
