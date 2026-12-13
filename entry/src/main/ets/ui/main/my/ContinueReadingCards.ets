import { AppModule } from '../../../di/AppModule';
import { Book } from '../../../data/entities/Book';
import { Logger } from '../../../utils/AppLog';
import { HosColors, HosRadius, HosSpacing, HosType } from '../../theme/HosTokens';
import { BookCoverView } from '../../widget/components/BookCoverView';

/**
 * 「我的」页阅读记录区（#183 UI-v2 规格v2 §2.4）：首页（#183 总账 8 裁定移除）的
 * 「最近在读」内容归位到此，数据链=AppModule.book.flowAll()（data/BookDaoImpl.ets:264
 * SQL_FLOW_ALL，durChapterTime desc，上游 1:1 查询直接复用）+ 1-3 张横排大卡
 * （聚合参考 HomeRouteScreen.ets:120-139）。
 *
 * - 继续读大卡：1-3 本（durChapterTime>0 且有章节题），点击回调 onOpenBook，
 *   宿主 MainShell 复用 openShelfBook 按 video/manga/audio/text 分派（规格 §2.4）。
 * - 统计两格：全部 / 已读完（finished = durChapterIndex >= total-1），**书架口径**
 *   （不是上游阅读记录累计口径），宿主经 onStatsReady 回调渲染，卡片标注「书架口径」。
 * - 组件不碰导航栈、不持久化状态；refreshTick 变化时重载（宿主下拉刷新用）。
 */

/** 继续读卡数据（上游 HomeScreen RecentBookCard 的延续面） */
export class ContinueReadingItem {
  bookUrl: string = '';
  name: string = '';
  chapterTitle: string = '';
  chapterIndex: number = 0;
  totalChapterNum: number = 0;
  lastTime: number = 0;
  coverPath: string = '';

  static of(book: Book): ContinueReadingItem {
    const item: ContinueReadingItem = new ContinueReadingItem();
    item.bookUrl = book.bookUrl;
    item.name = book.name;
    item.chapterTitle = book.durChapterTitle === null || book.durChapterTitle === undefined ? '' : book.durChapterTitle;
    item.chapterIndex = book.durChapterIndex;
    item.totalChapterNum = book.totalChapterNum;
    item.lastTime = book.durChapterTime;
    item.coverPath = book.coverPath;
    return item;
  }

  percent(): number {
    if (this.totalChapterNum <= 0) {
      return 0;
    }
    const value: number = (this.chapterIndex + 1) / this.totalChapterNum;
    return value > 1 ? 1 : value;
  }
}

/** 继续读大卡（单本；预览直接实例化本组件） */
@Component
export struct ContinueBookCard {
  @Prop item: ContinueReadingItem = new ContinueReadingItem();
  onOpenBook: (bookUrl: string) => void = () => {
  };

  private timeText(time: number): string {
    if (time <= 0) {
      return '';
    }
    const date: Date = new Date(time);
    const month: string = (date.getMonth() + 1 < 10 ? '0' : '') + (date.getMonth() + 1).toString();
    const day: string = (date.getDate() < 10 ? '0' : '') + date.getDate().toString();
    const hour: string = (date.getHours() < 10 ? '0' : '') + date.getHours().toString();
    const minute: string = (date.getMinutes() < 10 ? '0' : '') + date.getMinutes().toString();
    return month + '-' + day + ' ' + hour + ':' + minute;
  }

