/**
 * 听书定时归一化，转写上游 domain/model/PlaybackTimer.kt（39 行）。
 * 纯函数，无平台依赖。
 */
export class PlaybackTimer {
  static readonly MIN_MINUTES: number = 0;
  static readonly MAX_MINUTES: number = 180;
  /** 上游 private const val INCREMENT_MINUTES = 10 */
  private static readonly INCREMENT_MINUTES: number = 10;
  /** 章节定时的上限；0 表示未开启。 */
  static readonly MAX_CHAPTERS: number = 50;

  /** 上游 normalize：minutes.coerceIn(MIN_MINUTES, MAX_MINUTES) */
  static normalize(minutes: number): number {
    if (minutes < PlaybackTimer.MIN_MINUTES) {
      return PlaybackTimer.MIN_MINUTES;
    }
    if (minutes > PlaybackTimer.MAX_MINUTES) {
      return PlaybackTimer.MAX_MINUTES;
    }
    return minutes;
  }

  /** 上游 addIncrement：到上限后回到 0，否则 +10 且不超过上限 */
  static addIncrement(minutes: number): number {
    const normalized: number = PlaybackTimer.normalize(minutes);
    if (normalized === PlaybackTimer.MAX_MINUTES) {
      return PlaybackTimer.MIN_MINUTES;
    }
    const next: number = normalized + PlaybackTimer.INCREMENT_MINUTES;
    return next > PlaybackTimer.MAX_MINUTES ? PlaybackTimer.MAX_MINUTES : next;
  }

  /** 上游 normalizeChapters：chapters.coerceIn(0, MAX_CHAPTERS) */
  static normalizeChapters(chapters: number): number {
    if (chapters < 0) {
      return 0;
    }
    if (chapters > PlaybackTimer.MAX_CHAPTERS) {
      return PlaybackTimer.MAX_CHAPTERS;
    }
    return chapters;
  }

  /** 上游 consumeChapter：(chapters - 1).coerceAtLeast(0) */
  static consumeChapter(chapters: number): number {
    return chapters > 0 ? chapters - 1 : 0;
  }
}
