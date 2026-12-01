/**
 * PlaybackCapsuleState —— 上游 domain/model/PlaybackCapsuleState.kt（33 行）逐项复刻。
 *
 * 形态差异：enum class（无 payload）-> ArkTS enum，值取名字；data class -> 带只读字段与
 * 默认值构造参数的类（@Stable 是 Compose 注解，本端无对应物，语义是「不可变即可观察」）；
 * Float -> number；顶层函数 selectPlaybackCapsule 原样保留为模块级导出函数。
 */
export enum PlaybackCapsuleSource {
  ReadAloud = 'ReadAloud',
  AudioBook = 'AudioBook'
}

export class PlaybackCapsuleState {
  readonly source: PlaybackCapsuleSource | null;
  readonly bookUrl: string;
  readonly bookName: string;
  readonly author: string;
  readonly coverPath: string | null;
  readonly sourceOrigin: string | null;
  readonly isPaused: boolean;
  readonly progress: number;
  readonly inBookshelf: boolean;
  readonly chapterTitle: string;
  readonly chapterIndex: number;

  constructor(source: PlaybackCapsuleSource | null = null, bookUrl: string = '', bookName: string = '',
    author: string = '', coverPath: string | null = null, sourceOrigin: string | null = null,
    isPaused: boolean = true, progress: number = 0, inBookshelf: boolean = true,
    chapterTitle: string = '', chapterIndex: number = -1) {
    this.source = source;
    this.bookUrl = bookUrl;
    this.bookName = bookName;
    this.author = author;
    this.coverPath = coverPath;
    this.sourceOrigin = sourceOrigin;
    this.isPaused = isPaused;
    this.progress = progress;
    this.inBookshelf = inBookshelf;
    this.chapterTitle = chapterTitle;
    this.chapterIndex = chapterIndex;
  }
}

/**
 * 上游顶层函数 selectPlaybackCapsule：正在播放的会话优先；都暂停时保留当前会话，
 * 停止后回退到仍存活的会话。
 */
export function selectPlaybackCapsule(readAloud: PlaybackCapsuleState,
  audioBook: PlaybackCapsuleState, currentSource: PlaybackCapsuleSource | null): PlaybackCapsuleState {
  const all: PlaybackCapsuleState[] = [readAloud, audioBook];
  const candidates: PlaybackCapsuleState[] = [];
  for (let i = 0; i < all.length; i++) {
    if (all[i].source !== null) {
      candidates.push(all[i]);
    }
  }
  const playing: PlaybackCapsuleState[] = candidates.filter((it: PlaybackCapsuleState) => !it.isPaused);
  const preferred: PlaybackCapsuleState[] = playing.length > 0 ? playing : candidates;
  for (let i = 0; i < preferred.length; i++) {
    if (preferred[i].source === currentSource) {
      return preferred[i];
    }
  }
  return preferred.length > 0 ? preferred[0] : new PlaybackCapsuleState();
}
