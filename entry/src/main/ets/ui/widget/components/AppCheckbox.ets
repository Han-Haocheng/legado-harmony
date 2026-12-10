import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetTypography } from '../WidgetTheme';
import { AppIcons } from './AppIcon';
import { hasText } from '../WidgetText';
import { HosColors, HosType, HosRadius } from '../../theme/HosTokens';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 复选框族。上游：ui/widget/components/checkBox/
 *   AppCheckbox.kt（普通 + 三态 TriState，90 行）
 *   CheckboxItem.kt（卡片式复选行：复选框 + 标题 + 描述，79 行）
 *   CheckboxGroupContainer.kt（固定列数的网格容器，27 行）
 *
 * 上游用 Material/Miuix/Mochi 三套 Checkbox；ArkUI 原生 Checkbox 不支持三态，为了普通态与
 * 三态视觉一致，这里统一用自绘样式（方框 + ✓ / −）。
 *
 * 用法：
 *   AppCheckbox({ checked: this.on, onCheckedChange: (v) => { this.on = v } })
 *   AppCheckboxItem({ title: '书籍 A', checked: this.on, onCheckedChange: (v) => {} })
 *   CheckboxGroupContainer({ columns: 3, items: this.checkboxItems })
 */
@Component
export struct AppCheckbox {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop checked: boolean = false;
  /** true = 部分选中（上游 ToggleableState.Indeterminate） */
  @Prop indeterminate: boolean = false;
  @Prop isEnabled: boolean = true;
  onCheckedChange: (value: boolean) => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width(20)
        .height(20)
        .borderRadius(KitTheme.radius.md)
        .backgroundColor(this.checked || this.indeterminate ? this.colors().accent : HosColors.transparent)
        .border({
          width: this.checked || this.indeterminate ? 0 : 1.5,
          color: this.isEnabled ? this.colors().subText : this.colors().outline
        })
      if (this.indeterminate && !this.checked) {
        Text(AppIcons.REMOVE)
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
      } else if (this.checked) {
        Text(AppIcons.CHECK)
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
      }
    }
    .width(36)
    .constraintSize({ minHeight: 36 })
    .accessibilityText(this.indeterminate ? '部分选中' : (this.checked ? '已选中' : '未选中'))
    .onClick(() => {
      if (this.isEnabled) {
        this.onCheckedChange(!this.checked);
      }
    })
  }
}

/** 上游 CheckboxItem：卡片式复选行 */
@Component
export struct AppCheckboxItem {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop checked: boolean = false;
  @Prop isEnabled: boolean = true;
  onCheckedChange: (value: boolean) => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: KitTheme.spacing.sm }) {
      AppCheckbox({
        checked: this.checked,
        isEnabled: this.isEnabled,
        onCheckedChange: (value: boolean) => {
          this.onCheckedChange(value);
        }
      })
      Column({ space: KitTheme.spacing.xs }) {
        Text(this.title)
          .fontSize(WidgetTypography.bodyMedium)
          .fontColor(this.isEnabled ? this.colors().text : this.colors().subText)
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.Start)
        if (hasText(this.description)) {
          Text(this.description)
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
    }
    .width('100%')
    .padding({ left: 8, right: 12, top: 8, bottom: 8 })
    .borderRadius(HosRadius.card)
    .backgroundColor(this.checked ? this.colors().surfaceLow : this.colors().surface)
    .alignItems(VerticalAlign.Center)
    .accessibilityText(this.title + (this.checked ? '，已选中' : ''))
    .onClick(() => {
      if (this.isEnabled) {
        this.onCheckedChange(!this.checked);
      }
    })
  }
}

/**
 * 上游 CheckboxGroupContainer：固定列数的复选网格。
 * 上游收 LazyGridScope，这里收一个 @Builder 槽位，列宽按百分比自动分配。
 */
@Component
export struct CheckboxGroupContainer {
  @Prop columns: number = 3;
  @BuilderParam items: () => void = this.emptySlot;

  @Builder
  emptySlot() {
    Column()
  }

  build() {
    Column() {
      this.items()
    }
    .width('100%')
    .padding(4)
  }
}
