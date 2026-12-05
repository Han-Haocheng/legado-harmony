import { AppModule } from '../../../di/AppModule';
import { Book } from '../../../data/entities/Book';
import { ReadRecordBookSource, ReadRecordSnapshot } from './ReadRecordDataSource';
import { ReadRecordFormatter } from './ReadRecordFormatter';
import {
  ReadBookRanking,
  ReadPeriod,
  ReadRecordDate,
  ReadRecordOverviewUiState,
  StatItem,
} from './ReadRecordModels';
import { GetReadRecordOverviewUseCase } from './ReadRecordOverviewUseCase';
import { ReadingTimeBarChartCard, ReadRecordStatsCard } from './ReadRecordCharts';
import { Logger } from '../../../utils/AppLog';
import { HosColors, HosType, HosRadius } from '../../theme/HosTokens';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 阅读记录总览页。上游：ui/book/readRecord/ReadRecordOverviewScreen.kt（547 行）
 * + ReadRecordOverviewViewModel.kt（109 行）+ domain/usecase/readRecord/GetReadRecordOverviewUseCase.kt（176 行）
 *
 * 结构与上游一致：
 *   - 周期切换：日 / 周 / 月 / 年 / 总；
 *   - 日期导航：上一个 / 下一个（「总」模式不导航）；
 *   - 统计宫格：阅读时长 / 阅读天数 / 书籍数 / 已读完 / 在读；
 *   - 阅读时长分布柱状图（复用 ReadingTimeBarChartCard，取数自 dailyTimeData）；
 *   - 阅读排行：周期内时长前 10 的书（时长降序，与上游 topBooks 一致）。
 *
 * 统计口径全部由 GetReadRecordOverviewUseCase 决定（逐行对齐上游 use case），本页只做展示。
 */
