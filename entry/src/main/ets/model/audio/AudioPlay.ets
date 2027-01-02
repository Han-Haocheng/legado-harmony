import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookSource } from '../../data/entities/BookSource';
import { Status } from '../../constant/Status';

/**
 * 听书队列（数据面 1:1）—— 上游 model/AudioPlay.kt(481 行)，pin 2e2c63c3。
 *
 * 本文件只落**可脱平台**的 8 段：PlayMode/next()、next()/prev()/skipTo()、isPlayToEnd()、
 * addLoading/removeLoading、upData/resetData 的字段段、changePlayMode()、saveRead() 的字段算术。
 * 其余 29 个 fun（startService 指令、WebBook 拉流、DAO 落库、EventBus 广播、Context 注册）
 * 属**控制层**（Lead 2026-12-03 裁定），不在此文件，不产 golden。
 *
 * 平台边界（C 类替身可证范围）：上游用 `context.startService<AudioPlayService>` + `EventBus.postEvent`
 * 推进播放器；这里改为注入 AudioPlayHost（stopPlay/loadPlayUrl/saveChapterRead/random/
 * simulatedTotalChapterNum/updateBook）。可证 = 队列推进与状态字段的变化顺序；
 * 失效 = 跨进程投递、进程重启后恢复、播放器时序（见 cases/audio-play/README.md）。
 *
 * 证据：cases/audio-play/run.mjs 48 items，逐场景对应见该 case README「.ets ↔ case 对应表」。
 */

/** 上游 :42-56 enum class PlayMode：声明顺序即 ordinal，写入 books.play_mode */
export enum PlayMode {
  LIST_END_STOP = 0,
  SINGLE_LOOP = 1,
  RANDOM = 2,
  LIST_LOOP = 3
}

/** 上游 :48-55 PlayMode.next()：四态环 */
export function nextPlayMode(mode: PlayMode): PlayMode {
  switch (mode) {
    case PlayMode.LIST_END_STOP:
      return PlayMode.SINGLE_LOOP;
    case PlayMode.SINGLE_LOOP:
      return PlayMode.RANDOM;
    case PlayMode.RANDOM:
      return PlayMode.LIST_LOOP;
    default:
      return PlayMode.LIST_END_STOP;
  }
}

/**
 * 上游 :372-376 isPlayToEnd()：末章且播到音频长度。
 * 注意 size=1 / pos=0 / audioSize=0 时返回 true（单章空音频被判「播完」→ playNew），
 * 这是上游代码事实，按 B 类（照抄上游 bug）保留，见 docs/known-deviations.md B 类节。
 */
export function isPlayToEnd(durChapterIndex: number, durChapterPos: number,
  simulatedChapterSize: number, durAudioSize: number): boolean {
  return durChapterIndex + 1 === simulatedChapterSize && durChapterPos === durAudioSize;
}

/** 队列推进结果：上游没有该结构，纯为可断言；字段语义逐条对应上游赋值 */
export class QueueMoveResult {
  stopped: boolean = false;
  moved: boolean = false;
  loadUrlCalled: boolean = false;
  saveReadCalled: boolean = false;
  index: number = 0;
  pos: number = 0;
  url: string = '';
}

/** 上游 :399-411 saveRead() 的字段算术结果（落库与标题换算属控制层） */
export class SaveReadEffect {
  lastCheckCount: number = 0;
  durChapterTime: number = 0;
  chapterChanged: boolean = false;
  bookDurChapterIndex: number = 0;
  bookDurChapterPos: number = 0;
}

/**
 * 平台副作用出口（替身上游 context.startService / appDb / WebBook / random）。
 * 每个方法对应一个上游调用点，注释给行号。
 */
export interface AudioPlayHost {
  /** 上游 :340/:325/:311 stopPlay() → startService(action=stopPlay) */
  stopPlay(): void;

  /** 上游 :151 loadPlayUrl() */
  loadPlayUrl(): void;

  /** 上游 :226 play()：从当前位置续播（startService(action=play) 的替身） */
  play(): void;

