/*
 * ProgressWrite.ets —— 阅读进度落库的**唯一实现**（issue #537，B2 解冻前置）。
 *
 * 为什么要单独一个文件：`shelf.upReadProgress`（#511 B0）与 `reader.progress.up`（#537）是同一个能力
 * 的两个入口，按 AGENTS §5.1「替换即删除 / 禁并行两套」必须**共用一份落库实现**；本文件就是那一份，
 * ShelfMethods 里原来的内联实现已改为调用此处（同一 PR 内删除旧实现）。
 *
 * 语义（与上游一致）：只落 `durChapterIndex` / `durChapterPos` / `durChapterTitle` 三个字段——
 * 上游 `data/entities/Book.kt:105/108/111`；`durChapterPos` 是**首行字符索引**（不是页码），
 * 页内位置（当前页/总页）由渲染器派生、不入库。上游落库点见 `ui/book/read/ReadBookViewModel.kt:2104`。
 *
 * 落库成功后投一次主界面通知（上游 `constant/EventBus.kt:19 NOTIFY_MAIN`，本仓 ported 为 NotifyMainEvent）：
 * 书架/主界面按既有约定重拉。
 */

import { AppModule } from '../di/AppModule';
import { AppEventBus, NotifyMainEvent } from '../utils/AppEventBus';

/** 落库结果（调用方按需投影成信封） */
export interface ReadProgressWriteResult {
  bookUrl: string;
  chapterIndex: number;
  chapterPos: number;
  chapterTitle: string | null;
}

/**
 * 写一本书的阅读进度（唯一实现）。chapterTitle 为 null 时按上游不覆盖标题。
 */
export async function writeReadProgress(bookUrl: string, chapterIndex: number, chapterPos: number,
  chapterTitle: string | null): Promise<ReadProgressWriteResult> {
  if (chapterTitle === null) {
    await AppModule.books.upReadProgress(bookUrl, chapterIndex, chapterPos);
  } else {
    await AppModule.books.upReadProgress(bookUrl, chapterIndex, chapterPos, chapterTitle);
  }
  AppEventBus.post(new NotifyMainEvent(true));
  const result: ReadProgressWriteResult = {
    bookUrl: bookUrl,
    chapterIndex: chapterIndex,
    chapterPos: chapterPos,
    chapterTitle: chapterTitle,
  };
  return result;
}
