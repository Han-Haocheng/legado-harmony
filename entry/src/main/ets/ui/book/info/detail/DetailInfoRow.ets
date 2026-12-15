import { HdsListItemCard } from '@kit.UIDesignKit';

/**
 * DetailInfoRow —— 只读信息行（`detail/**` 真源；底栏「书籍信息」标签与详情整页同批共享）。
 *
 * 上游：ReaderBookSheet.kt:540-560 InformationRow（label 在上、value 在下，空值统一显示 "--"；
 * 行本身是一张 surfaceContainerLow 卡片，圆角 14dp，内边距 12/10dp）。
 * 承载形态 = HDS 列表卡片 HdsListItemCard（@kit.UIDesignKit，6.0.0(20)+）：
 *   primaryText = 行名（上游 labelMediumEmphasized）、secondaryText = 行值（上游 bodyMedium）。
 *   「label 在上 / value 在下」的行序与上游一致；字重与色阶改用 HDS 卡片自带层级（平台标准优先，
 *   2026-12-15 用户令：视图对齐鸿蒙设计原则，不再以「与上游同源」为判据）。
 * 空值回退 '--' 与上游 value.ifBlank { "--" } 同口径。
 */
@Component
export struct DetailInfoRow {
  @Prop label: string = '';
  @Prop value: string = '';

  private valueText(): string {
    return this.value.length > 0 ? this.value : '--';
  }

  build() {
    HdsListItemCard({
      textItem: {
        primaryText: { text: this.label },
        secondaryText: { text: this.valueText() }
      },
      accessibilityOptions: {
        accessibilityText: this.label + '，' + this.valueText()
      }
    })
  }
}

// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------

@Preview({ title: 'DetailInfoRow', deviceType: 'phone', width: 1080, height: 400, colorMode: 'light' })
@Component
struct DetailInfoRowPreview {
  build() {
    Column({ space: 8 }) {
      DetailInfoRow({ label: '作者', value: '爱潜水的乌贼' })
      DetailInfoRow({ label: '书源', value: '示例书源' })
      DetailInfoRow({ label: '备注', value: '' })
      DetailInfoRow({ label: '简介', value: '这是一段示例简介文本。' })
    }
    .padding(12)
    .width('100%')
  }
}
