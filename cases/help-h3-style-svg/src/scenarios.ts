// cases/help-h3-style-svg/src/scenarios.ts —— 重放（help 批 H3：ReadStyleResolver + PackageSvgResourceResolver）
// 驱动逻辑与 harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts。
import * as nodefs from 'node:fs';
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');
const ROOT = resolve(CASE_DIR, '.tmp/root');

const MOD = await import(join(ETS, 'help/config/ReadStyleResolver.ts'));
const CFG = await import(join(ETS, 'help/config/ReadBookConfig.ts'));
const RS = await import(join(ETS, 'model/ReadSessionState.ts'));
const SVG = await import(join(ETS, 'help/config/PackageSvgResourceResolver.ts'));
const PR = await import(join(ETS, 'help/config/PackageResource.ts'));
const ReadStyleResolver = MOD.ReadStyleResolver;
const resolveReadStyleMode = MOD.resolveReadStyleMode;
const ReadBookConfig = CFG.ReadBookConfig;
const ReadSessionState = RS.ReadSessionState;
const PackageSvgResourceResolver = SVG.PackageSvgResourceResolver;
const SvgTypeface = SVG.SvgTypeface;
const PackageResource = PR.PackageResource;

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];
const current = new Map<string, string[]>();
function rec(name: string, text: string): void {
  const rows = current.get(name);
  if (rows === undefined) { current.set(name, [text]); } else { rows.push(text); }
}
function flush(): void {
  current.forEach((rows: string[], name: string): void => {
    scenarios.push({ scenario: name, pages: rows.map((text: string): { text: string } => ({ text })) });
  });
  current.clear();
}
function setMode(mode: string, night: boolean, appTheme: string, override: boolean | null): void {
  ReadSessionState.setThemeMode(mode);
  ReadSessionState.setSystemNightMode(night);
  ReadSessionState.setAppTheme(appTheme);
  ReadSessionState.setDarkThemeOverride(override);
}
function makeConfig(bgType: number, bgStr: string, bgTypeNight: number, bgStrNight: string, bgTypeEInk: number, bgStrEInk: string): Object {
  const c = new ReadBookConfig();
  c.bgType = bgType; c.bgStr = bgStr;
  c.bgTypeNight = bgTypeNight; c.bgStrNight = bgStrNight;
  c.bgTypeEInk = bgTypeEInk; c.bgStrEInk = bgStrEInk;
  return c;
}
function rel(p: string | null): string {
  if (p === null) { return 'null'; }
  const prefix: string = ROOT + '/';
  return p.startsWith(prefix) ? p.substring(prefix.length) : p;
}
function bgStr(c: { bgType: number; bgStr: string; bgTypeNight: number; bgStrNight: string; bgTypeEInk: number; bgStrEInk: string }): string {
  return String(c.bgType) + ':' + c.bgStr + '|' + String(c.bgTypeNight) + ':' + c.bgStrNight + '|' + String(c.bgTypeEInk) + ':' + c.bgStrEInk;
}
function drawableDesc(bg: Object, w: number, h: number, night?: boolean): string {
  const d = night === undefined
    ? ReadStyleResolver.currentBackgroundDrawable(bg, w, h)
    : ReadStyleResolver.currentBackgroundDrawable(bg, w, h, night);
  if (d.isColor) { return 'color:' + String(d.color | 0); }
  return 'bitmap:' + d.bitmap.desc;
}
function bmOf(b: { width: number; height: number; tag: string } | null): string {
  return b === null ? 'null' : b.tag + '/' + String(b.width) + 'x' + String(b.height);
}
function tfOf(t: { family: string; style: number } | null): string {
  return t === null ? 'null' : t.family + '#' + String(t.style);
}

nodefs.rmSync(ROOT, { recursive: true, force: true });
nodefs.mkdirSync(ROOT, { recursive: true });
ReadStyleResolver.configure(ROOT);

