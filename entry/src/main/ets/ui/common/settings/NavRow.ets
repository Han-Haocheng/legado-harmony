import { SettingRow } from './SettingRowBase';
import { SettingsTheme } from '../theme/SettingsTheme';

@Component
export struct NavRow {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop option: ResourceStr = '';
  onClickAction: () => void = () => {};

  build() {
    SettingRow({
      title: this.title,
      description: this.description,
      option: this.option,
      showChevron: true,
      onTap: () => {
        this.onClickAction();
      }
    })
  }
}
