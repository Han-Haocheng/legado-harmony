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
import {
  ClickableSettingItem,
  InputSettingItem,
  SettingItem,
  SettingSwitchRow,
  SwitchSettingItem
} from './components/SettingItems';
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

/**
 * 组件库自检页（不是业务页面，不进 main_pages）。
 *
 * 存在理由：本轮所有组件还没有被业务页面引用，探针只能证明「组件自身能编译」，证不了
 * 「调用方按文档传参能编译」。本页把每个组件实例化一次，把这件事变成编译期可验证的，
 * 同时给后续接线的人一份可直接抄的参数样例。
 *
 * ⚠ 关键用法约束（本轮实测踩出来的）：
 *   @BuilderParam 只能传 **@Builder 方法引用**（`content: this.myBuilder`）或**尾随闭包**
 *   （`MyCard() { ... }`），**不能**传里面写 UI 语句的箭头函数 ——
 *   写成 `content: () => { Scroll() { ... } }` 会报一堆 "';' expected" /
 *   "Using this inside stand-alone functions is not supported"，很难从错误信息看出根因。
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

  private menuItems(): RoundDropdownMenuItem[] {
    const items: RoundDropdownMenuItem[] = [];
    items.push(new RoundDropdownMenuItem('刷新', () => {
    }));
    items.push(new RoundDropdownMenuItem('删除', () => {
    }, false));
    return items;
  }

  // ---------------------------------------------------------------- 各槽位 builder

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
      subtitle: 'ui/widget',
      onNavigationTap: () => {
      },
      actions: this.topBarActions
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
    ClickableSettingItem({
      title: '书源管理',
      description: '新建 • 导入 • 编辑',
      onClickAction: () => {
      }
    })
    SettingItemDivider()
    SwitchSettingItem({
      title: '开关项',
      checked: this.switchOn,
      onCheckedChange: (value: boolean) => {
        this.switchOn = value;
      }
    })
    SettingItemDivider()
    SettingItem({
      title: '通用行',
      description: '描述',
      option: '值',
      onTap: () => {
      }
    })
    SettingItemDivider()
    SettingSwitchRow({
      title: '组件库开关行',
      description: '样式取组件库令牌',
      checked: this.switchOn,
      onCheckedChange: (value: boolean) => {
        this.switchOn = value;
      }
    })
    SettingItemDivider()
    InputSettingItem({
      title: '输入项',
      value: this.textDraft,
      placeholder: '请输入',
      onValueChange: (value: string) => {
        this.textDraft = value;
      }
    })
  }

  @Builder
  scaffoldContent() {
    Scroll() {
      Column() {
        this.sectionTitle('文本 / 图标')
        Row({ space: 12 }) {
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
        Row({ space: 8 }) {
          SmallPlainButton({ text: '小文字', isEnabled: true, onTap: () => {
          } })
          SmallTonalButton({ text: '小填充', isEnabled: true, onTap: () => {
          } })
        }
        .padding({ left: 16, right: 16, top: 4 })

        Row({ space: 8 }) {
          MediumTonalButton({ text: '主操作', isEnabled: true, onTap: () => {
          } })
          MediumPlainButton({ text: '文字', isEnabled: true, onTap: () => {
          } })
          MediumOutlinedButton({ text: '描边', isEnabled: true, onTap: () => {
          } })
        }
        .padding({ left: 16, right: 16, top: 8 })

        Row({ space: 8 }) {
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
        NormalCard({ clickable: true, onTap: () => {
        }, content: this.normalCardContent })
          .margin({ left: 16, right: 16 })

        GlassCard({ content: this.glassCardContent })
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
        SplicedColumnGroup({ title: '规则', items: this.settingItemsSlot })
          .margin({ left: 16, right: 16 })

        this.sectionTitle('输入 / 标签页')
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

        Row({ space: 12 }) {
          BookCoverView({ name: '示例书', coverSource: '', coverWidth: 72, coverHeight: 100 })
          BookCoverView({ name: '网络封面', coverSource: 'https://example.com/x.jpg', coverWidth: 72, coverHeight: 100 })
        }
        .padding({ left: 16, right: 16 })

        this.sectionTitle('浮层')
        Row({ space: 8 }) {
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
        topBar: this.topBarSlot,
        content: this.scaffoldContent
      })

      AppModalBottomSheet({
        show: this.sheetVisible,
        title: '选择分组',
        onDismiss: () => {
          this.sheetVisible = false;
        },
        endAction: this.sheetEndAction,
        content: this.sheetContent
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