const fakePort = {
  decodeAssetsBitmap(assetPath: string, width: number, height: number): Object | null {
    if (assetPath.indexOf('missing') >= 0) { return null; }
    return { desc: 'asset:' + assetPath + ':' + String(width) + 'x' + String(height) };
  },
  decodeBitmap(path: string, width: number, height: number): Object | null {
    try {
      const text: string = nodefs.readFileSync(path, 'utf8').trim();
      if (!text.startsWith('img:')) { return null; }
      return { desc: 'decoded:' + text + ':' + String(width) + 'x' + String(height) };
    } catch (err) { return null; }
  },
  resizeAndRecycle(bitmap: { desc: string }, width: number, height: number): Object {
    return { desc: 'resized:' + bitmap.desc + ':' + String(width) + 'x' + String(height) };
  },
  fallbackBackgroundColor(): number { return -1; },
};
ReadStyleResolver.configureImagePort(fakePort);

// s1: 模式与夜间判定
setMode('1', false, '0', null);
rec('s1_theme_mode', 'day=' + String(ReadStyleResolver.currentMode()) + '/' + String(ReadStyleResolver.isNightTheme()));
setMode('2', false, '0', null);
rec('s1_theme_mode', 'night=' + String(ReadStyleResolver.currentMode()) + '/' + String(ReadStyleResolver.isNightTheme()));
setMode('0', false, '0', null);
rec('s1_theme_mode', 'followLight=' + String(ReadStyleResolver.currentMode()) + '/' + String(ReadStyleResolver.isNightTheme()));
setMode('0', true, '0', null);
rec('s1_theme_mode', 'followDark=' + String(ReadStyleResolver.currentMode()) + '/' + String(ReadStyleResolver.isNightTheme()));
setMode('2', false, '4', null);
rec('s1_theme_mode', 'eink=' + String(ReadStyleResolver.currentMode()) + '/' + String(ReadStyleResolver.isNightTheme()));
setMode('1', false, '4', null);
rec('s1_theme_mode', 'einkDay=' + String(ReadStyleResolver.currentMode()) + '/' + String(ReadStyleResolver.isNightTheme()));
setMode('1', false, '0', true);
rec('s1_theme_mode', 'overrideTrue=' + String(ReadStyleResolver.currentMode()) + '/' + String(ReadStyleResolver.isNightTheme()));
setMode('2', false, '0', false);
rec('s1_theme_mode', 'overrideFalse=' + String(ReadStyleResolver.currentMode()) + '/' + String(ReadStyleResolver.isNightTheme()));
setMode('1', false, '0', null);
rec('s1_theme_mode', 'argNight=' + String(ReadStyleResolver.currentMode(true)) + '/' + String(ReadStyleResolver.currentMode(false)));
rec('s1_theme_mode', 'resolve=' + String(resolveReadStyleMode(true, true)) + '/' + String(resolveReadStyleMode(false, true)) + '/' + String(resolveReadStyleMode(false, false)) + '/' + String(resolveReadStyleMode(true, false)));

// s2: currentBackground
const bg0 = makeConfig(0, '#FFFFFF', 0, '#000000', 0, '#EEEEEE');
setMode('1', false, '0', null);
const d1 = ReadStyleResolver.currentBackground(bg0);
rec('s2_current_background', 'day=' + String(d1.type) + ':' + d1.value);
setMode('2', false, '0', null);
const d2 = ReadStyleResolver.currentBackground(bg0);
rec('s2_current_background', 'night=' + String(d2.type) + ':' + d2.value);
setMode('2', false, '4', null);
const d3 = ReadStyleResolver.currentBackground(bg0);
rec('s2_current_background', 'eink=' + String(d3.type) + ':' + d3.value);
setMode('1', false, '0', null);
const d4 = ReadStyleResolver.currentBackground(bg0, true);
rec('s2_current_background', 'argNight=' + String(d4.type) + ':' + d4.value);
setMode('2', false, '0', null);
const d5 = ReadStyleResolver.currentBackground(bg0, false);
rec('s2_current_background', 'argDay=' + String(d5.type) + ':' + d5.value);

