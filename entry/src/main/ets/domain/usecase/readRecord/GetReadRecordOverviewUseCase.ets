import { Book } from '../../../data/entities/Book';
import { ReadRecord } from '../../../data/entities/ReadRecord';
import { ReadRecordDetail } from '../../../data/entities/ReadRecordDetail';
import {
  DateValuePair,
  PeriodRange,
  ReadBookRanking,
  ReadPeriod,
  ReadRecordDate,
  ReadRecordOverviewUiState,
} from '../../../ui/book/readRecord/ReadRecordModels';

/**
 * 阅读记录总览统计，逐行转写上游 domain/usecase/readRecord/GetReadRecordOverviewUseCase.kt（176 行）。
 *
 * 2027-01-02 issue #652 domain 批 4：原 ui/book/readRecord/ReadRecordOverviewUseCase.ets 归位到上游规范路径，
 * 旧位置删除；ReadRecordModels.ets 留在 ui（上游同样把 ReadBookRanking/ReadPeriod/ReadRecordOverviewUiState 定义在 ui）。
 *
 * 口径与上游完全一致：
 *   - totalTime：「总」模式用 latestRecords 汇总（含没有每日详情的旧版遗留时长）；
 *     周期模式只能按有日期的 details 统计；
 *   - readingDays：周期内出现过明细的不同日期数；
 *   - finishedBooks：书架里 totalChapterNum > 0 且 durChapterIndex >= totalChapterNum - 1 且 durChapterPos != 0；
 *   - topBooks：周期内按书聚合时长，降序取前 10；
 *   - dailyTimeData：日/周/月按天补零、年按月补零、「总」模式为空；
 *   - dailyTopBook / allReadTimes / allReadCounts 用**全部** details（不受周期过滤）。
 */
