/**
 * MangaBubbleBackgroundStatistics —— 上游 MangaBubbleBackgroundStatistics.kt（103 行）逐项复刻
 * （来自 ciddwd/overlay-translator 64a7aa2，Apache-2.0）。
 * 气泡底色估计用的原始、稳定的颜色统计：计数排序 + 秩中位数，不改动输入。
 *
 * 静默数值差异（不会报错只会计错，审计时先看这里）：
 *  - IntArray -> number[]，颜色按无符号 32 位处理（`color >>> 0`）；
 *  - `roundToInt()` -> Math.round()：Kotlin 的 roundToInt 与 java.lang.Math.round 同语义（.5 向正无穷），JS Math.round 亦然，故一致；
 *  - `value / 1000` 是 Kotlin 整数除法（向零取整），因亮度公式三项均非负，用 Math.floor 等价，且已在下方注释标明前提；
 *  - `ushr` -> `>>>`；`color and 0xff` -> `& 0xff`；
 *  - internal object -> 全静态类；data class Estimate -> class（readonly 字段）；
 *  - Scratch 的 `private set` 字段 -> readonly 属性 + 私有写方法（保证外部只读）。
 */

const CHANNEL_VALUES: number = 256;

/** 上游 data class Estimate（5 个只读字段）。 */
export class MangaBubbleBackgroundEstimate {
  readonly red: number;
  readonly green: number;
  readonly blue: number;
  readonly luminance: number;
  readonly lowLuminance: number;

  constructor(red: number, green: number, blue: number, luminance: number, lowLuminance: number) {
    this.red = red;
    this.green = green;
    this.blue = blue;
    this.luminance = luminance;
    this.lowLuminance = lowLuminance;
  }
}

export class MangaBubbleBackgroundScratch {
  private sampleBuffer: number[] = [];
  private sortedBuffer: number[] = [];
  private readonly luminanceCounts: number[] = new Array<number>(CHANNEL_VALUES).fill(0);
  private readonly writeOffsets: number[] = new Array<number>(CHANNEL_VALUES).fill(0);
  private readonly redCounts: number[] = new Array<number>(CHANNEL_VALUES).fill(0);
  private readonly greenCounts: number[] = new Array<number>(CHANNEL_VALUES).fill(0);
  private readonly blueCounts: number[] = new Array<number>(CHANNEL_VALUES).fill(0);

  /** 上游 `var samples = IntArray(0) private set`：对外只读。 */
  get samples(): number[] {
    return this.sampleBuffer;
  }

  ensureSampleCapacity(required: number): void {
    if (this.sampleBuffer.length >= required) {
      return;
    }
    const capacity = Math.max(required, Math.max(this.sampleBuffer.length, 64) * 2);
    this.sampleBuffer = new Array<number>(capacity).fill(0);
    this.sortedBuffer = new Array<number>(capacity).fill(0);
  }

  /** 写入第 index 个样本（替代上游对 samples 的直接下标赋值）。 */
  setSample(index: number, color: number): void {
    this.sampleBuffer[index] = color >>> 0;
  }

  estimate(count: number, brightSampleStartRatio: number, lowSampleRatio: number): MangaBubbleBackgroundEstimate {
    if (!(count >= 1 && count <= this.sampleBuffer.length)) {
      throw new Error('Invalid sample count');
    }
    const luminanceCounts = this.luminanceCounts;
    luminanceCounts.fill(0);
    for (let index = 0; index < count; index++) {
      luminanceCounts[mangaBubbleLuminanceOfColor(this.sampleBuffer[index])]++;
    }
    let offset = 0;
    for (let value = 0; value < CHANNEL_VALUES; value++) {
      this.writeOffsets[value] = offset;
      offset += luminanceCounts[value];
    }
    // 计数排序是稳定的：样本按原始顺序访问
    for (let index = 0; index < count; index++) {
      const color = this.sampleBuffer[index];
      const value = mangaBubbleLuminanceOfColor(color);
      this.sortedBuffer[this.writeOffsets[value]] = color;
      this.writeOffsets[value] = this.writeOffsets[value] + 1;
    }
    let brightestStart = Math.round(count * brightSampleStartRatio);
    brightestStart = Math.min(Math.max(brightestStart, 0), count - 1);
    this.redCounts.fill(0);
    this.greenCounts.fill(0);
    this.blueCounts.fill(0);
    for (let index = brightestStart; index < count; index++) {
      const color = this.sortedBuffer[index];
      this.redCounts[(color >>> 16) & 0xff]++;
      this.greenCounts[(color >>> 8) & 0xff]++;
      this.blueCounts[color & 0xff]++;
    }
    const brightestCount = count - brightestStart;
    const medianRank = Math.floor(brightestCount / 2);
    const red = mangaBubbleValueAtRank(this.redCounts, medianRank);
    const green = mangaBubbleValueAtRank(this.greenCounts, medianRank);
    const blue = mangaBubbleValueAtRank(this.blueCounts, medianRank);
    let lowIndex = Math.round((count - 1) * lowSampleRatio);
    lowIndex = Math.min(Math.max(lowIndex, 0), count - 1);
    return new MangaBubbleBackgroundEstimate(red, green, blue,
      mangaBubbleLuminance(red, green, blue), mangaBubbleLuminanceOfColor(this.sortedBuffer[lowIndex]));
  }
}

/** 上游 valueAtRank：累计数首次超过 rank 的那个桶值。 */
export function mangaBubbleValueAtRank(histogram: number[], rank: number): number {
  let cumulative = 0;
  for (let value = 0; value < histogram.length; value++) {
    cumulative += histogram[value];
    if (cumulative > rank) {
      return value;
    }
  }
  return CHANNEL_VALUES - 1;
}

/** 上游 luminance(color)：(r*299 + g*587 + b*114) / 1000，整数除法。 */
export function mangaBubbleLuminanceOfColor(color: number): number {
  const value = color >>> 0;
  return mangaBubbleLuminance((value >>> 16) & 0xff, (value >>> 8) & 0xff, value & 0xff);
}

export function mangaBubbleLuminance(red: number, green: number, blue: number): number {
  return Math.floor((red * 299 + green * 587 + blue * 114) / 1000);
}

