/**
 * MangaSeedSearchOrder —— 上游 MangaSeedSearchOrder.kt（80 行）逐项复刻（ciddwd/overlay-translator 64a7aa2，Apache-2.0）。
 * 按距离给多边形像素排序，保留行主序并列顺序。上游把「距离位」打包在「准备位置」之上组成 64 位 key，
 * 调用方只取最小 key（全局 + 四个空间极值），扫一遍即可。
 * 形态差异（本文件唯一的语义改写）：JS/ArkTS number 只有 53 位精度，放不下 (bits<<32)|position，
 * 因此 keys 拆成 distanceBits[]（float raw int bits，uint32）+ 位置下标，比较先比 bits 再比下标，
 * 与「比较打包后的 long」严格等价（高位距离、低位位置）。
 * 其余：LongArray -> number[]；IntArray -> number[]；java.lang.Float.floatToRawIntBits -> floatToRawIntBits()
 * （Float32Array/Uint32Array 同缓冲位重解释）；private constructor + companion.prepare -> 公开构造器 + 静态 prepare。
 */
import { MangaShapeRect } from './MangaShapeGeometry';

const floatView = new Float32Array(1);
const bitsView = new Uint32Array(floatView.buffer);

/** 上游 java.lang.Float.floatToRawIntBits(value) */
export function floatToRawIntBits(value: number): number {
  floatView[0] = value;
  return bitsView[0];
}

export class MangaSeedSearchOrder {
  private readonly imageWidth: number;
  private readonly globalIndices: number[];
  private readonly distanceBits: number[];

  constructor(imageWidth: number, globalIndices: number[], distanceBits: number[]) {
    this.imageWidth = imageWidth;
    this.globalIndices = globalIndices;
    this.distanceBits = distanceBits;
  }

  static prepare(imageWidth: number, globalIndices: number[], distanceSquared: number[],
    count: number = -1): MangaSeedSearchOrder {
    const effectiveCount = count < 0 ? globalIndices.length : count;
    if (!(imageWidth > 0)) {
      throw new Error('imageWidth must be > 0');
    }
    if (!(effectiveCount >= 0 && effectiveCount <= globalIndices.length)) {
      throw new Error('Invalid seed count');
    }
    if (!(effectiveCount <= distanceSquared.length)) {
      throw new Error('distanceSquared shorter than count');
    }
    const indices: number[] = globalIndices.slice(0, effectiveCount);
    const bits: number[] = [];
    for (let position = 0; position < effectiveCount; position++) {
      const distance = distanceSquared[position];
      if (!(Number.isFinite(distance) && distance >= 0)) {
        throw new Error('distanceSquared must be finite and >= 0');
      }
      bits.push(floatToRawIntBits(distance));
    }
    return new MangaSeedSearchOrder(imageWidth, indices, bits);
  }

  /** 采样中心与四个空间极值，避免单个字符计数器成为唯一种子。 */
  spatialSeeds(candidate: boolean[], roi: MangaShapeRect): number[] {
    if (!(roi.width > 0 && roi.height > 0)) {
      throw new Error('Invalid roi');
    }
    if (!(candidate.length === roi.width * roi.height)) {
      throw new Error('candidate size does not match roi');
    }
    let nearest = -1;
    let left = -1;
    let right = -1;
    let top = -1;
    let bottom = -1;
    let nearestKey = Number.MAX_SAFE_INTEGER;
    let leftKey = Number.MAX_SAFE_INTEGER;
    let rightKey = Number.MAX_SAFE_INTEGER;
    let topKey = Number.MAX_SAFE_INTEGER;
    let bottomKey = Number.MAX_SAFE_INTEGER;
    let minX = Number.MAX_SAFE_INTEGER;
    let maxX = -Number.MAX_SAFE_INTEGER;
    let minY = Number.MAX_SAFE_INTEGER;
    let maxY = -Number.MAX_SAFE_INTEGER;
    for (let position = 0; position < this.distanceBits.length; position++) {
      const globalIndex = this.globalIndices[position];
      const y = Math.floor(globalIndex / this.imageWidth);
      const x = globalIndex - y * this.imageWidth;
      if (x < roi.left || x >= roi.right || y < roi.top || y >= roi.bottom) {
        continue;
      }
      const index = (y - roi.top) * roi.width + x - roi.left;
      if (!candidate[index]) {
        continue;
      }
      const key = this.distanceBits[position];
      if (key < nearestKey) {
        nearestKey = key;
        nearest = index;
      }
      if (x < minX || (x === minX && key < leftKey)) {
        minX = x;
        leftKey = key;
        left = index;
      }
      if (x > maxX || (x === maxX && key < rightKey)) {
        maxX = x;
        rightKey = key;
        right = index;
      }
      if (y < minY || (y === minY && key < topKey)) {
        minY = y;
        topKey = key;
        top = index;
      }
      if (y > maxY || (y === maxY && key < bottomKey)) {
        maxY = y;
        bottomKey = key;
        bottom = index;
      }
    }
    const seeds: number[] = [];
    const candidates: number[] = [nearest, left, right, top, bottom];
    for (const item of candidates) {
      if (item >= 0 && seeds.indexOf(item) < 0) {
        seeds.push(item);
      }
    }
    return seeds;
  }
}
