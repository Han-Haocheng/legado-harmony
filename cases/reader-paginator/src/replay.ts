// reader-paginator 的重放 harness：与 harness/Main.kt 逐场景、逐行同构。
// 驱动逻辑（构造 block、序列化元素行）与 Main.kt 一一对应，被测逻辑只在 ./store.ts
// （以及 ./lineBreaker.ts）。禁 any / unknown / as const / globalThis。
import {
  ALIGN_CENTER,
  ALIGN_END,
  ALIGN_JUSTIFY,
  ALIGN_START,
  DECORATION_BULLET,
  DECORATION_QUOTE,
  SCALE_CONTAIN,
  SCALE_FIT_PAGE,
  SCALE_FIT_WIDTH,
  ReaderBgmSceneElement,
  ReaderCastOptions,
  ReaderCastProfile,
  ReaderEmphasisUnderline,
  ReaderImageElement,
  ReaderInlineBgmScene,
  ReaderInlineImage,
  ReaderInlineRoleCast,
  ReaderInlineText,
  ReaderMeasuredBlankLine,
  ReaderMeasuredImageBlock,
  ReaderMeasuredInlineParagraph,
  ReaderMeasuredPageBreak,
  ReaderMeasuredRule,
  ReaderPageUnderline,
  ReaderParagraphDecoration,
  ReaderParagraphMarkerElement,
  ReaderPaginationConfig,
  ReaderRoleCastElement,
  ReaderRuleElement,
  ReaderSpacerElement,
  ReaderTextBackgroundImage,
  ReaderTextElement,
  ReaderTextShadow,
  ReaderTextStyle,
  ReaderUnderline,
  paginateBlocks,
} from "./store.ts";
import type {
  ConfigOptions,
  ImageBlockOptions,
  ParagraphOptions,
  ReaderElement,
  ReaderMeasuredBlock,
  ReaderMeasuredInlineItem,
  ReaderPage,
  ReaderRect,
  StyleOptions,
} from "./store.ts";

const scenarios: Array<{ scenario: string; pages: Array<{ text: string }> }> = [];

function rec(scenario: string, row: string): void {
  for (const item of scenarios) {
    if (item.scenario === scenario) {
      item.pages.push({ text: row });
      return;
    }
  }
  scenarios.push({ scenario: scenario, pages: [{ text: row }] });
}

const buffer: ArrayBuffer = new ArrayBuffer(4);
const view: DataView = new DataView(buffer);

function pad8(value: string): string {
  let out: string = value;
  while (out.length < 8) out = "0" + out;
  return out;
}

function pad4(value: number): string {
  const digits: string = "0123456789abcdef";
  return "" + digits[(value >> 12) & 0xf] + digits[(value >> 8) & 0xf] +
    digits[(value >> 4) & 0xf] + digits[value & 0xf];
}

/** f32 原始位模式：8 位小写十六进制。 */
function f(value: number): string {
  view.setFloat32(0, value, false);
  return "h" + pad8(view.getUint32(0, false).toString(16));
}

function n(value: number): string {
  return value.toString();
}

function b(value: boolean): string {
  return value ? "1" : "0";
}

function c(value: number | null): string {
  if (value === null) return "-";
  return "x" + pad8((value >>> 0).toString(16));
}

/** 与 harness/Main.kt 的 esc() 逐字一致。 */
function esc(value: string): string {
  let out: string = "";
  for (let index: number = 0; index < value.length; index = index + 1) {
    const ch: string = value.charAt(index);
    const code: number = value.charCodeAt(index);
    if (ch === "\\") out = out + "\\\\";
    else if (ch === "|") out = out + "\\p";
    else if (ch === ";") out = out + "\\s";
    else if (ch === ",") out = out + "\\c";
    else if (code === 0x0a) out = out + "\\n";
    else if (code === 0x0d) out = out + "\\r";
    else if (code === 0x09) out = out + "\\t";
    else if (code < 0x20 || code === 0x7f) out = out + "\\u" + pad4(code);
    else out = out + ch;
  }
  return out;
}

