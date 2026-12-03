import { HosColors, HosFontScale } from '../../theme/HosTokens';
import { SettingRow } from './SettingRowBase';
import { SettingsTheme } from '../theme/SettingsTheme';

@Component
export struct InputRow {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop value: string = '';
  /** 上游 keyboardOptions = KeyboardType.Number 的等价开关 */
  @Prop numeric: boolean = false;
  /** 上游 PasswordVisualTransformation（WebDAV 密码等） */
  @Prop password: boolean = false;
  onConfirm: (value: string) => void = () => {};
  @State private expanded: boolean = false;
  @State private draft: string = '';

  private open(): void {
    this.draft = this.value;
    this.expanded = true;
  }

  private cancel(): void {
    this.expanded = false;
  }

  private confirm(): void {
    this.onConfirm(this.draft);
    this.expanded = false;
  }

  build() {
    Column() {
      SettingRow({
        title: this.title,
        description: this.description,
        option: this.expanded ? '' : this.value,
        showChevron: false,
        arrowDown: true,
        arrowExpanded: this.expanded,
        onTap: () => {
          if (this.expanded) {
            this.cancel();
          } else {
            this.open();
          }
        }
      })

      if (this.expanded) {
        Row() {
          TextInput({ text: $$this.draft })
            .type(this.numeric ? InputType.Number : (this.password ? InputType.Password : InputType.Normal))
            .layoutWeight(1)
            .constraintSize({ minHeight: 40 })
            .fontSize(HosFontScale.px(14))
            // 光标也走统一强调色：不显式给就会吃系统默认（深色实测为 #317af7，不是 #006cde）
            .caretColor(SettingsTheme.accent())
            .backgroundColor(SettingsTheme.background())
            .onChange((value: string) => {
              this.draft = value;
            })
          Button('取消')
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .fontSize(HosFontScale.px(14))
            .constraintSize({ minHeight: 40 })
            .margin({ left: 4 })
            .onClick(() => {
              this.cancel();
            })
          Button('确定')
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .fontSize(HosFontScale.px(14))
            .constraintSize({ minHeight: 40 })
            .onClick(() => {
              this.confirm();
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: 16, right: 8, bottom: 12 })
      }
    }
    .width('100%')
  }
}
