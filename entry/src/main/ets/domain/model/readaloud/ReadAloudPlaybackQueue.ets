/**
 * ReadAloudPlaybackQueue —— 上游 domain/model/readaloud/ReadAloudPlaybackQueue.kt（145 行）逐项复刻。
 *
 * 不重复落的类型（产品侧已有，直接 import）：
 *  - ReadAloudVoice / SpeechRoleType / SpeechPlanItem / CharacterPerformanceProfile -> model/audio/ReadAloudTypes.ets
 *  - ReadAloudPlaybackInfo -> 同上（上游本文件也有这个 data class，产品已落地，本文件不重复声明）
 *  - SpeechVoiceSelection -> domain/usecase/BuildSpeechPlanUseCase.ets（寄生位置，收口期归位）
 *
 * 形态差异：
 *  - data class -> class（readonly 字段 + 构造器默认值）；`init { require(...) }` -> 构造器内校验；
 *  - `class ... private constructor` -> 公开构造器 + 静态工厂（ArkTS 无私有构造器的稳定写法），
 *    对外语义由 from / withChapterTitle / 空队列工厂承担；
 *  - companion val Empty -> 静态方法 empty()（惰性创建，避免模块初始化顺序问题）；
 *  - subList + binarySearch -> 手写二分（返回命中下标或插入点的负值，语义与 Kotlin 一致）；
 *  - sortedWith(compareBy(start, end)) -> sort 比较器；zipWithNext 重叠校验 -> 相邻遍历。
 */
import { CharacterPerformanceProfile, ReadAloudVoice, SpeechPlanItem, SpeechRoleType } from '../../../model/audio/ReadAloudTypes';
import { SpeechVoiceSelection } from '../../usecase/BuildSpeechPlanUseCase';

export class ReadAloudPlaybackCue {
  readonly text: string;
  readonly chapterStart: number;
  readonly chapterEnd: number;
  readonly paragraphIndex: number;
  readonly voice: ReadAloudVoice | null;
  readonly fallbackVoices: ReadAloudVoice[];
  readonly roleType: SpeechRoleType;
  readonly characterId: string | null;
  readonly emotion: string;
  /** 这一段的变声器预设名（空 = 跟随角色全局），见 ChapterSpeechSegment.voiceEffect。 */
  readonly voiceEffect: string;
  /** 这一单元起播时要并行放的音效串（正则角色「命中不念、改放音效」），空 = 不放。 */
  readonly soundEffect: string;
  readonly characterPerformance: CharacterPerformanceProfile | null;
  readonly isChapterTitle: boolean;

  constructor(text: string, chapterStart: number, chapterEnd: number, paragraphIndex: number,
    voice: ReadAloudVoice | null, fallbackVoices: ReadAloudVoice[], roleType: SpeechRoleType,
    characterId: string | null, emotion: string = '', voiceEffect: string = '', soundEffect: string = '',
    characterPerformance: CharacterPerformanceProfile | null = null, isChapterTitle: boolean = false) {
    // 上游 init { require(chapterStart >= 0); 标题单元首尾都为 0，正文单元 chapterEnd == start + text.length }
    if (!(chapterStart >= 0)) {
      throw new Error('chapterStart must be >= 0');
    }
    if (isChapterTitle) {
      if (!(chapterStart === 0 && chapterEnd === 0)) {
        throw new Error('Chapter title cue must have zero range');
      }
    } else if (!(chapterEnd === chapterStart + text.length)) {
      throw new Error('chapterEnd must equal chapterStart + text.length');
    }
    this.text = text;
    this.chapterStart = chapterStart;
    this.chapterEnd = chapterEnd;
    this.paragraphIndex = paragraphIndex;
    this.voice = voice;
    this.fallbackVoices = fallbackVoices;
    this.roleType = roleType;
    this.characterId = characterId;
    this.emotion = emotion;
    this.voiceEffect = voiceEffect;
    this.soundEffect = soundEffect;
    this.characterPerformance = characterPerformance;
    this.isChapterTitle = isChapterTitle;
  }
}

export class ReadAloudPlaybackCursor {
  readonly cueIndex: number;
  readonly offset: number;

  constructor(cueIndex: number, offset: number) {
    this.cueIndex = cueIndex;
    this.offset = offset;
  }
}

/** Position-based playback queue independent from reader pagination. */
export class ReadAloudPlaybackQueue {
  readonly cues: ReadAloudPlaybackCue[];
  /** 上游 private val narration: SpeechVoiceSelection */
  private readonly narration: SpeechVoiceSelection | null;

