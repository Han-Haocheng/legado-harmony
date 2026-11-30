/**
 * MangaBubbleMaskAnalyzer —— 上游 data/repository/manga/translation/MangaBubbleMaskAnalyzer.kt（929 行）
 * 的**纯算子集**转写（ciddwd/overlay-translator 64a7aa2c，Apache-2.0）。
 *
 * 转写面（重要）：本文件只转「不依赖 Bitmap / 像素缓冲」的部分——掩膜连通域（floodCandidateRegion /
 * fillEnclosedHoles）、包围盒（Polygon.bounds / buildSeedCandidates 的多边形扫描）、边缘距离与梯度
 * （edgeBarrier / edgeDarkBarrierThreshold）、面积阈值（contentTooSmall / minimumLongSide /
 * minimumContentArea）、ROI 扩展（candidateRois / roiCandidates）、成员覆盖率、暗底/候选亮度阈值与诊断构造。
 * **未转面**（只留签名 + 依赖清单，见各自 TODO(依赖像素层)）：
 *   estimateBubbleInterior / estimateBubble / estimateBackgroundAroundText / extractLuminances /
 *   extractRoiFeatures / findEdgeBoundedRegion —— 这六个是 argb 像素通道（阈值化、形态学、重采样），
 *   按本仓口径不属于数据面；等 MangaPageComposer / Bitmap 等价物落地后按上游 1:1 补齐。
 * **不得**把本文件当作 929 行已转完；缺口就是上面六个函数。
 *
 * 判类表见文件末 NOTE。
 *
 * 形态差异（本仓既有惯例，见同目录 MangaSourceColumns.ets / MangaBubbleBackgroundStatistics.ets）：
 * - object MangaBubbleMaskAnalyzer -> export class + static 成员；嵌套 data class -> 前缀化的顶层类 + clone()。
 * - IntArray -> number[]；BooleanArray -> boolean[]；IntArray? / Long -> number[] | null / number。
 * - Kotlin 整数除法（Int/Long）向零截断 -> Math.trunc / Math.floor（本文件涉及的量都非负，两者等价，逐处标注）。
 * - roundToInt() -> Math.floor(x + 0.5)（Kotlin 用 Math.round 语义：floor(x+0.5)）。
 * - 上游 distinct() 依赖 data class 的结构相等；本端 MangaShapeRect 无 equals，故用坐标 key 去重，
 *   语义等价（去重的是矩形四边，不是引用）。
 * - 兄弟文件 MangaBubbleBackgroundStatistics.ets 已导出同公式的 mangaBubbleLuminanceOfColor /
 *   mangaBubbleLuminance（上游两处各有一份私有 luminance，公式相同），本文件 import 复用而不是再抄一份。
 */

import { MangaInstanceMask, MangaShapeRect } from './MangaShapeGeometry';
import {
  MangaBubbleBackgroundScratch, mangaBubbleLuminance, mangaBubbleLuminanceOfColor,
} from './MangaBubbleBackgroundStatistics';
import { MangaSeedSearchOrder } from './MangaSeedSearchOrder';

/** 上游 data class Point(val x: Float, val y: Float)。 */
export class MangaBubbleMaskPoint {
  readonly x: number;
  readonly y: number;

  constructor(x: number, y: number) {
    this.x = x;
    this.y = y;
  }

  clone(): MangaBubbleMaskPoint {
    return new MangaBubbleMaskPoint(this.x, this.y);
  }
}

/** 上游 data class Polygon(val points: List<Point>)：init 要求至少 3 个点，bounds 是 floor/ceil 包围盒。 */
export class MangaBubbleMaskPolygon {
  readonly points: MangaBubbleMaskPoint[];

  constructor(points: MangaBubbleMaskPoint[]) {
    if (!(points.length >= 3)) {
      throw new Error('Polygon requires at least 3 points');
    }
    this.points = points;
  }

  /** 上游 val bounds：left/top 取 floor，right/bottom 取 ceil（向外扩，不裁进点集内部）。 */
  get bounds(): MangaShapeRect {
    let minX = this.points[0].x;
    let minY = this.points[0].y;
    let maxX = this.points[0].x;
    let maxY = this.points[0].y;
    for (let index = 1; index < this.points.length; index++) {
      const point = this.points[index];
      minX = Math.min(minX, point.x);
      minY = Math.min(minY, point.y);
      maxX = Math.max(maxX, point.x);
      maxY = Math.max(maxY, point.y);
    }
    return new MangaShapeRect(Math.floor(minX), Math.floor(minY), Math.ceil(maxX), Math.ceil(maxY));
  }

  clone(): MangaBubbleMaskPolygon {
    return new MangaBubbleMaskPolygon(this.points.map((point: MangaBubbleMaskPoint) => point.clone()));
  }
}

