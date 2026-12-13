import { HosColors, HosSpacing, HosType } from '../../theme/HosTokens';
import { ShellMenuController } from '../../shell/ShellMenuController';

/**
 * 书架标签条（W2-v2，issue #183 规格书架节）。
 *
 * 形态：Scroll + chip 行（HDS 无可横滑 chip 组件 → ArkUI 口径，规格 §2.1）+ 两个固定行尾钮：
 *   「+」= 新建标签（打开新建标签 Sheet）；「⋮」= 更多菜单（第二栏收纳，bindMenu）。
 * 两个行尾钮**不随标签滚动**；行右缘留 4vp padding，防止悬浮胶囊底栏贴右缘时遮挡行尾钮。
 *
 * P4 语义：短按 chip = 切换标签（CHANGE_GROUP intent 分派不变）；长按 chip = 标签设置 Sheet
 * （重命名/删除/排序，单层 bindSheet）。「全部」（index 0）是内置虚拟标签，长按无动作。
 *
 * 数据口径：标签 = 现有分组（UI 文案改「标签」，DB 字段 groupName/groupId/order 不动）。
 * 标签名序列由 BookshelfScreen 按可见分组同序给出（index 0 恒为「全部」）。
 *
 * 菜单口径：⋮ 的键序 = ShellMenuController.BOOKSHELF_MORE_KEYS（issue #200 对齐：
 * 顶栏键 = 搜索/布局/缓存管理（下载直达），其余动作含检查更新收进本行尾菜单 12 键，dispatch 面不缩）。
 */
@Component
export struct TagStrip {
  /** 订阅应用内字号倍数（同 BookshelfScreen 口径，只负责值变化触发重绘） */
  @StorageProp('appFontScale') appFontScale: number = 1;
  /** 标签名序列（index 0 = 「全部」） */
  @Prop tags: string[] = [];
  /** 当前选中标签下标 */
  @Prop selectedIndex: number = 0;
  /** 长按编辑中的标签下标（-1 = 无）；编辑中的 chip 加描边提示 */
  @Prop editTagIndex: number = -1;
  onSelect: (index: number) => void = () => {};
  onLongPress: (index: number) => void = () => {};
  /** 「+」：打开新建标签 Sheet */
  onAddTag: () => void = () => {};

  /**
   * 单个标签 chip。整块用 Button 承载（docs/ui-baseline §5.5：Row + focusable 不产生 tab 停靠点）。
   * 选中 = 填充强调底 + 白字；未选中 = 组件填充底 + 次文字。
   */
  @Builder
  chip(title: string, index: number) {
    Button({ type: ButtonType.Capsule, stateEffect: false }) {
      Text(title)
        .fontSize(HosType.body2)
        .fontColor(this.selectedIndex === index ? HosColors.onEmphasize : HosColors.textSecondary)
        .fontWeight(this.selectedIndex === index ? FontWeight.Medium : FontWeight.Normal)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .padding({ left: 12, right: 12, top: 5, bottom: 5 })
    }
    .height(32)
    .padding(HosSpacing.none)
    .backgroundColor(this.selectedIndex === index ? HosColors.emphasize : HosColors.componentNormal)
    .border({
      width: 1,
      color: this.editTagIndex === index ? HosColors.emphasize : Color.Transparent
    })
    .accessibilityText('标签 ' + title + (this.selectedIndex === index ? '，已选中' : '')
      + '，长按打开标签设置')
    .onClick(() => {
      this.onSelect(index);
    })
    .gesture(LongPressGesture().onAction(() => {
      this.onLongPress(index);
    }))
  }

  /** 行尾「+」：新建标签（固定，不随滚动） */
  @Builder
  addTagButton() {
    Button({ type: ButtonType.Capsule, stateEffect: false }) {
      SymbolGlyph($r('sys.symbol.plus'))
        .fontSize(HosType.subtitle1)
        .fontColor([HosColors.textSecondary])
    }
    .width(32)
    .height(32)
    .padding(HosSpacing.none)
    .backgroundColor(HosColors.componentNormal)
    .accessibilityText('新建标签')
    .onClick(() => {
      this.onAddTag();
    })
  }

  /**
   * 行尾「⋮」：第二栏更多菜单（键序 BOOKSHELF_MORE_KEYS，动作经 ShellMenuController
   * 转回书架 dispatch；文案取 ShellMenuController 单源标签表）。
   */
  @Builder
  moreButton() {
    Button({ type: ButtonType.Circle, stateEffect: false }) {
      SymbolGlyph($r('sys.symbol.ellipsis_circle'))
        .fontSize(HosType.subtitle1)
        .fontColor([HosColors.textSecondary])
    }
    .width(32)
    .height(32)
    .padding(HosSpacing.none)
    .backgroundColor(Color.Transparent)
    .accessibilityText('更多书架操作')
    .bindMenu(this.moreMenuItems())
  }

  private moreMenuItems(): MenuElement[] {
    const items: MenuElement[] = [];
    const keys: string[] = ShellMenuController.BOOKSHELF_MORE_KEYS;
    for (const k of keys) {
      const item: MenuElement = {
        value: ShellMenuController.menuTitle(k),
        action: () => {
          ShellMenuController.invokeBookshelf(k);
        }
      };
      items.push(item);
    }
    return items;
  }

  build() {
    Row({ space: HosSpacing.sm }) {
      Scroll() {
        Row({ space: HosSpacing.sm }) {
          ForEach(this.tags, (title: string, index: number) => {
            this.chip(title, index)
          }, (title: string, index: number) => title + '#' + index.toString())
        }
        .alignItems(VerticalAlign.Center)
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .layoutWeight(1)
      .align(Alignment.Start)
      this.addTagButton()
      if (ShellMenuController.BOOKSHELF_MORE_KEYS.length > 0) {
        this.moreButton()
      }
    }
    .width('100%')
    .padding({ left: 8, right: 4 })
    .alignItems(VerticalAlign.Center)
  }
}

/** 预览：四个标签 + 选中态（@Preview 要求，规格 §任务 6） */
@Preview
@Component
struct TagStripPreview {
  build() {
    Column() {
      TagStrip({
        tags: ['全部', '追更', '完本', '本地'],
        selectedIndex: 1,
        editTagIndex: -1,
        onSelect: (index: number): void => {
        },
        onLongPress: (index: number): void => {
        },
        onAddTag: (): void => {
        }
      })
    }
    .backgroundColor(HosColors.background)
  }
}
