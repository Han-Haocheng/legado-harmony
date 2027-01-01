/**
 * 上游 utils/ReadRecordTimeFormatter.kt（13 行）1:1 落地。
 *
 *   fun formatReadDuration(millis: Long): String {
 *       val days = millis / (1000 * 60 * 60 * 24)
 *       val hours = millis % (1000 * 60 * 60 * 24) / (1000 * 60 * 60)
 *       val minutes = millis % (1000 * 60 * 60) / (1000 * 60)
 *       val seconds = millis % (1000 * 60) / 1000
 *       ... 只拼 >0 的段，全空回落 "0秒"
 *   }
 *
 * 数字语义：Kotlin Long 的 / 与 % 向零截断，JS number 的 / 不等于整除、% 保留被除数符号；
 * 这里每一步都用 Math.trunc 复刻 Long 除法截断（负数各段均 <=0，最终与上游同为 "0秒"）。
 * 该函数是阅读时长格式化的唯一 canonical 出口（ui/book/readRecord/ReadRecordFormatter.ets 委托到这里）。
 */
export function formatReadDuration(millis: number): string {
  const days: number = Math.trunc(millis / (1000 * 60 * 60 * 24));
  const hours: number = Math.trunc(millis % (1000 * 60 * 60 * 24) / (1000 * 60 * 60));
  const minutes: number = Math.trunc(millis % (1000 * 60 * 60) / (1000 * 60));
  const seconds: number = Math.trunc(millis % (1000 * 60) / 1000);
  const d: string = days > 0 ? days.toString() + '天' : '';
  const h: string = hours > 0 ? hours.toString() + '小时' : '';
  const m: string = minutes > 0 ? minutes.toString() + '分钟' : '';
  const s: string = seconds > 0 ? seconds.toString() + '秒' : '';
  const text: string = d + h + m + s;
  return text.length === 0 ? '0秒' : text;
}