/** 上游 data class BubbleInput。 */
export class MangaBubbleMaskBubbleInput {
  readonly contentBounds: MangaShapeRect;
  readonly memberIndices: number[];
  readonly searchBounds: MangaShapeRect | null;
  readonly retrySearchBounds: MangaShapeRect | null;
  readonly useExactSearchBounds: boolean;
  readonly interiorConstraint: MangaInstanceMask | null;

  constructor(contentBounds: MangaShapeRect, memberIndices: number[], searchBounds: MangaShapeRect | null = null,
    retrySearchBounds: MangaShapeRect | null = null, useExactSearchBounds: boolean = false,
    interiorConstraint: MangaInstanceMask | null = null) {
    this.contentBounds = contentBounds;
    this.memberIndices = memberIndices;
    this.searchBounds = searchBounds;
    this.retrySearchBounds = retrySearchBounds;
    this.useExactSearchBounds = useExactSearchBounds;
    this.interiorConstraint = interiorConstraint;
  }

  clone(): MangaBubbleMaskBubbleInput {
    return new MangaBubbleMaskBubbleInput(this.contentBounds, this.memberIndices, this.searchBounds,
      this.retrySearchBounds, this.useExactSearchBounds, this.interiorConstraint);
  }
}

/** 上游 data class BubbleDiagnostic。 */
export class MangaBubbleMaskBubbleDiagnostic {
  readonly roi: MangaShapeRect;
  readonly accepted: boolean;
  readonly confidence: number;
  readonly reason: string;
  readonly regionPixels: number;
  readonly attempts: number;
  readonly memberCoverage: number;

  constructor(roi: MangaShapeRect, accepted: boolean, confidence: number, reason: string, regionPixels: number,
    attempts: number = 1, memberCoverage: number = 0) {
    this.roi = roi;
    this.accepted = accepted;
    this.confidence = confidence;
    this.reason = reason;
    this.regionPixels = regionPixels;
    this.attempts = attempts;
    this.memberCoverage = memberCoverage;
  }

  clone(): MangaBubbleMaskBubbleDiagnostic {
    return new MangaBubbleMaskBubbleDiagnostic(this.roi, this.accepted, this.confidence, this.reason,
      this.regionPixels, this.attempts, this.memberCoverage);
  }
}

/** 上游 internal class BubbleTiming（长整型纳秒计时器，可变字段）。 */
export class MangaBubbleMaskBubbleTiming {
  backgroundNs: number = 0;
  luminanceNs: number = 0;
  candidateBuildNs: number = 0;
  seedNs: number = 0;
  floodNs: number = 0;
  edgeNs: number = 0;
  fillNs: number = 0;
  coverageAndCopyNs: number = 0;

  clone(): MangaBubbleMaskBubbleTiming {
    const copy = new MangaBubbleMaskBubbleTiming();
    copy.backgroundNs = this.backgroundNs;
    copy.luminanceNs = this.luminanceNs;
    copy.candidateBuildNs = this.candidateBuildNs;
    copy.seedNs = this.seedNs;
    copy.floodNs = this.floodNs;
    copy.edgeNs = this.edgeNs;
    copy.fillNs = this.fillNs;
    copy.coverageAndCopyNs = this.coverageAndCopyNs;
    return copy;
  }
}

/** 上游 internal class Workspace：每页复用的背景统计草稿。 */
export class MangaBubbleMaskWorkspace {
  readonly background: MangaBubbleBackgroundScratch = new MangaBubbleBackgroundScratch();
}

/** 上游 private data class BackgroundColor。 */
export class MangaBubbleMaskBackgroundColor {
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

  clone(): MangaBubbleMaskBackgroundColor {
    return new MangaBubbleMaskBackgroundColor(this.red, this.green, this.blue, this.luminance, this.lowLuminance);
  }
}

/** 上游 private data class RoiFeatures（两张大数组，clone 共享引用，与 data class 拷贝语义一致）。 */
export class MangaBubbleMaskRoiFeatures {
  readonly luminances: number[];
  readonly colorDistanceSquared: number[];

  constructor(luminances: number[], colorDistanceSquared: number[]) {
    this.luminances = luminances;
    this.colorDistanceSquared = colorDistanceSquared;
  }

  clone(): MangaBubbleMaskRoiFeatures {
    return new MangaBubbleMaskRoiFeatures(this.luminances, this.colorDistanceSquared);
  }
}

/** 上游 private data class CandidateProfile。 */
export class MangaBubbleMaskCandidateProfile {
  readonly maxColorDistance: number;
  readonly maxLuminanceDrop: number;
  readonly useSampledLuminanceFloor: boolean;

  constructor(maxColorDistance: number, maxLuminanceDrop: number, useSampledLuminanceFloor: boolean = false) {
    this.maxColorDistance = maxColorDistance;
    this.maxLuminanceDrop = maxLuminanceDrop;
    this.useSampledLuminanceFloor = useSampledLuminanceFloor;
  }

