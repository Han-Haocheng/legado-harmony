import { fileUri } from '@kit.CoreFileKit';
import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { BookshelfQuery } from '../data/repository/BookshelfQuery';
import { AppModule } from '../di/AppModule';
import { readableCount, readableIndexOf } from '../service/ChapterOrder';
import { ReadTheme } from '../common/Constants';
import { Logger } from '../utils/AppLog';
import { AppTheme, ThemeColors } from './Theme';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/** 无封面时的色块候选，与书架、详情页保持一致 */
const COVER_COLORS: string[] = ['#C0633F', '#4A7C8C', '#7A6BAE', '#5C8C5C', '#B2833F', '#A3556E'];
/** 搜索框组件 id，供焦点控制器定位 */
const SEARCH_INPUT_ID: string = 'shelfSearchInput';
/** 顶栏高度，与书架、替换净化页保持一致 */
const TOP_BAR_HEIGHT: number = 52;
/** 搜索框高度，与其它输入框保持一致 */
const INPUT_HEIGHT: number = 38;

/**
 * 书架全局搜索：顶栏输入即按书名/作者过滤，结果按最后阅读时间倒序。
 * 全量书架由父组件通过 books 传入，本组件只做过滤、渲染与回调。
 * 唯一的例外是进度文案：它要按可读章节（卷不占号）编号，而书籍行上没有卷标记，
 * 所以只向仓储要一份「只含 index/isVolume 的目录骨架」，见 loadVolumeMarks。
 */
@Component
export struct ShelfSearchView {
  /** 全量书架；换了就重取目录卷标记，见 onBooksChanged */
  @Prop @Watch('onBooksChanged') books: Book[];
  /** 跟随应用阅读主题，避免深色阅读下出现浅色页面 */
  @Prop theme: number;
  onOpen: (book: Book) => void = () => {};
  onBack: () => void = () => {};

  /** 当前关键词，输入即过滤，无需点搜索 */
  @State keyword: string = '';

  /** 目录骨架缓存：bookUrl → 只含 index/isVolume 的章节行（见 BookChapterDao.getChapterCacheInfoList） */
  @State volumeMarks: Map<string, BookChapter[]> = new Map<string, BookChapter[]>();

  aboutToAppear(): void {
    this.loadVolumeMarks();
  }

  /** 全量书架换了：卷标记与书籍行一一对应，整批重取 */
  onBooksChanged(): void {
    this.loadVolumeMarks();
  }