  /** 上游 :234 playNew()：从头播放新章节 */
  playNew(): void;

  /** 上游 :399-425 saveRead() 的 DAO 段（book.lastCheckCount/durChapterTime/durChapterIndex/durChapterPos + update） */
  /** chapterChanged 由数据面 saveRead() 的字段算术给出（上游 :406-416 据此重取章节标题） */
  saveChapterRead(book: Book, chapterChanged: boolean): void;

  /** 上游 (0 until size).random()；生产端用 Math.random，case 注入定值 */
  random(): number;

  // 上游 :169/:181 的 appDb.bookChapterDao.getChapterCount 不在此端口：本端 RDB 只有异步 API，
  // 查询上移到控制层（AudioPlayCoordinator.initBook），结果经 upData(book, chapterSize) 传入。

  /**
   * 上游 :170-174 book.simulatedTotalChapterNum()（help/book/BookExtensions.kt:710）。
   * 本端已按成员方法落在 Book.simulatedTotalChapterNum()，保留该端口仅供需要注入时钟/日期假的测试双。
   * 生产实现直接 book.simulatedTotalChapterNum()。
   */
  simulatedTotalChapterNum(book: Book): number;
}

/**
 * 上游 AudioPlay 单例（object AudioPlay）的数据面子集。
 * 进程内唯一实例：audioPlay（上游通过 AudioPlay.xxx 直接访问）。
 */
export class AudioPlay {
  playMode: PlayMode = PlayMode.LIST_END_STOP;
  /** 上游 :60 speed = 1f（进程内记忆，AUDIO_SPEED 事件回写） */
  speed: number = 1;
  /** 上游 :61 status = Status.STOP（constant/Status.ets 单源） */
  status: number = Status.STOP;
  book: Book | null = null;
  chapterSize: number = 0;
  simulatedChapterSize: number = 0;
  durChapterIndex: number = 0;
  durChapterPos: number = 0;
  durChapter: BookChapter | null = null;
  durPlayUrl: string = '';
  durLyric: string | null = null;
  durAudioSize: number = 0;
  inBookshelf: boolean = false;
  bookSource: BookSource | null = null;
  /** 上游 :78 val loadingChapters = arrayListOf<Int>() */
  loadingChapters: number[] = [];

  private host: AudioPlayHost | null = null;

  /** 装配入口：接线卡在 DI/控制层调用一次（数据面本身不写 DI） */
  bindHost(host: AudioPlayHost): void {
    this.host = host;
  }

  /** 上游 :128-135 addLoading：contains 则返回 false（不重复拉流） */
  addLoading(index: number): boolean {
    if (this.loadingChapters.indexOf(index) >= 0) {
      return false;
    }
    this.loadingChapters.push(index);
    return true;
  }

  /** 上游 :137-141 removeLoading */
  removeLoading(index: number): void {
    const at: number = this.loadingChapters.indexOf(index);
    if (at >= 0) {
      this.loadingChapters.splice(at, 1);
    }
  }