  clone(): MangaBubbleMaskCandidateProfile {
    return new MangaBubbleMaskCandidateProfile(this.maxColorDistance, this.maxLuminanceDrop,
      this.useSampledLuminanceFloor);
  }
}

/** 上游 private data class EdgeRegionAttempt。 */
export class MangaBubbleMaskEdgeRegionAttempt {
  readonly region: boolean[] | null;
  readonly regionPixels: number;
  readonly reason: string;
  readonly canRetryWithExpandedRoi: boolean;

  constructor(region: boolean[] | null, regionPixels: number, reason: string, canRetryWithExpandedRoi: boolean) {
    this.region = region;
    this.regionPixels = regionPixels;
    this.reason = reason;
    this.canRetryWithExpandedRoi = canRetryWithExpandedRoi;
  }

  clone(): MangaBubbleMaskEdgeRegionAttempt {
    return new MangaBubbleMaskEdgeRegionAttempt(this.region, this.regionPixels, this.reason,
      this.canRetryWithExpandedRoi);
  }
}

/** 上游 private data class FloodRegion。 */
export class MangaBubbleMaskFloodRegion {
  readonly mask: boolean[];
  readonly pixelCount: number;
  readonly touchesBoundary: boolean;

  constructor(mask: boolean[], pixelCount: number, touchesBoundary: boolean) {
    this.mask = mask;
    this.pixelCount = pixelCount;
    this.touchesBoundary = touchesBoundary;
  }

  clone(): MangaBubbleMaskFloodRegion {
    return new MangaBubbleMaskFloodRegion(this.mask, this.pixelCount, this.touchesBoundary);
  }
}

/** 上游 private data class FilledRegion。 */
export class MangaBubbleMaskFilledRegion {
  readonly mask: boolean[];
  readonly pixelCount: number;

  constructor(mask: boolean[], pixelCount: number) {
    this.mask = mask;
    this.pixelCount = pixelCount;
  }

  clone(): MangaBubbleMaskFilledRegion {
    return new MangaBubbleMaskFilledRegion(this.mask, this.pixelCount);
  }
}

/** 上游 object MangaBubbleMaskAnalyzer（只含纯算子；像素通道留签名，见文件头）。 */
export class MangaBubbleMaskAnalyzer {
  /** ROI 边距比例：内容长边的 35%。 */
  private static readonly ROI_MARGIN_RATIO = 0.35;
  private static readonly MIN_ROI_MARGIN_PX = 32;
  private static readonly MAX_ROI_MARGIN_PX = 160;
  private static readonly ROI_RETRY_MARGIN_MULTIPLIER = 2;
  private static readonly MAX_RETRY_ROI_MARGIN_PX = 320;
  private static readonly MIN_ROI_SIDE_PX = 12;
  private static readonly MIN_CONTENT_LONG_SIDE_PX = 24;
  private static readonly MIN_CONTENT_LONG_SIDE_SCREEN_DIVISOR = 40;
  private static readonly MIN_CONTENT_AREA_PX = 256;
  private static readonly MIN_CONTENT_AREA_SCREEN_DIVISOR = 4000;
  private static readonly MIN_BACKGROUND_LUMINANCE = 72;
  private static readonly MIN_CANDIDATE_LUMINANCE = 40;
  private static readonly SAMPLED_LUMINANCE_FLOOR_TOLERANCE = 24;
  private static readonly MIN_REGION_PIXELS = 24;
  private static readonly MIN_MEMBER_REGION_COVERAGE = 0.72;
  private static readonly EDGE_DARK_BACKGROUND_GAP = 32;
  private static readonly EDGE_MIN_DARK_THRESHOLD = 24;
  private static readonly EDGE_MAX_DARK_THRESHOLD = 64;
  private static readonly EDGE_GRADIENT_THRESHOLD = 72;
  private static readonly EDGE_BARRIER_DILATION_PX = 1;
  private static readonly EDGE_PREFERRED_SIZE_RATIO = 1.05;
  private static readonly IDEAL_REGION_ROI_RATIO = 0.35;
  private static readonly MAX_REGION_ROI_RATIO = 0.82;

  /** 上游 CANDIDATE_PROFILES：先按 165 色差/110 亮度落差试，再按 225 色差 + 采样亮度地板试。 */
  private static readonly CANDIDATE_PROFILES: MangaBubbleMaskCandidateProfile[] = [
    new MangaBubbleMaskCandidateProfile(165, 110),
    new MangaBubbleMaskCandidateProfile(225, 0, true),
  ];

  /** 只读暴露（对拍与调试用，不参与判定）。 */
  static candidateProfiles(): MangaBubbleMaskCandidateProfile[] {
    return MangaBubbleMaskAnalyzer.CANDIDATE_PROFILES;
  }

  static minRegionPixels(): number {
    return MangaBubbleMaskAnalyzer.MIN_REGION_PIXELS;
  }

  static minMemberRegionCoverage(): number {
    return MangaBubbleMaskAnalyzer.MIN_MEMBER_REGION_COVERAGE;
  }

