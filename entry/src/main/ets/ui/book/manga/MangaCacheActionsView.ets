/**
 * 缓存操作弹层 —— 上游 ui/book/manga/MangaReaderSheets.kt:315 `MangaReaderCacheActionsSheet` 的
 * ArkUI 等价物（#353 PR2）。
 *
 * 上游三个动作：当前章（CacheChapters(CURRENT)）/ 后续章（FOLLOWING）/ 全部章（ALL）；
 * 本端同一口径，区间算法走 canonical MangaCacheRangePolicy（未写第二份）。
 */
import { ReadTheme } from '../../../common/Constants';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import { MangaCacheSelection } from './MangaCacheRangePolicy';
import { HosColors, HosRadius, HosSpacing, HosType } from '../../theme/HosTokens';

@Component
export struct MangaCacheActionsView {
  @Prop theme: number = ReadTheme.LIGHT;
  @Prop chapterIndex: number = 0;
  @Prop chapterCount: number = 0;
  @Prop message: string = '';
  onCache: (selection: number) => void = () => {};
  onClose: () => void = () => {};

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  @Builder
  cacheSquare(label: string, description: string, accessible: string, selection: number) {
    Column() {
      Text(label)
        .fontSize(HosType.body1)
        .fontColor(this.colors().text)
      Text(description)
        .fontSize(HosType.caption)
        .fontColor(this.colors().subText)
        .margin({ top: 2 })
    }
    .layoutWeight(1)
    .padding({ top: 10, bottom: 10 })
    .borderRadius(HosRadius.lg)
    .backgroundColor(HosColors.surfaceContainerLow)
    .accessibilityText(accessible)
    .onClick(() => {
      this.onCache(selection);
    })
  }

  build() {
    Column() {
      Row() {
        Column() {
          Text('缓存')
            .fontSize(HosType.subtitle1)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.colors().text)
          Text('当前章 ' + (this.chapterIndex + 1).toString() + '/' + this.chapterCount.toString())
            .fontSize(HosType.caption)
            .fontColor(this.colors().subText)
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Text('关闭')
          .fontSize(HosType.body2)
          .fontColor(this.colors().accent)
          .padding(6)
          .accessibilityText('关闭缓存')
          .onClick(() => {
            this.onClose();
          })
      }
      .width('100%')
      .padding({ bottom: 10 })

      Row({ space: HosSpacing.sm }) {
        this.cacheSquare('当前章', '只下当前章', '缓存当前章', MangaCacheSelection.CURRENT)
        this.cacheSquare('后续章', '当前章之后全部', '缓存后续章', MangaCacheSelection.FOLLOWING)
        this.cacheSquare('全部章', '整本目录', '缓存全部章', MangaCacheSelection.ALL)
      }
      .width('100%')

      if (this.message.length > 0) {
        Text(this.message)
          .width('100%')
          .fontSize(HosType.caption)
          .fontColor(this.colors().accent)
          .margin({ top: 8 })
      }
    }
    .width('100%')
    .height('34%')
    .padding({ left: 16, right: 16, top: 14 })
    .backgroundColor(this.colors().surface)
    .borderRadius({ topLeft: 16, topRight: 16 })
  }
}
