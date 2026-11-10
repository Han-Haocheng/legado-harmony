import { fileUri } from '@kit.CoreFileKit';
import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { ReadTheme } from '../common/Constants';
import { AppTheme, ThemeColors } from './Theme';
import { bookReSegment } from '../service/BookContentAdapter';
import { readableCount, readableIndexOf } from '../service/ChapterOrder';

/** 无封面时的色块候选，与书架保持一致 */
const COVER_COLORS: string[] = ['#C0633F', '#4A7C8C', '#7A6BAE', '#5C8C5C', '#B2833F', '#A3556E'];

/** 目录每条 tocLevel 的缩进量，与阅读页目录保持一致 */
const TOC_INDENT: number = 16;

/**
 * 目录的一行。
 *
 * 卷章节（BookChapter.isVolume）只是目录里的分组标题、本身没有正文：点它只展开/折叠，不跳正文。
 * position 是章节在 chapters 里的真实下标——ForEach 回调的 index 是「当前可见行」的序号，
 * 折叠后与章节下标不再一致，不能拿去 onReadChapter。
 */
class TocRow {
  readonly chapter: BookChapter;
  readonly position: number;
  /** 缩进层级：tocLevel（0 基）归一到 0..6，卷与章节同一口径 */
  readonly level: number;
  /** 卷行是否折叠；可读章节恒 false */
  readonly folded: boolean;
  /** 行号：可读章节序号（1 基，卷不占号）；卷行恒 0 */
  readonly readableNumber: number;

  constructor(chapter: BookChapter, position: number, level: number, folded: boolean, readableNumber: number) {
    this.chapter = chapter;
    this.position = position;
    this.level = level;
    this.folded = folded;
    this.readableNumber = readableNumber;
  }
}

/**
 * 书籍详情页：先看信息与目录，再决定从哪一章开始读。
 * 数据由 Index 传入，本组件只负责渲染与回调。
 */
@Component
export struct BookInfoView {
  @Prop book: Book;
  /** 目录换了（换书 / 重新解析）就丢掉旧的折叠状态，见 onChaptersChanged */
  @Prop @Watch('onChaptersChanged') chapters: BookChapter[];
  /** 已折叠的卷（键是章节 index），默认全部展开 */
  @State collapsedVolumes: number[] = [];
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

