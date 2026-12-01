import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetTypography } from '../WidgetTheme';
import { hasText, a11yText } from '../WidgetText';
import { HosColors, HosType, HosSpacing } from '../../theme/HosTokens';

/**
 * 设置项。上游：
 *   settingItem/ClickableSettingItem.kt（28 个页面）
 *   settingItem/SwitchSettingItem.kt（20 个）
 *   settingItem/InputSettingItem.kt / SliderSettingItem.kt / SettingItem.kt（通用行）
 *
 * ClickableSettingItem / SwitchSettingItem 已由设置体系波次实现在
 * ui/config/components/SettingItems.ets（W2，逐条对齐上游）。组件库不再二次实现同名结构体
 * —— ArkUI 的 @Component 按名字全局注册，同名会撞（本轮和上一轮都踩过）。这里用**再导出**
 * 把导入路径收敛到组件库：页面统一 import from 'ui/widget/components/SettingItems'，
 * 实现仍然只有一份。等设置波次把那两个组件搬进本文件后，把 export ... from 换成真正的实现即可。
 *
 * 本文件另外补上游有、而 W2 临时版没有的通用行：SettingItem（标题/描述/右侧值/可点）、
 * InputSettingItem（行内输入）、SettingSwitchRow（带标题描述的开关行，语义同 SwitchSettingItem
 * 但样式来自组件库令牌，供非设置页复用）。
 */
export { ClickableSettingItem, SwitchSettingItem } from '../../config/components/SettingItems';

/**
 * 本文件各组件的一行用法：
 *   ClickableSettingItem({ title: '书源管理', description: '新建 • 导入', onClickAction: () => {} })  // 再导出
 *   SwitchSettingItem({ title: '开关项', checked: true, onCheckedChange: (v) => {} })                // 再导出
 *   SettingItem({ title: '行标题', description: '描述', option: '值', onTap: () => {} })
 *   InputSettingItem({ title: '输入项', value: draft, onValueChange: (v) => {} })
 *   SettingSwitchRow({ title: '开关行', checked: on, onCheckedChange: (v) => {} })
 */

/** 上游 SettingItem：通用设置行（标题 + 描述 + 右侧值 + 可选点击） */
@Component
export struct SettingItem {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop option: ResourceStr = '';
  @Prop isEnabled: boolean = true;
  @Prop showChevron: boolean = true;
  onTap: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: HosSpacing.sm }) {
      Column({ space: HosSpacing.xs }) {
        Text(this.title)
          .fontSize(WidgetTypography.bodyLarge)
          .fontColor(this.isEnabled ? this.colors().text : this.colors().subText)
          .width('100%')
          .textAlign(TextAlign.Start)
        if (hasText(this.description)) {
          Text(this.description)
            .fontSize(WidgetTypography.labelMedium)
            .fontColor(this.colors().subText)
            .width('100%')
            .textAlign(TextAlign.Start)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (hasText(this.option)) {
        Text(this.option)
          .fontSize(WidgetTypography.labelMedium)
          .fontColor(this.colors().subText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      if (this.showChevron) {
        Text('›')
          .fontSize(HosType.title4)
          .fontColor(this.colors().subText)
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .accessibilityText(a11yText(this.getUIContext(), this.title, this.description))
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
  }
}

/** 上游 InputSettingItem：一行标题 + 行内输入框 */
@Component
export struct InputSettingItem {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';
  @Prop value: string = '';
  @Prop placeholder: ResourceStr = '';
  @Prop inputType: InputType = InputType.Normal;
  onValueChange: (value: string) => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: HosSpacing.md }) {
      Text(this.title)
        .fontSize(WidgetTypography.bodyLarge)
        .fontColor(this.colors().text)
        .width('38%')
        .textAlign(TextAlign.Start)
      TextInput({ text: this.value, placeholder: this.placeholder })
        .type(this.inputType)
        .constraintSize({ minHeight: 40 })
        .layoutWeight(1)
        .fontSize(WidgetTypography.bodyMedium)
        .backgroundColor('HosColors.transparent')
        .onChange((value: string) => {
          this.onValueChange(value);
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
  }
}

/** 设置页之外的开关行（样式取组件库令牌；设置页内请用 SwitchSettingItem 保持与上游一致） */
@Component
export struct SettingSwitchRow {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop checked: boolean = false;
  @Prop switchEnabled: boolean = true;
  onCheckedChange: (value: boolean) => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: HosSpacing.sm }) {
      Column({ space: HosSpacing.xs }) {
        Text(this.title)
          .fontSize(WidgetTypography.bodyLarge)
          .fontColor(this.colors().text)
          .width('100%')
          .textAlign(TextAlign.Start)
        if (hasText(this.description)) {
          Text(this.description)
            .fontSize(WidgetTypography.labelMedium)
            .fontColor(this.colors().subText)
            .width('100%')
            .textAlign(TextAlign.Start)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Toggle({ type: ToggleType.Switch, isOn: this.checked })
        .enabled(this.switchEnabled)
        .accessibilityText(a11yText(this.getUIContext(), this.title))
        .onChange((isOn: boolean) => {
          if (isOn !== this.checked) {
            this.onCheckedChange(isOn);
          }
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
  }
}