export class GetReadRecordOverviewUseCase {
  invoke(
    period: string,
    referenceDate: string,
    details: ReadRecordDetail[],
    latestRecords: ReadRecord[],
    allBooks: Book[],
  ): ReadRecordOverviewUiState {
    const state: ReadRecordOverviewUiState = new ReadRecordOverviewUiState();
    state.period = period;
    state.referenceDate = referenceDate;
    const range: PeriodRange = ReadRecordDate.periodRange(period, referenceDate);

    const filteredDetails: ReadRecordDetail[] = [];
    for (const detail of details) {
      if (range.isAll()) {
        filteredDetails.push(detail);
        continue;
      }
      if (!ReadRecordDate.isValid(detail.date)) {
        continue;
      }
      if (detail.date >= range.start && detail.date <= range.end) {
        filteredDetails.push(detail);
      }
    }

    let totalTime: number = 0;
    if (period === ReadPeriod.ALL) {
      for (const record of latestRecords) {
        totalTime += record.readTime;
      }
    } else {
      for (const detail of filteredDetails) {
        totalTime += detail.readTime;
      }
    }

    const readingDays: Set<string> = new Set<string>();
    for (const detail of filteredDetails) {
      readingDays.add(detail.date);
    }

    /** 周期内出现的书：key = 书名 + '\u0001' + 作者 */
    const periodBooks: Map<string, ReadRecordDetail[]> = new Map<string, ReadRecordDetail[]>();
    for (const detail of filteredDetails) {
      const key: string = detail.bookName + '\u0001' + detail.bookAuthor;
      const bucket: ReadRecordDetail[] = periodBooks.get(key) ?? [];
      bucket.push(detail);
      periodBooks.set(key, bucket);
    }

    const shelfKeys: Set<string> = new Set<string>();
    for (const record of latestRecords) {
      shelfKeys.add(record.bookName + '\u0001' + record.bookAuthor);
    }
    const bookKeys: Map<string, Book> = new Map<string, Book>();
    for (const book of allBooks) {
      bookKeys.set(book.name + '\u0001' + book.author, book);
    }

    let readingCount: number = 0;
    let finishedCount: number = 0;
    periodBooks.forEach((_value: ReadRecordDetail[], key: string) => {
      if (shelfKeys.has(key)) {
        readingCount++;
      }
      const book: Book | undefined = bookKeys.get(key);
      if (book !== undefined) {
        if (book.totalChapterNum > 0
          && book.durChapterIndex >= book.totalChapterNum - 1
          && book.durChapterPos !== 0) {
          finishedCount++;
        }
      }
    });

    const rankings: ReadBookRanking[] = [];
    periodBooks.forEach((bucket: ReadRecordDetail[], key: string) => {
      let time: number = 0;
      for (const detail of bucket) {
        time += detail.readTime;
      }
      const names: string[] = key.split('\u0001');
      rankings.push(new ReadBookRanking(names[0], names.length > 1 ? names[1] : '', time));
    });
    rankings.sort((a: ReadBookRanking, b: ReadBookRanking) => b.readTime - a.readTime);

    const topBooks: ReadBookRanking[] = [];
    for (let i: number = 0; i < rankings.length && i < 10; i++) {
      topBooks.push(rankings[i]);
    }

    /** 每个日期的阅读时长最多的书（用全部 details，不受周期影响） */
    const dayDetails: Map<string, ReadRecordDetail[]> = new Map<string, ReadRecordDetail[]>();
    for (const detail of details) {
      if (!ReadRecordDate.isValid(detail.date)) {
        continue;
      }
      const bucket: ReadRecordDetail[] = dayDetails.get(detail.date) ?? [];
      bucket.push(detail);
      dayDetails.set(detail.date, bucket);
    }
    const dailyTopBook: Map<string, string[]> = new Map<string, string[]>();
    dayDetails.forEach((bucket: ReadRecordDetail[], date: string) => {
      let top: ReadRecordDetail | null = null;
      for (const detail of bucket) {
        if (top === null || detail.readTime > top.readTime) {
          top = detail;
        }
      }
      if (top !== null) {
        dailyTopBook.set(date, [top.bookName, top.bookAuthor]);
      }
    });

    const dailyTimeData: DateValuePair[] = [];
    if (period === ReadPeriod.ALL) {
      // 上游「总」模式不画柱状图
    } else if (period === ReadPeriod.YEAR) {
      const monthToTime: Map<string, number> = new Map<string, number>();
      for (const detail of filteredDetails) {
        const month: string = ReadRecordDate.startOfMonth(detail.date);
        monthToTime.set(month, (monthToTime.get(month) ?? 0) + detail.readTime);
      }
      const months: string[] = ReadRecordDate.eachMonth(range.start, range.end);
      for (const month of months) {
        dailyTimeData.push(new DateValuePair(month, monthToTime.get(month) ?? 0));
      }
    } else {
      const dateToTime: Map<string, number> = new Map<string, number>();
      for (const detail of filteredDetails) {
        dateToTime.set(detail.date, (dateToTime.get(detail.date) ?? 0) + detail.readTime);
      }
      const days: string[] = ReadRecordDate.eachDay(range.start, range.end);
      for (const day of days) {
        dailyTimeData.push(new DateValuePair(day, dateToTime.get(day) ?? 0));
      }
    }

    const allReadTimes: Map<string, number> = new Map<string, number>();
    const allReadCounts: Map<string, number> = new Map<string, number>();
    dayDetails.forEach((bucket: ReadRecordDetail[], date: string) => {
      let time: number = 0;
      for (const detail of bucket) {
        time += detail.readTime;
      }
      allReadTimes.set(date, time);
      allReadCounts.set(date, bucket.length);
    });

    state.totalTime = totalTime;
    state.readingDays = readingDays.size;
    state.totalBooks = periodBooks.size;
    state.finishedBooks = finishedCount;
    state.readingBooks = readingCount;
    state.dailyTimeData = dailyTimeData;
    state.topBooks = topBooks;
    state.dailyTopBook = dailyTopBook;
    state.allReadTimes = allReadTimes;
    state.allReadCounts = allReadCounts;
    return state;
  }
}