  static minRoiSide(): number {
    return MangaBubbleMaskAnalyzer.MIN_ROI_SIDE_PX;
  }

  static minBackgroundLuminance(): number {
    return MangaBubbleMaskAnalyzer.MIN_BACKGROUND_LUMINANCE;
  }

  /** 上游 clamp(rect, width, height)：四边分别 coerceIn(0..边)，不保持左<右。 */
  static clamp(rect: MangaShapeRect, width: number, height: number): MangaShapeRect {
    return new MangaShapeRect(
      mangaCoerceIn(rect.left, 0, width),
      mangaCoerceIn(rect.top, 0, height),
      mangaCoerceIn(rect.right, 0, width),
      mangaCoerceIn(rect.bottom, 0, height),
    );
  }

  /**
   * 上游 internal fun pointInPolygon：射线法（winding + 1e-6f 分母保护）。
   * 关键不变量：1e-6f 是加在**分母**上的，不是判等容差；去掉它遇到水平边会出 NaN。
   */
  static pointInPolygon(x: number, y: number, points: MangaBubbleMaskPoint[]): boolean {
    let inside = false;
    let previous = points[points.length - 1];
    for (const current of points) {
      if ((current.y > y) !== (previous.y > y) &&
        x < (previous.x - current.x) * (y - current.y) / (previous.y - current.y + 0.000001) + current.x) {
        inside = !inside;
      }
      previous = current;
    }
    return inside;
  }

  /** 上游 internal fun rasterizePolygons：多边形包围盒内逐像素中心采样（x+0.5, y+0.5）。 */
  static rasterizePolygons(width: number, height: number, polygons: MangaBubbleMaskPolygon[]): boolean[] {
    const output = new Array<boolean>(width * height).fill(false);
    for (const polygon of polygons) {
      const bounds = MangaBubbleMaskAnalyzer.clamp(polygon.bounds, width, height);
      for (let y = bounds.top; y < bounds.bottom; y++) {
        for (let x = bounds.left; x < bounds.right; x++) {
          if (MangaBubbleMaskAnalyzer.pointInPolygon(x + 0.5, y + 0.5, polygon.points)) {
            output[y * width + x] = true;
          }
        }
      }
    }
    return output;
  }

  /** 上游 private fun luminance(color)：公式与兄弟文件同源，复用其导出。 */
  static luminanceOfColor(color: number): number {
    return mangaBubbleLuminanceOfColor(color);
  }

  /** 上游 private fun luminance(red, green, blue)：整数除 1000 向零截断（三通道非负，floor 等价）。 */
  static luminance(red: number, green: number, blue: number): number {
    return mangaBubbleLuminance(red, green, blue);
  }

  /**
   * 上游 private fun candidateRois：内容长边的 35% 作基础边距（32..160），再乘 2 得重试边距（<=320），
   * 两个边距各自夹到画布内；矩形按四边去重（上游 data class distinct）。
   */
  static candidateRois(content: MangaShapeRect, width: number, height: number): MangaShapeRect[] {
    const maximumContentSpan = Math.max(content.width, content.height);
    const baseMargin = mangaCoerceIn(Math.floor(maximumContentSpan * MangaBubbleMaskAnalyzer.ROI_MARGIN_RATIO + 0.5),
      MangaBubbleMaskAnalyzer.MIN_ROI_MARGIN_PX, MangaBubbleMaskAnalyzer.MAX_ROI_MARGIN_PX);
    const expandedMargin = Math.min(Math.floor(baseMargin * MangaBubbleMaskAnalyzer.ROI_RETRY_MARGIN_MULTIPLIER + 0.5),
      MangaBubbleMaskAnalyzer.MAX_RETRY_ROI_MARGIN_PX);
    const margins: number[] = [];
    for (const margin of [baseMargin, expandedMargin]) {
      if (margins.indexOf(margin) < 0) {
        margins.push(margin);
      }
    }
    const rects: MangaShapeRect[] = [];
    const keys: string[] = [];
    for (const margin of margins) {
      const rect = new MangaShapeRect(
        Math.max(content.left - margin, 0),
        Math.max(content.top - margin, 0),
        Math.min(content.right + margin, width),
        Math.min(content.bottom + margin, height),
      );
      const key = mangaRectKey(rect);
      if (keys.indexOf(key) < 0) {
        keys.push(key);
        rects.push(rect);
      }
    }
    return rects;
  }

