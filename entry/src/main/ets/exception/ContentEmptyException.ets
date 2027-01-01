// Kotlin 源: app/src/main/java/io/legado/app/exception/ContentEmptyException.kt
//
// 上游：class ContentEmptyException(msg: String) : NoStackTraceException(msg)
// 产品侧的 NoStackTraceException 单源落在 exception/NoStackTraceException.ets（同上游行为：不录堆栈）。
import { NoStackTraceException } from './NoStackTraceException';

/** 内容为空（正文抓不到有效内容时抛，BookSourceCheckRepository / BookContent 用它分类） */
export class ContentEmptyException extends NoStackTraceException {
  constructor(msg: string) {
    super(msg);
    this.name = 'ContentEmptyException';
  }
}
