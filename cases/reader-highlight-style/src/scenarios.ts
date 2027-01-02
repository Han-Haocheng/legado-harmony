// cases/reader-highlight-style/src/scenarios.ts —— #792 / 784-a 产品 .ets 重放（与 harness/Main.kt 逐场景同构）。
// 被测逻辑 = .tmp/tree 下的产品 ReaderHighlightStyleMapper / ReaderPageUnderlineFactory /
// ReadStyleHighlightProducer / ReaderCharacterStyleResolver / run 函数真身；
// 额外行为断言（不进 golden）：producer 经 HighlightRuleRepository.loadEnabled 的接线、
// ReadBookConfig 口径换算、run 非空。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const BASE = join(TREE, 'entry/src/main/ets');

const StyleMapperMod = await import(pathToFileURL(join(BASE, 'feature/reader/core/style/ReaderHighlightStyleMapper.ts')).href);
const StyleMod = await import(pathToFileURL(join(BASE, 'feature/reader/core/style/ReaderCharacterStyle.ts')).href);
const PageMod = await import(pathToFileURL(join(BASE, 'feature/reader/core/model/ReaderPage.ts')).href);
const TbgMod = await import(pathToFileURL(join(BASE, 'feature/reader/core/model/ReaderTextBackgroundRun.ts')).href);
const UlMod = await import(pathToFileURL(join(BASE, 'feature/reader/core/model/ReaderUnderlineRun.ts')).href);
const BgBoundsMod = await import(pathToFileURL(join(BASE, 'feature/reader/core/style/ReaderBackgroundBounds.ts')).href);
const ProducerMod = await import(pathToFileURL(join(BASE, 'data/repository/ReadStyleHighlightProducer.ts')).href);

const StyleMapper = StyleMapperMod.ReaderHighlightStyleMapper;
const Metrics = StyleMapperMod.ReaderHighlightStyleMetrics;
const ReaderCharacterStyle = StyleMod.ReaderCharacterStyle;
const ReaderCharacterStyleResolver = StyleMod.ReaderCharacterStyleResolver;
const ReaderStyleTarget = StyleMod.ReaderStyleTarget;
const { ReaderPage, ReaderPageId, ReaderRect, ReaderElementText, ReaderTextBackgroundImage, ReaderTextStyle, ReaderTextShadow, ReaderUnderline, frameBottomPx, frameLeftPx, frameRightPx, frameTopPx } = PageMod;
const { textBackgroundRuns } = TbgMod;
const { underlineRuns } = UlMod;
const { mergeBackgroundBounds } = BgBoundsMod;

const DENSITY = 2.5;
const SCALED_DENSITY = 3;
const FALLBACK_TEXT_COLOR = 0xFF112233 | 0;
const metrics = new Metrics({ densityPx: DENSITY, scaledDensityPx: SCALED_DENSITY, fallbackTextColorArgb: FALLBACK_TEXT_COLOR });

// 平台背景图端口 test double：与 manual-extractions.json 的 ReaderTextBackgroundLoader stub 同值。
const BACKGROUND_PORT = {
  dimensions(source: string) {
    if (source === 'bg/auto.9.png') return { widthPx: 66, heightPx: 26 };
    if (source === 'bg/manual9.png') return { widthPx: 20, heightPx: 10 };
    if (source === 'bg/manual.png') return { widthPx: 80, heightPx: 40 };
    return { widthPx: 0, heightPx: 0 };
  },
  nineSliceFractions(source: string) {
    if (source === 'bg/auto.9.png') return { left: 0.25, right: 0.25, top: 0.5, bottom: 0.25 };
    return null;
  },
};

type Scenario = { scenario: string; pages: { text: string }[] };
const scenarios: Scenario[] = [];

function rec(name: string, text: string): void {
  let box: Scenario | undefined = undefined;
  for (const item of scenarios) {
    if (item.scenario === name) box = item;
  }
  if (box === undefined) {
    box = { scenario: name, pages: [] };
    scenarios.push(box);
  }
  box.pages.push({ text: text });
}