// s3: backgroundPath
const absFile = join(ROOT, 'abs.png');
nodefs.writeFileSync(absFile, 'img:abs');
const pathCfg = makeConfig(0, '#FFFFFF', 2, 'pic.png', 2, absFile);
rec('s3_background_path', 'idx0=' + rel(ReadStyleResolver.backgroundPath(pathCfg, 0)));
rec('s3_background_path', 'idx1=' + rel(ReadStyleResolver.backgroundPath(pathCfg, 1)));
rec('s3_background_path', 'idx2=' + rel(ReadStyleResolver.backgroundPath(pathCfg, 2)));
rec('s3_background_path', 'typeNot2=' + rel(ReadStyleResolver.backgroundPathByType(1, 'x.png')));
rec('s3_background_path', 'bgType2Bare=' + rel(ReadStyleResolver.backgroundPathByType(2, 'bare.png')));
rec('s3_background_path', 'bgType2Abs=' + rel(ReadStyleResolver.backgroundPathByType(2, absFile)));
rec('s3_background_path', 'bgType2RelMissing=' + rel(ReadStyleResolver.backgroundPathByType(2, 'files/none.png')));

// s4: currentBackgroundDrawable
const colorCfg = makeConfig(0, '#AABBCC', 0, '#000000', 0, '#EEEEEE');
setMode('1', false, '0', null);
rec('s4_background_drawable', 'color=' + drawableDesc(colorCfg, 100, 200));
const assetCfg = makeConfig(1, 'a.png', 0, '#000000', 0, '#EEEEEE');
rec('s4_background_drawable', 'asset=' + drawableDesc(assetCfg, 100, 200));
const assetMissingCfg = makeConfig(1, 'missing.png', 0, '#000000', 0, '#EEEEEE');
rec('s4_background_drawable', 'assetMissing=' + drawableDesc(assetMissingCfg, 100, 200));
nodefs.mkdirSync(join(ROOT, 'bg'), { recursive: true });
nodefs.writeFileSync(join(ROOT, 'bg/pic.png'), 'img:photo');
const imageCfg = makeConfig(2, 'pic.png', 0, '#000000', 0, '#EEEEEE');
rec('s4_background_drawable', 'image=' + drawableDesc(imageCfg, 100, 200));
rec('s4_background_drawable', 'zeroSize=' + drawableDesc(imageCfg, 0, 200));
const badColorCfg = makeConfig(0, '#zzz', 0, '#000000', 0, '#EEEEEE');
rec('s4_background_drawable', 'badColor=' + drawableDesc(badColorCfg, 100, 200));
const badImageCfg = makeConfig(2, '/nonexistent/x.png', 0, '#000000', 0, '#EEEEEE');
rec('s4_background_drawable', 'missingImage=' + drawableDesc(badImageCfg, 100, 200));
const nightCfg = makeConfig(1, 'a.png', 1, 'b.png', 0, '#EEEEEE');
rec('s4_background_drawable', 'argNight=' + drawableDesc(nightCfg, 100, 200, true));

// s5: withCurrentBackground（经产品 ReadBookConfig.withCurBg 转发，验证替换即删除收口）
setMode('1', false, '0', null);
rec('s5_with_current_background', 'day=' + bgStr(makeConfig(0, '#FFFFFF', 0, '#000000', 0, '#EEEEEE').withCurBg(2, 'day.png')));
setMode('2', false, '0', null);
rec('s5_with_current_background', 'night=' + bgStr(makeConfig(0, '#FFFFFF', 0, '#000000', 0, '#EEEEEE').withCurBg(1, 'night.png')));
setMode('2', false, '4', null);
rec('s5_with_current_background', 'eink=' + bgStr(makeConfig(0, '#FFFFFF', 0, '#000000', 0, '#EEEEEE').withCurBg(2, 'eink.png')));
setMode('1', false, '0', null);