function rect(r: ReaderRect): string {
  return f(r.left) + "," + f(r.top) + "," + f(r.right) + "," + f(r.bottom);
}

function underlineField(u: ReaderUnderline | null): string {
  if (u === null) return "-";
  return [n(u.mode), c(u.colorArgb), f(u.widthPx), f(u.offsetPx), esc(u.svgPath),
    f(u.dashOnPx), f(u.dashOffPx), f(u.waveAmplitudePx), f(u.waveLengthPx), f(u.doubleLineGapPx)].join(",");
}

function shadowField(s: ReaderTextShadow | null): string {
  if (s === null) return "-";
  return [c(s.colorArgb), f(s.radiusPx), f(s.dxPx), f(s.dyPx)].join(",");
}

function backgroundField(g: ReaderTextBackgroundImage | null): string {
  if (g === null) return "-";
  return [esc(g.source), n(g.fit), f(g.scale), f(g.ninePatchLeft), f(g.ninePatchRight),
    f(g.ninePatchTop), f(g.ninePatchBottom), f(g.lengthOffsetLeftPx), f(g.lengthOffsetRightPx),
    f(g.contentInsetLeftPx), f(g.contentInsetRightPx), f(g.contentInsetTopPx),
    f(g.contentInsetBottomPx), f(g.contentBandHeightPx)].join(",");
}

function styleField(s: ReaderTextStyle): string {
  return [c(s.colorArgb), f(s.fontSizePx), esc(s.fontPath), n(s.fontWeight), b(s.italic),
    c(s.backgroundArgb), c(s.borderColorArgb), f(s.borderWidthPx), f(s.borderRadiusPx),
    underlineField(s.underline), shadowField(s.shadow), backgroundField(s.backgroundImage),
    esc(s.fontFamily), b(s.linearText), b(s.strikeThrough), b(s.nativeUnderline),
    f(s.matchSpacingBeforePx), f(s.matchSpacingAfterPx), f(s.linePadTopPx), f(s.linePadBottomPx)].join(";");
}

function runField(u: ReaderEmphasisUnderline | null): string {
  if (u === null) return "-";
  return [c(u.colorArgb), f(u.widthPx), f(u.bottomOffsetPx)].join(",");
}

function elementRow(element: ReaderElement): string {
  if (element instanceof ReaderTextElement) {
    return [
      "T", rect(element.bounds), f(element.baselinePx), esc(element.value), styleField(element.style),
      b(element.selected), b(element.emphasized), b(false), b(false),
      runField(null), esc(element.link === null ? "-" : element.link),
      esc(element.markingId === null ? "-" : element.markingId),
      n(element.chapterPosition), n(element.paragraphIndex),
      f(element.backgroundFrameTopPx), f(element.backgroundFrameBottomPx),
      f(element.backgroundFrameLeftPx), f(element.backgroundFrameRightPx),
      b(element.continuesBackgroundRun),
    ].join("|");
  }
  if (element instanceof ReaderImageElement) {
    return [
      "I", rect(element.bounds), esc(element.source), esc(element.action === null ? "-" : element.action),
      n(element.chapterPosition), b(element.inline), rect(element.touchBounds),
    ].join("|");
  }
  if (element instanceof ReaderRoleCastElement) {
    return [
      "C", rect(element.bounds), esc(element.name), esc(element.voicePoolLabel),
      esc(element.avatarUri), b(element.assigned), b(element.voiceEffectMark),
      n(element.quoteOrdinal), esc(element.characterId), n(element.chapterPosition),
    ].join("|");
  }
  if (element instanceof ReaderBgmSceneElement) {
    return [
      "B", rect(element.bounds), n(element.paragraphIndex), esc(element.poolName),
      esc(element.trackName), n(element.chapterPosition),
    ].join("|");
  }
  if (element instanceof ReaderSpacerElement) {
    return [
      "S", rect(element.bounds), n(element.chapterPosition), n(element.paragraphIndex),
      n(element.semanticLength),
    ].join("|");
  }
  if (element instanceof ReaderParagraphMarkerElement) {
    return [
      "M", rect(element.bounds), c(element.colorArgb), f(element.strokeWidthPx),
      b(element.circular), esc(element.label === null ? "-" : element.label), f(element.textSizePx),
    ].join("|");
  }
  const rule: ReaderRuleElement = element as ReaderRuleElement;
  return [
    "U", rect(rule.bounds), c(rule.colorArgb), f(rule.widthPx), b(rule.dashed),
    f(rule.dashOnPx), f(rule.dashOffPx), b(rule.overlayStyledUnderline),
  ].join("|");
}

