import { HdsListItemCard, SuffixSwitch } from '@kit.UIDesignKit';
import { resolve as resolveText } from '../theme/HasText';

/**
 * SwitchRow —— 开关设置行（HDS 重生长，#183 设置二级页重写车道）。
 *
 * 旧实现 = 手拼 Row + Toggle（两条触发路径：点文本列翻转 + Toggle 自身 onChange）；
 * 本行替换为 HdsListItemCard + SuffixSwitch（CheckOptions）：
 *   - 整行点击（HdsListItemCard.onClick）与开关自身点击（CheckOptions.onClick）都翻转，
 *     onChange 里按「值真的变了」短路，避免整行 + onChange 双触发（MyScreen.setWebService 同判据）。
 *   - isCheck 绑定 @Prop checked：受控值由调用方 save/reload 回流（旧 Toggle isOn 同口径）。
 *   - 不可用语义（旧 switchEnabled） = 两个触发点内短路 + accessibilityText 标注。
 * 文案解析走 ui/common 唯一实现 HasText.resolve。
 */
@Component
export struct SwitchRow {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop checked: boolean = false;
  /** 不叫 enabled：ArkUI CustomComponent 基类已有 enabled，覆写基类属未定义行为（旧组件同名注释） */
  @Prop switchEnabled: boolean = true;
  @Prop rowKey: string = '';
  onCheckedChange: (value: boolean) => void = () => {};

  private toggle(): void {
    if (this.switchEnabled) {
      this.onCheckedChange(!this.checked);
    }
  }

  private secondaryText(): string {
    const desc: string = resolveText(this.getUIContext(), this.description);
    return desc.length > 0 ? desc : ' ';
  }

  /** 无障碍 = 标题 + 说明 + 当前态（+ 不可用） */
  private accessibility(): string {
    const ui: UIContext = this.getUIContext();
    const title: string = resolveText(ui, this.title);
    const desc: string = resolveText(ui, this.description);
    const state: string = this.checked ? '已开启' : '已关闭';
    const disabled: string = this.switchEnabled ? '' : '，不可用';
    return desc.length > 0 ? title + '，' + desc + '，' + state + disabled : title + '，' + state + disabled;
  }

  build() {
    HdsListItemCard({
      textItem: {
        primaryText: { text: this.title },
        secondaryText: { text: this.secondaryText() }
      },
      suffixItem: new SuffixSwitch({
        isCheck: this.checked,
        onChange: (isCheck: boolean) => {
          // 程序化改 isCheck 也会触发 onChange：只在值真的变化时上报，防双触发
          if (this.switchEnabled && isCheck !== this.checked) {
            this.onCheckedChange(isCheck);
          }
        },
        onClick: () => {
          this.toggle();
        }
      }),
      onClick: () => {
        this.toggle();
      },
      accessibilityOptions: {
        accessibilityText: this.accessibility()
      }
    })
  }
}

/**
 * ===== 预览（issue #172 用户令：重生长的行原语附 @Preview 静态入口）=====
 */
@Preview({ title: 'SwitchRowHDS', width: 360, height: 140, deviceType: 'Phone' })
@Component
struct PreviewSwitchRow {
  build() {
    Column() {
      SwitchRow({
        title: '沉浸光感导航栏顶栏',
        description: '底栏与顶栏采用沉浸光感材质（与系统背景融合）',
        checked: true,
        onCheckedChange: (value: boolean) => {
        }
      })
    }
    .width('100%')
    .padding(12)
  }
}