@Component
export struct ReadRecordOverviewScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @State overview: ReadRecordOverviewUiState = new ReadRecordOverviewUiState();
  @State busy: boolean = false;

  onBack: () => void = () => {};

  private period: string = ReadPeriod.DAY;
  private referenceDate: string = ReadRecordDate.today();
  private useCase: GetReadRecordOverviewUseCase = new GetReadRecordOverviewUseCase();
  private source: ReadRecordBookSource = new ReadRecordBookSource();

  aboutToAppear(): void {
    this.reload();
  }

  private async reload(): Promise<void> {
    this.busy = true;
    try {
      const snapshot: ReadRecordSnapshot = await this.source.loadSnapshot();
      let books: Book[] = [];
      try {
        books = await AppModule.books.getAll();
      } catch (err) {
        Logger.error('ReadRecordOverviewScreen load books failed: ' + (err as Error).message);
      }
      this.overview = this.useCase.invoke(this.period, this.referenceDate,
        snapshot.details, snapshot.latestRecords, books);
    } catch (err) {
      Logger.error('ReadRecordOverviewScreen.reload failed: ' + (err as Error).message);
    } finally {
      this.busy = false;
    }
  }

  private setPeriod(period: string): void {
    this.period = period;
    this.reload();
  }

  private shiftDate(delta: number): void {
    if (this.period === ReadPeriod.ALL) {
      return;
    }
    if (this.period === ReadPeriod.DAY) {
      this.referenceDate = ReadRecordDate.addDays(this.referenceDate, delta);
    } else if (this.period === ReadPeriod.WEEK) {
      this.referenceDate = ReadRecordDate.addDays(this.referenceDate, delta * 7);
    } else if (this.period === ReadPeriod.MONTH) {
      this.referenceDate = ReadRecordDate.addMonths(this.referenceDate, delta);
    } else {
      this.referenceDate = ReadRecordDate.addYears(this.referenceDate, delta);
    }
    this.reload();
  }

  private periodLabel(): string {
    if (this.period === ReadPeriod.ALL) {
      return '全部';
    }
    return this.referenceDate;
  }

  private statItems(): StatItem[] {
    const items: StatItem[] = [];
    items.push(new StatItem('阅读时长', ReadRecordFormatter.formatDuration(this.overview.totalTime)));
    items.push(new StatItem('阅读天数', this.overview.readingDays.toString() + ' 天'));
    items.push(new StatItem('书籍数', this.overview.totalBooks.toString() + ' 本'));
    items.push(new StatItem('已读完', this.overview.finishedBooks.toString() + ' 本'));
    items.push(new StatItem('在读', this.overview.readingBooks.toString() + ' 本'));
    return items;
  }

  @Builder
  header() {
    Row() {
      Button($r('app.string.back'))
        .fontSize(HosType.body2)
        .constraintSize({ minHeight: 36 })
        .backgroundColor(HosColors.componentNormal)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .onClick(() => {
          this.onBack();
        })
      Column() {
        Text('阅读记录总览')
          .fontSize(HosType.title4)
          .fontWeight(FontWeight.Medium)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        Text('按书 / 按时间统计')
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)
      Blank().width(56)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
  }

  @Builder
  periodBar() {
    Row({ space: KitTheme.spacing.sm }) {
      this.periodButton('日', ReadPeriod.DAY)
      this.periodButton('周', ReadPeriod.WEEK)
      this.periodButton('月', ReadPeriod.MONTH)
      this.periodButton('年', ReadPeriod.YEAR)
      this.periodButton('总', ReadPeriod.ALL)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 4, bottom: 4 })
  }

  @Builder
  periodButton(label: string, period: string) {
    Button(label)
      .fontSize(HosType.body3)
      .constraintSize({ minHeight: 32 })
      .layoutWeight(1)
      .backgroundColor(this.period === period ? KitTheme.scheme(this.kitRevision).primary : HosColors.componentNormal)
      .fontColor(this.period === period ? KitTheme.scheme(this.kitRevision).onPrimary : KitTheme.scheme(this.kitRevision).outline)
      .onClick(() => {
        this.setPeriod(period);
      })
  }

  @Builder
  dateBar() {
    Row() {
      Button('‹')
        .fontSize(HosType.subtitle1)
        .constraintSize({ minHeight: 32 })
        .width(44)
        .backgroundColor(HosColors.componentNormal)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .enabled(this.period !== ReadPeriod.ALL)
        .onClick(() => {
          this.shiftDate(-1);
        })
      Text(this.periodLabel())
        .fontSize(HosType.body2)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
      Button('›')
        .fontSize(HosType.subtitle1)
        .constraintSize({ minHeight: 32 })
        .width(44)
        .backgroundColor(HosColors.componentNormal)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .enabled(this.period !== ReadPeriod.ALL)
        .onClick(() => {
          this.shiftDate(1);
        })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 4, bottom: 4 })
  }

  @Builder
  rankingCard() {
    Column() {
      Row() {
        Text('▤')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
        Text('阅读排行')
          .fontSize(HosType.subtitle1)
          .fontWeight(FontWeight.Medium)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .margin({ left: 8 })
      }
      .width('100%')

      if (this.overview.topBooks.length === 0) {
        Text('该周期没有阅读记录')
          .fontSize(HosType.body3)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .width('100%')
          .margin({ top: 12 })
      } else {
        ForEach(this.overview.topBooks, (ranking: ReadBookRanking, index: number) => {
          Row() {
            Text((index + 1).toString())
              .fontSize(HosType.body3)
              .fontColor(KitTheme.scheme(this.kitRevision).primary)
              .width(20)
            Column() {
              Text(ranking.bookName)
                .fontSize(HosType.body2)
                .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(ranking.bookAuthor.length > 0 ? ranking.bookAuthor : '未知作者')
                .fontSize(HosType.caption)
                .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
                .margin({ top: 2 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Text(ReadRecordFormatter.formatDuration(ranking.readTime))
              .fontSize(HosType.body3)
              .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          }
          .width('100%')
          .padding({ top: 8, bottom: 8 })
        }, (ranking: ReadBookRanking) => ranking.bookName + '|' + ranking.bookAuthor)
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(KitTheme.scheme(this.kitRevision).surface)
    .borderRadius(HosRadius.card)
    .margin({ left: 12, right: 12, top: 8 })
  }

  build() {
    Stack() {
      Column() {
        this.header()
        this.periodBar()
        this.dateBar()
        Scroll() {
          Column() {
            ReadRecordStatsCard({ title: '统计', items: this.statItems() })
            if (this.period !== ReadPeriod.ALL) {
              ReadingTimeBarChartCard({ data: this.overview.dailyTimeData, period: this.period })
            }
            this.rankingCard()
            Text('统计口径：汇总视图按书籍累计阅读时长（Book.readTime）；逐日明细/时段需阅读记录数据层接入后自动细化')
              .fontSize(HosType.caption)
              .fontColor(KitTheme.scheme(this.kitRevision).outline)
              .width('100%')
              .padding({ left: 16, right: 16, top: 8, bottom: 24 })
          }
          .width('100%')
        }
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(KitTheme.scheme(this.kitRevision).background)

      if (this.busy) {
        Column() {
          LoadingProgress()
            .width(40)
            .height(40)
            .color(KitTheme.scheme(this.kitRevision).primary)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(HosColors.maskLight)
      }
    }
    .width('100%')
    .height('100%')
  }
}
