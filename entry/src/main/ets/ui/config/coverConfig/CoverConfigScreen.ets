import { ClickableSettingItem, DropdownSettingItem, SettingsGroup, SettingsPage, SwitchSettingItem, SettingsTheme } from '../components/SettingItems';
import { SettingSpec } from '../search/SettingSpec';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { ColorPickerSheet } from '../../theme/ColorPickerSheet';
import { ColorUtils } from '../../common/theme/ColorUtils';
import { CoverSettings } from '../../../help/config/settings/CoverSettings';
import { ConfigNav } from '../ConfigNav';

/**
 * 封面设置页。
 * Kotlin 源: ui/config/coverConfig/CoverConfigScreen.kt（573 行）+ CoverConfigViewModel.kt +
 *            CoverConfigContract.kt + CoverRuleConfigSheet.kt(83) + CoverAlbumManageScreen.kt(449) + CoverAlbumSelectSheet.kt(164)
 *
 * 分组与条目顺序照上游：
 *   无标题组：仅 WiFi / 封面规则 / 总是使用默认封面 / 默认封面 / 显示字体阴影 / 显示字体描边 /
 *     使用默认字体颜色 / 限制封面比例
 *   无标题组：封面信息方向
 *   网络书籍角标设置：网络书籍角标设置（exploreFilterState 四选一）
 *   白天：正文（文字颜色）/ 阴影（文字阴影颜色）/ 显示书名 / 显示作者
 *   夜间：同上四项（*Dark 字段）
 *
 * 与上游的差异（都是「依赖未移植能力」的占位，不含编造值）：
 *   1) 颜色四项（正文/阴影 × 白天夜间）上游打开 ColorPickerSheet；取色器与主题色板未移植，
 *      所以只把当前色值按上游的显示方式（"#" + Integer.toHexString 的大写）展示出来，点击提示未移植。
 *   2) 「封面规则」上游弹 CoverRuleConfigSheet（按正则/规则重取封面），规则引擎那侧没接，点击提示未移植。
 *   3) 「默认封面」上游弹 CoverAlbumSelectSheet（选择封面相册）；该选择页不在本批，默认封面仍走内置图，点击给提示。
 *   4) 相册管理页（CoverAlbumManageScreen 449 行）已移植：本页「封面相册」行进
 *      ui/config/coverConfig/CoverAlbumManageScreen.ets；相册数据层（CoverAlbumRepository）先于本页落地，可真实增删改。
 * 注意：颜色值没有写进任何新逻辑，只是 READ 出来展示 + 原样写回（本页没有颜色写入路径）。
 */
@Component
export struct CoverConfigScreen {
  onBack: () => void = () => {};
  @State private settings: CoverSettings = SettingsGateways.cover.currentSettings;
  /** 取色器状态：target 0=日间正文 1=日间阴影 2=夜间正文 3=夜间阴影 */
  @State private pickerVisible: boolean = false;
  @State private pickerInitial: number = 0xFF000000;
  @State private pickerTarget: number = 0;

