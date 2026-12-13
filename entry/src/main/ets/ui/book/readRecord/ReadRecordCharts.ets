import { DateValuePair, ReadPeriod, ReadRecordDate, StatItem } from './ReadRecordModels';
import { ReadRecordFormatter } from './ReadRecordFormatter';
import { HosColors, HosRadius, HosSpacing, HosType } from '../../theme/HosTokens';

/**
 * 阅读记录的两个卡片，对应上游 component/ReadRecordStats.kt（109 行）与
 * component/ReadRecordCharts.kt（181 行）：
 *   - 统计宫格：每行两格 label + 大号数值（上游 StatsGridCard / StatCell）；
 *   - 阅读时长分布柱状图：Y 轴取"向上对齐"后的最大值，柱高按比例，X 标签按周期取舍。
 *
 * ArkUI 适配：上游用 GlassCard + Material 图标；这里用白底圆角卡片 + 纯色柱，
 * 排版层级（标题 / 图例 / 140 高的柱区 / 20 高的标签区）与上游一致。
 * 图表最大值对齐规则逐条照抄（1 分钟 / 5 分钟 / 1 小时 / 4 小时分档向上取整）。
 */

const CHART_HEIGHT: number = 140;
const CHART_LABEL_HEIGHT: number = 20;

/** 上游 StatsGridCard */
@Component
export struct ReadRecordStatsCard {
  title: string = '';
  items: StatItem[] = [];

  build() {
    Column() {
      Row() {
        Text('◫')
          .fontSize(HosType.subtitle1)
          .fontColor(HosColors.emphasize)
        Text(this.title)
          .fontSize(HosType.subtitle1)
          .fontWeight(FontWeight.Medium)
          .fontColor(HosColors.textPrimary)
          .margin({ left: 8 })
      }
      .width('100%')

      ForEach(this.rows(), (row: number) => {
        Row({ space: HosSpacing.md }) {
          this.statCell(this.items[row * 2])
          if (row * 2 + 1 < this.items.length) {
            this.statCell(this.items[row * 2 + 1])
          } else {
            Blank()
              .layoutWeight(1)
          }
        }
        .width('100%')
        .margin({ top: row === 0 ? 16 : 16 })
      }, (row: number) => row.toString())
    }
    .width('100%')
    .padding(16)
    .backgroundColor(HosColors.surface)
    .borderRadius(HosRadius.card)
    .margin({ left: 12, right: 12, top: 8 })
  }

