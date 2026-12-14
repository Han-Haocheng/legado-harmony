import { HosSpacing } from '../../../theme/HosTokens';
import { DetailTheme } from './theme/detailTheme';

/** 元信息单格（章节/分组/来源/备注四格的两两行） */
@Component
struct DetailMetaCell {
  @Prop label: string = '';
  @Prop value: string = '';

  build() {
    Column({ space: HosSpacing.xs }) {
      Text(this.label)
        .fontSize(DetailTheme.rowCaption)
        .fontColor(DetailTheme.subText)
        .width('100%')
        .textAlign(TextAlign.Start)
      Text(this.value.length > 0 ? this.value : '—')
        .fontSize(DetailTheme.rowTitle)
        .fontColor(DetailTheme.text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .textAlign(TextAlign.Start)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }
}

/**
 * 元信息卡（规格 §4.4 汇总四格）。上游：BookInfoScreen.kt BookInfoSummary 区块。
 * 四格 = 章节 / 分组 / 来源 / 备注，无值显示「—」；纯展示，无动作。
 */
@Component
export struct DetailMetaCard {
  @Prop chapterText: string = '';
  @Prop groupText: string = '';
  @Prop sourceText: string = '';
  @Prop remarkText: string = '';

  build() {
    Column({ space: HosSpacing.md }) {
      Row() {
        DetailMetaCell({ label: '章节', value: this.chapterText })
        DetailMetaCell({ label: '分组', value: this.groupText })
      }
      .width('100%')
      Row() {
        DetailMetaCell({ label: '来源', value: this.sourceText })
        DetailMetaCell({ label: '备注', value: this.remarkText })
      }
      .width('100%')
    }
    .width('100%')
    .padding(HosSpacing.md)
    .backgroundColor(DetailTheme.card)
    .borderRadius(DetailTheme.cardRadius)
    .margin({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.md })
  }
}
// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------

@Preview({ title: 'DetailMetaCard', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct DetailMetaCardPreview {
  build() {
    Column() {
      DetailMetaCard({
        chapterText: '共 1392 章',
        groupText: '默认分组',
        sourceText: '示例书源',
        remarkText: '示例备注'
      })
    }
    .backgroundColor(DetailTheme.bg)
  }
}
