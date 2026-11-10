import { fileUri } from '@kit.CoreFileKit';
import { Book } from '../model/Book';
import { BookChapter } from '../model/BookChapter';
import { ReadTheme } from '../common/Constants';
import { AppTheme, ThemeColors } from './Theme';
import { ContentPipeline } from '../service/ContentPipeline';

/** 无封面时的色块候选，与书架保持一致 */
const COVER_COLORS: string[] = ['#C0633F', '#4A7C8C', '#7A6BAE', '#5C8C5C', '#B2833F', '#A3556E'];

/**
 * 书籍详情页：先看信息与目录，再决定从哪一章开始读。
 * 数据由 Index 传入，本组件只负责渲染与回调。
 */
@Component
export struct BookInfoView {
  @Prop book: Book;
  @Prop chapters: BookChapter[];
  @Prop loading: boolean;
  /** 跟随应用阅读主题 */
  @Prop theme: number = ReadTheme.LIGHT;
  onBack: () => void = () => {};
  onRead: () => void = () => {};
  onReadChapter: (index: number) => void = () => {};
  onDelete: () => void = () => {};
  onMoveGroup: () => void = () => {};
  onReparse: () => void = () => {};
  /** 段落重排开关（写 Book.config.reSegment，按书生效） */
  onReSegmentChange: (enabled: boolean) => void = () => {};

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  /** 有封面时用沙箱 URI，失败则退回色块 */
  private coverUri(book: Book): string {
    try {
      return fileUri.getUriFromPath(book.coverPath);
    } catch (err) {
      // 路径不可用时让色块兜底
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

  /** 累计阅读时长文案 */
  private readTimeText(): string {
    const ms: number = this.book.readTime;
    if (ms <= 0) {
      return '';
    }
    const minutes: number = Math.floor(ms / 60000);
    if (minutes < 60) {
      return '累计阅读 ' + Math.max(minutes, 1).toString() + ' 分钟';
    }
    const hours: number = Math.floor(minutes / 60);
    const rest: number = minutes % 60;
    return '累计阅读 ' + hours.toString() + ' 小时' + (rest > 0 ? ' ' + rest.toString() + ' 分钟' : '');
  }

  private authorText(): string {
    return this.book.author.length > 0 ? this.book.author : '佚名';
  }

  /** 优先用书籍总章数，未解析到则退回已加载目录长度 */
  private chapterTotal(): number {
    if (this.book.totalChapterNum > 0) {
      return this.book.totalChapterNum;
    }
    return this.chapters.length;
  }

  private chapterCountText(): string {
    const total: number = this.chapterTotal();
    return total > 0 ? '共 ' + total.toString() + ' 章' : '章节数未知';
  }

  /** 读过才有进度 */
  private hasProgress(): boolean {
    return this.book.durChapterTime > 0;
  }

  private progressText(): string {
    const total: number = this.chapterTotal();
    if (total <= 0) {
      return '';
    }
    const current: number = this.book.durChapterIndex + 1;
    return '第 ' + current.toString() + ' 章 / 共 ' + total.toString() + ' 章';
  }

  private pad2(value: number): string {
    return value < 10 ? '0' + value.toString() : value.toString();
  }

  /** 最后阅读时间格式化为 yyyy-MM-dd HH:mm，未读过显示「未读」 */
  private lastReadText(): string {
    if (!this.hasProgress()) {
      return '未读';
    }
    const date: Date = new Date(this.book.durChapterTime);
    const day: string = date.getFullYear().toString() + '-' + this.pad2(date.getMonth() + 1) + '-' +
      this.pad2(date.getDate());
    const time: string = this.pad2(date.getHours()) + ':' + this.pad2(date.getMinutes());
    return day + ' ' + time;
  }

  private isCurrent(index: number): boolean {
    return index === this.book.durChapterIndex;
  }

  /** 每本书的段落重排开关，读 readConfig.reSegment，开关状态由 Index 落库后回传 */
  private reSegmentEnabled(): boolean {
    return ContentPipeline.isReSegmentEnabled(this.book);
  }

  @Builder
  topBar() {
    Row() {
      Text('返回')
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
        .accessibilityText('返回书架')
        .onClick(() => {
          this.onBack();
        })

      Text(this.book.name)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.colors().text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
        .layoutWeight(1)
        .padding({ left: 4, right: 4 })
        .accessibilityText('书名 ' + this.book.name)

      Text('分组')
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
        .accessibilityText('移动到分组')
        .onClick(() => {
          this.onMoveGroup();
        })

      Text('删除')
        .fontSize(15)
        .fontColor('#D33A3A')
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
        .accessibilityText('删除书籍')
        .onClick(() => {
          this.onDelete();
        })
    }
    .width('100%')
    .height(52)
    .padding({ left: 4, right: 4 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  headerInfo() {
    Row() {
      Stack({ alignContent: Alignment.Center }) {
        Text(this.initialOf(this.book))
          .fontSize(30)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
        if (this.book.coverPath.length > 0) {
          Image(this.coverUri(this.book))
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
        }
      }
      .width(84)
      .height(116)
      .backgroundColor(this.coverColor(this.book))
      .borderRadius(8)
      .clip(true)

      Column() {
        Text(this.book.name)
          .width('100%')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.colors().text)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.authorText())
          .width('100%')
          .fontSize(13)
          .fontColor(this.colors().subText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 6 })
        if (this.readTimeText().length > 0) {
        Text(this.readTimeText())
          .fontSize(12)
          .fontColor(this.colors().subText)
          .margin({ top: 2 })
      }
      Text(this.chapterCountText())
          .width('100%')
          .fontSize(12)
          .fontColor(this.colors().subText)
          .margin({ top: 4 })
        Text(this.hasProgress() ? '最后阅读 ' + this.lastReadText() : '未读')
          .width('100%')
          .fontSize(12)
          .fontColor(this.colors().subText)
          .maxLines(1)
          .margin({ top: 4 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .justifyContent(FlexAlign.Center)
      .margin({ left: 14 })
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 16, right: 16, top: 16, bottom: 12 })
  }

  @Builder
  readButton() {
    Button() {
      Column() {
        Text(this.hasProgress() ? '继续阅读' : '开始阅读')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
        if (this.hasProgress() && this.progressText().length > 0) {
          Text(this.progressText())
            .fontSize(12)
            .fontColor('#FFFFFF')
            .opacity(0.85)
            .margin({ top: 2 })
        }
      }
      .justifyContent(FlexAlign.Center)
    }
    .type(ButtonType.Normal)
    .width('100%')
    .height(this.hasProgress() ? 60 : 48)
    .borderRadius(10)
    .backgroundColor(this.colors().accent)
    .accessibilityText(this.hasProgress() ? '继续阅读 ' + this.progressText() : '开始阅读')
    .onClick(() => {
      this.onRead();
    })
  }

  /** 每本书独立的段落重排开关，样式与阅读设置面板的开关行一致 */
  @Builder
  reSegmentRow() {
    Row() {
      Column() {
        Text('段落重排')
          .fontSize(14)
          .fontColor(this.colors().text)
        Text(this.reSegmentEnabled() ? '已开启，正文会修正错误分段' : '关闭时正文按原样显示')
          .fontSize(11)
          .fontColor(this.colors().subText)
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Toggle({ type: ToggleType.Switch, isOn: this.reSegmentEnabled() })
        .selectedColor(this.colors().accent)
        .accessibilityText('段落重排')
        .onChange((isOn: boolean) => {
          this.onReSegmentChange(isOn);
        })
    }
    .width('100%')
    .height(56)
    .padding({ top: 4 })
  }

  @Builder
  tocHeader() {
    Row() {
      Text('目录')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
      Blank()
      Text(this.chapters.length.toString() + ' 章')
        .fontSize(12)
        .fontColor(this.colors().subText)
    }
    .width('100%')
    .height(40)
    .padding({ left: 16, right: 16 })
  }

  @Builder
  tocEmpty() {
    Column() {
      Text(this.loading ? '正在加载目录…' : '没有找到章节')
        .fontSize(14)
        .fontColor(this.colors().subText)
        .textAlign(TextAlign.Center)
        .padding(24)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  tocList() {
    List() {
      ForEach(this.chapters, (item: BookChapter, index: number) => {
        ListItem() {
          Row() {
            Text((index + 1).toString())
              .fontSize(12)
              .fontColor(this.isCurrent(index) ? this.colors().accent : this.colors().subText)
              .width(44)
            Text(item.title)
              .fontSize(14)
              .fontWeight(this.isCurrent(index) ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.isCurrent(index) ? this.colors().accent : this.colors().text)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            if (this.isCurrent(index)) {
              Text('阅读中')
                .fontSize(11)
                .fontColor(this.colors().accent)
            }
          }
          .width('100%')
          .height(46)
          .padding({ left: 16, right: 16 })
          .accessibilityText('第' + (index + 1).toString() + '章 ' + item.title)
          .onClick(() => {
            this.onReadChapter(index);
          })
        }
      }, (item: BookChapter) => item.bookUrl + '_' + item.index.toString())
    }
    .width('100%')
    .layoutWeight(1)
    .cachedCount(8)
  }

  build() {
    Column() {
      this.topBar()
      this.headerInfo()

      Column() {
        this.readButton()
        Text('重新解析目录')
          .fontSize(13)
          .fontColor(this.colors().subText)
          .padding({ top: 8, bottom: 4 })
          .accessibilityText('重新解析目录')
          .onClick(() => {
            this.onReparse();
          })
        this.reSegmentRow()
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 12 })

      this.tocHeader()

      if (this.chapters.length === 0) {
        this.tocEmpty()
      } else {
        this.tocList()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
  }
}