  @Builder
  statCell(item: StatItem) {
    Column() {
      Text(item.label)
        .fontSize(HosType.caption)
        .fontColor(HosColors.textSecondary)
      Text(item.value)
        .fontSize(HosType.title3)
        .fontWeight(FontWeight.Bold)
        .fontColor(HosColors.emphasize)
        .margin({ top: 4 })
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  private rows(): number[] {
    const count: number = Math.ceil(this.items.length / 2);
    const result: number[] = [];
    for (let i: number = 0; i < count; i++) {
      result.push(i);
    }
    return result;
  }
}

/** 上游 ReadingTimeBarChartCard */
@Component
export struct ReadingTimeBarChartCard {
  data: DateValuePair[] = [];
  period: string = ReadPeriod.DAY;

  build() {
    Column() {
      Row() {
        Text('▥')
          .fontSize(HosType.subtitle1)
          .fontColor(HosColors.emphasize)
        Text('阅读时长分布')
          .fontSize(HosType.subtitle1)
          .fontWeight(FontWeight.Medium)
          .fontColor(HosColors.textPrimary)
          .margin({ left: 8 })
      }
      .width('100%')

      Row() {
        Column() {
          Text(ReadRecordFormatter.formatDuration(this.roundedMaxTime()))
            .fontSize(8)
            .fontColor(HosColors.textSecondary)
          Blank()
          Text('0')
            .fontSize(8)
            .fontColor(HosColors.textSecondary)
        }
        .width(32)
        .height(CHART_HEIGHT)
        .alignItems(HorizontalAlign.End)

        Blank().width(8)

        Row() {
          ForEach(this.data, (item: DateValuePair, index: number) => {
            Column() {
              Column() {
                Blank()
              }
              .width(this.period === ReadPeriod.MONTH ? '80%' : '60%')
              .height(this.barHeight(item.value))
              .backgroundColor(item.value > 0 ? HosColors.emphasize : HosColors.componentNormal)
              .borderRadius({ topLeft: 4, topRight: 4 })
              .justifyContent(FlexAlign.End)

              Blank()
                .height(CHART_LABEL_HEIGHT)

              if (this.showLabel(item.date, index)) {
                Text(this.labelText(item.date))
                  .fontSize(8)
                  .fontColor(HosColors.textSecondary)
                  .height(CHART_LABEL_HEIGHT)
              }
            }
            .layoutWeight(1)
            .height(CHART_HEIGHT + CHART_LABEL_HEIGHT)
            .justifyContent(FlexAlign.End)
          }, (item: DateValuePair, index: number) => item.date + '_' + index.toString())
        }
        .layoutWeight(1)
        .height(CHART_HEIGHT + CHART_LABEL_HEIGHT)
        .alignItems(VerticalAlign.Bottom)
      }
      .width('100%')
      .height(CHART_HEIGHT + CHART_LABEL_HEIGHT)
      .margin({ top: 16 })
    }
    .width('100%')
    .padding(16)
    .backgroundColor(HosColors.surface)
    .borderRadius(HosRadius.card)
    .margin({ left: 12, right: 12, top: 8 })
  }

  private rawMaxTime(): number {
    let max: number = 1;
    for (const item of this.data) {
      if (item.value > max) {
        max = item.value;
      }
    }
    return max;
  }

  /** 上游的向上对齐分档 */
  private roundedMaxTime(): number {
    const raw: number = this.rawMaxTime();
    const minute: number = 60 * 1000;
    const hour: number = 60 * minute;
    if (raw < minute) {
      return minute;
    }
    if (raw < 10 * minute) {
      return Math.ceil(raw / minute) * minute;
    }
    if (raw < hour) {
      return Math.ceil(raw / (5 * minute)) * 5 * minute;
    }
    if (raw < 12 * hour) {
      return Math.ceil(raw / hour) * hour;
    }
    return Math.ceil(raw / (4 * hour)) * 4 * hour;
  }

  private barHeight(value: number): number {
    const available: number = CHART_HEIGHT - CHART_LABEL_HEIGHT;
    const ratio: number = value / this.roundedMaxTime();
    const height: number = available * ratio;
    return height < 2 ? 2 : height;
  }

  /** 上游 showLabel：日/周/年每个都显示；月只显示 1 号、15 号与最后一根 */
  private showLabel(date: string, index: number): boolean {
    if (this.period === ReadPeriod.MONTH) {
      const day: number = ReadRecordDate.dayOfMonth(date);
      return day === 1 || day === 15 || index === this.data.length - 1;
    }
    if (this.period === ReadPeriod.ALL) {
      return false;
    }
    return true;
  }

  /** 上游 labelText：年显示"n月"，周显示"一二三…"，其余显示日 */
  private labelText(date: string): string {
    if (this.period === ReadPeriod.YEAR) {
      return ReadRecordDate.monthValue(date).toString() + '月';
    }
    if (this.period === ReadPeriod.WEEK) {
      const weekday: number = ReadRecordDate.dayOfWeekValue(date);
      const names: string[] = ['一', '二', '三', '四', '五', '六', '日'];
      return names[weekday - 1];
    }
    return ReadRecordDate.dayOfMonth(date).toString();
  }
}

// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------

@Preview({ title: 'ReadRecordStatsCard', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct PreviewReadRecordStatsCard {
  private items: StatItem[] = [
    new StatItem('今日时长', '1 小时 23 分'),
    new StatItem('本周时长', '12 小时 45 分'),
    new StatItem('连续阅读', '5 天'),
    new StatItem('读完全本', '3 本')
  ];

  build() {
    Column() {
      ReadRecordStatsCard({ title: '阅读统计', items: this.items })
    }
    .backgroundColor(HosColors.background)
  }
}

@Preview({ title: 'ReadingTimeBarChartCard', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct PreviewReadTimeBarChartCard {
  private data: DateValuePair[] = [
    new DateValuePair('2026-12-07', 45),
    new DateValuePair('2026-12-08', 82),
    new DateValuePair('2026-12-09', 0),
    new DateValuePair('2026-12-10', 133),
    new DateValuePair('2026-12-11', 64),
    new DateValuePair('2026-12-12', 20),
    new DateValuePair('2026-12-13', 97)
  ];

  build() {
    Column() {
      ReadingTimeBarChartCard({ data: this.data, period: ReadPeriod.WEEK })
    }
    .backgroundColor(HosColors.background)
  }
}