function emitPage(scenario: string, page: ReaderPage): void {
  rec(scenario, [
    "P", n(page.id.chapterIndex), n(page.id.pageIndex), n(page.widthPx), n(page.heightPx),
    f(page.contentTopPx), f(page.contentBottomPx), f(page.contentLeftPx), f(page.contentRightPx),
    f(page.scrollExtentPx), n(page.revision), n(page.layoutRevision),
    esc(page.chapterTitle), esc(page.text), n(page.elements.length),
  ].join("|"));
  for (const element of page.elements) rec(scenario, elementRow(element));
}

function run(scenario: string, blocks: Array<ReaderMeasuredBlock>, config: ReaderPaginationConfig): void {
  const pages: Array<ReaderPage> = paginateBlocks(blocks, config);
  for (const page of pages) emitPage(scenario, page);
}

// ---------------- 输入构造（与 Main.kt 逐字对应） ----------------

function textStyle(options: StyleOptions): ReaderTextStyle {
  return new ReaderTextStyle(options);
}

const baseStyle: ReaderTextStyle = textStyle({ colorArgb: 0xff333333, fontSizePx: 100 });

function glyph(
  value: string,
  widthPx: number,
  chapterPosition: number,
  style: ReaderTextStyle,
  link: string | null,
  markingId: string | null,
): ReaderMeasuredInlineItem {
  return new ReaderInlineText(value, widthPx, style, chapterPosition, link, markingId, null, null, 0);
}

function plainGlyph(value: string, widthPx: number, chapterPosition: number): ReaderMeasuredInlineItem {
  return glyph(value, widthPx, chapterPosition, baseStyle, null, null);
}

/** 一段 CJK 文本切成逐字 cluster（宽 100），chapterPosition 连续递增。 */
function cjkParagraph(
  text: string,
  startPosition: number,
  styleAt: ((index: number) => ReaderTextStyle) | null,
  linkAt: ((index: number) => string | null) | null,
  markingIdAt: ((index: number) => string | null) | null,
): Array<ReaderMeasuredInlineItem> {
  const items: Array<ReaderMeasuredInlineItem> = [];
  for (let index: number = 0; index < text.length; index = index + 1) {
    const ch: string = text.charAt(index);
    items.push(
      glyph(
        ch,
        100,
        startPosition + index,
        styleAt === null ? baseStyle : styleAt(index),
        linkAt === null ? null : linkAt(index),
        markingIdAt === null ? null : markingIdAt(index),
      ),
    );
  }
  return items;
}

function plainCjk(text: string, startPosition: number): Array<ReaderMeasuredInlineItem> {
  return cjkParagraph(text, startPosition, null, null, null);
}

/** 拉丁文本：字母 50、空格 30。 */
function latinParagraph(text: string, startPosition: number): Array<ReaderMeasuredInlineItem> {
  const items: Array<ReaderMeasuredInlineItem> = [];
  for (let index: number = 0; index < text.length; index = index + 1) {
    const ch: string = text.charAt(index);
    items.push(plainGlyph(ch, ch === " " ? 30 : 50, startPosition + index));
  }
  return items;
}

