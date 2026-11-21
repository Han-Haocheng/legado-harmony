import { ClickableSettingItem, DropdownSettingItem, SettingsGroup, SettingsPage, SwitchSettingItem } from '../components/SettingItems';
import { SettingSpec } from '../search/SettingSpec';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { CoverSettings } from '../../../help/config/settings/CoverSettings';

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
 *   3) 「默认封面」上游弹 CoverAlbumSelectSheet（封面相册，含日间/夜间图片集），
 *      CoverAlbum 数据层（CoverAlbumManageViewModel 169 行 + 相册存储）未移植，这里只显示内置封面文案，点击提示未移植。
 *   4) 相册管理页（CoverAlbumManageScreen 449 行）不在本页内，属另一张卡。
 * 注意：颜色值没有写进任何新逻辑，只是 READ 出来展示 + 原样写回（本页没有颜色写入路径）。
 */
@Component
export struct CoverConfigScreen {
  onBack: () => void = () => {};
  @State private settings: CoverSettings = SettingsGateways.cover.currentSettings;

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
    return '#' + (argb >>> 0).toString(16).toUpperCase();
  }

  build() {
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
            // TODO(CoverAlbum)：上游弹 CoverAlbumSelectSheet，相册数据层未移植。
            this.toast('封面相册尚未移植（当前使用应用内置封面）');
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
            // TODO(ColorPickerSheet)：取色器与色板未移植，只读展示当前色值。
            this.toast('颜色选择器尚未移植');
          }
        })
        ClickableSettingItem({
          title: '阴影',
          option: this.colorText(this.settings.shadowColor),
          onClickAction: () => {
            this.toast('颜色选择器尚未移植');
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
            this.toast('颜色选择器尚未移植');
          }
        })
        ClickableSettingItem({
          title: '阴影',
          option: this.colorText(this.settings.shadowColorDark),
          onClickAction: () => {
            this.toast('颜色选择器尚未移植');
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
}

/** 本页设置项清单（搜索索引的唯一来源：新增/删除设置项必须同步这里，否则搜不到） */
export const COVER_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('cover.only_wifi', '仅 WiFi', '', '仅在 WiFi 下加载网络封面'),
  new SettingSpec('cover.cover_rule', '封面规则', '', '进入详情页时使用封面规则重新获取封面'),
  new SettingSpec('cover.use_default_cover', '总是使用默认封面', '', '总是显示默认封面（不显示网络封面）'),
  new SettingSpec('cover.default_cover', '默认封面', '', ''),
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
