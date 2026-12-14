import { fileUri } from '@kit.CoreFileKit';
import { BookType } from '../../../../constant/BookType';
import { HosSpacing } from '../../../theme/HosTokens';
import { BookInfoBookUi, BookInfoIntent, BookInfoIntentKind } from '../BookInfoContract';
import { DetailTheme } from './theme/detailTheme';

/** 无封面时的色块候选（自旧 BookInfoScreen.ets:25 平移，保持书架/详情取色一致） */
const COVER_COLORS: string[] = ['#C0633F', '#4A7C8C', '#7A6BAE', '#5C8C5C', '#B2833F', '#A3556E'];

/**
 * 详情头部（issue #172 UI 重设计规格 v1 §4.4「头部信息」）。上游：BookInfoScreen.kt BookInfoHeader 区块。
 *
 * 形态：单行 HDS 比例头 —— 左封面（图片或书名首字色块，108:158 ≈ HDS 头部比例），
 * 右信息列（书名 / 作者·载体 / 书源 / 读到进度），目录加载中在封面角标 LoadingProgress。
 * 纯展示组件：状态由屏快照展开成普通成员入参，动作经 onIntent 上抛屏 dispatch（控制面不动）。
 */
@Component
export struct DetailHead {
  /** 屏快照变化要同步进本组件：数据成员一律 @Prop（普通成员只在创建时赋值，父组件重渲染不同步——2026-12-14 空壳缺陷根因） */
  @Prop book: BookInfoBookUi | null = null;
  @Prop chapterCount: number = 0;
  @Prop isTocLoading: boolean = false;
  onIntent: (intent: BookInfoIntent) => void = () => {};

  /** 封面地址：本地缓存路径转 file URI，网络地址原样用（自旧屏平移） */
  private coverSource(): string {
    const book = this.book;
    if (book === null || book.coverPath === null || book.coverPath.length === 0) {
      return '';
    }
    if (book.coverPath.startsWith('http')) {
      return book.coverPath;
    }
    try {
      return fileUri.getUriFromPath(book.coverPath);
    } catch (err) {
      return '';
    }
  }

  private initial(): string {
    const book = this.book;
    if (book === null || book.name.length === 0) {
      return '书';
    }
    return book.name.substring(0, 1);
  }

  private coverColor(): string {
    const book = this.book;
    if (book === null) {
      return COVER_COLORS[0];
    }
    let hash: number = 0;
    for (let i: number = 0; i < book.name.length; i++) {
      hash = hash * 31 + book.name.charCodeAt(i);
    }
    return COVER_COLORS[Math.abs(hash) % COVER_COLORS.length];
  }

  private authorText(): string {
    const book = this.book;
    if (book === null || book.author.length === 0) {
      return '佚名';
    }
    return book.author;
  }

  private sourceText(): string {
    const book = this.book;
    if (book === null) {
      return '';
    }
    if (book.isLocal) {
      return '本地书籍';
    }
    return book.originName;
  }

  private progressText(): string {
    const book = this.book;
    if (book === null || book.durChapterTitle === null || book.durChapterTitle.length === 0) {
      return '';
    }
    return '读到：' + book.durChapterTitle;
  }

  /** 载体类型标签（自旧屏 typeText/formatText 平移：本地书从 bookUrl 后缀读格式，前端面不碰解析） */
  private typeText(): string {
    const book = this.book;
    if (book === null) {
      return '';
    }
    if ((book.type & BookType.audio) !== 0) {
      return '有声';
    }
    if ((book.type & BookType.image) !== 0) {
      return '漫画';
    }
    if ((book.type & BookType.video) !== 0) {
      return '视频';
    }
    if (book.isLocal) {
      return this.formatText(book.bookUrl);
    }
    return '文本';
  }

  private formatText(bookUrl: string): string {
    const lower: string = bookUrl.toLowerCase();
    const dot: number = lower.lastIndexOf('.');
    if (dot < 0) {
      return '文本';
    }
    const ext: string = lower.substring(dot);
    if (ext === '.epub') {
      return 'EPUB';
    }
    if (ext === '.pdf') {
      return 'PDF';
    }
    if (ext === '.umd') {
      return 'UMD';
    }
    if (ext === '.mobi') {
      return 'MOBI';
    }
    if (ext === '.azw3' || ext === '.azw') {
      return 'AZW3';
    }
    if (ext === '.cbz') {
      return 'CBZ';
    }
    if (ext === '.zip') {
      return '压缩包';
    }
    if (ext === '.txt') {
      return 'TXT';
    }
    return '文本';
  }

  build() {
    Row({ space: HosSpacing.md }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.coverSource().length > 0) {
          Image(this.coverSource())
            .width(108)
            .height(158)
            .borderRadius(DetailTheme.cardRadius)
            .objectFit(ImageFit.Cover)
            .alt('')
        } else {
          Text(this.initial())
            .fontSize(DetailTheme.headTitle)
            .fontColor(DetailTheme.text)
            .width(108)
            .height(158)
            .textAlign(TextAlign.Center)
            .backgroundColor(DetailTheme.card)
            .borderRadius(DetailTheme.cardRadius)
        }
        if (this.isTocLoading) {
          LoadingProgress()
            .width(24)
            .height(24)
            .color(DetailTheme.text)
        }
      }
      .width(108)
      .height(158)
      .borderRadius(DetailTheme.cardRadius)
      .accessibilityText('封面')
      .onClick(() => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.COVER_CLICK));
      })

      Column({ space: HosSpacing.sm }) {
        Text(this.book === null ? '' : this.book.name)
          .fontSize(DetailTheme.headTitle)
          .fontWeight(FontWeight.Bold)
          .fontColor(DetailTheme.text)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .textAlign(TextAlign.Start)

        Text(this.authorText() + ' · ' + this.typeText())
          .fontSize(DetailTheme.headSub)
          .fontColor(DetailTheme.subText)
          .width('100%')
          .textAlign(TextAlign.Start)

        Text(this.sourceText())
          .fontSize(DetailTheme.rowCaption)
          .fontColor(DetailTheme.subText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .textAlign(TextAlign.Start)

        if (this.progressText().length > 0) {
          Text(this.progressText())
            .fontSize(DetailTheme.rowCaption)
            .fontColor(DetailTheme.accent)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .textAlign(TextAlign.Start)
        }

        if (this.chapterCount > 0) {
          Text('共 ' + this.chapterCount.toString() + ' 章')
            .fontSize(DetailTheme.rowCaption)
            .fontColor(DetailTheme.subText)
            .width('100%')
            .textAlign(TextAlign.Start)
        }

        Blank()
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .height(158)
    }
    .width('100%')
    .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.sm, bottom: HosSpacing.sm })
  }
}
// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------

function previewDetailBook(): BookInfoBookUi {
  const ui = new BookInfoBookUi();
  ui.name = '诡秘之主';
  ui.author = '爱潜水的乌贼';
  ui.originName = '示例书源';
  ui.durChapterTitle = '第一百二十章 愚者';
  return ui;
}

@Preview({ title: 'DetailHead', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct DetailHeadPreview {
  build() {
    Column() {
      DetailHead({
        book: previewDetailBook(),
        chapterCount: 1392,
        isTocLoading: false,
        onIntent: () => {}
      })
    }
    .backgroundColor(DetailTheme.bg)
  }
}