function pad8(v: string): string { return v.length >= 8 ? v : '0'.repeat(8 - v.length) + v; }
function f(v: number): string { return v.toFixed(3); }
function c(v: number | null): string { return v === null ? '-' : 'x' + pad8((v >>> 0).toString(16).toUpperCase()); }
function n(v: number | null): string { return v === null ? '-' : String(v); }
function b(v: boolean | null): string { return v === null ? '-' : (v ? '1' : '0'); }
function esc(value: string): string {
  let out = '';
  for (const ch of value) {
    if (ch === '\\') out += '\\\\';
    else if (ch === '|') out += '\\p';
    else if (ch === ';') out += '\\s';
    else if (ch === ',') out += '\\c';
    else if (ch === '\n') out += '\\n';
    else if (ch === '\r') out += '\\r';
    else if (ch === '\t') out += '\\t';
    else out += ch;
  }
  return out;
}
function str(v: string | null | undefined): string { return v === null || v === undefined ? '-' : esc(v); }
function rect(r: any): string { return f(r.left) + ',' + f(r.top) + ',' + f(r.right) + ',' + f(r.bottom); }

function underlineDump(u: any): string {
  if (u === null || u === undefined) return '-';
  return [n(u.mode), c(u.colorArgb), f(u.widthPx), f(u.offsetPx), esc(u.svgPath), f(u.dashOnPx), f(u.dashOffPx),
    f(u.waveAmplitudePx), f(u.waveLengthPx), f(u.doubleLineGapPx)].join(',');
}
function imageDump(img: any): string {
  if (img === null || img === undefined) return '-';
  return [esc(img.source), n(img.fit), f(img.scale), f(img.ninePatchLeft), f(img.ninePatchRight),
    f(img.ninePatchTop), f(img.ninePatchBottom), f(img.lengthOffsetLeftPx), f(img.lengthOffsetRightPx),
    f(img.contentInsetLeftPx), f(img.contentInsetRightPx), f(img.contentInsetTopPx), f(img.contentInsetBottomPx),
    f(img.contentBandHeightPx)].join(',');
}
function shadowDump(s: any): string {
  if (s === null || s === undefined) return '-';
  return [c(s.colorArgb), f(s.radiusPx), f(s.dxPx), f(s.dyPx)].join(',');
}
function charStyleDump(style: any): string {
  if (style === null || style === undefined) return '-';
  return [c(style.colorArgb), c(style.backgroundArgb), c(style.borderColorArgb), f(style.borderWidthPx),
    f(style.borderRadiusPx), underlineDump(style.underline), str(style.fontPath), n(style.fontWeight),
    b(style.italic), f(style.fontSizeOffsetPx), str(style.markingId), imageDump(style.backgroundImage),
    f(style.matchSpacingBeforePx), f(style.matchSpacingAfterPx), f(style.linePadTopPx), f(style.linePadBottomPx)].join('|');
}
function textStyleDump(style: any): string {
  return [c(style.colorArgb), f(style.fontSizePx), str(style.fontPath), n(style.fontWeight), b(style.italic),
    c(style.backgroundArgb), c(style.borderColorArgb), f(style.borderWidthPx), f(style.borderRadiusPx),
    underlineDump(style.underline), shadowDump(style.shadow), imageDump(style.backgroundImage),
    esc(style.fontFamily), b(style.linearText), b(style.strikeThrough), b(style.nativeUnderline),
    f(style.matchSpacingBeforePx), f(style.matchSpacingAfterPx), f(style.linePadTopPx), f(style.linePadBottomPx)].join('|');
}
function rangeDump(r: any): string {
  return String(r.start) + '-' + String(r.endExclusive) + '|' + r.target + '|' + String(r.priority) + '|' + charStyleDump(r.style);
}

