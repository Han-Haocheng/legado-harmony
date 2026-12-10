import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetTypography } from '../WidgetTheme';
import { AppIcons } from './AppIcon';
import { a11yText } from '../WidgetText';
import { HosColors, HosType, HosRadius } from '../../theme/HosTokens';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 搜索组件族。上游：
 *   AppSearchBar.kt（可展开的搜索栏：收起态是「放大镜 + label」，展开后是输入框 + 下方内容槽）
 *   SearchBar.kt（常驻搜索输入框，可挂前置/后置图标、可带下拉菜单）
 *   CompactSearchField.kt（32dp 高的小搜索框，用于工具条内）
 *
 * ArkUI 版按同样的三种形态实现；Compose 里的 BasicTextField / TextFieldState 换成 TextInput，
 * 「展开」用外部 expanded + onExpandedChange 控制（与上游一致，组件内部不藏状态）。
 */

/** 上游 AppSearchBar：可展开搜索栏。content 槽位用于放搜索建议/历史 */
@Component
export struct AppSearchBar {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop query: string = '';
  @Prop expanded: boolean = false;
  @Prop label: ResourceStr = '';
  @Prop cancelText: ResourceStr = '';
  @Prop placeholder: ResourceStr = '输入关键字';
  @Prop autoFocus: boolean = true;
  onQueryChange: (value: string) => void = () => {};
  onSearch: (value: string) => void = () => {};
  onExpandedChange: (expanded: boolean) => void = () => {};

  @BuilderParam content: () => void = this.emptySlot;

  @Builder
  emptySlot() {
    Column()
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Column({ space: KitTheme.spacing.sm }) {
      if (!this.expanded) {
        Row({ space: KitTheme.spacing.sm }) {
          Text(AppIcons.SEARCH)
            .fontSize(HosType.subtitle1)
            .fontColor(this.colors().subText)
          Text(this.label)
            .fontSize(WidgetTypography.bodyMedium)
            .fontColor(this.colors().subText)
            .layoutWeight(1)
            .textAlign(TextAlign.Start)
        }
        .width('100%')
        .constraintSize({ minHeight: 40 })
        .padding({ left: 12, right: 12 })
        .borderRadius(HosRadius.button)
        .backgroundColor(this.colors().surfaceLow)
        .accessibilityText(a11yText(this.getUIContext(), this.label))
        .onClick(() => {
          this.onExpandedChange(true);
        })

        Column() {
          this.content()
        }
        .width('100%')
      } else {
        Row({ space: KitTheme.spacing.sm }) {
          Text(AppIcons.SEARCH)
            .fontSize(HosType.subtitle1)
            .fontColor(this.colors().subText)
          TextInput({ text: this.query, placeholder: this.placeholder })
            .layoutWeight(1)
            .constraintSize({ minHeight: 40 })
            .fontSize(WidgetTypography.bodyMedium)
            .backgroundColor(HosColors.transparent)
            .focusable(this.autoFocus)
            .onChange((value: string) => {
              this.onQueryChange(value);
            })
            .onSubmit(() => {
              this.onSearch(this.query);
            })
          Text(this.cancelText)
            .fontSize(WidgetTypography.labelMedium)
            .fontColor(this.colors().accent)
            .accessibilityText(a11yText(this.getUIContext(), this.cancelText))
            .onClick(() => {
              this.onExpandedChange(false);
            })
        }
        .width('100%')
        .height(44)
        .padding({ left: 12, right: 12 })
        .borderRadius(HosRadius.button)
        .backgroundColor(this.colors().surfaceLow)

        Column() {
          this.content()
        }
        .width('100%')
      }
    }
    .width('100%')
  }
}

/** 上游 SearchBar：常驻搜索输入框（前置放大镜 + 后置槽位 + 回车搜索） */
@Component
export struct SearchBar {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop query: string = '';
  @Prop placeholder: ResourceStr = '';
  @Prop clearDescription: ResourceStr = '';
  @Prop autoFocus: boolean = false;
  onQueryChange: (value: string) => void = () => {};
  onSearch: (value: string) => void = () => {};

  @BuilderParam trailing: () => void = this.emptySlot;

  @Builder
  emptySlot() {
    Column()
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: KitTheme.spacing.sm }) {
      Text(AppIcons.SEARCH)
        .fontSize(HosType.subtitle1)
        .fontColor(this.colors().subText)
      TextInput({ text: this.query, placeholder: this.placeholder })
        .layoutWeight(1)
        .constraintSize({ minHeight: 40 })
        .fontSize(WidgetTypography.bodyMedium)
        .backgroundColor(HosColors.transparent)
        .focusable(this.autoFocus)
        .onChange((value: string) => {
          this.onQueryChange(value);
        })
        .onSubmit(() => {
          this.onSearch(this.query);
        })
      if (this.query.length > 0) {
        Text(AppIcons.CLOSE)
          .fontSize(HosType.body2)
          .fontColor(this.colors().subText)
          .padding(4)
          .accessibilityText(a11yText(this.getUIContext(), this.clearDescription))
          .onClick(() => {
            this.onQueryChange('');
          })
      }
      this.trailing()
    }
    .width('100%')
    .height(44)
    .padding({ left: 12, right: 12 })
    .borderRadius(HosRadius.button)
    .backgroundColor(this.colors().surfaceLow)
  }
}

/** 上游 CompactSearchField：工具栏/标题栏里的小号搜索框（32dp 高、圆角 10） */
@Component
export struct CompactSearchField {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop query: string = '';
  @Prop placeholder: ResourceStr = '搜索';
  onQueryChange: (value: string) => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    TextInput({ text: this.query, placeholder: this.placeholder })
      .constraintSize({ minHeight: 32 })
      .width('100%')
      .fontSize(WidgetTypography.bodySmall)
      .borderRadius(KitTheme.radius.md)
      .backgroundColor(this.colors().surfaceLow)
      .onChange((value: string) => {
        this.onQueryChange(value);
      })
  }
}
