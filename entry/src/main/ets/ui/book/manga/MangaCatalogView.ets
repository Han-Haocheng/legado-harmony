/**
 * 漫画目录弹层 —— 上游 ui/book/manga/MangaReaderSheets.kt（484 行）的 Catalog sheet 与
 * MangaReaderScreen 目录入口的 ArkUI 等价物。
 *
 * 行为：列出全部章节（卷也显示，但点击卷跳到卷内第一个可读章）；当前章高亮；点击跳转；
 * 顶部显示「N 章」；支持滚动定位由调用方负责（ArkUI List 初次渲染滚动到当前项：用 scrollToIndex）。
 *
 * 平台映射：Compose ModalBottomSheet → 本组件是由父级 Stack 承载的底部面板；不自己管理可见性。
 */
import { ReadTheme } from '../../../common/Constants';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import { MangaChapterItem } from './MangaReaderContract';
import { HosColors, HosType } from '../../theme/HosTokens';

@Component
export struct MangaCatalogView {
  @Prop theme: number = ReadTheme.LIGHT;
  @Prop chapters: MangaChapterItem[] = [];
  @Prop currentIndex: number = 0;
  @Prop currentTitle: string = '';
  onSelect: (chapterIndex: number) => void = () => {};
  onClose: () => void = () => {};

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  build() {
    Column() {
      Row() {
        Column() {
          Text('目录')
            .fontSize(HosType.subtitle1)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.colors().text)
          Text('共 ' + this.chapters.length.toString() + ' 章 · 当前 ' + (this.currentIndex + 1).toString())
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
          .accessibilityText('关闭目录')
          .onClick(() => {
            this.onClose();
          })
      }
      .width('100%')
      .padding({ bottom: 8 })

      List({ initialIndex: this.currentIndex }) {
        ForEach(this.chapters, (chapter: MangaChapterItem, index: number) => {
          ListItem() {
            Row() {
              Text((index + 1).toString())
                .width(38)
                .fontSize(HosType.caption)
                .fontColor(chapter.index === this.currentIndex ? this.colors().accent : this.colors().subText)
                .textAlign(TextAlign.Center)
              Column() {
                Text(chapter.title)
                  .width('100%')
                  .fontSize(HosType.body2)
                  .fontWeight(chapter.index === this.currentIndex ? FontWeight.Bold : FontWeight.Normal)
                  .fontColor(chapter.index === this.currentIndex ? this.colors().accent : this.colors().text)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                if (chapter.isVolume) {
                  Text('卷')
                    .fontSize(HosType.caption)
                    .fontColor(this.colors().subText)
                    .margin({ top: 2 })
                }
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .padding({ left: 4, right: 4, top: 7, bottom: 7 })
            .accessibilityText('第 ' + (index + 1).toString() + ' 章 ' + chapter.title
              + (chapter.index === this.currentIndex ? '，当前章' : ''))
            .onClick(() => {
              this.onSelect(chapter.index);
            })
          }
        }, (chapter: MangaChapterItem) => chapter.index.toString() + '|' + chapter.title + '|' + this.currentIndex.toString())
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .divider({
        strokeWidth: 0.5,
        color: HosColors.separator
      })
    }
    .width('100%')
    .height('72%')
    .padding({ left: 16, right: 16, top: 14 })
    .backgroundColor(this.colors().surface)
    .borderRadius({ topLeft: 16, topRight: 16 })
  }
}

// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------

function previewChapter(index: number, title: string, isVolume: boolean): MangaChapterItem {
  const item: MangaChapterItem = new MangaChapterItem();
  item.index = index;
  item.title = title;
  item.isVolume = isVolume;
  return item;
}

@Preview({ title: 'MangaCatalogView', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct PreviewMangaCatalogView {
  private chapters: MangaChapterItem[] = [
    previewChapter(0, '第一卷', true),
    previewChapter(1, '第 1 话 相遇', false),
    previewChapter(2, '第 2 话 放学后', false),
    previewChapter(3, '第 3 话 雨夜', false)
  ];

  build() {
    Column() {
      MangaCatalogView({
        theme: ReadTheme.LIGHT,
        chapters: this.chapters,
        currentIndex: 2,
        currentTitle: '第 2 话',
        onSelect: (chapterIndex: number): void => {
        },
        onClose: (): void => {
        }
      })
    }
  }
}