type RuleOverrides = Record<string, any>;
function rule(pattern: string, overrides: RuleOverrides = {}): any {
  const base: any = {
    id: '', name: '', pattern: pattern, sampleText: '', targetScope: 0, enabled: true, position: 0,
    textColor: null, bgColor: null, underlineMode: 0, underlineColor: null, underlineWidth: 1, underlineOffset: 2,
    underlineSvgPath: null, bgImage: null, bgImageFit: 0, bgImageScale: 1, configName: null, fontPath: null,
    fontWeight: 400, isItalic: false, fontSizeOffset: 0, npLeft: 0.1, npRight: 0.1, npTop: 0.1, npBottom: 0.1,
    manualNineSlice: true, letterSpacingBefore: 0, letterSpacingAfter: 0, lineSpacingTop: 0, lineSpacingBottom: 0,
    bgLengthOffsetLeft: 0, bgLengthOffsetRight: 0, borderColor: null, borderWidth: 1, borderRadius: 4,
  };
  for (const key of Object.keys(overrides)) base[key] = overrides[key];
  return base;
}

// s1_rule_style
const rBasic = rule('甲', { textColor: 0xFF112233 | 0, bgColor: 0xFF445566 | 0, borderColor: 0xFF778899 | 0, borderWidth: 1, borderRadius: 4, underlineMode: 1 });
const rUnderlineColor = rule('乙', { textColor: null, underlineMode: 2, underlineColor: 0xFFAA0000 | 0, underlineWidth: 4, underlineOffset: 0, underlineSvgPath: 'M0 0 L10 10' });
const rUnderlineTextFallback = rule('丙', { textColor: 0xFF010203 | 0, underlineMode: 3 });
const rUnderlineConfigFallback = rule('丁', { textColor: null, underlineColor: null, underlineMode: 4, underlineWidth: 1.5, underlineOffset: 2.5, underlineSvgPath: '' });
const rFonts = rule('戊', { fontPath: 'fonts/custom.ttf', fontWeight: 700, isItalic: true, fontSizeOffset: 3, letterSpacingBefore: 2, letterSpacingAfter: -1, lineSpacingTop: 2, lineSpacingBottom: 4, borderColor: null, borderWidth: 2, borderRadius: 6 });
const rBgManual = rule('己', { bgImage: 'bg/manual.png', bgImageFit: 1, bgImageScale: 1.5, manualNineSlice: true, npLeft: 0.2, npRight: 0.3, npTop: 0.4, npBottom: 0.5, bgLengthOffsetLeft: -1.5, bgLengthOffsetRight: 2.5 });
const rBgAuto = rule('庚', { bgImage: 'bg/auto.9.png', bgImageFit: 3, bgImageScale: 1, manualNineSlice: false, npLeft: 0.9, npRight: 0.9, npTop: 0.9, npBottom: 0.9 });
const rBgManual9 = rule('辛', { bgImage: 'bg/manual9.png', bgImageFit: 3, bgImageScale: 2, manualNineSlice: true, npLeft: 0.25, npRight: 0.25, npTop: 0.5, npBottom: 0.25 });
const rMisc = rule('壬', { textColor: null, bgColor: null, underlineMode: 0, bgImage: '   ', fontPath: null, fontWeight: 400, isItalic: false, borderColor: null, borderWidth: 5, borderRadius: 6, letterSpacingBefore: -1, letterSpacingAfter: -2, lineSpacingTop: -1, lineSpacingBottom: -2 });
const rulesS1: [string, any][] = [
  ['basic', rBasic], ['underlineColor', rUnderlineColor], ['underlineTextFallback', rUnderlineTextFallback],
  ['underlineConfigFallback', rUnderlineConfigFallback], ['fonts', rFonts], ['bgManual', rBgManual],
  ['bgAuto', rBgAuto], ['bgManual9', rBgManual9], ['misc', rMisc],
];
for (const [name, r] of rulesS1) {
  rec('s1_rule_style', name + '=' + charStyleDump(StyleMapper.styleOf(r, metrics, BACKGROUND_PORT)));
}

// s1b_literal_ranges
const rLiteral = rule('甲', { textColor: 0xFF010101 | 0, bgColor: 0xFF020202 | 0, underlineMode: 1, underlineColor: 0xFF030303 | 0, letterSpacingBefore: 2, letterSpacingAfter: 1, lineSpacingTop: 1, lineSpacingBottom: 2 });
const literalRange = StyleMapper.rangesForLiteralRange(rLiteral, 2, 5, ReaderStyleTarget.BODY, 7, metrics, BACKGROUND_PORT);
rec('s1b_literal_ranges', 'single=' + String(StyleMapper.rangesForLiteralRange(rLiteral, 4, 6, ReaderStyleTarget.BODY, 8, metrics, BACKGROUND_PORT).length));
rec('s1b_literal_ranges', 'empty=' + String(StyleMapper.rangesForLiteralRange(rLiteral, 3, 3, ReaderStyleTarget.BODY, 9, metrics, BACKGROUND_PORT).length));
literalRange.forEach((r: any, i: number) => rec('s1b_literal_ranges', 'r' + i + '=' + rangeDump(r)));

