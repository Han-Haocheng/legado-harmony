// Kotlin 源: app/src/main/java/io/legado/app/exception/TocEmptyException.kt
//
// 上游：class TocEmptyException(msg: String) : NoStackTraceException(msg)
// 产品侧的 NoStackTraceException 落在 service/localBook/import/Models.ets（同上游行为：不录堆栈）。
import { NoStackTraceException } from '../service/localBook/import/Models';

/** 目录为空（目录抓不到章节时抛，BookSourceCheckRepository / BookChapterList 用它分类） */
export class TocEmptyException extends NoStackTraceException {
  constructor(msg: string) {
    super(msg);
    this.name = 'TocEmptyException';
  }
}