function inline(options: ParagraphOptions): ReaderMeasuredBlock {
  return new ReaderMeasuredInlineParagraph(options);
}

const BASE_CONFIG: ConfigOptions = {
  chapterIndex: 0,
  chapterTitle: "第一章 起始",
  viewportWidthPx: 800,
  viewportHeightPx: 1200,
  paddingLeftPx: 20,
  paddingTopPx: 40,
  paddingRightPx: 20,
  paddingBottomPx: 40,
  lineHeightPx: 120,
  baselineOffsetPx: 96,
  paragraphSpacingPx: 20,
};

function pick(value: number | undefined, fallback: number): number {
  return value === undefined ? fallback : value;
}

function cfg(overrides: ConfigOptions): ReaderPaginationConfig {
  return new ReaderPaginationConfig({
    chapterIndex: pick(overrides.chapterIndex, 0),
    chapterTitle: overrides.chapterTitle === undefined ? "第一章 起始" : overrides.chapterTitle,
    viewportWidthPx: pick(overrides.viewportWidthPx, 800),
    viewportHeightPx: pick(overrides.viewportHeightPx, 1200),
    paddingLeftPx: pick(overrides.paddingLeftPx, 20),
    paddingTopPx: pick(overrides.paddingTopPx, 40),
    paddingRightPx: pick(overrides.paddingRightPx, 20),
    paddingBottomPx: pick(overrides.paddingBottomPx, 40),
    lineHeightPx: pick(overrides.lineHeightPx, 120),
    baselineOffsetPx: pick(overrides.baselineOffsetPx, 96),
    paragraphSpacingPx: pick(overrides.paragraphSpacingPx, 20),
    letterSpacingPx: overrides.letterSpacingPx,
    revision: overrides.revision,
    titleTopSpacingPx: overrides.titleTopSpacingPx,
    titleBottomSpacingPx: overrides.titleBottomSpacingPx,
    titleParagraphSpacingPx: overrides.titleParagraphSpacingPx,
    titleSegmentSpacingPx: overrides.titleSegmentSpacingPx,
    titlePageCenterVertical: overrides.titlePageCenterVertical,
    columnCount: overrides.columnCount,
    lineSpacingMultiplier: overrides.lineSpacingMultiplier,
    continuousScroll: overrides.continuousScroll,
    singleImageStyle: overrides.singleImageStyle,
    chapterEndPaddingPx: overrides.chapterEndPaddingPx,
    textBottomJustify: overrides.textBottomJustify,
    pageUnderline: overrides.pageUnderline,
    inlineImagesPreserveScrollLine: overrides.inlineImagesPreserveScrollLine,
    emphasisUnderlineStyle: overrides.emphasisUnderlineStyle,
    castOptions: overrides.castOptions,
  });
}

function imageBlock(options: ImageBlockOptions): ReaderMeasuredBlock {
  return new ReaderMeasuredImageBlock(options);
}

function paragraph(items: Array<ReaderMeasuredInlineItem>): ParagraphOptions {
  return { items: items, lineHeightPx: 120, baselineOffsetPx: 96, baseTextSizePx: 100 };
}

// ---------------- 场景（与 Main.kt 的 main() 一一对应） ----------------

// s01 单页纯文本
const s01: ParagraphOptions = paragraph(plainCjk("中文断行核心", 0));
s01.indentCharacters = 2;
run("s01_single_page", [inline(s01)], cfg({}));

// s02 多页分页
let longText: string = "阅读器分页核心是产品的心脏它决定一页能放多少字与每行的基线位置";
longText = longText + longText + longText;
longText = longText.slice(0, 90);
run("s02_multi_page", [inline(paragraph(plainCjk(longText, 0)))], cfg({}));

