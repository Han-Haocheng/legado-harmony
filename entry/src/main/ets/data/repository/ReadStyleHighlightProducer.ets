// 阅读器高亮数据生产层（#792 / 784-a）：HighlightRuleRepository.loadEnabled(configName)
//   → 高亮规则 → ReaderHighlightStyleMapper (mate) → ReaderCharacterStyleResolver.compile(ranges)
//   + ReadBookConfig 的 underline 几何 → ReaderPageUnderline + ReadBookConfig 文本色 → 兜底色。
//
// 上游对应：
//   - ReadBookController.kt:1672 / ReadBook.kt:510 `HighlightRuleRepository().loadEnabled(ReadBookConfig.durConfig.name)`
//   - LegacyReaderStyleRangeMapper.map(...)（本卡只实现高亮规则支路；用户标记/角色气泡不在本卡）
//   - LegacyReaderPaginationStyleFactory.create() 的 pageUnderline 段
//   - READER 渲染侧 `ReaderView.loadChapter` 的规则消费属后续接线（本端本轮只建成数据生产层）
//
// 说明：本类 import 的仓储 / 实体 / 配置均为类型导入（type-only），调用方注入真实实例；
// 因此本类不依赖 @kit.*，可在 Node 重放里直接跑（见 cases/reader-highlight-style）。

import type { HighlightRuleRepository } from './HighlightRuleRepository';
import type { HighlightRule } from '../entities/HighlightRule';
import type { ReadBookConfig } from '../../help/config/ReadBookConfig';
import type { ReaderPage } from '../../feature/reader/core/model/ReaderPage';
import type { ReaderPageUnderline } from '../../feature/reader/core/layout/ReaderPaginator';
import {
  ReaderCharacterStyleResolver,
  ReaderCompiledStyleRanges,
  ReaderStyleRange,
} from '../../feature/reader/core/style/ReaderCharacterStyle';
import {
  ReaderHighlightStyleMapper,
  ReaderHighlightStyleMetrics,
  ReaderHighlightRuns,
} from '../../feature/reader/core/style/ReaderHighlightStyleMapper';
import type { ReaderHighlightBackgroundPort } from '../../feature/reader/core/style/ReaderHighlightStyleMapper';
import { ReaderPageUnderlineFactory } from '../../feature/reader/core/style/ReaderPageUnderlineFactory';
import { ColorUtils } from '../../ui/common/theme/ColorUtils';

export interface ReaderHighlightProducedStylesOptions {
  rules: HighlightRule[];
  ranges: ReaderStyleRange[];
  compiled: ReaderCompiledStyleRanges;
}

/** 一次数据生产的结果：仓库加载到的启用规则 + 未编译区间 + 编译后的逐字符样式区间。 */
export class ReaderHighlightProducedStyles {
  readonly rules: HighlightRule[];
  readonly ranges: ReaderStyleRange[];
  readonly compiled: ReaderCompiledStyleRanges;

  constructor(options: ReaderHighlightProducedStylesOptions) {
    this.rules = options.rules;
    this.ranges = options.ranges;
    this.compiled = options.compiled;
  }
}

export class ReadStyleHighlightProducer {
  private readonly repository: HighlightRuleRepository;

  constructor(repository: HighlightRuleRepository) {
    this.repository = repository;
  }

  /** 上游 HighlightRuleRepository().loadEnabled(ReadBookConfig.durConfig.name)。 */
  async loadEnabledRules(configName: string): Promise<HighlightRule[]> {
    return await this.repository.loadEnabled(configName);
  }

  /**
   * 产出一章的高亮样式区间：规则过 loadEnabled → mapRules（title/body 语义坐标）→
   * ReaderCharacterStyleResolver.compile。titleText/bodyText 必须是 ReaderChapterSource 的
   * semanticTitle / semanticContent（与上游 LegacyReaderChapterPaginator 传 source 同口径）。
   */
  async produce(
    titleText: string,
    bodyText: string,
    configName: string,
    metrics: ReaderHighlightStyleMetrics,
    background: ReaderHighlightBackgroundPort | null = null,
  ): Promise<ReaderHighlightProducedStyles> {
    const rules: HighlightRule[] = await this.loadEnabledRules(configName);
    const ranges: ReaderStyleRange[] = ReaderHighlightStyleMapper.mapRules(
      titleText, bodyText, rules, metrics, background);
    const compiled: ReaderCompiledStyleRanges = ReaderCharacterStyleResolver.compile(ranges);
    return new ReaderHighlightProducedStyles({ rules: rules, ranges: ranges, compiled: compiled });
  }

  /** 规则已知（已 loadEnabled 缓存）时按当前配置重编译；供配置变更后同步重排。 */
  static compile(
    rules: HighlightRule[],
    titleText: string,
    bodyText: string,
    metrics: ReaderHighlightStyleMetrics,
    background: ReaderHighlightBackgroundPort | null = null,
  ): ReaderCompiledStyleRanges {
    return ReaderHighlightStyleMapper.compile(rules, titleText, bodyText, metrics, background);
  }

  /**
   * ReadBookConfig → 高亮换算口径：
   *   - fallbackTextColorArgb = 上游 ReadBookConfig.textColor（EInk → textColorEInk / 夜间 → textColorNight / 日间 → textColor，
   *     解析失败兜底同 ensureColorInts：EInk #FF000000 / 夜 #FFADADAD / 日 #FF3E3D3B）；
   *   - densityPx / scaledDensityPx 由调用方按平台量（上游 dpToPx / spToPx 的密度与缩放密度）。
   */
  static metricsFromConfig(
    config: ReadBookConfig,
    densityPx: number,
    scaledDensityPx: number,
    isEInkMode: boolean,
    isNightTheme: boolean,
  ): ReaderHighlightStyleMetrics {
    let raw: string = config.textColor;
    let fallback: number = 0xFF3E3D3B | 0;
    if (isEInkMode) {
      raw = config.textColorEInk;
      fallback = 0xFF000000 | 0;
    } else if (isNightTheme) {
      raw = config.textColorNight;
      fallback = 0xFFADADAD | 0;
    }
    const parsed: number | null = ColorUtils.parseArgb(raw);
    return new ReaderHighlightStyleMetrics({
      densityPx: densityPx,
      scaledDensityPx: scaledDensityPx,
      fallbackTextColorArgb: parsed !== null ? parsed : fallback,
    });
  }

  /** ReadBookConfig 的 underline 几何字段 → ReaderPageUnderline（上游 pageUnderline 段）。 */
  static pageUnderlineFromConfig(
    config: ReadBookConfig,
    densityPx: number,
    isEInkMode: boolean,
    isNightTheme: boolean,
    isImageBook: boolean = false,
  ): ReaderPageUnderline | null {
    return ReaderPageUnderlineFactory.fromConfig(
      config, densityPx, isEInkMode, isNightTheme, isImageBook);
  }

  /** 一页的三个 run 读数（textBackgroundRuns / mergeBackgroundBounds / underlineRuns）。 */
  static pageRuns(page: ReaderPage): ReaderHighlightRuns {
    return ReaderHighlightStyleMapper.buildRuns(page);
  }
}