// s2_map_ranges_compile
const titleText = '序章 张三';
const bodyText = '张三：我是李四。他惊了！他从没想过会在这里碰上老同学。';
const rulesS2: any[] = [
  rule('张', { textColor: 0xFF000009 | 0, enabled: false }),
  rule('张三', { targetScope: 0, textColor: 0xFF000001 | 0, bgColor: 0xFF000002 | 0, underlineMode: 1, underlineColor: 0xFF000003 | 0, letterSpacingBefore: 2, letterSpacingAfter: 1, lineSpacingTop: 1, lineSpacingBottom: 2 }),
  rule('李四', { targetScope: 2, textColor: 0xFF000004 | 0, bgColor: 0xFF000005 | 0, bgImage: 'bg/auto.9.png', bgImageFit: 3, bgImageScale: 1, manualNineSlice: false }),
  rule('序章', { targetScope: 1, bgColor: 0xFF000006 | 0, fontWeight: 700 }),
  rule('(', { targetScope: 0, textColor: 0xFF00000A | 0 }),
  rule('老同学', { targetScope: 0, textColor: 0xFF000007 | 0, underlineMode: 2, underlineWidth: 2 }),
  rule('同学', { targetScope: 0, textColor: 0xFF000008 | 0 }),
  rule('z*', { targetScope: 2, textColor: 0xFF00000B | 0 }),
];
const rangesS2 = StyleMapper.mapRules(titleText, bodyText, rulesS2, metrics, BACKGROUND_PORT);
rec('s2_map_ranges_compile', 'ranges=' + String(rangesS2.length));
rangesS2.forEach((r: any, i: number) => rec('s2_map_ranges_compile', 'r' + i + '=' + rangeDump(r)));
const compiledS2 = ReaderCharacterStyleResolver.compile(rangesS2);
for (let pos = 0; pos < bodyText.length; pos++) {
  rec('s2_map_ranges_compile', 'b:' + pos + '=' + charStyleDump(compiledS2.resolve(pos, false)));
}
for (let pos = 0; pos < titleText.length; pos++) {
  rec('s2_map_ranges_compile', 't:' + pos + '=' + charStyleDump(compiledS2.resolve(pos, true)));
}
rec('s2_map_ranges_compile', 'bEnd=' + charStyleDump(compiledS2.resolve(bodyText.length, false)));
rec('s2_map_ranges_compile', 'tEnd=' + charStyleDump(compiledS2.resolve(titleText.length, true)));

