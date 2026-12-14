import { HosSpacing } from '../../../theme/HosTokens';
import { BookInfoIntent, BookInfoIntentKind } from '../BookInfoContract';
import { DetailTheme } from './theme/detailTheme';

/**
 * 简介 + 备注 + 编辑入口（规格 §4.4「备注/简介」区块）。
 * 上游：BookInfoScreen.kt BookInfoSummary/BookInfoRemark 区块；按钮语义 = 上游 setDialog(EditRemark)。
 * 备注行仅在有备注时展示；状态由屏快照展开入参，动作经 onIntent 上抛。
 */
@Component
export struct DetailIntro {
  @Prop introText: string = '';
  @Prop remark: string = '';
  onIntent: (intent: BookInfoIntent) => void = () => {};

  build() {
    Column({ space: HosSpacing.md }) {
      Row() {
        Text('简介')
          .fontSize(DetailTheme.sheetTitle)
          .fontWeight(FontWeight.Medium)
          .fontColor(DetailTheme.text)
          .layoutWeight(1)
          .textAlign(TextAlign.Start)
        Text('编辑备注')
          .fontSize(DetailTheme.headSub)
          .fontColor(DetailTheme.accent)
          .accessibilityText('编辑备注')
          .onClick(() => {
            this.onIntent(BookInfoIntent.of(BookInfoIntentKind.REMARK_CLICK));
          })
      }
      .width('100%')

      Text(this.introText.length > 0 ? this.introText : '暂无简介')
        .fontSize(DetailTheme.headSub)
        .lineHeight(20)
        .fontColor(this.introText.length > 0 ? DetailTheme.text : DetailTheme.subText)
        .width('100%')
        .textAlign(TextAlign.Start)

      if (this.remark.length > 0) {
        Text('备注：' + this.remark)
          .fontSize(DetailTheme.rowCaption)
          .fontColor(DetailTheme.subText)
          .width('100%')
          .textAlign(TextAlign.Start)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(HosSpacing.md)
    .backgroundColor(DetailTheme.card)
    .borderRadius(DetailTheme.cardRadius)
    .margin({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.sm })
  }
}
// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------

@Preview({ title: 'DetailIntro', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct DetailIntroPreview {
  build() {
    Column() {
      DetailIntro({
        introText: '这是一个简介的示例文本，用于预览简介区块的排版形态。',
        remark: '示例备注',
        onIntent: () => {}
      })
    }
    .backgroundColor(DetailTheme.bg)
  }
}