// s03 两端对齐
const s03: ParagraphOptions = paragraph(latinParagraph("the quick brown fox jumps over the lazy dog", 0));
s03.alignment = ALIGN_JUSTIFY;
s03.justifyAtWordBoundaries = true;
run("s03_justify_words", [inline(s03)], cfg({}));

// s04 标题段
const s04a: ParagraphOptions = paragraph(plainCjk("卷一", 0));
s04a.emphasized = true;
const s04b: ParagraphOptions = paragraph(plainCjk("楔子", 2));
s04b.emphasized = true;
s04b.titleSpacingScale = 2;
run(
  "s04_title_segments",
  [inline(s04a), inline(s04b), inline(paragraph(plainCjk("正文从这里开始，标题底部间距已经加过。", 4)))],
  cfg({ titleTopSpacingPx: 30, titleBottomSpacingPx: 25, titleSegmentSpacingPx: 10 }),
);

// s05 独立图
run(
  "s05_images",
  [
    imageBlock({
      source: "cover.png",
      intrinsicWidthPx: 400,
      intrinsicHeightPx: 300,
      chapterPosition: 0,
      horizontalAlignment: ALIGN_START,
      scaleMode: SCALE_CONTAIN,
    }),
    imageBlock({
      source: "wide.png",
      intrinsicWidthPx: 400,
      intrinsicHeightPx: 300,
      chapterPosition: 1,
      horizontalAlignment: ALIGN_END,
      scaleMode: SCALE_FIT_WIDTH,
    }),
    imageBlock({
      source: "page.png",
      intrinsicWidthPx: 400,
      intrinsicHeightPx: 300,
      chapterPosition: 2,
      scaleMode: SCALE_FIT_PAGE,
      pageBreakBefore: true,
      pageBreakAfter: true,
    }),
    imageBlock({
      source: "tail.png",
      intrinsicWidthPx: 900,
      intrinsicHeightPx: 1200,
      chapterPosition: 3,
      scaleMode: SCALE_FIT_PAGE,
    }),
  ],
  cfg({ chapterIndex: 2, chapterTitle: "第二章 图版" }),
);

// s06 行内项
const castProfiles: Map<string, ReaderCastProfile> = new Map<string, ReaderCastProfile>();
castProfiles.set("林夕", new ReaderCastProfile("cast-1", "avatar/linxi.png"));
const s06Items: Array<ReaderMeasuredInlineItem> = [
  plainGlyph("“", 100, 0),
  new ReaderInlineRoleCast(240, 64, 1, "<<林夕>>", "林夕", "默认", 1, true),
  new ReaderInlineBgmScene(180, 52, 2, 0, "雨夜", "钢琴"),
  plainGlyph("走吧", 200, 3),
  new ReaderInlineImage("inline.png", 120, 90, 4, "open"),
  plainGlyph("”", 100, 5),
];
run(
  "s06_inline_items",
  [inline(paragraph(s06Items))],
  cfg({ chapterIndex: 1, chapterTitle: "第一章 对话", castOptions: new ReaderCastOptions(true, castProfiles) }),
);

// s07 空行 / 分隔线 / 段首装饰
const s07a: ParagraphOptions = paragraph(plainCjk("引用段落。", 0));
s07a.decorations = [
  new ReaderParagraphDecoration(DECORATION_QUOTE, 0xff0088ff, 8, 4, null),
  new ReaderParagraphDecoration(DECORATION_BULLET, null, 6, 10, null),
];
const s07b: ParagraphOptions = paragraph(plainCjk("列表段落。", 8));
s07b.decorations = [new ReaderParagraphDecoration(DECORATION_BULLET, 0xffcc0000, 6, 10, "•")];
run(
  "s07_blank_rule_decoration",
  [
    inline(s07a),
    new ReaderMeasuredBlankLine(6, 120, 1.25, true),
    new ReaderMeasuredRule(0xff888888, 2, 8, false, 7, true),
    inline(s07b),
    new ReaderMeasuredRule(0xff444444, 1, 4, true, null, true),
  ],
  cfg({ chapterIndex: 3, chapterTitle: "第三章 装饰" }),
);

