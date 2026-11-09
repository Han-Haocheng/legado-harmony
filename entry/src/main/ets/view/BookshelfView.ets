import { fileUri } from '@kit.CoreFileKit';
import { Book } from '../model/Book';
import { BookGroup } from '../model/BookGroup';
import { ReadTheme } from '../common/Constants';
import { Logger } from '../common/Logger';
import { AppTheme, ThemeColors } from './Theme';

/** 无封面时的色块候选 */
const COVER_COLORS: string[] = ['#C0633F', '#4A7C8C', '#7A6BAE', '#5C8C5C', '#B2833F', '#A3556E'];

/**
 * 书架。数据由 Index 传入，本组件只负责渲染与回调。
 */
@Component
export struct BookshelfView {
  @Prop books: Book[];
  onOpen: (book: Book) => void = () => {};
  onImport: () => void = () => {};
  onDelete: (book: Book) => void = () => {};
  onOpenReplace: () => void = () => {};
  onBackup: () => void = () => {};
  @Prop groups: BookGroup[];
  @Prop currentGroupId: number;
  onSelectGroup: (groupId: number) => void = () => {};
  onCreateGroup: () => void = () => {};

  private colors: ThemeColors = AppTheme.colorsOf(ReadTheme.LIGHT);

  /** 有封面时用沙箱 URI，失败则退回色块 */
  private coverUri(book: Book): string {
    try {
      return fileUri.getUriFromPath(book.coverPath);
    } catch (err) {
      Logger.warn('cover uri failed: ' + JSON.stringify(err));
      return '';
    }
  }

  private initialOf(book: Book): string {
    if (book.name.length > 0) {
      return book.name.substring(0, 1);
    }
    return '书';
  }

  private coverColor(book: Book): string {
    let hash: number = 0;
    for (let i = 0; i < book.name.length; i++) {
      hash = hash * 31 + book.name.charCodeAt(i);
    }
    const index: number = Math.abs(hash) % COVER_COLORS.length;
    return COVER_COLORS[index];
  }

  private progressText(book: Book): string {
    const current: number = book.durChapterIndex + 1;
    return current.toString() + '/' + book.totalChapterNum.toString();
  }

  @Builder
  groupChip(groupId: number, label: string) {
    Text(label)
      .fontSize(14)
      .fontColor(this.currentGroupId === groupId ? '#FFFFFF' : this.colors.text)
      .backgroundColor(this.currentGroupId === groupId ? this.colors.accent : this.colors.background)
      .padding({ left: 14, right: 14, top: 6, bottom: 6 })
      .borderRadius(14)
      .accessibilityText('分组 ' + label)
      .onClick(() => {
        this.onSelectGroup(groupId);
      })
  }

  @Builder
  bookCard(book: Book) {
    Column() {
      Stack({ alignContent: Alignment.Center }) {
        Text(this.initialOf(book))
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
        if (book.coverPath.length > 0) {
          Image(this.coverUri(book))
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
        }
      }
      .width('100%')
      .aspectRatio(0.72)
      .backgroundColor(this.coverColor(book))
      .borderRadius(8)
      .clip(true)

      Text(book.name)
        .width('100%')
        .fontSize(13)
        .fontColor(this.colors.text)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 6 })

      Text(book.totalChapterNum > 0 ? this.progressText(book) : '未开始')
        .width('100%')
        .fontSize(11)
        .fontColor(this.colors.subText)
        .maxLines(1)
        .margin({ top: 2 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .onClick(() => {
      this.onOpen(book);
    })
    .gesture(
      LongPressGesture()
        .onAction(() => {
          this.onDelete(book);
        })
    )
  }

  build() {
    Column() {
      Row() {
        Text('书架')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.colors.text)
        Blank()
        Button('备份')
          .fontSize(14)
          .height(36)
          .backgroundColor(this.colors.surface)
          .fontColor(this.colors.text)
          .margin({ right: 8 })
          .accessibilityText('备份与恢复')
          .onClick(() => {
            this.onBackup();
          })
        Button('净化')
          .fontSize(14)
          .height(36)
          .backgroundColor(this.colors.surface)
          .fontColor(this.colors.text)
          .margin({ right: 8 })
          .accessibilityText('替换净化规则')
          .onClick(() => {
            this.onOpenReplace();
          })
        Button('导入')
          .fontSize(14)
          .height(36)
          .backgroundColor(this.colors.accent)
          .fontColor('#FFFFFF')
          .accessibilityText('导入本地书籍')
          .onClick(() => {
            this.onImport();
          })
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .backgroundColor(this.colors.surface)

      // 分组标签：全部 + 各分组 + 新建
      Scroll() {
        Row({ space: 8 }) {
          this.groupChip(0, '全部')
          ForEach(this.groups, (group: BookGroup) => {
            this.groupChip(group.groupId, group.groupName)
          }, (group: BookGroup) => group.groupId.toString())
          Text('+')
            .fontSize(15)
            .fontColor(this.colors.accent)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .borderRadius(14)
            .border({ width: 1, color: this.colors.accent })
            .accessibilityText('新建分组')
            .onClick(() => {
              this.onCreateGroup();
            })
        }
        .padding({ left: 16, right: 16 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .height(44)
      .backgroundColor(this.colors.surface)

      if (this.books.length === 0) {
        Column() {
          Text('书架还是空的，点右上角导入本地书籍')
            .fontSize(14)
            .fontColor(this.colors.subText)
            .textAlign(TextAlign.Center)
            .padding(24)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Grid() {
          ForEach(this.books, (book: Book) => {
            GridItem() {
              this.bookCard(book)
            }
          }, (book: Book) => book.bookUrl)
        }
        .columnsTemplate('1fr 1fr 1fr')
        .columnsGap(12)
        .rowsGap(18)
        .padding({ left: 16, right: 16, top: 16, bottom: 16 })
        .width('100%')
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors.background)
  }
}