  /**
   * 上游 estimateBubble 的 ROI 选择分支（152-162）：检测框自带工作区时直接用（含重试框），
   * 否则用 candidateRois(searchBounds ?: content)。纯几何，故单独抽出实现。
   */
  static roiCandidates(bubble: MangaBubbleMaskBubbleInput, content: MangaShapeRect, width: number,
    height: number): MangaShapeRect[] {
    if (bubble.useExactSearchBounds && bubble.searchBounds !== null) {
      const rects: MangaShapeRect[] = [];
      const keys: string[] = [];
      const bounds: (MangaShapeRect | null)[] = [bubble.searchBounds, bubble.retrySearchBounds];
      for (const candidate of bounds) {
        if (candidate === null) {
          continue;
        }
        const rect = MangaBubbleMaskAnalyzer.clamp(candidate, width, height);
        const key = mangaRectKey(rect);
        if (keys.indexOf(key) < 0) {
          keys.push(key);
          rects.push(rect);
        }
      }
      return rects;
    }
    const search = bubble.searchBounds === null ? content : bubble.searchBounds;
    return MangaBubbleMaskAnalyzer.candidateRois(search, width, height);
  }

  /** 上游 minimumLongSide = max(24, min(width,height) / 40)（整数除法）。 */
  static minimumLongSide(width: number, height: number): number {
    return Math.max(MangaBubbleMaskAnalyzer.MIN_CONTENT_LONG_SIDE_PX,
      Math.trunc(Math.min(width, height) / MangaBubbleMaskAnalyzer.MIN_CONTENT_LONG_SIDE_SCREEN_DIVISOR));
  }

  /** 上游 minimumContentArea = max(256L, width.toLong() * height / 4000L)（Long 除法，非负故 floor 等价）。 */
  static minimumContentArea(width: number, height: number): number {
    return Math.max(MangaBubbleMaskAnalyzer.MIN_CONTENT_AREA_PX,
      Math.floor(width * height / MangaBubbleMaskAnalyzer.MIN_CONTENT_AREA_SCREEN_DIVISOR));
  }

  /**
   * 上游 content 面积判据（145-150）：长边不足或像素面积不足都拒绝，两者是**或**不是与。
   * 注意面积用 Long 乘法：先乘后除，不能先除后乘（不然小图会被误判过小）。
   */
  static contentTooSmall(content: MangaShapeRect, width: number, height: number): boolean {
    return Math.max(content.width, content.height) < MangaBubbleMaskAnalyzer.minimumLongSide(width, height) ||
      content.width * content.height < MangaBubbleMaskAnalyzer.minimumContentArea(width, height);
  }

  /** 上游 private fun minimumCandidateLuminance：采样地板档用 lowLuminance-24，否则 luminance-maxDrop。 */
  static minimumCandidateLuminance(background: MangaBubbleMaskBackgroundColor,
    profile: MangaBubbleMaskCandidateProfile): number {
    if (profile.useSampledLuminanceFloor) {
      return Math.max(MangaBubbleMaskAnalyzer.MIN_CANDIDATE_LUMINANCE,
        background.lowLuminance - MangaBubbleMaskAnalyzer.SAMPLED_LUMINANCE_FLOOR_TOLERANCE);
    }
    return Math.max(MangaBubbleMaskAnalyzer.MIN_CANDIDATE_LUMINANCE,
      background.luminance - profile.maxLuminanceDrop);
  }

  /** 上游 private fun acceptedReason：扩 ROI 与梯度档的组合，四种字符串逐字保留（落盘/日志依赖它）。 */
  static acceptedReason(attempts: number, profileIndex: number): string {
    if (attempts > 1 && profileIndex > 0) {
      return 'accepted_gradient_after_roi_expand';
    }
    if (attempts > 1) {
      return 'accepted_after_roi_expand';
    }
    if (profileIndex > 0) {
      return 'accepted_gradient';
    }
    return 'accepted';
  }

  /** 上游 private fun rejected：accepted=false、confidence=0，memberCoverage 保持默认 0。 */
  static rejected(roi: MangaShapeRect, reason: string, regionPixels: number = 0,
    attempts: number = 1): MangaBubbleMaskBubbleDiagnostic {
    return new MangaBubbleMaskBubbleDiagnostic(roi, false, 0, reason, regionPixels, attempts, 0);
  }

  /** 上游 edge 通道的暗阈值：(background.lowLuminance - 32).coerceIn(24, 64)。 */
  static edgeDarkBarrierThreshold(background: MangaBubbleMaskBackgroundColor): number {
    return mangaCoerceIn(background.lowLuminance - MangaBubbleMaskAnalyzer.EDGE_DARK_BACKGROUND_GAP,
      MangaBubbleMaskAnalyzer.EDGE_MIN_DARK_THRESHOLD, MangaBubbleMaskAnalyzer.EDGE_MAX_DARK_THRESHOLD);
  }

