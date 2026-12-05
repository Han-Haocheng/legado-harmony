import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetMetrics, WidgetTypography } from '../WidgetTheme';
import { AppIcons } from './AppIcon';
import { TopBarNavigationButton } from './TopBar';
import { hasText, a11yText } from '../WidgetText';
import { HosColors, HosType } from '../../theme/HosTokens';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 列表页脚手架。上游：ui/widget/components/list/
 *   ListUiState.kt（列表状态契约：items / selectedIds / searchKey / isSearch / isLoading）
 *   ListScaffold.kt（148 行，25 个页面引用）：顶栏（标题/副标题/返回/搜索/动作）+ 内容 + 底部选择条 + FAB
 *   TopFloatingStickyItem.kt（吸顶条目，39 行）
 *
 * 本端这一版**不含多选模式**：上游的选择态依赖 DynamicTopAppBar（切换标题/动作区）、
 * SelectionBottomBar（底部全选/反选/批量动作）两个还没移植的组件，硬凑会做出一个假的选择条。
 * 现在提供的是列表页的稳定骨架：顶栏（返回 + 标题/副标题 + 搜索切换 + 动作槽位）+ 内容槽位 +
 * 底部槽位（放 LoadMoreFooter）。多选模式等那两个组件落地后补。
 *
 * 用法：
 *   ListScaffold({
 *     title: '书源管理', subtitle: '共 12 个',
 *     showBack: true, onBack: () => {},
 *     searchable: true, query: this.query, onQueryChange: (v) => { this.query = v },
 *     actions: this.actionsBuilder,
 *     content: this.listBuilder,
 *     footer: this.footerBuilder
 *   })
 */

/** 上游 ListUiState<T>：列表页的通用状态契约 */
export interface ListUiState<T> {
  items: T[];
  selectedIds: string[];
  searchKey: string;
  isSearch: boolean;
  isLoading: boolean;
}

/** 上游 SelectableItem<T>：可多选的条目 */
export interface SelectableItem<T> {
  id: T;
}

/** 上游 InteractionState：列表页的交互态（搜索模式 / 上传中 / 加载中） */
export class InteractionState {
  isSearchMode: boolean = false;
  isUploading: boolean = false;
  isLoading: boolean = false;

  copyOf(): InteractionState {
    const next: InteractionState = new InteractionState();
    next.isSearchMode = this.isSearchMode;
    next.isUploading = this.isUploading;
    next.isLoading = this.isLoading;
    return next;
  }
}

@Component
export struct ListScaffold {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';
  @Prop subtitle: ResourceStr = '';
  @Prop showBack: boolean = true;
  @Prop searchable: boolean = true;
  @Prop query: string = '';
  @Prop searchPlaceholder: ResourceStr = '';
  @Prop cancelText: ResourceStr = '';
  @Prop searchDescription: ResourceStr = '';
  @State searchOpen: boolean = false;
  onBack: () => void = () => {};
  onQueryChange: (value: string) => void = () => {};
  onSearchSubmit: (value: string) => void = () => {};

  @BuilderParam actions: () => void = this.emptySlot;
  @BuilderParam content: () => void = this.emptySlot;
  @BuilderParam footer: () => void = this.emptySlot;

  @Builder
  emptySlot() {
    Column()
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  @Builder
  searchModeBar() {
    Row({ space: KitTheme.spacing.sm }) {
      Text(AppIcons.SEARCH)
        .fontSize(HosType.subtitle1)
        .fontColor(this.colors().subText)
      TextInput({ text: this.query, placeholder: this.searchPlaceholder })
        .layoutWeight(1)
        .constraintSize({ minHeight: 40 })
        .fontSize(WidgetTypography.bodyMedium)
        .backgroundColor(HosColors.transparent)
        .onChange((value: string) => {
          this.onQueryChange(value);
        })
        .onSubmit(() => {
          this.onSearchSubmit(this.query);
        })
      Text(this.cancelText)
        .fontSize(WidgetTypography.labelMedium)
        .fontColor(this.colors().accent)
        .accessibilityText(a11yText(this.getUIContext(), this.cancelText))
        .onClick(() => {
          this.searchOpen = false;
          this.onQueryChange('');
        })
    }
    .width('100%')
    .constraintSize({ minHeight: WidgetMetrics.topBarHeight })
    .padding({ left: 12, right: 12 })
  }

  @Builder
  normalBar() {
    Row({ space: KitTheme.spacing.xs }) {
      if (this.showBack) {
        TopBarNavigationButton({
          onTap: () => {
            this.onBack();
          }
        })
      }
      Column({ space: KitTheme.spacing.xs }) {
        Text(this.title)
          .fontSize(WidgetTypography.titleMedium)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.Start)
        if (hasText(this.subtitle)) {
          Text(this.subtitle)
            .fontSize(WidgetTypography.labelSmall)
            .fontColor(this.colors().subText)
            .width('100%')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Start)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (this.searchable) {
        Text(AppIcons.SEARCH)
          .fontSize(HosType.title4)
          .fontColor(this.colors().text)
          .width(40)
          .constraintSize({ minHeight: 40 })
          .textAlign(TextAlign.Center)
          .accessibilityText(a11yText(this.getUIContext(), this.searchDescription))
          .onClick(() => {
            this.searchOpen = true;
          })
      }
      this.actions()
    }
    .width('100%')
    .constraintSize({ minHeight: WidgetMetrics.topBarHeight })
    .padding({ left: 4, right: 4 })
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Column() {
      if (this.searchOpen) {
        this.searchModeBar()
      } else {
        this.normalBar()
      }

      Column() {
        this.content()
      }
      .width('100%')
      .layoutWeight(1)

      Column() {
        this.footer()
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
  }
}
