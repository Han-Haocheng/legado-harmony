// DEBUG-ONLY: 正式版应移除（组件预览页，不参与主流程）
import { ReadTheme } from '../../common/Constants';
import { AppText, AppTextStyle } from './components/AppText';
import { AppScaffold } from './components/AppScaffold';
import {
  GlassMediumFlexibleTopAppBar,
  TopBarActionButton,
  TopBarNavigationButton,
  TopBarTextActionButton
} from './components/TopBar';
import {
  ActionChip,
  AppIconButton,
  MediumOutlinedButton,
  MediumPlainButton,
  MediumTonalButton,
  SmallPlainButton,
  SmallTonalButton
} from './components/Buttons';
import { GlassCard, InfoCard, NormalCard, TextCard } from './components/Cards';
import { SettingItemDivider, SplicedColumnGroup } from './components/SplicedColumnGroup';
import { InputRow, NavRow, SwitchRow } from '../common';
import { EmptyMessage } from './components/EmptyMessage';
import {
  AppCircularProgressIndicator,
  AppContainedLoadingIndicator,
  AppLinearProgressIndicator
} from './components/ProgressIndicators';
import { AppTextField } from './components/AppTextField';
import { AppTabRow } from './components/AppTabRow';
import { AppIcon, AppIcons } from './components/AppIcon';
import { BookCoverView } from './components/BookCoverView';
import { AppAlertDialog } from './components/AppAlertDialog';
import { AppModalBottomSheet } from './components/AppModalBottomSheet';
import { RoundDropdownMenuItem, RoundDropdownMenuItemView, roundMenuElements } from './components/RoundDropdownMenu';
import {
  TinyClickableSettingItem,
  TinyColorSettingItem,
  TinyDropdownSettingItem,
  TinySettingItem,
  TinySliderSettingItem,
  TinySwitchSettingItem
} from './components/TinySettingItems';
import { AppFloatingActionButton } from './components/AppFloatingActionButton';
import { AppCheckbox, AppCheckboxItem, CheckboxGroupContainer } from './components/AppCheckbox';
import { LoadMoreFooter } from './components/LoadMoreFooter';
import { AppSearchBar, CompactSearchField, SearchBar } from './components/SearchBars';
import { InteractionState, ListScaffold, ListUiState, SelectableItem } from './components/ListScaffold';
import {
  SearchableSetting,
  SearchableSettingsList,
  SettingSearchTarget,
  SettingsSearchJump
} from './components/SearchableSetting';
import { CustomColorSettingItem, DropdownListSettingItem, SliderSettingItem } from './components/SettingRows';
import {
  CompactClickableSettingItem,
  CompactDropdownSettingItem,
  CompactSliderSettingItem,
  CompactSwitchSettingItem
} from './components/CompactSettingItems';
import { PillDivider, SectionTitle } from './components/SectionBits';
import { MenuItemIcon } from './components/RoundDropdownMenu';
import { HosColors, HosRadius, HosSpacing } from '../theme/HosTokens';

/**
 * 组件库自检页（不是业务页面，不进 main_pages）。
 *
 * 存在理由：本轮所有组件还没有被业务页面引用，探针只能证明「组件自身能编译」，证不了
 * 「调用方按文档传参能编译」。本页把每个组件实例化一次，把这件事变成编译期可验证的，
 * 同时给后续接线的人一份可直接抄的参数样例。
 *
 * ⚠ 关键用法约束（实测口径，2026-12-15 按 #451 修正）：
 *   1) 禁止裸传 `@Builder` 方法引用（`content: this.myBuilder`）——@Builder 跨组件传递时
 *      this 会漂到**调用点组件**，方法体内读 `this.xxx` 拿到 undefined 而崩溃（#451）。
 *   2) 正确形态两种：尾随闭包（`MyCard() { ... }`），或**只含一句方法调用的箭头**
 *      （`content: () => { this.myBuilder() }`，this 钉回声明组件）。
 *   3) 箭头里**不要写 UI 语句**——`content: () => { Scroll() { ... } }` 会报一堆
 *      "';' expected" / "Using this inside stand-alone functions is not supported"。
 *   官方对照表见 ArkTS 18-arkts-rules/arkts-ui-extension.md §2.2。
 */
