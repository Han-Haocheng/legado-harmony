#!/usr/bin/env node
/**
 * case: theme-package-data —— 主题包数据面（SavedTheme 落盘形态 / 旧版 JSON / 清单 / 命名与路径）
 *
 * 机制（为何不走 kotlinc）：
 *  - 上游 ThemeImportExport.kt 的解析/映射与 ThemePackageManager.kt 的命名、路径、剥离逻辑是**纯数据变换**，
 *    没有 Android API 依赖；本端把产品实现（.ets）复制成 .ts 后由 Node 直接执行（AGENTS §7：只证明 ETS 语义等价，
 *    不是 ArkTS 运行时等价）。
 *  - 平台 IO（zip、File、ContentResolver、图集）不在本 case 覆盖范围，见 README「无 golden 覆盖」。
 *
 * 证据来源：table.mjs 的 LEGACY_MAP 逐项转写自上游 ThemeImportExport.kt:296-366，
 * 期望值由该表独立生成（不是抄实现输出）；golden.json 是期望值快照（--update 冻结），用于防漂移。
 *
 * 用法：node cases/theme-package-data/run.mjs [--json] [--update]
 */
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { LEGACY_MAP, NEW_FORMAT_SAMPLE } from './table.mjs';
import { assertProductPins } from "../../scripts/case-product-pin.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const repoRoot = join(here, '..', '..');
const tmpDir = join(here, '.tmp');
const outDir = join(repoRoot, 'out', 'theme-package-data');
const args = process.argv.slice(2);
const asJson = args.includes('--json');
const update = args.includes('--update');

const IMPORTS = [
  'entry/src/main/ets/domain/model/settings/ThemeExportData.ets',
  'entry/src/main/ets/help/config/ThemeExportDataJson.ets',
  'entry/src/main/ets/help/config/ThemePackageManifest.ets',
  'entry/src/main/ets/help/config/ThemeImportExport.ets',
  'entry/src/main/ets/help/config/ThemePackageManager.ets'
];

const REWRITE = [
  ["'../../domain/model/settings/ThemeExportData'", "'./ThemeExportData.ts'"],
  ["'./ThemeExportDataJson'", "'./ThemeExportDataJson.ts'"],
  ["'./ThemePackageManifest'", "'./ThemePackageManifest.ts'"],
  ["'./ThemeImportExport'", "'./ThemeImportExport.ts'"]
];

// #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 是 runner 模式（无 prepare stage），
// 故 pin 断言放在 runner 入口最先执行；产品漂移即本 case 需复跑，直接 fail-closed 退 2。
function failPins(msg) { process.stderr.write("pin(theme-package-data): " + msg + "\n"); process.exit(2); }
assertProductPins({
  selfRoot: repoRoot,
  caseDir: here,
  fail: failPins,
  pins: [
    ['entry/src/main/ets/domain/model/settings/ThemeExportData.ets',
     '75adcbe9e4971b3067589fb49662274a09b0fdd16b728293d207b2d50ae95a6e'],
    ['entry/src/main/ets/help/config/ThemeExportDataJson.ets',
     '4446095790fe8d1065dd954ece4ad05225a11664d288d636f13df7c9b53dd156'],
    ['entry/src/main/ets/help/config/ThemePackageManifest.ets',
     '33fe8d85b4b7cfad9dc5abdac02af96ccd8ce6cb48aa2c1a2cfeea8b08ecd829'],
    ['entry/src/main/ets/help/config/ThemeImportExport.ets',
     'd6d32509b717a43dfd0bb9a526b2e25942b6486aaf0cd98cbee0d2bae06e0ec7'],
    ['entry/src/main/ets/help/config/ThemePackageManager.ets',
     '3acfe1f59ce5f0e7c0e002ab9737f40b304b742b6086da7cca466e239be46aaf'],
  ],
});

function stageSources() {
  rmSync(tmpDir, { recursive: true, force: true });
  mkdirSync(tmpDir, { recursive: true });
  for (const rel of IMPORTS) {
    const source = readFileSync(join(repoRoot, rel), 'utf8');
    let rewritten = source;
    for (const [from, to] of REWRITE) rewritten = rewritten.split(from).join(to);
    const name = rel.split('/').pop().replace(/\.ets$/, '.ts');
    writeFileSync(join(tmpDir, name), rewritten);
  }
}