// s3_merge_text_style
const baseStyle = new ReaderTextStyle({
  colorArgb: 0xFF101010 | 0, fontSizePx: 20, fontPath: 'base.ttf', fontWeight: 500, italic: true,
  backgroundArgb: 0xFFABABAB | 0, borderColorArgb: 0xFFCDCDCD | 0, borderWidthPx: 2, borderRadiusPx: 3,
  underline: new ReaderUnderline({ mode: 1, colorArgb: 0xFFEEEEEE | 0, widthPx: 2, offsetPx: 3, svgPath: 'base' }),
  shadow: new ReaderTextShadow({ colorArgb: 0xFF121212 | 0, radiusPx: 1, dxPx: 2, dyPx: 3 }),
  backgroundImage: new ReaderTextBackgroundImage({ source: 'base.png', fit: 0, scale: 1, ninePatchLeft: 0.1, ninePatchRight: 0.1, ninePatchTop: 0.1, ninePatchBottom: 0.1 }),
  fontFamily: 'serif', linearText: true, strikeThrough: true, nativeUnderline: false,
  matchSpacingBeforePx: 1, matchSpacingAfterPx: 2, linePadTopPx: 3, linePadBottomPx: 4,
});
const cEmpty = new ReaderCharacterStyle({});
const cPartial = new ReaderCharacterStyle({
  colorArgb: 0xFF000001 | 0, backgroundArgb: 0xFF000002 | 0, borderColorArgb: null, underline: null,
  fontPath: null, fontWeight: 700, italic: false, fontSizeOffsetPx: 5,
  backgroundImage: new ReaderTextBackgroundImage({ source: 'overlay.png', fit: 3, scale: 1, ninePatchLeft: 0.2, ninePatchRight: 0.2, ninePatchTop: 0.2, ninePatchBottom: 0.2 }),
  matchSpacingBeforePx: 4, matchSpacingAfterPx: 0, linePadTopPx: 0, linePadBottomPx: 6,
});
const cBorder = new ReaderCharacterStyle({
  colorArgb: null, backgroundArgb: null, borderColorArgb: 0xFF000003 | 0, borderWidthPx: 1.5, borderRadiusPx: 7,
  underline: new ReaderUnderline({ mode: 2, colorArgb: 0xFF000004 | 0, widthPx: 4, offsetPx: 1 }),
  fontPath: 'override.ttf', fontSizeOffsetPx: -50,
});
rec('s3_merge_text_style', 'null=' + textStyleDump(StyleMapper.mergeCharacterStyle(baseStyle, null)));
rec('s3_merge_text_style', 'empty=' + textStyleDump(StyleMapper.mergeCharacterStyle(baseStyle, cEmpty)));
rec('s3_merge_text_style', 'partial=' + textStyleDump(StyleMapper.mergeCharacterStyle(baseStyle, cPartial)));
rec('s3_merge_text_style', 'border=' + textStyleDump(StyleMapper.mergeCharacterStyle(baseStyle, cBorder)));

// s4_runs_non_empty
const bodyRuns = '甲乙丙丁戊己庚';
const rulesS4: any[] = [
  rule('甲乙丙', { targetScope: 2, bgImage: 'bg/auto.9.png', bgImageFit: 3, bgImageScale: 1, manualNineSlice: false, lineSpacingTop: 1, lineSpacingBottom: 2, letterSpacingBefore: 1.5, letterSpacingAfter: 2, textColor: 0xFF000001 | 0 }),
  rule('丁戊', { targetScope: 2, bgColor: 0xFF223344 | 0, borderColor: 0xFF556677 | 0, borderWidth: 1, borderRadius: 4, textColor: 0xFF000002 | 0 }),
  rule('己庚', { targetScope: 2, underlineMode: 1, underlineColor: 0xFF8899AA | 0, underlineWidth: 1, underlineOffset: 2, textColor: 0xFF000003 | 0 }),
];
const compiledS4 = ReaderCharacterStyleResolver.compile(StyleMapper.mapRules('', bodyRuns, rulesS4, metrics, BACKGROUND_PORT));
const baseRuns = new ReaderTextStyle({ colorArgb: 0xFF111111 | 0, fontSizePx: 20 });
const elements: any[] = [];
let previousImage: any = null;
for (let i = 0; i < bodyRuns.length; i++) {
  const style = StyleMapper.mergeCharacterStyle(baseRuns, compiledS4.resolve(i, false));
  const image = style.backgroundImage;
  const bounds = new ReaderRect(i * 10, 100, (i + 1) * 10, 120);
  elements.push(new ReaderElementText({
    bounds: bounds,
    baselinePx: 116,
    value: bodyRuns.charAt(i),
    style: style,
    selected: false,
    emphasized: false,
    chapterPosition: i,
    paragraphIndex: 0,
    backgroundFrameTopPx: image !== null ? frameTopPx(image, 20) : 0,
    backgroundFrameBottomPx: image !== null ? frameBottomPx(image, 20) : 0,
    backgroundFrameLeftPx: image !== null ? frameLeftPx(image, 20) : 0,
    backgroundFrameRightPx: image !== null ? frameRightPx(image, 20) : 0,
    continuesBackgroundRun: image !== null && i > 0 && previousImage !== null && previousImage.equals(image),
  }));
  previousImage = image;
}
const page = new ReaderPage({
  id: new ReaderPageId(0, 0), chapterTitle: '标题', text: bodyRuns, widthPx: 400, heightPx: 800,
  contentTopPx: 80, contentBottomPx: 720, elements: elements, revision: 1,
});
const tbg = textBackgroundRuns(page);
const textElements = elements.filter((e: any) => e.kind === 'Text');
const bands = mergeBackgroundBounds(textElements);
const uls = underlineRuns(page);
rec('s4_runs_non_empty', 'counts=' + String(tbg.length) + '/' + String(bands.length) + '/' + String(uls.length));
tbg.forEach((run: any) => rec('s4_runs_non_empty', 'tbg=' + rect(run.bounds) + '|' + rect(run.contentBounds) + '|' + imageDump(run.image)));
bands.forEach((band: any) => rec('s4_runs_non_empty', 'band=' + c(band.fillColorArgb) + '|' + rect(band.bounds) + '|' + c(band.borderColorArgb) + '|' + f(band.borderWidthPx) + '|' + f(band.borderRadiusPx)));
uls.forEach((run: any) => rec('s4_runs_non_empty', 'ul=' + rect(run.bounds) + '|' + underlineDump(run.underline)));

