/**
 * 上游 utils/TimeUtils.kt（38 行）1:1 落地：
 *
 *   fun Long.toTimeAgo(): String {
 *       val curTime = System.currentTimeMillis()
 *       val seconds = abs(System.currentTimeMillis() - time) / 1000f
 *       val end = if (time < curTime) "前" else "后"
 *       ... 按 60 / 3600 / 86400 / 604800 / 2_628_000 / 31_536_000 秒分级取整
 *   }
 *
 * 数字语义：上游 seconds 及派生商都是 Kotlin Float（32 位）；
 * 这里每一步都用 Math.fround 复刻 float32 舍入，Math.trunc 复刻 Float.toInt() 的向零取整。
 * 时钟走本机 Date.now()（毫秒，与 System.currentTimeMillis 同单位）。
 */
export function toTimeAgo(time: number): string {
  const curTime: number = Date.now();
  const seconds: number = Math.fround(Math.fround(Math.abs(Date.now() - time)) / 1000);
  const end: string = time < curTime ? '前' : '后';
  let start: string;
  if (seconds < 60) {
    start = Math.trunc(seconds).toString() + '秒';
  } else if (seconds < 3600) {
    const minutes: number = Math.fround(seconds / 60);
    start = Math.trunc(minutes).toString() + '分钟';
  } else if (seconds < 86400) {
    const hours: number = Math.fround(seconds / 3600);
    start = Math.trunc(hours).toString() + '小时';
  } else if (seconds < 604800) {
    const days: number = Math.fround(seconds / 86400);
    start = Math.trunc(days).toString() + '天';
  } else if (seconds < 2628000) {
    const weeks: number = Math.fround(seconds / 604800);
    start = Math.trunc(weeks).toString() + '周';
  } else if (seconds < 31536000) {
    const months: number = Math.fround(seconds / 2628000);
    start = Math.trunc(months).toString() + '月';
  } else {
    const years: number = Math.fround(seconds / 31536000);
    start = Math.trunc(years).toString() + '年';
  }
  return start + end;
}