  /**
   * 共 N 章：目录已加载时按可读章数（卷不占号，见 service/ChapterOrder.ets），与阅读页同一口径；
   * 目录没加载出来时无从判断卷，退回书籍行上的总章数（此时行号也用真实下标）。
   */
  private chapterTotal(): number {
    if (this.chapters.length > 0) {
      return readableCount(this.chapters);
    }
    return this.book.totalChapterNum > 0 ? this.book.totalChapterNum : 0;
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
    let current: number = this.book.durChapterIndex + 1;
    if (this.chapters.length > 0) {
      // 进度可能停在卷上（老数据）：readableIndexOf 按阅读页打开书时的收敛口径换算
      const ordinal: number = readableIndexOf(this.chapters, this.book.durChapterIndex);
      if (ordinal >= 0) {
        current = ordinal + 1;
      }
    }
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
    return bookReSegment(this.book);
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
      Text(readableCount(this.chapters).toString() + ' 章')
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

  /** 目录换了：旧的折叠下标对应不上新目录，回到「全部展开」 */
  onChaptersChanged(): void {
    if (this.collapsedVolumes.length > 0) {
      this.collapsedVolumes = [];
    }
  }

  /** 缩进层级：tocLevel 是 0 基，负值归 0、上限 6，避免脏数据把标题挤出屏幕 */
  private tocLevelOf(chapter: BookChapter): number {
    if (chapter.tocLevel <= 0) {
      return 0;
    }
    return Math.min(chapter.tocLevel, 6);
  }

  /**
   * 目录的可见行：卷渲染成分组标题，可读章节按 tocLevel 缩进。
   *
   * 折叠靠一个「卷栈」：栈里记着外层还没结束的卷及其折叠状态，栈里有折叠卷就跳过当前行。
   * 出栈条件按行类型区分，层级不连续（卷 0 级 + 平铺 0 级章节、卷 0 级 + 章节 1 级、
   * 或层级跳级）都不会算错：
   *   - 卷行：层级 >= 本行的卷结束（同层是兄弟卷）；
   *   - 章节行：层级 > 本行的卷才算结束——同级章节仍属于前面那个卷，平铺目录也能折叠。
   */
  private tocRows(): TocRow[] {
    const rows: TocRow[] = [];
    const levelStack: number[] = [];
    const foldedStack: boolean[] = [];
    for (let i: number = 0; i < this.chapters.length; i++) {
      const chapter: BookChapter = this.chapters[i];
      const level: number = this.tocLevelOf(chapter);
      const limit: number = chapter.isVolume ? level : level + 1;
      while (levelStack.length > 0 && levelStack[levelStack.length - 1] >= limit) {
        levelStack.pop();
        foldedStack.pop();
      }
      let visible: boolean = true;
      for (let j: number = 0; j < foldedStack.length; j++) {
        if (foldedStack[j]) {
          visible = false;
          break;
        }
      }
      const folded: boolean = chapter.isVolume && this.collapsedVolumes.indexOf(chapter.index) >= 0;
      if (visible) {
        // 行号按可读序号（卷不占号）：position 仍是真实下标，onReadChapter 不受影响
        const number: number = chapter.isVolume ? 0 : readableIndexOf(this.chapters, i) + 1;
        rows.push(new TocRow(chapter, i, level, folded, number));
      }
      if (chapter.isVolume) {
        // 卷自身折叠只影响子项，所以先算完本行可见性再入栈
        levelStack.push(level);
        foldedStack.push(folded);
      }
    }
    return rows;
  }

  /** 卷行点击：只展开/折叠该卷的子章节，不跳正文 */
  private toggleVolume(position: number): void {
    if (position < 0 || position >= this.chapters.length || !this.chapters[position].isVolume) {
      return;
    }
    const key: number = this.chapters[position].index;
    const next: number[] = [];
    let removed: boolean = false;
    for (let i: number = 0; i < this.collapsedVolumes.length; i++) {
      if (this.collapsedVolumes[i] === key) {
        removed = true;
      } else {
        next.push(this.collapsedVolumes[i]);
      }
    }
    if (!removed) {
      next.push(key);
    }
    // 整体替换数组，@State 才能感知折叠状态变化
    this.collapsedVolumes = next;
  }

  @Builder
  tocList() {
    List() {
      ForEach(this.tocRows(), (item: TocRow) => {
        ListItem() {
          if (item.chapter.isVolume) {
            // 卷：分组标题，加粗 + 底色 + 折叠箭头；点它只展开/折叠，不跳正文
            Row() {
              Text(item.folded ? '▸' : '▾')
                .fontSize(12)
                .fontColor(this.colors().subText)
                .width(20)
              Text(item.chapter.title)
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.colors().text)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')
            .height(46)
            .padding({ left: 16 + item.level * TOC_INDENT, right: 16 })
            .backgroundColor(this.colors().surface)
            .accessibilityText('卷 ' + item.chapter.title
              + (item.folded ? ' 已折叠，点击展开' : ' 已展开，点击折叠'))
            .onClick(() => {
              this.toggleVolume(item.position);
            })
          } else {
            Row() {
              Text(item.readableNumber.toString())
                .fontSize(12)
                .fontColor(this.isCurrent(item.position) ? this.colors().accent : this.colors().subText)
                .width(44)
              Text(item.chapter.title)
                .fontSize(14)
                .fontWeight(this.isCurrent(item.position) ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.isCurrent(item.position) ? this.colors().accent : this.colors().text)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              if (this.isCurrent(item.position)) {
                Text('阅读中')
                  .fontSize(11)
                  .fontColor(this.colors().accent)
              }
            }
            .width('100%')
            .height(46)
            .padding({ left: 16 + item.level * TOC_INDENT, right: 16 })
            .accessibilityText('第' + item.readableNumber.toString() + '章 ' + item.chapter.title)
            .onClick(() => {
              // position 是章节在数组里的真实下标，折叠不影响它
              this.onReadChapter(item.position);
            })
          }
        }
      }, (item: TocRow) => {
        // 折叠状态进 key：展开/折叠后卷行要重建，否则箭头与可见行会沿用旧节点
        return item.chapter.bookUrl + '_' + item.position.toString()
          + (item.chapter.isVolume ? (item.folded ? '_c' : '_e') : '');
      })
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