// s5_page_underline_config
type PageCfg = { name: string; underline: boolean; underlineHeight: number; underlinePadding: number; underlineExtend: boolean; dottedLine: boolean; dottedBase: number; dottedRatio: number; isEInkMode: boolean; isNightTheme: boolean; dayColor: string; nightColor: string; isImageBook: boolean };
const cfgs: PageCfg[] = [
  { name: 'c1', underline: true, underlineHeight: 1, underlinePadding: 10, underlineExtend: false, dottedLine: false, dottedBase: 6, dottedRatio: 6, isEInkMode: false, isNightTheme: false, dayColor: '#FF112233', nightColor: '#FF445566', isImageBook: false },
  { name: 'c2', underline: true, underlineHeight: 3, underlinePadding: 11, underlineExtend: true, dottedLine: true, dottedBase: 8.5, dottedRatio: 4.5, isEInkMode: false, isNightTheme: true, dayColor: '#FF112233', nightColor: '#FF445566', isImageBook: false },
  { name: 'c3', underline: true, underlineHeight: 2, underlinePadding: 20, underlineExtend: false, dottedLine: true, dottedBase: 6, dottedRatio: 6, isEInkMode: true, isNightTheme: false, dayColor: '#FF112233', nightColor: '#FF445566', isImageBook: false },
  { name: 'c4', underline: false, underlineHeight: 1, underlinePadding: 10, underlineExtend: false, dottedLine: false, dottedBase: 6, dottedRatio: 6, isEInkMode: false, isNightTheme: false, dayColor: '#FF112233', nightColor: '#FF445566', isImageBook: false },
  { name: 'c5', underline: true, underlineHeight: 1, underlinePadding: 10, underlineExtend: false, dottedLine: false, dottedBase: 6, dottedRatio: 6, isEInkMode: false, isNightTheme: false, dayColor: '#FF112233', nightColor: '#FF445566', isImageBook: true },
  { name: 'c6', underline: true, underlineHeight: 1, underlinePadding: 10, underlineExtend: false, dottedLine: true, dottedBase: 6, dottedRatio: 6, isEInkMode: false, isNightTheme: true, dayColor: '#FF112233', nightColor: '#FFAABBCC', isImageBook: false },
];
for (const cfg of cfgs) {
  const config: any = {
    underline: cfg.underline, underlineHeight: cfg.underlineHeight, underlinePadding: cfg.underlinePadding,
    underlineExtend: cfg.underlineExtend, dottedLine: cfg.dottedLine, dottedBase: cfg.dottedBase, dottedRatio: cfg.dottedRatio,
    underlineColor: cfg.dayColor, underlineColorNight: cfg.nightColor,
    textColor: '#FF3E3D3B', textColorNight: '#FFADADAD', textColorEInk: '#FF000000',
  };
  const u = ProducerMod.ReadStyleHighlightProducer.pageUnderlineFromConfig(config, DENSITY, cfg.isEInkMode, cfg.isNightTheme, cfg.isImageBook);
  const row = u === null ? '-' : [c(u.colorArgb), f(u.widthPx), f(u.offsetPx), b(u.extendToColumn), b(u.dashed), f(u.dashOnPx), f(u.dashOffPx)].join('|');
  rec('s5_page_underline_config', cfg.name + '=' + row);
}

