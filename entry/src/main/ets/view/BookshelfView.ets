import { fileUri } from '@kit.CoreFileKit';
import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { BookGroup } from '../data/entities/BookGroup';
import { AppModule } from '../di/AppModule';
import { readableCount, readableIndexOf } from '../service/ChapterOrder';
import { ReadTheme } from '../common/Constants';
import { Logger } from '../utils/AppLog';
import { AppTheme, ThemeColors } from './Theme';

/** 无封面时的色块候选 */
const COVER_COLORS: string[] = ['#C0633F', '#4A7C8C', '#7A6BAE', '#5C8C5C', '#B2833F', '#A3556E'];

/**
 * 书架。数据由 Index 传入，本组件只负责渲染与回调。
 */
@Component
export struct BookshelfView {
  /** 书架列表换了（导入 / 删除 / 读完返回）就重取目录卷标记，见 onBooksChanged */
  @Prop @Watch('onBooksChanged') books: Book[];
  onOpen: (book: Book) => void = () => {};
  onImport: () => void = () => {};
  onDelete: (book: Book) => void = () => {};
  onOpenReplace: () => void = () => {};
  onBackup: () => void = () => {};
  /** 打开内置 Web 服务面板 */
  onOpenWeb: () => void = () => {};
  /** 打开书源管理页 */
  onOpenSources: () => void = () => {};
  /** 打开在线搜书页（用书源搜书） */
  onOpenSourceSearch: () => void = () => {};
  /**
   * 书架管理。集成接线（agent-4）：上游是书架顶栏下拉里的「书架管理」项
   * （BookshelfScreen.kt:745-755，落 MainRouteCache(groupId)），本组件的「更多」菜单是它的等价物，
   * 分组号由宿主（BookshelfRouteScreen）从当前分组取，所以这里不传参。
   */
  onOpenManage: () => void = () => {};
  @Prop groups: BookGroup[];
  @Prop currentGroupId: number;
  onSelectGroup: (groupId: number) => void = () => {};
  onCreateGroup: () => void = () => {};
  /** 0=网格 1=列表 */
  @Prop layoutMode: number;
  onToggleLayout: () => void = () => {};
  /** 排序码（上游 bookSort：0 进度时间 / 1 最新章节 / 2 书名 / 3 order / 4 双时间 / 5 作者 / 6 加入时间） */
  onPickSort: (code: number) => void = () => {};
  onOpenInfo: (book: Book) => void = () => {};
  onOpenSearch: () => void = () => {};
  onOpenTocRules: () => void = () => {};
  onEditBook: (book: Book) => void = () => {};

  private colors: ThemeColors = AppTheme.colorsOf(ReadTheme.LIGHT);

  /**
   * 目录骨架缓存：bookUrl → 只含 index/isVolume 的章节行（见 BookChapterDao.getChapterCacheInfoList）。
   * 书架只拿到书籍行，进度里的可读章数与可读序号都要靠它换算。
   */
  @State volumeMarks: Map<string, BookChapter[]> = new Map<string, BookChapter[]>();

  aboutToAppear(): void {
    this.loadVolumeMarks();
  }