  constructor(cues: ReadAloudPlaybackCue[], narration: SpeechVoiceSelection | null = null) {
    this.cues = cues;
    this.narration = narration;
  }

  get isEmpty(): boolean {
    return this.cues.length === 0;
  }

  /** 前置章节标题单元的数量（标题单元一定排在正文之前）。 */
  get leadingTitleCueCount(): number {
    for (let i = 0; i < this.cues.length; i++) {
      if (!this.cues[i].isChapterTitle) {
        return i;
      }
    }
    return this.cues.length;
  }

  cursorAt(chapterPosition: number): ReadAloudPlaybackCursor | null {
    const bodyStartIndex = this.leadingTitleCueCount;
    if (bodyStartIndex >= this.cues.length) {
      return null;
    }
    const position = Math.max(0, chapterPosition);
    const bodyCues = this.cues.slice(bodyStartIndex);
    // 上游在 subList 上做 binarySearch：cue.chapterEnd <= position -> -1，chapterStart > position -> 1，否则 0
    let low = 0;
    let high = bodyCues.length - 1;
    let containing = -(bodyCues.length) - 1;
    while (low <= high) {
      const mid = (low + high) >> 1;
      const cue = bodyCues[mid];
      if (cue.chapterEnd <= position) {
        low = mid + 1;
      } else if (cue.chapterStart > position) {
        high = mid - 1;
      } else {
        containing = mid;
        break;
      }
    }
    const index = containing >= 0 ? containing : Math.min(-containing - 1, bodyCues.length - 1);
    const cueIndex = bodyStartIndex + index;
    const cue = this.cues[cueIndex];
    const offset = Math.min(Math.max(position - cue.chapterStart, 0), cue.text.length);
    return new ReadAloudPlaybackCursor(cueIndex, offset);
  }

  previous(cursor: ReadAloudPlaybackCursor): ReadAloudPlaybackCursor | null {
    const index = cursor.cueIndex - 1;
    return index >= 0 && index < this.cues.length ? new ReadAloudPlaybackCursor(index, 0) : null;
  }

  next(cursor: ReadAloudPlaybackCursor): ReadAloudPlaybackCursor | null {
    const index = cursor.cueIndex + 1;
    return index >= 0 && index < this.cues.length ? new ReadAloudPlaybackCursor(index, 0) : null;
  }

  withChapterTitle(title: string): ReadAloudPlaybackQueue {
    const normalizedTitle = title.trim();
    if (normalizedTitle.length === 0 || this.isEmpty || this.cues[0].isChapterTitle) {
      return this;
    }
    const narration = this.narration;
    const titleCue = new ReadAloudPlaybackCue(normalizedTitle, 0, 0, -1,
      narration === null ? null : narration.voice,
      narration === null ? [] : narration.fallbackVoices,
      SpeechRoleType.Narrator, null, '', '', '', null, true);
    const extended: ReadAloudPlaybackCue[] = [titleCue];
    for (const cue of this.cues) {
      extended.push(cue);
    }
    return new ReadAloudPlaybackQueue(extended, this.narration);
  }

  /** 上游 companion val Empty（惰性创建，等价于空队列单例的用法）。 */
  static empty(): ReadAloudPlaybackQueue {
    return new ReadAloudPlaybackQueue([], null);
  }

  static from(plan: SpeechPlanItem[], narration: SpeechVoiceSelection | null = null): ReadAloudPlaybackQueue {
    if (plan.length === 0) {
      return ReadAloudPlaybackQueue.empty();
    }
    const cues: ReadAloudPlaybackCue[] = plan.map((item: SpeechPlanItem) => {
      const segment = item.segment;
      return new ReadAloudPlaybackCue(segment.text, segment.chapterPosition,
        segment.chapterPosition + segment.text.length, segment.paragraphIndex, item.voice,
        item.fallbackVoices, segment.roleType, segment.characterId, segment.emotion,
        segment.voiceEffect, item.soundEffect, item.characterPerformance);
    });
    cues.sort((left: ReadAloudPlaybackCue, right: ReadAloudPlaybackCue) => {
      if (left.chapterStart !== right.chapterStart) {
        return left.chapterStart - right.chapterStart;
      }
      return left.chapterEnd - right.chapterEnd;
    });
    for (let i = 0; i + 1 < cues.length; i++) {
      if (cues[i].chapterEnd > cues[i + 1].chapterStart) {
        throw new Error('Playback cues must not overlap');
      }
    }
    return new ReadAloudPlaybackQueue(cues, narration);
  }
}