  /** 上游 :337-380 next()：先 stopPlay，再按 playMode 推进 */
  next(): QueueMoveResult {
    const result: QueueMoveResult = new QueueMoveResult();
    this.stopPlay();
    result.stopped = true;
    if (this.playMode === PlayMode.LIST_END_STOP) {
      if (this.durChapterIndex + 1 < this.simulatedChapterSize) {
        this.durChapterIndex += 1;
        this.durChapterPos = 0;
        this.durPlayUrl = '';
        this.saveRead();
        result.saveReadCalled = true;
        this.loadPlayUrl();
        result.loadUrlCalled = true;
        result.moved = true;
      }
    } else if (this.playMode === PlayMode.SINGLE_LOOP) {
      this.durChapterPos = 0;
      this.durPlayUrl = '';
      this.saveRead();
      result.saveReadCalled = true;
      this.loadPlayUrl();
      result.loadUrlCalled = true;
      result.moved = true;
    } else if (this.playMode === PlayMode.RANDOM) {
      // 上游 (0 until simulatedChapterSize).random()：size<=0 时上游抛 IllegalArgumentException
      if (this.simulatedChapterSize <= 0) {
        throw new Error('Cannot get random in empty range: 0..<' + this.simulatedChapterSize);
      }
      this.durChapterIndex = Math.floor(this.random() * this.simulatedChapterSize);
      this.durChapterPos = 0;
      this.durPlayUrl = '';
      this.saveRead();
      result.saveReadCalled = true;
      this.loadPlayUrl();
      result.loadUrlCalled = true;
      result.moved = true;
    } else {
      this.durChapterIndex = (this.durChapterIndex + 1) % this.simulatedChapterSize;
      this.durChapterPos = 0;
      this.durPlayUrl = '';
      this.saveRead();
      result.saveReadCalled = true;
      this.loadPlayUrl();
      result.loadUrlCalled = true;
      result.moved = true;
    }
    result.index = this.durChapterIndex;
    result.pos = this.durChapterPos;
    result.url = this.durPlayUrl;
    return result;
  }

  /** 上游 :322-334 prev()：先 stopPlay，仅 index>0 时后退 */
  prev(): QueueMoveResult {
    const result: QueueMoveResult = new QueueMoveResult();
    this.stopPlay();
    result.stopped = true;
    if (this.durChapterIndex > 0) {
      this.durChapterIndex -= 1;
      this.durChapterPos = 0;
      this.durPlayUrl = '';
      this.saveRead();
      result.saveReadCalled = true;
      this.loadPlayUrl();
      result.loadUrlCalled = true;
      result.moved = true;
    }
    result.index = this.durChapterIndex;
    result.pos = this.durChapterPos;
    result.url = this.durPlayUrl;
    return result;
  }

  /** 上游 :307-320 skipTo(index)：stopPlay 总是发生；越界只停不跳 */
  skipTo(index: number): QueueMoveResult {
    const result: QueueMoveResult = new QueueMoveResult();
    this.stopPlay();
    result.stopped = true;
    if (index >= 0 && index < this.simulatedChapterSize) {
      this.durChapterIndex = index;
      this.durChapterPos = 0;
      this.durPlayUrl = '';
      this.saveRead();
      result.saveReadCalled = true;
      this.loadPlayUrl();
      result.loadUrlCalled = true;
      result.moved = true;
    }
    result.index = this.durChapterIndex;
    result.pos = this.durChapterPos;
    result.url = this.durPlayUrl;
    return result;
  }

  /** 上游 :372-376 isPlayToEnd()（upPlayUrl :219-225 用它决定 play vs playNew） */
  playToEnd(): boolean {
    return isPlayToEnd(this.durChapterIndex, this.durChapterPos,
      this.simulatedChapterSize, this.durAudioSize);
  }

  /** 上游 :85-90 changePlayMode()：切模式 + book.setPlayMode(ordinal)（持久化经宿主端口） */
  changePlayMode(): PlayMode {
    this.playMode = nextPlayMode(this.playMode);
    const book: Book | null = this.book;
    if (book !== null) {
      // 上游 :87 book.setPlayMode(playMode.ordinal) → Book.kt:225-227 config.playMode
      book.setPlayMode(this.playMode);
    }
    return this.playMode;
  }

  /**
   * 上游 :167-176 upData(book)：章节数对齐；书内进度变化才重置播放态。
   * chapterSize 由调用方（控制层）用 BookChapterDao.getChapterCount 异步查好后传入：
   * 上游在方法内同步读 appDb.bookChapterDao，本端 RDB 只有 Promise API，故把「查数」上移，保持本方法同步。
   */
  upData(book: Book, chapterSize: number): void {
    this.book = book;
    this.chapterSize = chapterSize;
    // 上游 :170-174：book.readSimulating() ? book.simulatedTotalChapterNum() : chapterSize
    this.simulatedChapterSize = book.readSimulating()
      ? book.simulatedTotalChapterNum()
      : this.chapterSize;
    if (this.durChapterIndex !== book.durChapterIndex) {
      this.stopPlay();
      this.durChapterIndex = book.durChapterIndex;
      this.durChapterPos = book.durChapterPos;
      this.durPlayUrl = '';
      this.durAudioSize = 0;
    }
  }