// 额外行为断言（不进 golden）：仓库 loadEnabled 接线、ReadBookConfig 口径、buildRuns 非空。
async function checkProducerWiring(): Promise<void> {
  const rules: any[] = [rule('甲乙', { targetScope: 2, bgColor: 0xFF334455 | 0, underlineMode: 1, underlineColor: 0xFF667788 | 0 })];
  let loadedName = '';
  const fakeRepo = { loadEnabled: async (configName: string) => { loadedName = configName; return rules; } };
  const producer = new ProducerMod.ReadStyleHighlightProducer(fakeRepo);
  const config: any = {
    textColor: '#FF102030', textColorNight: '#FF405060', textColorEInk: '#FF000000',
    underline: true, underlineHeight: 2, underlinePadding: 15, underlineExtend: true,
    dottedLine: true, dottedBase: 7, dottedRatio: 3,
    underlineColor: '#FF112233', underlineColorNight: '#FF445566',
  };
  const m = ProducerMod.ReadStyleHighlightProducer.metricsFromConfig(config, DENSITY, SCALED_DENSITY, false, false);
  if (m.densityPx !== DENSITY || m.scaledDensityPx !== SCALED_DENSITY) throw new Error('metrics density mismatch');
  if (m.fallbackTextColorArgb !== (0xFF102030 | 0)) throw new Error('metrics fallback day mismatch');
  const mNight = ProducerMod.ReadStyleHighlightProducer.metricsFromConfig(config, DENSITY, SCALED_DENSITY, false, true);
  if (mNight.fallbackTextColorArgb !== (0xFF405060 | 0)) throw new Error('metrics fallback night mismatch');
  const mEink = ProducerMod.ReadStyleHighlightProducer.metricsFromConfig(config, DENSITY, SCALED_DENSITY, true, false);
  if (mEink.fallbackTextColorArgb !== (0xFF000000 | 0)) throw new Error('metrics fallback eink mismatch');
  const produced = await producer.produce('', '甲乙丙', 'styleName', m, null);
  if (loadedName !== 'styleName') throw new Error('loadEnabled configName not forwarded: ' + loadedName);
  if (produced.rules.length !== 1 || produced.ranges.length < 1) throw new Error('produce returned empty ranges');
  if (produced.compiled.resolve(0, false) === null) throw new Error('compiled.resolve(0) is null');
  if (produced.compiled.resolve(2, false) !== null) throw new Error('compiled.resolve(2) should be null');
  const runs = ProducerMod.ReadStyleHighlightProducer.pageRuns(page);
  if (runs.textBackgroundRuns.length === 0 || runs.backgroundBands.length === 0 || runs.underlineRuns.length === 0) {
    throw new Error('pageRuns expected all three non-empty');
  }
  const u = ProducerMod.ReadStyleHighlightProducer.pageUnderlineFromConfig(config, DENSITY, false, false, false);
  if (u === null || u.widthPx !== 2 || u.offsetPx !== 12 || !u.extendToColumn || !u.dashed || u.dashOnPx !== 7 || u.dashOffPx !== 3) {
    throw new Error('pageUnderlineFromConfig mismatch');
  }
}
await checkProducerWiring();

if (tbg.length === 0 || bands.length === 0 || uls.length === 0) {
  throw new Error('s4 runs must be non-empty');
}

const target = join(REPO, 'out', 'case', 'reader-highlight-style', 'actual.json');
mkdirSync(dirname(target), { recursive: true });
writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
process.stdout.write(JSON.stringify({
  ok: true,
  scenarios: scenarios.length,
  pages: scenarios.reduce((n: number, s: Scenario): number => n + s.pages.length, 0),
  runs: { textBackgroundRuns: tbg.length, backgroundBands: bands.length, underlineRuns: uls.length },
  target,
}) + '\n');