  build() {
    Column() {
      BookCoverView({
        name: this.item.name,
        coverSource: this.item.coverPath,
        coverWidth: 56,
        coverHeight: 78,
        showShadow: false
      })
      Text(this.item.name)
        .fontSize(HosType.body2)
        .fontWeight(FontWeight.Medium)
        .fontColor(HosColors.textPrimary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .margin({ top: HosSpacing.xs })
      Text(this.item.chapterTitle.length > 0 ? this.item.chapterTitle : '未开始阅读')
        .fontSize(HosType.caption)
        .fontColor(HosColors.textSecondary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .margin({ top: 2 })
      Progress({ value: this.item.percent() * 100, total: 100, type: ProgressType.Linear })
        .width('100%')
        .margin({ top: HosSpacing.sm })
      Text('第 ' + (this.item.chapterIndex + 1).toString() + ' / ' + this.item.totalChapterNum.toString() + ' 章'
        + (this.timeText(this.item.lastTime).length > 0 ? ' · ' + this.timeText(this.item.lastTime) : ''))
        .fontSize(HosType.caption)
        .fontColor(HosColors.textTertiary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .margin({ top: 2 })
    }
    .padding(HosSpacing.sm)
    .backgroundColor(HosColors.surface)
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Start)
    .accessibilityText('继续读：' + this.item.name + '，'
      + (this.item.chapterTitle.length > 0 ? this.item.chapterTitle : '未开始阅读') + '，点按继续阅读')
    .onClick(() => {
      this.onOpenBook(this.item.bookUrl);
    })
  }
}

@Component
export struct ContinueReadingCards {
  /** 宿主下拉刷新信号：数值变化时重载 */
  @Prop @Watch('onRefreshTick') refreshTick: number = 0;
  /** 预览注入：非 null 时跳过真实数据加载（@Preview 环境无数据库） */
  itemsOverride: ContinueReadingItem[] | null = null;
  onOpenBook: (bookUrl: string) => void = () => {
  };
  /** 统计两格回调（全部 / 已读完，书架口径） */
  onStatsReady: (shelfCount: number, finishedCount: number) => void = () => {
  };
  @State items: ContinueReadingItem[] = [];
  @State loading: boolean = true;
  @State loadError: string = '';

  aboutToAppear(): void {
    if (this.itemsOverride !== null) {
      this.items = this.itemsOverride;
      this.loading = false;
      return;
    }
    this.load();
  }

  onRefreshTick(): void {
    if (this.itemsOverride === null) {
      this.load();
    }
  }

  private async load(): Promise<void> {
    try {
      // flowAll 已按 durChapterTime desc 排序（BookDaoImpl SQL_FLOW_ALL），继续读卡直接取头部
      const books: Book[] = await AppModule.book.flowAll();
      let finished: number = 0;
      const recents: ContinueReadingItem[] = [];
      for (const book of books) {
        const total: number = book.totalChapterNum;
        if (total > 0 && book.durChapterIndex >= total - 1) {
          finished = finished + 1;
        }
        if (book.durChapterTime > 0 && book.durChapterTitle !== null && book.durChapterTitle !== undefined) {
          recents.push(ContinueReadingItem.of(book));
        }
      }
      recents.sort((a: ContinueReadingItem, b: ContinueReadingItem): number => b.lastTime - a.lastTime);
      this.items = recents.slice(0, 3);
      this.loadError = '';
      this.onStatsReady(books.length, finished);
    } catch (err) {
      const message: string = (err as Error).message;
      Logger.error('ContinueReadingCards.load failed: ' + message);
      this.loadError = '读取书架失败：' + message;
    } finally {
      this.loading = false;
    }
  }

  build() {
    Column({ space: HosSpacing.xs }) {
      if (this.loading) {
        LoadingProgress()
          .width(24)
          .height(24)
          .color(HosColors.textSecondary)
          .margin({ top: HosSpacing.sm })
      } else if (this.loadError.length > 0) {
        Text(this.loadError)
          .fontSize(HosType.body3)
          .fontColor(HosColors.warning)
          .width('100%')
      } else if (this.items.length === 0) {
        Column() {
          Text('还没有在读的书')
            .fontSize(HosType.body2)
            .fontColor(HosColors.textPrimary)
            .width('100%')
          Text('打开一本书开始阅读后，这里会显示上次读到的章节')
            .fontSize(HosType.caption)
            .fontColor(HosColors.textSecondary)
            .width('100%')
            .margin({ top: 4 })
        }
        .alignItems(HorizontalAlign.Start)
      } else {
        Row({ space: HosSpacing.sm }) {
          ForEach(this.items, (item: ContinueReadingItem) => {
            Column() {
              ContinueBookCard({ item: item, onOpenBook: this.onOpenBook })
            }
            .layoutWeight(1)
          }, (item: ContinueReadingItem) => item.bookUrl)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      }
    }
    .width('100%')
  }
}

/**
 * ===== 预览段（issue #172 用户令：每个新组件附 @Preview 静态预览入口）=====
 * itemsOverride 注入 mock，不走真实数据链（预览环境无数据库）。
 */
function previewItem(name: string, chapterTitle: string, chapterIndex: number, total: number, lastTime: number): ContinueReadingItem {
  const item: ContinueReadingItem = new ContinueReadingItem();
  item.name = name;
  item.chapterTitle = chapterTitle;
  item.chapterIndex = chapterIndex;
  item.totalChapterNum = total;
  item.lastTime = lastTime;
  item.bookUrl = '/storage/books/' + name + '.epub';
  return item;
}

@Preview({ title: 'ContinueReadingCards', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct PreviewContinueReadingCards {
  private mock: ContinueReadingItem[] = [
    previewItem('诡秘之主', '第 1200 章 愚者', 1199, 1432, 1734000000000),
    previewItem('红楼梦', '第五十四回', 53, 120, 1733000000000),
    previewItem('三体', '黑暗森林 上部', 40, 301, 1732000000000)
  ];

  build() {
    Column() {
      ContinueReadingCards({ itemsOverride: this.mock })
    }
    .padding(HosSpacing.lg)
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.background)
  }
}