  private async loadVolumeMarks(): Promise<void> {
    if (this.books.length === 0) {
      if (this.volumeMarks.size > 0) {
        this.volumeMarks = new Map<string, BookChapter[]>();
      }
      return;
    }
    const bookUrls: string[] = [];
    for (let i: number = 0; i < this.books.length; i++) {
      bookUrls.push(this.books[i].bookUrl);
    }
    try {
      this.volumeMarks = await AppModule.chapters.getChapterCacheInfoList(bookUrls);
    } catch (err) {
      // 服务未初始化 / 查询失败：进度退回真实下标口径，不影响搜索本身
      Logger.warn('load volume marks failed: ' + JSON.stringify(err));
    }
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  /** 归一化关键词：去首尾空白并转小写，匹配与高亮共用 */
  private query(): string {
    return this.keyword.trim().toLowerCase();
  }

  /**
   * 命中判据走数据面 BookshelfQuery.matchesSearchKey（上游 BookshelfViewModel.kt:1422）：
   * name / author / originName / kind / customTag 五个字段忽略大小写，不再是「书名或作者」两项。
   */
  private matches(book: Book, keyword: string): boolean {
    const kind: string | null = book.kind;
    const customTag: string | null = book.customTag;
    return BookshelfQuery.matchesSearchKey(book.name, book.author, book.originName, kind, customTag, keyword);
  }

  /** 过滤结果按 durChapterTime 降序；未输入时返回空数组 */
  private filteredBooks(): Book[] {
    const keyword: string = this.query();
    const hits: Book[] = [];
    if (keyword.length === 0) {
      return hits;
    }
    for (let i = 0; i < this.books.length; i++) {
      const book: Book = this.books[i];
      if (this.matches(book, keyword)) {
        hits.push(book);
      }
    }
    hits.sort((a: Book, b: Book) => b.durChapterTime - a.durChapterTime);
    return hits;
  }

  /** 关键词在书名中的下标，未命中返回 -1 */
  private hitIndex(name: string): number {
    const keyword: string = this.query();
    if (keyword.length === 0 || name.length === 0) {
      return -1;
    }
    return name.toLowerCase().indexOf(keyword);
  }

  /** 书名拆分：命中之前的部分 */
  private nameHead(name: string): string {
    const hit: number = this.hitIndex(name);
    return hit < 0 ? name : name.substring(0, hit);
  }

  /** 书名拆分：命中段，大小写按原文保留 */
  private nameHit(name: string): string {
    const hit: number = this.hitIndex(name);
    if (hit < 0) {
      return '';
    }
    return name.substring(hit, hit + this.query().length);
  }

  /** 书名拆分：命中之后的部分 */
  private nameTail(name: string): string {
    const hit: number = this.hitIndex(name);
    if (hit < 0) {
      return '';
    }
    return name.substring(hit + this.query().length);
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

  private authorText(book: Book): string {
    return book.author.length > 0 ? book.author : '佚名';
  }

  /**
   * 右侧阅读进度：章号与章数都按可读章节（卷不占号，见 service/ChapterOrder.ets），
   * 与书架卡片、阅读页底部进度同口径。目录未解析出章数时不显示假进度；
   * 目录骨架没取到时退回书籍行上的真实下标口径。
   */
  private chapterText(book: Book): string {
    if (book.totalChapterNum <= 0) {
      return '章节数未知';
    }
    const marks: BookChapter[] | undefined = this.volumeMarks.get(book.bookUrl);
    if (marks !== undefined && marks.length > 0) {
      const total: number = readableCount(marks);
      const ordinal: number = readableIndexOf(marks, book.durChapterIndex);
      if (total > 0 && ordinal >= 0) {
        return '第 ' + (ordinal + 1).toString() + '/' + total.toString() + ' 章';
      }
    }
    const current: number = book.durChapterIndex + 1;
    return '第 ' + current.toString() + '/' + book.totalChapterNum.toString() + ' 章';
  }

  /** 分隔线：深色主题用白色半透明，浅色用黑色半透明 */
  private dividerColor(): string {
    return this.theme === ReadTheme.DARK ? '#26FFFFFF' : '#1A000000';
  }

  /** 进页面自动聚焦到搜索框 */
  private focusInput(): void {
    this.getUIContext().getFocusController().requestFocus(SEARCH_INPUT_ID);
  }

  @Builder
  topBar() {
    Row() {
      Text('返回')
        .width(56)
        .textAlign(TextAlign.Center)
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ top: 10, bottom: 10 })
        .accessibilityText('返回书架')
        .onClick(() => {
          this.onBack();
        })

      TextInput({ text: this.keyword, placeholder: '搜索书名或作者' })
        .layoutWeight(1)
        .height(INPUT_HEIGHT)
        .fontSize(14)
        .fontColor(this.colors().text)
        .placeholderColor(this.colors().subText)
        .backgroundColor(this.colors().background)
        .borderRadius(INPUT_HEIGHT / 2)
        .padding({ left: 14, right: 14 })
        .id(SEARCH_INPUT_ID)
        .accessibilityText('搜索书名或作者')
        .onChange((value: string) => {
          this.keyword = value;
        })
        .onAppear(() => {
          // 等输入框挂载完成后再请求焦点，直接请求可能拿不到焦点
          setTimeout(() => {
            this.focusInput();
          }, 100);
        })

      Text('清空')
        .width(48)
        .textAlign(TextAlign.Center)
        .fontSize(14)
        .fontColor(this.colors().accent)
        .padding({ top: 10, bottom: 10 })
        .visibility(this.keyword.length > 0 ? Visibility.Visible : Visibility.Hidden)
        .accessibilityText('清空搜索关键词')
        .onClick(() => {
          this.keyword = '';
          this.focusInput();
        })
    }
    .width('100%')
    .height(TOP_BAR_HEIGHT)
    .padding({ left: 4, right: 8 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  emptyState(hint: string) {
    Column() {
      Text(hint)
        .fontSize(14)
        .fontColor(this.colors().subText)
        .textAlign(TextAlign.Center)
        .padding(KitTheme.spacing.xl)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  resultRow(book: Book) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Text(this.initialOf(book))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
        if (book.coverPath.length > 0) {
          Image(this.coverUri(book))
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
        }
      }
      .width(40)
      .height(54)
      .borderRadius(KitTheme.radius.xs)
      .backgroundColor(this.coverColor(book))

      Column({ space: 4 }) {
        // 书名按首个命中位置拆成三段 Span，命中段用主题色
        Text() {
          Span(this.nameHead(book.name)).fontColor(this.colors().text)
          Span(this.nameHit(book.name)).fontColor(this.colors().accent)
          Span(this.nameTail(book.name)).fontColor(this.colors().text)
        }
        .width('100%')
        .fontSize(15)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(this.authorText(book))
          .width('100%')
          .fontSize(12)
          .fontColor(this.colors().subText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(this.chapterText(book))
        .fontSize(12)
        .fontColor(this.colors().subText)
        .maxLines(1)
        .margin({ left: 8 })
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
    .accessibilityText(book.name + '，' + this.authorText(book) + '，' + this.chapterText(book))
    .onClick(() => {
      this.onOpen(book);
    })
  }

  @Builder
  resultList() {
    List() {
      ForEach(this.filteredBooks(), (book: Book) => {
        ListItem() {
          this.resultRow(book)
        }
      }, (book: Book) => book.bookUrl)
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: 16, right: 16 })
    .divider({ strokeWidth: 0.5, color: this.dividerColor() })
    .cachedCount(8)
    .scrollBar(BarState.Off)
  }

  build() {
    Column() {
      this.topBar()

      if (this.keyword.trim().length === 0) {
        this.emptyState('输入书名或作者开始搜索')
      } else if (this.filteredBooks().length === 0) {
        this.emptyState('没有找到匹配的书')
      } else {
        this.resultList()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
  }
}
