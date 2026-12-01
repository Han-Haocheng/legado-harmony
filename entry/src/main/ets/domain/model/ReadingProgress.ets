/**
 * 上游 domain/model/ReadingProgress.kt（data class，6 字段）的 1:1 落地。
 * 云端阅读进度同步的载荷；durChapterTime 是毫秒时间戳（上游 Long → 本端 number）。
 */
export class ReadingProgress {
  name: string;
  author: string;
  durChapterIndex: number;
  durChapterPos: number;
  durChapterTime: number;
  durChapterTitle: string | null;

  constructor(name: string, author: string, durChapterIndex: number, durChapterPos: number,
    durChapterTime: number, durChapterTitle: string | null = null) {
    this.name = name;
    this.author = author;
    this.durChapterIndex = durChapterIndex;
    this.durChapterPos = durChapterPos;
    this.durChapterTime = durChapterTime;
    this.durChapterTitle = durChapterTitle;
  }
}