  /**
   * 上游 findEdgeBoundedRegion 里 barrier 的构造（566-577）：纯数组算子（输入是已抽取的亮度数组，
   * 不含 Bitmap）。判据 = 亮度 <= 暗阈值 **或** 四邻梯度（|右-左| + |下-上|）>= 72。
   * 边界外按「复制最近一行/列」处理（coerceAtLeast/coerceAtMost），不是补 0。
   */
  static edgeBarrier(luminances: number[], width: number, height: number,
    background: MangaBubbleMaskBackgroundColor): boolean[] {
    const threshold = MangaBubbleMaskAnalyzer.edgeDarkBarrierThreshold(background);
    const barrier = new Array<boolean>(luminances.length).fill(false);
    for (let y = 0; y < height; y++) {
      for (let x = 0; x < width; x++) {
        const index = y * width + x;
        const left = luminances[y * width + Math.max(x - 1, 0)];
        const right = luminances[y * width + Math.min(x + 1, width - 1)];
        const top = luminances[Math.max(y - 1, 0) * width + x];
        const bottom = luminances[Math.min(y + 1, height - 1) * width + x];
        const gradient = Math.abs(right - left) + Math.abs(bottom - top);
        barrier[index] = luminances[index] <= threshold ||
          gradient >= MangaBubbleMaskAnalyzer.EDGE_GRADIENT_THRESHOLD;
      }
    }
    return barrier;
  }

  /**
   * 上游 private fun floodCandidateRegion：从种子出发的 4 邻接连通域（掩膜连通域算子）。
   * 不变量：pixelCount 是入队总数（= tail），不是 mask 里 true 的个数；两者在去重逻辑下相等。
   * touchesBoundary 只在**已入队**像素落在 ROI 边缘时置位（不是「候选掩膜触边」）。
   */
  static floodCandidateRegion(candidate: boolean[], width: number, height: number, seeds: number[],
    queue: number[] | null = null): MangaBubbleMaskFloodRegion {
    const region = new Array<boolean>(candidate.length).fill(false);
    const workQueue = queue === null ? new Array<number>(candidate.length).fill(0) : queue;
    if (!(workQueue.length >= candidate.length)) {
      throw new Error('queue must hold at least candidate.size entries');
    }
    let head = 0;
    let tail = 0;
    let reachedBoundary = false;
    for (const seed of seeds) {
      if (seed >= 0 && seed < candidate.length && candidate[seed] && !region[seed]) {
        region[seed] = true;
        workQueue[tail++] = seed;
      }
    }
    while (head < tail) {
      const index = workQueue[head++];
      const x = index % width;
      const y = Math.trunc(index / width);
      if (x === 0 || x + 1 === width || y === 0 || y + 1 === height) {
        reachedBoundary = true;
      }
      if (x > 0) {
        tail = MangaBubbleMaskAnalyzer.enqueue(index - 1, candidate, region, workQueue, tail);
      }
      if (x + 1 < width) {
        tail = MangaBubbleMaskAnalyzer.enqueue(index + 1, candidate, region, workQueue, tail);
      }
      if (y > 0) {
        tail = MangaBubbleMaskAnalyzer.enqueue(index - width, candidate, region, workQueue, tail);
      }
      if (y + 1 < height) {
        tail = MangaBubbleMaskAnalyzer.enqueue(index + width, candidate, region, workQueue, tail);
      }
    }
    return new MangaBubbleMaskFloodRegion(region, tail, reachedBoundary);
  }

  /** 上游 private fun enqueue：已在队列或候选为假则跳过，返回新的 tail。 */
  static enqueue(index: number, candidate: boolean[], visited: boolean[], queue: number[], tail: number): number {
    if (!candidate[index] || visited[index]) {
      return tail;
    }
    visited[index] = true;
    queue[tail] = index;
    return tail + 1;
  }

  /**
   * 上游 private fun fillEnclosedHoles：从 ROI 四边泛洪「非区域」像素得到 exterior，
   * 再把 !exterior 并入区域（填掉被区域包住的气泡内空洞）。pixelCount = 填洞后的 true 总数。
   */
  static fillEnclosedHoles(region: boolean[], width: number, height: number,
    queue: number[] | null = null): MangaBubbleMaskFilledRegion {
    const exterior = new Array<boolean>(region.length).fill(false);
    const workQueue = queue === null ? new Array<number>(region.length).fill(0) : queue;
    if (!(workQueue.length >= region.length)) {
      throw new Error('queue must hold at least region.size entries');
    }
    let head = 0;
    let tail = 0;
    for (let x = 0; x < width; x++) {
      if (!region[x] && !exterior[x]) {
        exterior[x] = true;
        workQueue[tail++] = x;
      }
      const bottomStart = (height - 1) * width + x;
      if (!region[bottomStart] && !exterior[bottomStart]) {
        exterior[bottomStart] = true;
        workQueue[tail++] = bottomStart;
      }
    }
    for (let y = 0; y < height; y++) {
      const leftStart = y * width;
      if (!region[leftStart] && !exterior[leftStart]) {
        exterior[leftStart] = true;
        workQueue[tail++] = leftStart;
      }
      const rightStart = y * width + width - 1;
      if (!region[rightStart] && !exterior[rightStart]) {
        exterior[rightStart] = true;
        workQueue[tail++] = rightStart;
      }
    }
    while (head < tail) {
      const index = workQueue[head++];
      const x = index % width;
      const y = Math.trunc(index / width);
      if (x > 0) {
        tail = MangaBubbleMaskAnalyzer.enqueueComplement(index - 1, region, exterior, workQueue, tail);
      }
      if (x + 1 < width) {
        tail = MangaBubbleMaskAnalyzer.enqueueComplement(index + 1, region, exterior, workQueue, tail);
      }
      if (y > 0) {
        tail = MangaBubbleMaskAnalyzer.enqueueComplement(index - width, region, exterior, workQueue, tail);
      }
      if (y + 1 < height) {
        tail = MangaBubbleMaskAnalyzer.enqueueComplement(index + width, region, exterior, workQueue, tail);
      }
    }
    let pixelCount = 0;
    const filled = new Array<boolean>(region.length).fill(false);
    for (let index = 0; index < region.length; index++) {
      const included = region[index] || !exterior[index];
      filled[index] = included;
      if (included) {
        pixelCount++;
      }
    }
    return new MangaBubbleMaskFilledRegion(filled, pixelCount);
  }