  /** 上游 :196-201 resetData 的播放模式恢复：ordinal 越界（getOrNull → null）保持当前值 */
  applyPlayMode(ordinal: number): PlayMode {
    const entries: PlayMode[] = [PlayMode.LIST_END_STOP, PlayMode.SINGLE_LOOP,
      PlayMode.RANDOM, PlayMode.LIST_LOOP];
    if (ordinal >= 0 && ordinal < entries.length) {
      this.playMode = entries[ordinal];
    }
    return this.playMode;
  }

  /** 上游 :399-411 saveRead() 的字段算术；DAO/标题换算留在控制层（host.saveChapterRead） */
  applySaveReadFields(book: Book, now: number): SaveReadEffect {
    const effect: SaveReadEffect = new SaveReadEffect();
    effect.lastCheckCount = 0;
    effect.durChapterTime = now;
    effect.chapterChanged = book.durChapterIndex !== this.durChapterIndex;
    effect.bookDurChapterIndex = this.durChapterIndex;
    effect.bookDurChapterPos = this.durChapterPos;
    book.lastCheckCount = 0;
    book.durChapterTime = now;
    book.durChapterIndex = this.durChapterIndex;
    book.durChapterPos = this.durChapterPos;
    return effect;
  }

  /** 上游 :289-296 StopPlay（host 为空时静默：未接线即无播放器可停） */
  private stopPlay(): void {
    const host: AudioPlayHost | null = this.host;
    if (host !== null) {
      host.stopPlay();
    }
  }

  /** 上游 :399-425 saveRead()：先算字段，再交 host 落库 */
  private saveRead(): void {
    const book: Book | null = this.book;
    const host: AudioPlayHost | null = this.host;
    if (book !== null) {
      const effect: SaveReadEffect = this.applySaveReadFields(book, Date.now());
      if (host !== null) {
        host.saveChapterRead(book, effect.chapterChanged);
      }
    }
  }

  /**
   * 上游 :141-147 loadOrUpPlayUrl()（**公开**入口）：durPlayUrl 为空则取流，否则继续播。
   * 上游 loadPlayUrl(:152)/upPlayUrl(:214) 都是 private，跨层只能走这个公开入口。
   */
  loadOrUpPlayUrl(): void {
    if (this.durPlayUrl.length === 0) {
      this.loadPlayUrl();
    } else {
      this.upPlayUrl();
    }
  }

  /** 上游 :214-225 upPlayUrl()（私有）：播完则从头播新章节，否则续播 */
  private upPlayUrl(): void {
    if (this.playToEnd()) {
      this.playNew();
    } else {
      this.play();
    }
  }

  /** 上游 :226-232 play()：服务指令，经 host 端口下发 */
  play(): void {
    const host: AudioPlayHost | null = this.host;
    if (host !== null) {
      host.play();
    }
  }

  /** 上游 :234-246 playNew()：从头播放新章节，经 host 端口下发 */
  playNew(): void {
    const host: AudioPlayHost | null = this.host;
    if (host !== null) {
      host.playNew();
    }
  }

  /** 上游 :151-201 loadPlayUrl()；本文件只在队列推进里触发，实际取流由 host 完成 */
  private loadPlayUrl(): void {
    const host: AudioPlayHost | null = this.host;
    if (host !== null) {
      host.loadPlayUrl();
    }
  }

  /** 上游 (0 until size).random() 的生产实现；case 里替换成定值 */
  private random(): number {
    const host: AudioPlayHost | null = this.host;
    return host === null ? Math.random() : host.random();
  }
}

/** 上游 object AudioPlay 的进程内唯一实例 */
export const audioPlay: AudioPlay = new AudioPlay();
