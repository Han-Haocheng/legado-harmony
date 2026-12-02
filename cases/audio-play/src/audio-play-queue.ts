/**
 * 听书队列数据面（AudioPlay.kt 的纯逻辑子集）—— 逐函数转写自上游 pin 2e2c63c。
 *
 * 上游 model/AudioPlay.kt(481 行) 的 37 个 fun 里，属于数据面的只有「状态机 + 队列推进 + 进度/边界」这一段；
 * 其余（startService 指令、Context 注册、WebBook 拉流、DAO 落库、EventBus 广播）是控制层，不在此文件，
 * 也不产 golden（见 cases/audio-play/README.md「转写面」）。
 *
 * 类名/字段名/方法名与上游一致；平台副作用以回调注入（stopPlay/loadPlayUrl/saveRead），
 * 这样同一份逻辑可在 Node 重放并逐项断言 —— AGENTS §7：只证明 ETS 语义等价，不是 ArkTS 运行时等价。
 */

/**
 * 上游 :42-56 enum class PlayMode（声明顺序即 ordinal，供 books 表持久化）。
 *
 * 本 case 用 static readonly 常量复刻而不是 TS enum：本机 node v26.13.1 的 strip-only 模式直接拒绝 enum
 * （实测 `node t-enum.ts` → SyntaxError [ERR_UNSUPPORTED_TYPESCRIPT_SYNTAX] "TypeScript enum is not supported in strip-only mode"；
 *   `--experimental-transform-types` 在 26 已不存在，实测 `bad option`）。
 * 取值与 ordinal 顺序逐项由 S1:ordinals 断言；产品端 .ets 仍按上游写 enum（ArkTS 支持）。
 */
export class PlayMode {
  static readonly LIST_END_STOP: number = 0;
  static readonly SINGLE_LOOP: number = 1;
  static readonly RANDOM: number = 2;
  static readonly LIST_LOOP: number = 3;
}

/** 上游 :48-55 PlayMode.next()：四态环 */
export function nextPlayMode(mode: number): number {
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

/** 上游 :372-376 isPlayToEnd()：末章且播到音频长度。注意 size=1/pos=0/audioSize=0 时上游返回 true（原样保留） */
export function isPlayToEnd(durChapterIndex: number, durChapterPos: number,
  simulatedChapterSize: number, durAudioSize: number): boolean {
  return durChapterIndex + 1 === simulatedChapterSize && durChapterPos === durAudioSize;
}

/** 一次队列推进的结果（上游没有这个结构，纯为断言；语义逐条对应上游赋的字段） */
export class QueueMoveResult {
  stopped: boolean = false;
  moved: boolean = false;
  loadUrlCalled: boolean = false;
  saveReadCalled: boolean = false;
  index: number = 0;
  pos: number = 0;
  url: string = '';
}

/**
 * 队列状态机：只保留上游 AudioPlay 里可脱平台的字段。
 * 播放模式与进度是 books 表字段（book.playMode / durChapterIndex / durChapterPos）的内存镜像。
 */
export class AudioPlayQueue {
  playMode: number = PlayMode.LIST_END_STOP;
  simulatedChapterSize: number = 0;
  durChapterIndex: number = 0;
  durChapterPos: number = 0;
  durPlayUrl: string = '';
  durAudioSize: number = 0;
  loadingChapters: number[] = [];

  // 平台/持久化副作用（上游是 context.startService / WebBook / appDb，这里注入）
  stopPlay: () => void = () => {};
  loadPlayUrl: () => void = () => {};
  saveRead: () => void = () => {};
  /** 上游 (0 until size).random() —— 注入 [0,1) 随机源以便断言范围 */
  random: () => number = () => Math.random();

  /** 上游 :128-135 addLoading：contains 则 false，不重复加载 */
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

  /** 上游 :337-352 next()：先 stopPlay，再按 playMode 推进 */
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
      // 上游 (0 until simulatedChapterSize).random()：size<=0 时上游抛异常，这里同样抛（不做兜底）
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
      // LIST_LOOP：(index + 1) % size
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

  /** 上游 :372-376（经 upPlayUrl :219-225）：播完则 playNew 而不是 play —— 结果只暴露判定 */
  playToEnd(): boolean {
    return isPlayToEnd(this.durChapterIndex, this.durChapterPos,
      this.simulatedChapterSize, this.durAudioSize);
  }

  /** 上游 :85-99 changePlayMode()：切模式 + 回写 ordinal */
  changePlayMode(): number {
    this.playMode = nextPlayMode(this.playMode);
    return this.playMode;
  }

  /** 上游 :167-176 upData(book)：章节数对齐；书内进度变化则重置播放态 */
  upData(durChapterIndexInBook: number, durChapterPosInBook: number,
    chapterCount: number, readSimulating: boolean, simulatedTotal: number): void {
    this.simulatedChapterSize = readSimulating ? simulatedTotal : chapterCount;
    if (this.durChapterIndex !== durChapterIndexInBook) {
      this.stopPlay();
      this.durChapterIndex = durChapterIndexInBook;
      this.durChapterPos = durChapterPosInBook;
      this.durPlayUrl = '';
      this.durAudioSize = 0;
    }
  }

  /**
   * 上游 :178-206 resetData(book) 的模式恢复段：book.getPlayMode() 是 ordinal，
   * 越界（含 -1/99）时 getOrNull 返回 null，保持当前模式不变。
   */
  resetPlayMode(ordinal: number): number {
    const entries: number[] = [PlayMode.LIST_END_STOP, PlayMode.SINGLE_LOOP,
      PlayMode.RANDOM, PlayMode.LIST_LOOP];
    if (ordinal >= 0 && ordinal < entries.length) {
      this.playMode = entries[ordinal];
    }
    return this.playMode;
  }

  /** 上游 :399-425 saveRead() 的字段算术（落库与标题换算留在控制层，不在此断言） */
  saveReadFieldMath(bookDurChapterIndex: number, durChapterPosBefore: number,
    now: number): SaveReadEffect {
    const effect: SaveReadEffect = new SaveReadEffect();
    effect.lastCheckCount = 0;
    effect.durChapterTime = now;
    effect.chapterChanged = bookDurChapterIndex !== this.durChapterIndex;
    effect.bookDurChapterIndex = this.durChapterIndex;
    effect.bookDurChapterPos = this.durChapterPos;
    return effect;
  }
}

export class SaveReadEffect {
  lastCheckCount: number = 0;
  durChapterTime: number = 0;
  chapterChanged: boolean = false;
  bookDurChapterIndex: number = 0;
  bookDurChapterPos: number = 0;
}