  /** 上游 private fun enqueueComplement：区域为真或已外部标记则跳过。 */
  static enqueueComplement(index: number, region: boolean[], exterior: boolean[], queue: number[],
    tail: number): number {
    if (region[index] || exterior[index]) {
      return tail;
    }
    exterior[index] = true;
    queue[tail] = index;
    return tail + 1;
  }

  /** 上游 private fun touchesBoundary：只看四条边（不是四角，也不是整个 mask）。 */
  static touchesBoundary(mask: boolean[], width: number, height: number): boolean {
    for (let x = 0; x < width; x++) {
      if (mask[x] || mask[(height - 1) * width + x]) {
        return true;
      }
    }
    for (let y = 0; y < height; y++) {
      if (mask[y * width] || mask[y * width + width - 1]) {
        return true;
      }
    }
    return false;
  }

  /**
   * 上游 private fun memberRegionCoverage：成员多边形**内部**像素被区域覆盖的比例。
   * memberPixels === 0 时返回 0（不是 1，也不是 NaN）：这会与 0.72 阈值判假，属上游口径。
   */
  static memberRegionCoverage(region: boolean[], roi: MangaShapeRect,
    members: MangaBubbleMaskPolygon[]): number {
    let memberPixels = 0;
    let coveredPixels = 0;
    for (const polygon of members) {
      const bounds = polygon.bounds;
      const left = Math.max(bounds.left, roi.left);
      const top = Math.max(bounds.top, roi.top);
      const right = Math.min(bounds.right, roi.right);
      const bottom = Math.min(bounds.bottom, roi.bottom);
      for (let y = top; y < bottom; y++) {
        for (let x = left; x < right; x++) {
          if (!MangaBubbleMaskAnalyzer.pointInPolygon(x + 0.5, y + 0.5, polygon.points)) {
            continue;
          }
          memberPixels++;
          if (region[(y - roi.top) * roi.width + (x - roi.left)]) {
            coveredPixels++;
          }
        }
      }
    }
    return memberPixels === 0 ? 0 : coveredPixels / memberPixels;
  }

  /**
   * 上游 private fun buildSeedCandidates：多边形包围盒内每个内部像素一个种子，距离按到多边形**顶点均值**
   * （不是重心、不是包围盒中心）的平方距离；行主序写入，并列顺序由 MangaSeedSearchOrder 保持。
   */
  static buildSeedCandidates(polygon: MangaBubbleMaskPolygon, imageWidth: number,
    imageHeight: number): MangaSeedSearchOrder {
    const bounds = MangaBubbleMaskAnalyzer.clamp(polygon.bounds, imageWidth, imageHeight);
    let sumX = 0;
    let sumY = 0;
    for (const point of polygon.points) {
      sumX += point.x;
      sumY += point.y;
    }
    const centerX = sumX / polygon.points.length;
    const centerY = sumY / polygon.points.length;
    const capacity = Math.max(bounds.width * bounds.height, 0);
    const globalIndices = new Array<number>(capacity).fill(0);
    const distances = new Array<number>(capacity).fill(0);
    let count = 0;
    for (let y = bounds.top; y < bounds.bottom; y++) {
      for (let x = bounds.left; x < bounds.right; x++) {
        if (!MangaBubbleMaskAnalyzer.pointInPolygon(x + 0.5, y + 0.5, polygon.points)) {
          continue;
        }
        const dx = x + 0.5 - centerX;
        const dy = y + 0.5 - centerY;
        globalIndices[count] = y * imageWidth + x;
        distances[count] = dx * dx + dy * dy;
        count++;
      }
    }
    return MangaSeedSearchOrder.prepare(imageWidth, globalIndices, distances, count);
  }