@Component
export struct WidgetGalleryScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State textDraft: string = '';
  @State switchOn: boolean = true;
  @State tabSelected: number = 0;
  @State chipSelected: boolean = false;
  @State sheetVisible: boolean = false;
  @State dialogVisible: boolean = false;
  @State sliderValue: number = 40;
  @State dropdownValue: string = 'b';
  @State checkboxOn: boolean = true;
  @State compactQuery: string = '';
  @State scaffoldQuery: string = '';
  @State footerLoading: boolean = false;
  @State footerEnd: boolean = false;
  @State searchExpanded: boolean = false;
  @State searchQuery: string = '';
  @State jumpStatus: string = '';
  /** 路由宿主传入：顶栏返回键（调试页，不进主 Tab） */
  onBack: () => void = () => {};
  private settingsScroller: Scroller = new Scroller();

  private menuItems(): RoundDropdownMenuItem[] {
    const items: RoundDropdownMenuItem[] = [];
    items.push(new RoundDropdownMenuItem('刷新', () => {
    }));
    items.push(new RoundDropdownMenuItem('删除', () => {
    }, false));
    return items;
  }

  // ---------------------------------------------------------------- 各槽位 builder

  /** 视觉验收用的规格行：组件 · 上游文件 · 关键尺寸（截图时对照用） */
  @Builder
  specLine(text: string) {
    Row() {
      AppText({ text: text, style: AppTextStyle.LABEL_SMALL, maxLines: 4 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 2, bottom: 6 })
  }

  @Builder
  sectionTitle(title: string) {
    AppText({ text: title, style: AppTextStyle.LABEL_MEDIUM, maxLines: 1 })
      .padding({ left: 16, right: 16, top: 16, bottom: 6 })
      .width('100%')
  }

  @Builder
  topBarActions() {
    Row() {
      TopBarActionButton({
        icon: AppIcons.REFRESH,
        contentDescription: '刷新',
        isEnabled: true,
        onTap: () => {
        }
      })
      TopBarTextActionButton({
        text: '保存',
        isEnabled: true,
        onTap: () => {
        }
      })
    }
  }

  @Builder
  topBarSlot() {
    GlassMediumFlexibleTopAppBar({
      title: '组件库自检',
      subtitle: '开发调试页，正式版应移除',
      onNavigationTap: () => {
        this.onBack();
      },
      actions: () => { this.topBarActions() }
    })
  }

  @Builder
  normalCardContent() {
    AppText({ text: 'NormalCard 内容', style: AppTextStyle.BODY_MEDIUM })
  }

  @Builder
  glassCardContent() {
    AppText({ text: 'GlassCard 内容', style: AppTextStyle.BODY_MEDIUM })
  }

  @Builder
  settingItemsSlot() {
    NavRow({
      title: '书源管理',
      description: '新建 • 导入 • 编辑',
      onClickAction: () => {
      }
    })
    SettingItemDivider()
    SwitchRow({
      title: '开关项',
      checked: this.switchOn,
      onCheckedChange: (value: boolean) => {
        this.switchOn = value;
      }
    })
    SettingItemDivider()
    NavRow({
      title: '通用行',
      description: '描述',
      option: '值',
      onClickAction: () => {
      }
    })
    SettingItemDivider()
    SwitchRow({
      title: '组件库开关行',
      description: '样式取组件库令牌',
      checked: this.switchOn,
      onCheckedChange: (value: boolean) => {
        this.switchOn = value;
      }
    })
    SettingItemDivider()
    InputRow({
      title: '输入项',
      value: this.textDraft,
      onConfirm: (value: string) => {
        this.textDraft = value;
      }
    })
  }

  @Builder
  scaffoldContent() {
    Scroll() {
      Column() {
        Row() {
          AppText({ text: '开发调试页，正式版应移除（debug/widget_gallery）', style: AppTextStyle.BODY_SMALL })
        }
        .width('100%')
        .padding(12)
        .margin({ left: 16, right: 16, top: 8 })
        .borderRadius(HosRadius.grid)
        .border({ width: 1, color: HosColors.emphasize })

        this.sectionTitle('文本 / 图标')
        this.specLine('AppText · text/AppText.kt · 三档 15/13/12sp ｜ AppIcon · text/AppIcon.kt · 字符替身(AppIcons) ｜ AppIconButton · 40 圆形 ｜ TopBarNavigationButton · topBar/TopBar.kt · 44 见方')
        Row({ space: HosSpacing.md }) {
          AppIcon({ icon: AppIcons.SEARCH, contentDescription: '搜索', iconSize: 20 })
          AppIconButton({
            icon: AppIcons.MORE,
            description: '更多',
            isEnabled: true,
            iconSize: 40,
            onTap: () => {
            }
          })
          TopBarNavigationButton({
            contentDescription: '返回',
            onTap: () => {
            }
          })
          Text('更多')
            .bindMenu(roundMenuElements(this.menuItems()))
        }
        .padding({ left: 16, right: 16 })

        this.sectionTitle('按钮')
        this.specLine('SmallPlain/SmallTonal · button/series/SmallButton.kt · 高 32 / 圆角 16 ｜ MediumTonal/MediumPlain/MediumOutlined · MediumButton.kt · 高 40 / 圆角 20 ｜ ActionChip · 高 32 / 圆角 16 ｜ TextCard · 内边距 8x4 / 圆角 8')
        Row({ space: HosSpacing.sm }) {
          SmallPlainButton({ text: '小文字', isEnabled: true, onTap: () => {
          } })
          SmallTonalButton({ text: '小填充', isEnabled: true, onTap: () => {
          } })
        }
        .padding({ left: 16, right: 16, top: 4 })

        Row({ space: HosSpacing.sm }) {
          MediumTonalButton({ text: '主操作', isEnabled: true, onTap: () => {
          } })
          MediumPlainButton({ text: '文字', isEnabled: true, onTap: () => {
          } })
          MediumOutlinedButton({ text: '描边', isEnabled: true, onTap: () => {
          } })
        }
        .padding({ left: 16, right: 16, top: 8 })

        Row({ space: HosSpacing.sm }) {
          ActionChip({
            label: '标签',
            selected: this.chipSelected,
            onTap: () => {
              this.chipSelected = !this.chipSelected;
            }
          })
          TextCard({ text: '一行小字', icon: AppIcons.INFO, onTap: () => {
          } })
        }
        .padding({ left: 16, right: 16, top: 8 })

        this.sectionTitle('卡片')
        this.specLine('NormalCard / GlassCard · card/GlassCard.kt · 圆角 16 / 内边距 12 ｜ InfoCard · 内边距 14 / 圆角 16')
        NormalCard({ clickable: true, onTap: () => {
        }, content: () => { this.normalCardContent() } })
          .margin({ left: 16, right: 16 })

        GlassCard({ content: () => { this.glassCardContent() } })
          .margin({ left: 16, right: 16, top: 8 })

        InfoCard({
          text: 'InfoCard 提示条',
          actionIcon: AppIcons.CLOSE,
          actionDescription: '关闭提示',
          onAction: () => {
          }
        })
          .margin({ left: 16, right: 16, top: 8 })

        this.sectionTitle('分组 / 设置项')
        this.specLine('SplicedColumnGroup · SplicedColumnGroup.kt · 圆角 12 + 1px 分隔 ｜ Clickable/Switch/SettingItem · settingItem/*.kt · 高 56 / 左右 16 ｜ InputSettingItem · 输入框高 40')
        SplicedColumnGroup({ title: '规则', items: () => { this.settingItemsSlot() } })
          .margin({ left: 16, right: 16 })

        this.sectionTitle('输入 / 标签页')
        this.specLine('AppTextField · textField/AppTextField.kt · 高 40 / 描边 1 / 圆角 8 ｜ AppTabRow · tabRow/AppTabRow.kt · 高 40 / 指示条厚度 3')
        AppTextField({
          label: '分组名称',
          placeholder: '输入名称',
          value: this.textDraft,
          supportingText: '支持辅助说明',
          onValueChange: (value: string) => {
            this.textDraft = value;
          }
        })
          .margin({ left: 16, right: 16 })

        AppTabRow({
          titles: ['书籍', '目录', '评论'],
          selectedIndex: this.tabSelected,
          onSelect: (index: number) => {
            this.tabSelected = index;
          }
        })

        this.sectionTitle('进度 / 空态 / 封面')
        this.specLine('AppCircularProgressIndicator · progress=-1 无限旋转 ｜ AppLinearProgressIndicator · 高 4 / 圆角 2 ｜ EmptyMessage · 上下内边距 32 ｜ BookCoverView · 2:3 / 圆角 4（示例 72x100）')
        Row({ space: 16 }) {
          AppCircularProgressIndicator({ progress: -1 })
          AppCircularProgressIndicator({ progress: 0.4 })
          AppContainedLoadingIndicator({ text: '加载中…' })
        }
        .padding({ left: 16, right: 16 })

        AppLinearProgressIndicator({ progress: 0.6 })
          .margin({ left: 16, right: 16, top: 8 })

        EmptyMessage({
          text: '书架还是空的',
          detail: '导入本地书或从书源搜书',
          actionText: '去搜书',
          onAction: () => {
          }
        })

        Row({ space: HosSpacing.md }) {
          BookCoverView({ name: '示例书', coverSource: '', coverWidth: 72, coverHeight: 100 })
          BookCoverView({ name: '网络封面', coverSource: 'https://example.com/x.jpg', coverWidth: 72, coverHeight: 100 })
        }
        .padding({ left: 16, right: 16 })

        this.sectionTitle('浮层')
        this.specLine('AppAlertDialog · alert/AppAlertDialog.kt · 圆角 28 / 宽 min(312, 90%) ｜ AppModalBottomSheet · modalBottomSheet/AppModalBottomSheet.kt · 顶部圆角 28 ｜ RoundDropdownMenuItem · 高 48')
        Row({ space: HosSpacing.sm }) {
          MediumPlainButton({
            text: '打开底部面板',
            onTap: () => {
              this.sheetVisible = true;
            }
          })
          MediumPlainButton({
            text: '打开对话框',
            onTap: () => {
              this.dialogVisible = true;
            }
          })
        }
        .padding({ left: 16, right: 16 })

        RoundDropdownMenuItemView({
          text: '自绘菜单行',
          isEnabled: true,
          selected: true,
          onTap: () => {
          }
        })
          .margin({ left: 16, right: 16, top: 8 })

        this.sectionTitle('紧凑设置项（TinySettingItems）')
        this.specLine('TinySettingItems.kt · 高 56 / 左右 12 ｜ 6 个变体：可展开 / 可点 / 开关 / 下拉 / 滑杆 / 颜色（颜色面板见 ui/theme）')
        Column() {
          this.tinyItemsSlot()
        }
        .padding({ left: 16, right: 16 })

        this.sectionTitle('复选框 / 悬浮按钮')
        this.specLine('AppCheckbox · checkBox/AppCheckbox.kt · 20x20 / 圆角 4（含 indeterminate 三态） ｜ AppCheckboxItem · 圆角 12 / 内边距 8x12 ｜ AppFloatingActionButton · fab/*.kt · 56 圆形')
        Row({ space: HosSpacing.md }) {
          AppCheckbox({
            checked: this.checkboxOn,
            onCheckedChange: (value: boolean) => {
              this.checkboxOn = value;
            }
          })
          AppCheckbox({ checked: false, indeterminate: true })
          AppFloatingActionButton({
            icon: AppIcons.ADD,
            text: '新建',
            description: '新建书籍',
            onTap: () => {
            }
          })
        }
        .padding({ left: 16, right: 16, top: 4 })

        CheckboxGroupContainer({
          columns: 2,
          items: () => { this.checkboxGridSlot() }
        })
          .margin({ left: 16, right: 16, top: 8 })

        this.sectionTitle('搜索组件')
        this.specLine('AppSearchBar · searchBar/AppSearchBar.kt · 高 40 / 圆角 20 ｜ SearchBar · 高 40 ｜ CompactSearchField · 高 32 / 圆角 16')
        AppSearchBar({
          query: this.searchQuery,
          expanded: this.searchExpanded,
          label: '可展开搜索栏',
          placeholder: '输入关键字',
          cancelText: '取消',
          onQueryChange: (value: string) => {
            this.searchQuery = value;
          },
          onSearch: (value: string) => {
          },
          onExpandedChange: (expanded: boolean) => {
            this.searchExpanded = expanded;
          },
          content: () => { this.searchContentSlot() }
        })
          .margin({ left: 16, right: 16 })

        SearchBar({
          query: this.searchQuery,
          placeholder: '常驻搜索框',
          onQueryChange: (value: string) => {
            this.searchQuery = value;
          },
          onSearch: (value: string) => {
          }
        })
          .margin({ left: 16, right: 16, top: 8 })

        CompactSearchField({
          query: this.compactQuery,
          placeholder: '小搜索框',
          onQueryChange: (value: string) => {
            this.compactQuery = value;
          }
        })
          .margin({ left: 16, right: 16, top: 8 })

        this.sectionTitle('列表脚手架')
        this.specLine('ListScaffold · list/ListScaffold.kt · 顶栏 52 + 内容区 ｜ LoadMoreFooter · 高 48 / 三态 + 失败详情走系统对话框')
        Column() {
          ListScaffold({
            title: '列表页标题',
            subtitle: '共 12 项',
            showBack: false,
            searchable: true,
            query: this.scaffoldQuery,
            searchPlaceholder: '搜索',
            cancelText: '取消',
            searchDescription: '搜索',
            onQueryChange: (value: string) => {
              this.scaffoldQuery = value;
            },
            actions: () => { this.listActionsSlot() },
            content: () => { this.listContentSlot() },
            footer: () => { this.listFooterSlot() }
          })
        }
        .height(240)
        .margin({ left: 16, right: 16 })

        this.sectionTitle('设置搜索定位（SearchableSetting / SettingSearchTarget）')
        this.specLine('feature/settings/search/ · 命中后闪 1.2s（对齐上游 keyframes 两段闪）/ 圆角 8 ｜ SearchableSettingsList · 状态行内边距 16')
        Row({ space: HosSpacing.sm }) {
          MediumPlainButton({
            text: '触发定位 A',
            onTap: () => {
              SettingsSearchJump.request('demo_setting_a');
            }
          })
          MediumPlainButton({
            text: '触发定位 B',
            onTap: () => {
              SettingsSearchJump.request('demo_setting_b');
            }
          })
          AppText({ text: this.jumpStatus, style: AppTextStyle.BODY_SMALL })
        }
        .padding({ left: 16, right: 16 })

        Column() {
          SearchableSettingsList({
            scroller: this.settingsScroller,
            statusText: '没有找到该设置项（可能被条件隐藏）',
            showStatus: false,
            content: () => { this.settingsListSlot() }
          })
        }
        .height(140)
        .margin({ left: 16, right: 16, top: 8 })

        this.sectionTitle('设置行（非紧凑：下拉 / 滑杆 / 颜色）')
        this.specLine('DropdownListSettingItem · settingItem/ListSettingItem.kt · 内边距 16x12 ｜ SliderSettingItem · settingItem/SliderSettingItem.kt · 滑杆区高 40 ｜ CustomColorSettingItem · CustomThemeScreen.kt:230 · 色块 28 圆形')
        Column() {
          DropdownListSettingItem({
            title: '下拉设置行',
            description: '带不可用档位示例',
            selectedValue: this.dropdownValue,
            displayEntries: ['选项 A', '选项 B（增强版）'],
            entryValues: ['a', 'b'],
            unavailableValues: ['b'],
            onUnavailableSelected: (value: string) => {
            },
            onValueChange: (value: string) => {
              this.dropdownValue = value;
            }
          })
          SliderSettingItem({
            title: '滑杆设置行',
            description: '松手后应用',
            value: this.sliderValue,
            minValue: 0,
            maxValue: 100,
            steps: 0,
            onValueChange: (value: number) => {
              this.sliderValue = value;
            }
          })
          CustomColorSettingItem({
            title: '自定义颜色行',
            colorValue: 0xFFC0633F,
            emptyOptionText: '点击选择',
            onTap: () => {
            }
          })
        }
        .margin({ left: 16, right: 16 })
        .backgroundColor(HosColors.surface)
        .borderRadius(HosRadius.card)

        this.sectionTitle('批 A/B 新增：紧凑设置行 + 小件')
        this.specLine('CompactXxxSettingItem · settingItem/CompactSettingItems.kt · 高 48 / 圆角 8 ｜ SectionTitle · 上下 8 / 居中 ｜ PillDivider · 厚 2 / 宽 20% ｜ MenuItemIcon · 宽 28 居中')
        Column() {
          this.compactItemsSlot()
        }
        .padding({ left: 16, right: 16 })

        SectionTitle({ title: $r('app.string.setting') })
        PillDivider()
        Row({ space: HosSpacing.md }) {
          MenuItemIcon({ icon: AppIcons.REFRESH, description: '刷新' })
          MenuItemIcon({ icon: AppIcons.SETTINGS, description: '设置' })
          AppText({ text: 'MenuItemIcon', style: AppTextStyle.BODY_SMALL })
        }
        .padding({ left: 16, right: 16 })

        Column().height(120)
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
  }

  @Builder
  sheetEndAction() {
    TopBarTextActionButton({
      text: '确定',
      onTap: () => {
        this.sheetVisible = false;
      }
    })
  }

  @Builder
  searchableRowsSlot() {
    SearchableSetting({
      settingId: 'demo_setting_a',
      locatedDescription: '已定位到该设置',
      onLocated: () => {
        this.jumpStatus = 'onLocated: demo_setting_a';
      },
      content: () => { this.searchableRowContent() }
    })
    SettingSearchTarget({
      settingId: 'demo_setting_b',
      locatedDescription: '已定位到该设置',
      content: () => { this.searchableRowContent() }
    })
  }

  @Builder
  searchableRowContent() {
    Column() {
      AppText({ text: '可被设置搜索定位的行', style: AppTextStyle.BODY_MEDIUM })
    }
    .width('100%')
    .padding(12)
  }

  @Builder
  settingsListSlot() {
    Column() {
      this.searchableRowsSlot()
    }
    .width('100%')
  }

  @Builder
  compactItemsSlot() {
    CompactSwitchSettingItem({
      title: $r('app.string.setting'),
      description: '资源 key 直接传，无需查表',
      checked: this.switchOn,
      onCheckedChange: (value: boolean) => {
        this.switchOn = value;
      }
    })
    CompactClickableSettingItem({
      title: '紧凑可点行',
      description: '右侧可挂槽位',
      onTap: () => {
      }
    })
    CompactDropdownSettingItem({
      title: '紧凑下拉行',
      selectedValue: this.dropdownValue,
      displayEntries: ['选项 A', '选项 B'],
      entryValues: ['a', 'b'],
      onValueChange: (value: string) => {
        this.dropdownValue = value;
      }
    })
    CompactSliderSettingItem({
      title: '紧凑滑杆行',
      description: '点行展开滑杆',
      value: this.sliderValue,
      minValue: 0,
      maxValue: 100,
      onValueChange: (value: number) => {
        this.sliderValue = value;
      }
    })
  }

  @Builder
  checkboxGridSlot() {
    Row({ space: HosSpacing.sm }) {
      AppCheckboxItem({
        title: '选项 A',
        description: '说明',
        checked: this.checkboxOn,
        onCheckedChange: (value: boolean) => {
          this.checkboxOn = value;
        }
      })
      AppCheckboxItem({
        title: '选项 B',
        checked: false,
        onCheckedChange: (value: boolean) => {
        }
      })
    }
    .padding({ top: 4 })
  }

  @Builder
  searchContentSlot() {
    Column() {
      AppText({ text: '搜索建议槽位', style: AppTextStyle.BODY_SMALL })
    }
    .width('100%')
    .padding(8)
  }

  @Builder
  tinyItemsSlot() {
    TinySettingItem({
      title: '基础行（可展开）',
      description: '点开看展开内容',
      icon: AppIcons.INFO,
      expandable: true,
      expanded: false,
      onExpandChange: (expanded: boolean) => {
      },
      expandContent: () => { this.tinyExpandSlot() }
    })
    TinyClickableSettingItem({
      title: '可点行',
      description: '右侧可挂槽位',
      onTap: () => {
      }
    })
    TinySwitchSettingItem({
      title: '开关行',
      checked: this.switchOn,
      onCheckedChange: (value: boolean) => {
        this.switchOn = value;
      }
    })
    TinyDropdownSettingItem({
      title: '下拉行',
      selectedValue: this.dropdownValue,
      displayEntries: ['选项 A', '选项 B', '选项 C'],
      entryValues: ['a', 'b', 'c'],
      onValueChange: (value: string) => {
        this.dropdownValue = value;
      }
    })
    TinySliderSettingItem({
      title: '滑杆行',
      value: this.sliderValue,
      minValue: 0,
      maxValue: 100,
      stepValue: 1,
      onValueChange: (value: number) => {
        this.sliderValue = value;
      }
    })
    TinyColorSettingItem({
      title: '颜色行',
      colorValue: '#C0633F',
      description: '取色面板由 ui/theme 波次提供',
      onTap: () => {
      }
    })
  }

  @Builder
  tinyExpandSlot() {
    AppText({ text: '展开后的内容槽位', style: AppTextStyle.BODY_SMALL })
  }

  @Builder
  listActionsSlot() {
    TopBarActionButton({
      icon: AppIcons.ADD,
      contentDescription: '新建',
      onTap: () => {
      }
    })
  }

  @Builder
  listContentSlot() {
    Column() {
      AppText({ text: '列表内容槽位', style: AppTextStyle.BODY_MEDIUM })
    }
    .width('100%')
    .padding(12)
  }

  @Builder
  listFooterSlot() {
    LoadMoreFooter({
      isLoading: this.footerLoading,
      errorMsg: '',
      isEnd: this.footerEnd,
      autoLoad: false,
      loadingText: '加载中…',
      endText: '没有更多了',
      loadMoreText: '上拉加载更多',
      onRetry: () => {
      },
      onLoadMore: () => {
      }
    })
  }

  @Builder
  sheetContent() {
    Column() {
      AppText({ text: '面板内容', style: AppTextStyle.BODY_MEDIUM })
    }
    .width('100%')
    .padding(16)
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      AppScaffold({
        withTopBar: true,
        topBar: () => { this.topBarSlot() },
        content: () => { this.scaffoldContent() }
      })

      AppModalBottomSheet({
        show: this.sheetVisible,
        title: '选择分组',
        onDismiss: () => {
          this.sheetVisible = false;
        },
        endAction: () => { this.sheetEndAction() },
        content: () => { this.sheetContent() }
      })

      AppAlertDialog({
        show: this.dialogVisible,
        title: '删除书籍',
        text: '确定删除吗？',
        confirmText: '删除',
        danger: true,
        onConfirm: () => {
          this.dialogVisible = false;
        },
        onDismiss: () => {
          this.dialogVisible = false;
        }
      })
    }
    .width('100%')
    .height('100%')
  }
}