  private reload(): void {
    this.settings = SettingsGateways.cover.currentSettings;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private save(transform: (settings: CoverSettings) => CoverSettings): void {
    SettingsGateways.cover.update(transform);
    this.reload();
  }

  /** 上游 option = "#" + Integer.toHexString(color).uppercase()（ARGB 整型按无符号十六进制显示） */
  private colorText(argb: number): string {
    return ColorUtils.toHex(argb);
  }

  /** 打开取色器（上游 CoverConfigSheet.Color(field)） */
  private openPicker(target: number, initial: number): void {
    this.pickerTarget = target;
    this.pickerInitial = initial;
    this.pickerVisible = true;
  }

  /** 取色器确认：按 target 写回对应字段（落库值与上游一致，都是一个 ARGB 整型） */
  private onColorPicked(argb: number): void {
    const target: number = this.pickerTarget;
    this.save((current: CoverSettings): CoverSettings => {
      const next: CoverSettings = current.clone();
      if (target === 0) {
        next.textColor = argb;
      } else if (target === 1) {
        next.shadowColor = argb;
      } else if (target === 2) {
        next.textColorDark = argb;
      } else {
        next.shadowColorDark = argb;
      }
      return next;
    });
  }

  /** 取色器浮层（挂在 SettingsPage 上，不改变页面布局） */
  @Builder
  colorPickerOverlay() {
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
      },
      onColorSelected: (argb: number) => {
        this.onColorPicked(argb);
      }
    })
  }

  build() {
    Column() {
    SettingsPage({ title: '封面设置', onBack: () => { this.onBack(); } }) {
      SettingsGroup() {
        SwitchSettingItem({
          title: '仅 WiFi',
          description: '仅在 WiFi 下加载网络封面',
          checked: this.settings.loadOnlyOnWifi,
          onCheckedChange: (value: boolean) => {
            this.save((current: CoverSettings): CoverSettings => {
              const next: CoverSettings = current.clone();
              next.loadOnlyOnWifi = value;
              return next;
            });
          }
        })
        ClickableSettingItem({
          title: '封面规则',
          description: '进入详情页时使用封面规则重新获取封面',
          onClickAction: () => {
            // TODO(CoverRuleConfigSheet + 规则引擎)：上游按规则重取封面。
            this.toast('封面规则设置尚未移植');
          }
        })
        SwitchSettingItem({
          title: '总是使用默认封面',
          description: '总是显示默认封面（不显示网络封面）',
          checked: this.settings.useDefaultCover,
          onCheckedChange: (value: boolean) => {
            this.save((current: CoverSettings): CoverSettings => {
              const next: CoverSettings = current.clone();
              next.useDefaultCover = value;
              return next;
            });
          }
        })
        ClickableSettingItem({
          title: '默认封面',
          description: '应用内置封面',
          onClickAction: () => {
            // 上游弹 CoverAlbumSelectSheet（选择封面相册）；该选择页不在本批，默认封面仍走内置图。
            this.toast('相册选择页尚未移植（当前使用应用内置封面）');
          }
        })
        ClickableSettingItem({
          title: '封面相册',
          description: '管理白天/夜间封面图集（相册数据已落盘；选择默认封面仍不可用）',
          onClickAction: () => {
            ConfigNav.openCoverAlbum();
          }
        })
        SwitchSettingItem({
          title: '显示字体阴影',
          checked: this.settings.showShadow,
          onCheckedChange: (value: boolean) => {
            this.save((current: CoverSettings): CoverSettings => {
              const next: CoverSettings = current.clone();
              next.showShadow = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '显示字体描边',
          checked: this.settings.showStroke,
          onCheckedChange: (value: boolean) => {
            this.save((current: CoverSettings): CoverSettings => {
              const next: CoverSettings = current.clone();
              next.showStroke = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '使用默认字体颜色',
          checked: this.settings.useDefaultColor,
          onCheckedChange: (value: boolean) => {
            this.save((current: CoverSettings): CoverSettings => {
              const next: CoverSettings = current.clone();
              next.useDefaultColor = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '限制封面比例',
          description: '开启时封面固定 5:7 显示；关闭后搜索、发现与书籍详情页封面按原图宽高比自适应',
          checked: this.settings.restrictCoverRatio,
          onCheckedChange: (value: boolean) => {
            this.save((current: CoverSettings): CoverSettings => {
              const next: CoverSettings = current.clone();
              next.restrictCoverRatio = value;
              return next;
            });
          }
        })
      }

      SettingsGroup() {
        DropdownSettingItem({
          title: '封面信息方向',
          selectedValue: this.settings.infoOrientation,
          displayEntries: ['竖向', '横向'],
          entryValues: ['0', '1'],
          onValueChange: (value: string) => {
            this.save((current: CoverSettings): CoverSettings => {
              const next: CoverSettings = current.clone();
              next.infoOrientation = value;
              return next;
            });
          }
        })
      }

      SettingsGroup({ title: '网络书籍角标设置' }) {
        DropdownSettingItem({
          title: '网络书籍角标设置',
          selectedValue: this.settings.exploreFilterState.toString(),
          displayEntries: ['全部显示', '隐藏已在书架的同源书籍', '隐藏已在书架的非同源书籍', '只显示不在书架的书籍'],
          entryValues: ['0', '1', '2', '3'],
          onValueChange: (value: string) => {
            this.save((current: CoverSettings): CoverSettings => {
              const next: CoverSettings = current.clone();
              next.exploreFilterState = Number.parseInt(value, 10);
              return next;
            });
          }
        })
      }

      SettingsGroup({ title: '白天' }) {
        ClickableSettingItem({
          title: '正文',
          option: this.colorText(this.settings.textColor),
          onClickAction: () => {
            this.openPicker(0, this.settings.textColor);
          }
        })
        ClickableSettingItem({
          title: '阴影',
          option: this.colorText(this.settings.shadowColor),
          onClickAction: () => {
            this.openPicker(1, this.settings.shadowColor);
          }
        })
        SwitchSettingItem({
          title: '显示书名',
          checked: this.settings.showName,
          onCheckedChange: (value: boolean) => {
            this.save((current: CoverSettings): CoverSettings => {
              const next: CoverSettings = current.clone();
              next.showName = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '显示作者',
          checked: this.settings.showAuthor,
          onCheckedChange: (value: boolean) => {
            this.save((current: CoverSettings): CoverSettings => {
              const next: CoverSettings = current.clone();
              next.showAuthor = value;
              return next;
            });
          }
        })
      }

      SettingsGroup({ title: '夜间' }) {
        ClickableSettingItem({
          title: '正文',
          option: this.colorText(this.settings.textColorDark),
          onClickAction: () => {
            this.openPicker(2, this.settings.textColorDark);
          }
        })
        ClickableSettingItem({
          title: '阴影',
          option: this.colorText(this.settings.shadowColorDark),
          onClickAction: () => {
            this.openPicker(3, this.settings.shadowColorDark);
          }
        })
        SwitchSettingItem({
          title: '显示书名',
          checked: this.settings.showNameDark,
          onCheckedChange: (value: boolean) => {
            this.save((current: CoverSettings): CoverSettings => {
              const next: CoverSettings = current.clone();
              next.showNameDark = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '显示作者',
          checked: this.settings.showAuthorDark,
          onCheckedChange: (value: boolean) => {
            this.save((current: CoverSettings): CoverSettings => {
              const next: CoverSettings = current.clone();
              next.showAuthorDark = value;
              return next;
            });
          }
        })
      }
    }
    }
    .width('100%')
    .height('100%')
    .overlay(this.colorPickerOverlay())
  }
}

/** 本页设置项清单（搜索索引的唯一来源：新增/删除设置项必须同步这里，否则搜不到） */
export const COVER_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('cover.only_wifi', '仅 WiFi', '', '仅在 WiFi 下加载网络封面'),
  new SettingSpec('cover.cover_rule', '封面规则', '', '进入详情页时使用封面规则重新获取封面'),
  new SettingSpec('cover.use_default_cover', '总是使用默认封面', '', '总是显示默认封面（不显示网络封面）'),
  new SettingSpec('cover.default_cover', '默认封面', '', ''),
  new SettingSpec('cover.cover_album', '封面相册', '', '管理白天/夜间封面图集（选择默认封面仍不可用）'),
  new SettingSpec('cover.cover_show_shadow', '显示字体阴影', '', ''),
  new SettingSpec('cover.cover_show_stroke', '显示字体描边', '', ''),
  new SettingSpec('cover.default_color', '使用默认字体颜色', '', ''),
  new SettingSpec('cover.cover_restrict_ratio', '限制封面比例', '',
    '开启时封面固定 5:7 显示；关闭后搜索、发现与书籍详情页封面按原图宽高比自适应'),
  new SettingSpec('cover.cover_info_orientation', '封面信息方向', '', ''),
  new SettingSpec('cover.network_book_badge_setting', '网络书籍角标设置', '网络书籍角标设置', ''),
  new SettingSpec('cover.text_color.day', '正文', '白天', ''),
  new SettingSpec('cover.text_shadow_color.day', '阴影', '白天', ''),
  new SettingSpec('cover.cover_show_name.day', '显示书名', '白天', '封面上显示书名'),
  new SettingSpec('cover.cover_show_author.day', '显示作者', '白天', '封面上显示作者'),
  new SettingSpec('cover.text_color.night', '正文', '夜间', ''),
  new SettingSpec('cover.text_shadow_color.night', '阴影', '夜间', ''),
  new SettingSpec('cover.cover_show_name.night', '显示书名', '夜间', '封面上显示书名'),
  new SettingSpec('cover.cover_show_author.night', '显示作者', '夜间', '封面上显示作者'),
];