  /**
   * 上游 internal fun estimateBubbleInterior(width, height, argb, polygons, bubble, output, timing, workspace)。
   * TODO(依赖像素层) 整条是 argb 像素通道：requires 校验 + estimateBubble。不缺等价位图前不写替身。
   */
  static estimateBubbleInterior(width: number, height: number, argb: number[],
    polygons: MangaBubbleMaskPolygon[], bubble: MangaBubbleMaskBubbleInput, output: boolean[],
    timing: MangaBubbleMaskBubbleTiming | null = null,
    workspace: MangaBubbleMaskWorkspace | null = null): MangaBubbleMaskBubbleDiagnostic {
    throw new Error('TODO(依赖像素层): estimateBubbleInterior 需要 argb 像素通道');
  }

  /**
   * 上游 private fun estimateBubble（118-404）：ROI 循环 + 背景估计 + 候选掩膜 + 泛洪 + 边缘兜底 + 填洞 + 覆盖率。
   * TODO(依赖像素层) 依赖 estimateBackgroundAroundText / extractRoiFeatures / findEdgeBoundedRegion
   *   / MangaSeedSearchOrder.spatialSeeds 与 argb 缓冲；纯算子部分已在本类中拆出可单独对拍。
   */
  static estimateBubble(width: number, height: number, argb: number[], polygons: MangaBubbleMaskPolygon[],
    bubble: MangaBubbleMaskBubbleInput, output: boolean[], timing: MangaBubbleMaskBubbleTiming | null,
    workspace: MangaBubbleMaskWorkspace): MangaBubbleMaskBubbleDiagnostic {
    throw new Error('TODO(依赖像素层): estimateBubble 需要 argb 像素通道');
  }

  /**
   * 上游 private fun estimateBackgroundAroundText(argb, width, roi, members, scratch): BackgroundColor?。
   * TODO(依赖像素层) 依赖 Bitmap 取像素（argb 缓冲）、步进采样 SAMPLE_STRIDE_PX=3、
   *   MangaBubbleBackgroundScratch.estimate（本端已落地，可直接用）。
   */
  static estimateBackgroundAroundText(argb: number[], width: number, roi: MangaShapeRect,
    members: MangaBubbleMaskPolygon[], scratch: MangaBubbleBackgroundScratch): MangaBubbleMaskBackgroundColor | null {
    throw new Error('TODO(依赖像素层): estimateBackgroundAroundText 需要 argb 像素通道');
  }

  /**
   * 上游 private fun extractLuminances(argb, imageWidth, roi): IntArray。
   * TODO(依赖像素层) 逐像素抽亮度（重采样/搬运），按上游 1:1 需 Bitmap.getPixels 等价物。
   */
  static extractLuminances(argb: number[], imageWidth: number, roi: MangaShapeRect): number[] {
    throw new Error('TODO(依赖像素层): extractLuminances 需要 argb 像素通道');
  }

  /**
   * 上游 private fun extractRoiFeatures(argb, imageWidth, roi, background): RoiFeatures。
   * TODO(依赖像素层) 逐像素算亮度 + 与背景的色差平方（阈值化前的特征抽取），需要 argb 缓冲。
   */
  static extractRoiFeatures(argb: number[], imageWidth: number, roi: MangaShapeRect,
    background: MangaBubbleMaskBackgroundColor): MangaBubbleMaskRoiFeatures {
    throw new Error('TODO(依赖像素层): extractRoiFeatures 需要 argb 像素通道');
  }

  /**
   * 上游 private fun findEdgeBoundedRegion(argb, imageWidth, roi, members, background, luminances, queue,
   * seedCandidates, allowedInterior): EdgeRegionAttempt。灰度渐变兜底：暗像素 + 强梯度当屏障后泛洪。
   * TODO(依赖像素层) 需要 extractLuminances（argb 抽取）与 BinarySquareDilation.dilate（本端已落地）
   *   + MangaSeedSearchOrder.spatialSeeds（本端已落地）+ floodCandidateRegion（本类已实现）。
   *   屏障构造已拆成纯算子 edgeBarrier（可单独对拍），故只差像素抽取这一段。
   */
  static findEdgeBoundedRegion(argb: number[], imageWidth: number, roi: MangaShapeRect,
    members: MangaBubbleMaskPolygon[], background: MangaBubbleMaskBackgroundColor,
    luminances: number[] | null = null, queue: number[] | null = null,
    seedCandidates: MangaSeedSearchOrder[] | null = null,
    allowedInterior: boolean[] | null = null): MangaBubbleMaskEdgeRegionAttempt {
    throw new Error('TODO(依赖像素层): findEdgeBoundedRegion 需要 argb 像素通道');
  }
}

/** Kotlin coerceIn(min, max) 的有界实现（min <= max 由调用点保证）。 */
function mangaCoerceIn(value: number, minimum: number, maximum: number): number {
  return Math.min(Math.max(value, minimum), maximum);
}

/** 矩形结构相等 key（替代上游 data class distinct 的结构相等）。 */
function mangaRectKey(rect: MangaShapeRect): string {
  return rect.left + ':' + rect.top + ':' + rect.right + ':' + rect.bottom;
}