// PackageSvgResourceResolver
nodefs.mkdirSync(join(ROOT, 'assets'), { recursive: true });
nodefs.mkdirSync(join(ROOT, 'images'), { recursive: true });
nodefs.writeFileSync(join(ROOT, 'assets/logo.svg'), 'svg:logo');
nodefs.writeFileSync(join(ROOT, 'images/pic.png'), 'raster:100x50:pic');
nodefs.writeFileSync(join(ROOT, 'assets/font.ttf'), 'font:MyFont');
nodefs.writeFileSync(join(ROOT, 'assets/badfont.ttf'), 'bad');
nodefs.writeFileSync(join(ROOT, 'assets/badimg.png'), 'broken');
const resources = [
  new PackageResource('logo', 'assets/logo.svg', 'image'),
  new PackageResource('pic', 'images/pic.png', 'image'),
  new PackageResource('font', 'assets/font.ttf', 'font'),
  new PackageResource('badfont', 'assets/badfont.ttf', 'font'),
  new PackageResource('badimg', 'assets/badimg.png', 'image'),
];
let onCreateHook: (() => void) | null = null;
ReadStyleResolver.configureImagePort(fakePort);
const svgPort = {
  svgCreateBitmap(path: string, width: number, height: number): Object | null {
    let text: string = '';
    try { text = nodefs.readFileSync(path, 'utf8').trim(); } catch (err) { return null; }
    if (onCreateHook !== null) { onCreateHook(); }
    if (!text.startsWith('svg:')) { return null; }
    return { tag: 'svg:' + text + ':' + String(width) + 'x' + String(height), width, height };
  },
  decodeBounds(path: string): { width: number; height: number } | null {
    let text: string = '';
    try { text = nodefs.readFileSync(path, 'utf8').trim(); } catch (err) { return null; }
    if (!text.startsWith('raster:')) { return null; }
    const parts: string[] = text.split(':');
    if (parts.length < 3) { return null; }
    const dims: string[] = parts[1].split('x');
    if (dims.length !== 2) { return null; }
    const w: number = Number(dims[0]);
    const h: number = Number(dims[1]);
    if (Number.isNaN(w) || Number.isNaN(h)) { return null; }
    return { width: w, height: h };
  },
  decodeRaster(path: string, sampleSize: number): Object | null {
    let text: string = '';
    try { text = nodefs.readFileSync(path, 'utf8').trim(); } catch (err) { return null; }
    const parts: string[] = text.split(':');
    if (parts.length < 3) { return null; }
    const dims: string[] = parts[1].split('x');
    const w: number = Number(dims[0]);
    const h: number = Number(dims[1]);
    return { tag: 'raster:' + parts[2] + ':' + String(sampleSize), width: Math.floor(w / sampleSize), height: Math.floor(h / sampleSize) };
  },
  typefaceFromFile(path: string): Object | null {
    let text: string = '';
    try { text = nodefs.readFileSync(path, 'utf8').trim(); } catch (err) { return null; }
    if (!text.startsWith('font:')) { return null; }
    return { family: text.substring(5), style: 0 };
  },
};
PackageSvgResourceResolver.configurePlatformPort(svgPort);
const resolver = new PackageSvgResourceResolver(ROOT, resources, 10, 10, () => ({ family: 'Pref', style: 0 }));

// s6: isFormatSupported
rec('s6_svg_format', 'png=' + String(resolver.isFormatSupported('image/png')) + '|upper=' + String(resolver.isFormatSupported('IMAGE/SVG+XML')) + '|text=' + String(resolver.isFormatSupported('text/plain')) + '|empty=' + String(resolver.isFormatSupported('')));