  /** 书架列表换了：卷标记与书籍行一一对应，整批重取 */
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
      // 服务未初始化 / 查询失败：进度退回真实下标口径，不阻塞书架渲染
      Logger.warn('load volume marks failed: ' + JSON.stringify(err));
    }
  }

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

  /**
   * 阅读进度 N/M：N 是可读章节序号、M 是可读章数（卷不占号，见 service/ChapterOrder.ets），
   * 与阅读页底部进度、详情页行号同一口径。目录还没读到（或没有目录）时退回书籍行上的
   * 真实下标口径，显示与旧行为一致。
   */
  private progressText(book: Book): string {
    const marks: BookChapter[] | undefined = this.volumeMarks.get(book.bookUrl);
    if (marks !== undefined && marks.length > 0) {
      const total: number = readableCount(marks);
      const ordinal: number = readableIndexOf(marks, book.durChapterIndex);
      if (total > 0 && ordinal >= 0) {
        return (ordinal + 1).toString() + '/' + total.toString();
      }
    }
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
  bookMenu(book: Book) {
    Column() {
      Text('书籍详情')
        .fontSize(15)
        .fontColor('#333333')
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .onClick(() => {
          this.onOpenInfo(book);
        })
      Text('编辑信息')
        .fontSize(15)
        .fontColor('#333333')
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .onClick(() => {
          this.onEditBook(book);
        })
      Text('删除')
        .fontSize(15)
        .fontColor('#D33A3A')
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .onClick(() => {
          this.onDelete(book);
        })
    }
    .width(160)
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
  }

  @Builder
  bookRow(book: Book) {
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
      .borderRadius(4)
      .backgroundColor(this.coverColor(book))

      Column({ space: 4 }) {
        Text(book.name)
          .fontSize(15)
          .fontColor(this.colors.text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(book.author.length > 0 ? book.author : '佚名')
          .fontSize(12)
          .fontColor(this.colors.subText)
          .maxLines(1)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(this.progressText(book))
        .fontSize(12)
        .fontColor(this.colors.subText)
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
    .accessibilityText(book.name)
    .onClick(() => {
      this.onOpen(book);
    })
    .bindContextMenu(this.bookMenu(book), ResponseType.LongPress)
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
    .bindContextMenu(this.bookMenu(book), ResponseType.LongPress)
  }

  build() {
    Column() {
      Row() {
        Text('书架')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.colors.text)
        Blank()
        Button('更多')
          .fontSize(14)
          .height(36)
          .backgroundColor(this.colors.surface)
          .fontColor(this.colors.text)
          .margin({ right: 8 })
          .accessibilityText('更多操作')
          .bindMenu([
            {
              value: '搜索书架',
              action: () => {
                this.onOpenSearch();
              }
            },
            {
              value: '备份与恢复',
              action: () => {
                this.onBackup();
              }
            },
            {
              value: '替换净化',
              action: () => {
                this.onOpenReplace();
              }
            },
            {
              value: 'TXT 分章规则',
              action: () => {
                this.onOpenTocRules();
              }
            },
            {
              value: '搜书',
              action: () => {
                this.onOpenSourceSearch();
              }
            },
            {
              value: '书源管理',
              action: () => {
                this.onOpenSources();
              }
            },
            // 集成接线（agent-4）：补上游的「书架管理」入口（下拉顺序见 BookshelfScreen.kt:700-790）
            {
              value: '书架管理',
              action: () => {
                this.onOpenManage();
              }
            },
            {
              value: 'Web 服务',
              action: () => {
                this.onOpenWeb();
              }
            }
          ])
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
          Text(this.layoutMode === 0 ? '列表' : '网格')
            .fontSize(13)
            .fontColor(this.colors.subText)
            .padding({ left: 8, right: 8, top: 6, bottom: 6 })
            .accessibilityText(this.layoutMode === 0 ? '切换到列表' : '切换到网格')
            .onClick(() => {
              this.onToggleLayout();
            })
          Text('排序')
            .fontSize(13)
            .fontColor(this.colors.subText)
            .padding({ left: 8, right: 8, top: 6, bottom: 6 })
            .accessibilityText('选择排序方式')
            .bindMenu([
              {
                value: '按阅读进度',
                action: () => {
                  this.onPickSort(0);
                }
              },
              {
                value: '按最新章节',
                action: () => {
                  this.onPickSort(1);
                }
              },
              {
                value: '按书名',
                action: () => {
                  this.onPickSort(2);
                }
              },
              {
                value: '手动排序',
                action: () => {
                  this.onPickSort(3);
                }
              },
              {
                value: '按最近有变化',
                action: () => {
                  this.onPickSort(4);
                }
              },
              {
                value: '按作者',
                action: () => {
                  this.onPickSort(5);
                }
              },
              {
                value: '按加入时间',
                action: () => {
                  this.onPickSort(6);
                }
              }
            ])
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
        if (this.layoutMode === 0) {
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
        } else {
          List() {
            ForEach(this.books, (book: Book) => {
              ListItem() {
                this.bookRow(book)
              }
            }, (book: Book) => book.bookUrl)
          }
          .divider({ strokeWidth: 0.5, color: this.colors.background })
          .padding({ left: 16, right: 16 })
          .width('100%')
          .layoutWeight(1)
        }
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors.background)
  }
}