// s08 双栏 + 页下划线
run(
  "s08_two_columns",
  [
    inline(paragraph(plainCjk("左栏第一段。", 0))),
    new ReaderMeasuredPageBreak(),
    inline(paragraph(plainCjk("右栏第一段。", 6))),
    new ReaderMeasuredPageBreak(),
    inline(paragraph(plainCjk("第二页左栏。", 12))),
  ],
  cfg({
    chapterIndex: 4,
    chapterTitle: "第四章 双栏",
    columnCount: 2,
    pageUnderline: new ReaderPageUnderline(0xff2266aa, 2, 4, true, false, 6, 6),
  }),
);

// s09 连续滚动
run(
  "s09_continuous_scroll",
  [
    inline(paragraph(plainCjk("连续滚动第一段，行数偏多好让底部对齐有剩余空间。", 0))),
    inline(paragraph(plainCjk("第二段继续推进游标，段落间距计入页高。", 24))),
  ],
  cfg({
    chapterIndex: 5,
    chapterTitle: "第五章 滚动",
    continuousScroll: true,
    textBottomJustify: true,
    chapterEndPaddingPx: 52,
    paragraphSpacingPx: 24,
  }),
);

// s10 逐字富文本
const richStyleAt = (index: number): ReaderTextStyle => {
  if (index === 0) {
    return textStyle({
      colorArgb: 0xffaa0000,
      fontSizePx: 100,
      matchSpacingBeforePx: 6,
      matchSpacingAfterPx: 4,
      linePadTopPx: 8,
      linePadBottomPx: 12,
    });
  }
  if (index === 3) {
    return textStyle({
      colorArgb: 0xffaa0000,
      fontSizePx: 100,
      backgroundArgb: 0x2200ff00,
      underline: new ReaderUnderline(1, 0xff00aa00, 2, 3, "", 9, 4, 3, 12, 3),
    });
  }
  if (index === 5) {
    return textStyle({
      colorArgb: 0xff0000aa,
      fontSizePx: 80,
      shadow: new ReaderTextShadow(0x44000000, 2, 1, 1),
      strikeThrough: true,
      nativeUnderline: true,
    });
  }
  if (index === 7) {
    return textStyle({
      colorArgb: 0xff005577,
      fontSizePx: 100,
      backgroundImage: new ReaderTextBackgroundImage({
        source: "bubble.9.png",
        fit: 3,
        scale: 1,
        ninePatchLeft: 0.2,
        ninePatchRight: 0.2,
        ninePatchTop: 0.25,
        ninePatchBottom: 0.25,
        contentInsetLeftPx: 6,
        contentInsetRightPx: 6,
        contentInsetTopPx: 10,
        contentInsetBottomPx: 10,
        contentBandHeightPx: 40,
      }),
    });
  }
  return baseStyle;
};
const richLinkAt = (index: number): string | null => (index === 7 ? "note:1" : null);
const richMarkingAt = (index: number): string | null => (index === 7 ? "mark-1" : null);
run(
  "s10_rich_style",
  [inline(paragraph(cjkParagraph("命中字距与行距都要进 golden。", 0, richStyleAt, richLinkAt, richMarkingAt)))],
  cfg({ chapterIndex: 6, chapterTitle: "第六章 富文本", emphasisUnderlineStyle: new ReaderEmphasisUnderline(0xff00cc00, 2, 3) }),
);

// s11 竖排居中标题页
const s11: ParagraphOptions = paragraph(plainCjk("卷名", 0));
s11.emphasized = true;
s11.alignment = ALIGN_CENTER;
run("s11_title_page_center", [inline(s11)], cfg({ chapterIndex: 7, chapterTitle: "卷名", titlePageCenterVertical: true }));

process.stdout.write(JSON.stringify(scenarios));
process.stdout.write("\n");
