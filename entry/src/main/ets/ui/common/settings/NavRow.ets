import { HdsListItemCard, SuffixArrow } from '@kit.UIDesignKit';
import { resolve as resolveText } from '../theme/HasText';

/**
 * NavRow —— 导航设置行（HDS 重生长，#183 设置二级页重写车道）。
 *
 * 旧实现 = SettingRowBase 手拼 Row + Text('›')（上游 SettingItem 的 ArkUI 等价物）；
 * 本行替换为 HDS 列表卡片 HdsListItemCard（@kit.UIDesignKit，6.0.0(20)+），形态与
 * MyScreen 分组行同款（textItem + SuffixArrow，已按 W1-v2 收口编译/点检）：
 *   primaryText=标题 / secondaryText=说明或尾注（空给单空格防行高抖动）/ 整行点击进目标页。
 * 文案解析走 ui/common 唯一实现 HasText.resolve（UIContext 由组件自身取）。
 *
 * 替换即删除：旧 Row + Text('›') 骨架随本文件重写删除；SettingRow 剩余消费面见
 * InputRow（展开型行，HDS 无对应形态）与 ColorRow（自绘尾件）。
 */
@Component
export struct NavRow {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop option: ResourceStr = '';
  onClickAction: () => void = () => {};

  /** 次行文案：尾注（上游 option=labelMediumEmphasized）优先，无则说明，再无为单空格 */
  private secondaryText(): string {
    const option: string = resolveText(this.getUIContext(), this.option);
    if (option.length > 0) {
      return option;
    }
    const desc: string = resolveText(this.getUIContext(), this.description);
    return desc.length > 0 ? desc : ' ';
  }

  /** 无障碍文本 = 标题 + 次行（旧 accessibilityGroup 朗读语义） */
  private accessibility(): string {
    const title: string = resolveText(this.getUIContext(), this.title);
    const secondary: string = this.secondaryText();
    return secondary === ' ' ? title : title + '，' + secondary;
  }

  build() {
    HdsListItemCard({
      textItem: {
        primaryText: { text: this.title },
        secondaryText: { text: this.secondaryText() }
      },
      suffixItem: new SuffixArrow({}),
      onClick: () => {
        this.onClickAction();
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
@Preview({ title: 'NavRowHDS', width: 360, height: 140, deviceType: 'Phone' })
@Component
struct PreviewNavRow {
  build() {
    Column() {
      NavRow({
        title: '阅读界面',
        description: '排版、翻页与提示',
        onClickAction: () => {
        }
      })
    }
    .width('100%')
    .padding(12)
  }
}