const items = [];
function item(id, actual, expected) {
  const ok = JSON.stringify(actual) === JSON.stringify(expected);
  items.push({ id, ok, actual, expected });
}

const FALLBACK_DEFAULTS = {
  themeColorNight: 0,
  secondaryThemeColorNight: 0,
  primaryTextColorNight: 0,
  secondaryTextColorNight: 0,
  themeBackgroundColorNight: 0,
  labelContainerColorNight: 0,
  mainNavigationOrder: 'home,bookshelf,explore,rss,my',
  selectedCoverAlbumId: null,
  bookInfoFollowCoverColor: true,
  topBarButtonStyle: 'tonal'
};

function legacyExpected() {
  const expected = {};
  LEGACY_MAP.forEach((row, index) => {
    const [, field, kind] = row;
    if (kind === 'str') expected[field] = 'v_' + field;
    else if (kind === 'nstr') expected[field] = 'n_' + field;
    else if (kind === 'int') expected[field] = 100 + index;
    else if (kind === 'num') expected[field] = 0.5 + index;
    else expected[field] = index % 2 === 0;
  });
  return expected;
}

function expectThrows(fn) {
  try {
    fn();
    return false;
  } catch (err) {
    return true;
  }
}

async function main() {
  stageSources();
  const { ThemeExportData } = await import(pathToFileURL(join(tmpDir, 'ThemeExportData.ts')).href);
  const { ThemeExportDataJson } = await import(pathToFileURL(join(tmpDir, 'ThemeExportDataJson.ts')).href);
  const { ThemePackageManifest } = await import(pathToFileURL(join(tmpDir, 'ThemePackageManifest.ts')).href);
  const { ThemeImportExport, SavedTheme } = await import(pathToFileURL(join(tmpDir, 'ThemeImportExport.ts')).href);
  const { ThemePackageManager, ThemePackageConstants, LegacyThemeMigrationResult } =
    await import(pathToFileURL(join(tmpDir, 'ThemePackageManager.ts')).href);

  const legacyJson = readFileSync(join(here, 'fixtures', 'legacy-obfuscated.json'), 'utf8');
  const newJson = readFileSync(join(here, 'fixtures', 'new-format.json'), 'utf8');

  // S1 旧版混淆 JSON → 字段逐项（76 项映射 + 11 项未映射默认值）
  const legacy = ThemeImportExport.parseLegacyThemeData(legacyJson);
  item('S1:legacy:parsed', legacy !== null && legacy !== undefined, true);
  const expectedLegacy = legacyExpected();
  for (const field of Object.keys(expectedLegacy)) {
    item('S1:field:' + field, legacy ? legacy[field] : '<null>', expectedLegacy[field]);
  }
  for (const field of Object.keys(FALLBACK_DEFAULTS)) {
    item('S1:default:' + field, legacy ? legacy[field] : '<null>', FALLBACK_DEFAULTS[field]);
  }
  item('S1:assets:size', legacy && legacy.assets ? legacy.assets.size : -1, 1);
  item('S1:assets:value', legacy && legacy.assets ? legacy.assets.get('background.light') : '<none>',
    '/tmp/legacy-bg-light.jpg');

  // S2 新格式直读（有 appTheme + themeMode）
  const fresh = ThemeImportExport.parseLegacyThemeData(newJson);
  for (const key of Object.keys(NEW_FORMAT_SAMPLE)) {
    item('S2:field:' + key, fresh ? fresh[key] : '<null>', NEW_FORMAT_SAMPLE[key]);
  }
  item('S2:default:containerOpacity', fresh ? fresh.containerOpacity : -1, 100);
  item('S2:assets:null', fresh ? fresh.assets : 'missing', null);

  // S3 非主题 JSON → null
  item('S3:unsupported', ThemeImportExport.parseLegacyThemeData('{"foo":1}'), null);
  item('S3:missing-themeMode', ThemeImportExport.parseLegacyThemeData('{"appTheme":"1"}'), null);
  item('S3:bad-json', ThemeImportExport.parseLegacyThemeData('{not json'), null);

  // S4 清单 JSON（GSON 口径：键名/键序/null 省略/assets 对象）
  const manifest = new ThemePackageManifest();
  manifest.name = null;
  manifest.config = legacy;
  manifest.assets.set('background.light', 'assets/background/light.jpg');
  const manifestJson = manifest.toJson();
  const manifestObj = JSON.parse(manifestJson);
  item('S4:key-order', Object.keys(manifestObj)[0], 'formatVersion');
  item('S4:formatVersion', manifestObj.formatVersion, 1);
  item('S4:name-omitted', Object.prototype.hasOwnProperty.call(manifestObj, 'name'), false);
  item('S4:assets-object', manifestObj.assets['background.light'], 'assets/background/light.jpg');
  item('S4:coverSelection-empty', JSON.stringify(manifestObj.coverSelection), '{}');
  item('S4:coverAlbums-empty', manifestObj.coverAlbums.length, 0);
  const roundTrip = ThemePackageManifest.fromJson(manifestJson);
  item('S4:roundtrip:formatVersion', roundTrip.formatVersion, 1);
  item('S4:roundtrip:assets', roundTrip.assets.get('background.light'), 'assets/background/light.jpg');
  item('S4:roundtrip:config-themeColor', roundTrip.config.themeColor, expectedLegacy.themeColor);
  item('S4:roundtrip:coverSelection', roundTrip.coverSelection.albumRef, null);

  // S5 目录命名 / 导入名 / 路径校验 / 扩展名 / 剥离
  item('S5:dir:cn', ThemePackageManager.savedThemeDirName('极简 主题'),
    'theme_%E6%9E%81%E7%AE%80+%E4%B8%BB%E9%A2%98');
  item('S5:dir:blank', ThemePackageManager.savedThemeDirName(''), 'theme_theme');
  item('S5:unique:free', ThemePackageManager.uniqueSavedThemeName('A', () => false), 'A');
  const taken = new Set(['theme_A', 'theme_A+2']);
  item('S5:unique:taken',
    ThemePackageManager.uniqueSavedThemeName('A', (dir) => taken.has(dir)), 'A 3');
  item('S5:name:ext-strip', ThemePackageManager.importedThemeName('我的主题.zip', null), '我的主题');
  item('S5:name:package-wins', ThemePackageManager.importedThemeName('x.zip', '包名'), '包名');
  item('S5:name:sanitize', ThemePackageManager.sanitizeImportedName('a/b:c*d?"<>|e'), 'a_b_c_d_____e');
  item('S5:name:dots', ThemePackageManager.sanitizeImportedName('..主题..'), '主题');
  item('S5:name:blank', ThemePackageManager.sanitizeImportedName('   '), '导入主题');
  item('S5:path:ok', ThemePackageManager.resolvePackageFile('/root/pkg', 'manifest.json'),
    '/root/pkg/manifest.json');
  item('S5:path:trailing-slash', ThemePackageManager.resolvePackageFile('/root/pkg', 'assets/'),
    '/root/pkg/assets');
  item('S5:path:reject-abs', expectThrows(() => ThemePackageManager.resolvePackageFile('/root', '/etc/passwd')), true);
  item('S5:path:reject-dotdot', expectThrows(() => ThemePackageManager.resolvePackageFile('/root', '../x')), true);
  item('S5:path:reject-empty-seg', expectThrows(() => ThemePackageManager.resolvePackageFile('/root', 'a//b')), true);
  item('S5:path:reject-backslash', expectThrows(() => ThemePackageManager.resolvePackageFile('/root', 'a\\b')), true);
  item('S5:ext:jpg', ThemePackageManager.sourceExtension('/x/photo.JPG', 'background.light'), 'jpg');
  item('S5:ext:nine-patch', ThemePackageManager.sourceExtension('/x/a.9.png', 'navigation.home'), '9.png');
  item('S5:ext:font-fallback', ThemePackageManager.sourceExtension('/x/noext', 'font.app'), 'ttf');
  item('S5:ext:img-fallback', ThemePackageManager.sourceExtension('/x/noext', 'background.light'), 'img');

  const sample = new ThemeExportData();
  sample.themeColor = 123;
  sample.bgImageLight = '/x/bg.jpg';
  sample.navIconHome = '/x/nav.png';
  sample.selectedCoverAlbumId = 'album-1';
  const portable = ThemePackageManager.toPortableConfig(sample);
  item('S5:portable:bg-null', portable.bgImageLight, null);
  item('S5:portable:nav-empty', portable.navIconHome, '');
  item('S5:portable:album-null', portable.selectedCoverAlbumId, null);
  item('S5:portable:keep-color', portable.themeColor, 123);
  const saved = ThemePackageManager.toSavedConfig(sample);
  item('S5:saved:album-kept', saved.selectedCoverAlbumId, 'album-1');
  item('S5:entries:bg', ThemePackageManager.assetEntryPaths(sample)
    .get('background.light'), 'assets/background/light.jpg');

  const resolved = new Map([['navigation.home', '/saved/theme_A/assets/navigation/home.png'],
    ['background.light', '/saved/theme_A/assets/background/light.jpg']]);
  const savedManifest = new ThemePackageManifest();
  savedManifest.name = '我的主题';
  const savedData = ThemePackageManager.savedThemeData(savedManifest, resolved);
  item('S5:savedTheme:nav', savedData.navIconHome, '/saved/theme_A/assets/navigation/home.png');
  item('S5:savedTheme:bg', savedData.bgImageLight, '/saved/theme_A/assets/background/light.jpg');
  item('S5:savedTheme:missing-font', savedData.appFontPath, null);
  item('S5:savedTheme:assets-null', savedData.assets, null);
  item('S5:legacy-json-names', ThemePackageManager.legacyJsonNames(['a.json', 'b.zip', 'c.json']).join(','),
    'a.json,c.json');
  item('S5:migrate-name', ThemePackageManager.migrateLegacyName('old theme.json', () => false), 'old theme');
  item('S5:migration-result', new LegacyThemeMigrationResult(2, 1).migratedCount, 2);
  item('S5:constants:manifest', ThemePackageConstants.MANIFEST_PATH, 'manifest.json');
  item('S5:savedTheme:ctor', new SavedTheme('n', sample).packageRootPath, null);
  item('S5:clone:isolated', (() => {
    const a = new ThemeExportData();
    a.themeColor = 7;
    const b = ThemeExportDataJson.clone(a);
    b.themeColor = 9;
    return a.themeColor;
  })(), 7);

  const goldenPath = join(here, 'golden.json');
  const expectedItems = items.map(({ id, expected }) => ({ id, expected }));
  if (update || !existsSync(goldenPath)) {
    writeFileSync(goldenPath, JSON.stringify(expectedItems, null, 2) + '\n');
  }
  const golden = JSON.parse(readFileSync(goldenPath, 'utf8'));
  const drift = [];
  if (golden.length !== expectedItems.length) drift.push('golden length ' + golden.length + ' -> ' + expectedItems.length);
  const goldenMap = new Map(golden.map((entry) => [entry.id, entry.expected]));
  for (const entry of expectedItems) {
    if (!goldenMap.has(entry.id)) drift.push('golden missing item ' + entry.id);
    else if (JSON.stringify(goldenMap.get(entry.id)) !== JSON.stringify(entry.expected)) {
      drift.push('golden drift ' + entry.id);
    }
  }

  mkdirSync(outDir, { recursive: true });
  writeFileSync(join(outDir, 'actual.json'), JSON.stringify(items, null, 2) + '\n');
  const failed = items.filter((entry) => !entry.ok);
  const pass = failed.length === 0 && drift.length === 0;
  const summary = {
    pass,
    counts: { ran: items.length, pass: items.length - failed.length, fail: failed.length, drift: drift.length },
    evidence: join(outDir, 'actual.json'),
    failures: failed.slice(0, 10).map((entry) => ({ id: entry.id, actual: entry.actual, expected: entry.expected })),
    drift: drift.slice(0, 10)
  };
  writeFileSync(join(outDir, 'evidence.json'), JSON.stringify(summary, null, 2) + '\n');
  if (asJson) console.log(JSON.stringify(summary, null, 2));
  else console.log(pass ? 'PASS ' + items.length + ' items' : 'FAIL ' + failed.length + '/' + items.length);
  process.exit(pass ? 0 : 1);
}

main().catch((error) => {
  console.error(error);
  process.exit(2);
});
