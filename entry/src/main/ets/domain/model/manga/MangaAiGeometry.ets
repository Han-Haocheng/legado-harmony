/**
 * MangaAiGeometry —— 上游 domain/model/manga/MangaAiGeometry.kt（68 行）逐项复刻。
 *
 * 形态差异：@Serializable data class -> class（readonly 字段 + 构造器默认值）；enum class -> enum；
 * `fun MangaTextBox.contains()` 与 `internal fun MangaTranslatedRegion.validateAiGeometry()` 在上游本文件声明，
 * 本端为避免 .ets 模块循环依赖，分别落在 MangaTranslation.ets 的 mangaTextBoxContains 与
 * MangaTranslationPlan.validate 内联段（行为一致，位置为已知偏差）。
 */
import { MangaSourceLine, MangaTextBox, MangaTranslatedRegion, MangaTranslationPlan, mangaTextBoxContains } from './MangaTranslation';

export enum MangaGlyphRole { BODY, RUBY }

export class MangaSourceGlyph {
  readonly text: string;
  readonly bounds: MangaTextBox;
  readonly role: MangaGlyphRole;

  constructor(text: string, bounds: MangaTextBox, role: MangaGlyphRole = MangaGlyphRole.BODY) {
    this.text = text;
    this.bounds = bounds;
    this.role = role;
  }
}

/** Suggestions from vision, distinct from locally verified masks and measurements. */
export class MangaAiGeometry {
  readonly containerId: string | null;
  readonly containerBox: MangaTextBox | null;
  readonly safeBox: MangaTextBox | null;
  readonly glyphSamples: MangaSourceGlyph[];

  constructor(containerId: string | null = null, containerBox: MangaTextBox | null = null,
    safeBox: MangaTextBox | null = null, glyphSamples: MangaSourceGlyph[] = []) {
    this.containerId = containerId;
    this.containerBox = containerBox;
    this.safeBox = safeBox;
    this.glyphSamples = glyphSamples;
  }
}

export class MangaDialogueFlow {
  readonly id: string;
  readonly regionIds: string[];

  constructor(id: string, regionIds: string[]) {
    this.id = id;
    this.regionIds = regionIds;
  }
}

export enum MangaFontEvidence { ORIGINAL_GLYPHS, ORIGINAL_INK }

/** Glyph height is normalized by the original analysis band's height, never a font's pt/sp. */
export class MangaFontMeasurement {
  readonly glyphHeight: number;
  readonly samples: number;
  readonly evidence: MangaFontEvidence;
  readonly version: number;

  constructor(glyphHeight: number, samples: number, evidence: MangaFontEvidence, version: number = 1) {
    this.glyphHeight = glyphHeight;
    this.samples = samples;
    this.evidence = evidence;
    this.version = version;
  }
}

export class MangaAiTextBlock {
  readonly id: string;
  readonly original: string;
  readonly textBox: MangaTextBox;
  readonly vertical: boolean;
  readonly sourceLines: MangaSourceLine[];
  readonly aiGeometry: MangaAiGeometry | null;

  constructor(id: string, original: string, textBox: MangaTextBox, vertical: boolean = false,
    sourceLines: MangaSourceLine[] = [], aiGeometry: MangaAiGeometry | null = null) {
    this.id = id;
    this.original = original;
    this.textBox = textBox;
    this.vertical = vertical;
    this.sourceLines = sourceLines;
    this.aiGeometry = aiGeometry;
  }

  /** 上游 region()：译文先用原文占位，eraseBoxes 取 sourceLines 的 bounds（空则回落到 textBox）。 */
  region(): MangaTranslatedRegion {
    const boxes: MangaTextBox[] = this.sourceLines.length === 0
      ? [this.textBox]
      : this.sourceLines.map((line: MangaSourceLine) => line.bounds);
    return new MangaTranslatedRegion(this.id, this.original, this.original, this.textBox, null,
      boxes, this.vertical, null, null, null, this.sourceLines, this.aiGeometry, null, null, null);
  }
}

export class MangaAiRecognition {
  readonly regions: MangaAiTextBlock[];
  readonly noText: boolean;
  readonly flows: MangaDialogueFlow[];

  constructor(regions: MangaAiTextBlock[], noText: boolean = false, flows: MangaDialogueFlow[] = []) {
    this.regions = regions;
    this.noText = noText;
    this.flows = flows;
  }

  plan(): MangaTranslationPlan {
    return new MangaTranslationPlan(this.regions.map((block: MangaAiTextBlock) => block.region()),
      new Map<string, string>(), this.noText, 0, '', this.flows).validate(null);
  }
}

/** 上游 internal fun MangaTranslatedRegion.validateAiGeometry()：校验 AI 容器/安全区/字形样本与字号测量。 */
export function mangaTranslatedRegionValidateAiGeometry(region: MangaTranslatedRegion): void {
  const geometry = region.aiGeometry;
  if (geometry !== null) {
    if (!(geometry.containerId === null ||
      (geometry.containerId.trim().length > 0 && geometry.containerId.length <= 80))) {
      throw new Error('Invalid AI container id');
    }
    if (!((geometry.containerId === null) === (geometry.containerBox === null))) {
      throw new Error('Incomplete AI container');
    }
    if (geometry.containerBox !== null) {
      geometry.containerBox.validate();
      if (!mangaTextBoxContains(geometry.containerBox, region.textBox, 5)) {
        throw new Error('Source outside AI container');
      }
    }
    if (geometry.safeBox !== null) {
      geometry.safeBox.validate();
      if (geometry.containerBox !== null && !mangaTextBoxContains(geometry.containerBox, geometry.safeBox)) {
        throw new Error('Safe area outside container');
      }
    }
    if (!(geometry.glyphSamples.length <= 8)) {
      throw new Error('Too many glyph samples');
    }
    for (const glyph of geometry.glyphSamples) {
      if (!(glyph.text.trim().length > 0 && glyph.text.length <= 16)) {
        throw new Error('Invalid glyph sample text');
      }
      glyph.bounds.validate();
      if (!mangaTextBoxContains(region.textBox, glyph.bounds, 5)) {
        throw new Error('Glyph sample outside source');
      }
    }
  }
  const measurement = region.fontMeasurement;
  if (measurement !== null) {
    if (!(Number.isFinite(measurement.glyphHeight) && measurement.glyphHeight > 0 &&
      measurement.glyphHeight <= 1000 && measurement.samples >= 1 && measurement.samples <= 128 &&
      measurement.version === 1)) {
      throw new Error('Invalid font measurement');
    }
  }
}