// s7: resolveImage
rec('s7_svg_resolve_image', 'svg=' + bmOf(resolver.resolveImage('assets/logo.svg')));
rec('s7_svg_resolve_image', 'alias=' + bmOf(resolver.resolveImage('asset://logo')));
rec('s7_svg_resolve_image', 'raster=' + bmOf(resolver.resolveImage('images/pic.png')));
rec('s7_svg_resolve_image', 'missing=' + bmOf(resolver.resolveImage('images/missing.png')));
rec('s7_svg_resolve_image', 'traversal=' + bmOf(resolver.resolveImage('../etc')));
rec('s7_svg_resolve_image', 'empty=' + bmOf(resolver.resolveImage('')));
rec('s7_svg_resolve_image', 'wrongType=' + bmOf(resolver.resolveImage('assets/font.ttf')));
rec('s7_svg_resolve_image', 'badImg=' + bmOf(resolver.resolveImage('assets/badimg.png')));
const smallResolver = new PackageSvgResourceResolver(ROOT, resources, 0, 0, () => new SvgTypeface('Pref', 0));
rec('s7_svg_resolve_image', 'zeroSvg=' + bmOf(smallResolver.resolveImage('assets/logo.svg')));
rec('s7_svg_resolve_image', 'zeroRaster=' + bmOf(smallResolver.resolveImage('images/pic.png')));
const nullRootResolver = new PackageSvgResourceResolver(null, resources, 10, 10, () => new SvgTypeface('Pref', 0));
rec('s7_svg_resolve_image', 'nullRoot=' + bmOf(nullRootResolver.resolveImage('assets/logo.svg')));

// s8: 递归守卫
const guardResolver = new PackageSvgResourceResolver(ROOT, resources, 10, 10, () => new SvgTypeface('Pref', 0));
let inner: Object | null = null;
onCreateHook = (): void => { inner = guardResolver.resolveImage('assets/logo.svg'); };
const outer = guardResolver.resolveImage('assets/logo.svg');
onCreateHook = null;
rec('s8_svg_recursion_guard', 'outer=' + bmOf(outer) + '|inner=' + bmOf(inner));
rec('s8_svg_recursion_guard', 'after=' + bmOf(guardResolver.resolveImage('assets/logo.svg')));

// s9: resolveFont
const fontResolver = new PackageSvgResourceResolver(ROOT, resources, 10, 10, () => ({ family: 'Pref', style: 0 }));
rec('s9_svg_resolve_font', 'pkg=' + tfOf(fontResolver.resolveFont('assets/font.ttf', 400, '')));
rec('s9_svg_resolve_font', 'pkgBoldItalic=' + tfOf(fontResolver.resolveFont('assets/font.ttf', 700, 'italic')));
rec('s9_svg_resolve_font', 'badBoldItalic=' + tfOf(fontResolver.resolveFont('assets/badfont.ttf', 700, 'italic')));
rec('s9_svg_resolve_font', 'badBold=' + tfOf(fontResolver.resolveFont('assets/badfont.ttf', 600, '')));
rec('s9_svg_resolve_font', 'badOblique=' + tfOf(fontResolver.resolveFont('none.ttf', 500, 'oblique')));
rec('s9_svg_resolve_font', 'badNormal=' + tfOf(fontResolver.resolveFont('none.ttf', 500, '')));
rec('s9_svg_resolve_font', 'badUnder=' + tfOf(fontResolver.resolveFont('none.ttf', 500, 'ITALIC-underline')));
const throwResolver = new PackageSvgResourceResolver(ROOT, resources, 10, 10, () => { throw new Error('no fallback'); });
rec('s9_svg_resolve_font', 'blankName=' + tfOf(throwResolver.resolveFont('   ', 700, 'ITALIC')));
rec('s9_svg_resolve_font', 'customName=' + tfOf(throwResolver.resolveFont('Custom', 400, '')));
const nullRootFontResolver = new PackageSvgResourceResolver(null, resources, 10, 10);
rec('s9_svg_resolve_font', 'nullRootFont=' + tfOf(nullRootFontResolver.resolveFont('assets/font.ttf', 400, '')));
flush();

const target = join(REPO, 'out', 'case', 'help-h3-style-svg', 'actual.json');
mkdirSync(dirname(target), { recursive: true });
writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
process.stdout.write(JSON.stringify({ ok: true, scenarios: scenarios.length, pages: scenarios.reduce((n: number, s: { pages: Object[] }): number => n + s.pages.length, 0), target }) + '\n');