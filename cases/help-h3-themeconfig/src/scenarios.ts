// cases/help-h3-themeconfig/src/scenarios.ts —— 重放（help 批 H3：ThemeConfigStore）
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

const MOD = await import(join(ETS, 'help/config/ThemeConfigStore.ts'));
const CFG = await import(join(ETS, 'help/config/ThemeConfigStoreConfig.ts'));
const RS = await import(join(ETS, 'model/ReadSessionState.ts'));
const PK = await import(join(ETS, 'constant/PreferKey.ts'));
const GW = await import(join(ETS, 'help/config/settings/SettingsGateways.ts'));
const STORE = await import(join(ETS, 'help/config/AppConfigStore.ts'));
const ThemeConfigStore = MOD.ThemeConfigStore;
const DisplayMetrics = MOD.DisplayMetrics;
const ThemeConfigStoreConfig = CFG.ThemeConfigStoreConfig;
const ReadSessionState = RS.ReadSessionState;
const PreferKey = PK.PreferKey;
const stubShellSettings = GW.stubShellSettings;
const stubThemeSettings = GW.stubThemeSettings;
const stubPrefsState: Map<string, string | number | boolean | string[] | null> = STORE.stubPrefsState;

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
function setThemeMode(mode: string, night: boolean): void {
  stubShellSettings.themeMode = mode;
  ReadSessionState.setThemeMode(mode);
  ReadSessionState.setSystemNightMode(night);
}
function descOf(img: { desc: string } | null): string {
  return img === null ? 'null' : img.desc;
}

nodefs.rmSync(ROOT, { recursive: true, force: true });
nodefs.mkdirSync(join(ROOT, 'files'), { recursive: true });
ThemeConfigStore.configure(join(ROOT, 'files'));
stubPrefsState.clear();
ReadSessionState.setDarkThemeOverride(null);

// s1: isNightTheme / getTheme
setThemeMode('1', false);
rec('s1_theme_mode', 'mode1=' + String(ThemeConfigStore.isNightTheme) + '/' + String(ThemeConfigStore.getTheme()));
setThemeMode('2', false);
rec('s1_theme_mode', 'mode2=' + String(ThemeConfigStore.isNightTheme) + '/' + String(ThemeConfigStore.getTheme()));
setThemeMode('0', false);
rec('s1_theme_mode', 'mode0light=' + String(ThemeConfigStore.isNightTheme) + '/' + String(ThemeConfigStore.getTheme()));
setThemeMode('0', true);
rec('s1_theme_mode', 'mode0dark=' + String(ThemeConfigStore.isNightTheme) + '/' + String(ThemeConfigStore.getTheme()));
setThemeMode('3', true);
rec('s1_theme_mode', 'mode3dark=' + String(ThemeConfigStore.isNightTheme) + '/' + String(ThemeConfigStore.getTheme()));
setThemeMode('0', false);

// s2: applyDayNight* / initNightMode
const posted: string[] = [];
ThemeConfigStore.configureConfigUpdateHook((actions: string[]): void => { posted.push(actions.join(',')); });
posted.length = 0;
setThemeMode('1', false);
ThemeConfigStore.applyDayNight({});
rec('s2_apply_day_night', 'day=' + String(ThemeConfigStore.lastNightMode) + '|posted=' + String(posted.length) + '|' + posted[posted.length - 1]);
setThemeMode('2', false);
ThemeConfigStore.applyDayNightLive();
rec('s2_apply_day_night', 'live=' + String(ThemeConfigStore.lastNightMode) + '|posted=' + String(posted.length) + '|' + posted[posted.length - 1]);
setThemeMode('0', false);
ThemeConfigStore.applyDayNightInit({});
rec('s2_apply_day_night', 'init=' + String(ThemeConfigStore.lastNightMode) + '|posted=' + String(posted.length));
setThemeMode('9', false);
ThemeConfigStore.applyDayNightLive();
rec('s2_apply_day_night', 'other=' + String(ThemeConfigStore.lastNightMode) + '|posted=' + String(posted.length));

// s3: getDurConfig
setThemeMode('1', false);
stubThemeSettings.backgroundImageLight = null;
stubThemeSettings.backgroundImageDark = null;
stubThemeSettings.backgroundImageBlurring = 0;
stubThemeSettings.backgroundImageDarkBlurring = 0;
const day = ThemeConfigStore.getDurConfig({});
rec('s3_get_dur_config', 'day=' + day.themeName + '|' + String(day.isNightTheme) + '|' + day.primaryColor + '|' + day.accentColor + '|' + day.backgroundColor + '|' + day.bottomBackground + '|' + String(day.backgroundImgPath) + '|' + String(day.backgroundImgBlur));
stubPrefsState.set(PreferKey.cPrimary, 0xFF112233 | 0);
stubPrefsState.set(PreferKey.cAccent, 0xFF445566 | 0);
stubPrefsState.set(PreferKey.cBackground, 0xFF778899 | 0);
stubPrefsState.set(PreferKey.cBBackground, 0xFFAABBCC | 0);
stubThemeSettings.backgroundImageLight = '/imgs/light.png';
stubThemeSettings.backgroundImageBlurring = 2;
const day2 = ThemeConfigStore.getDurConfig({});
rec('s3_get_dur_config', 'dayPrefs=' + day2.primaryColor + '|' + day2.accentColor + '|' + day2.backgroundColor + '|' + day2.bottomBackground + '|' + String(day2.backgroundImgPath) + '|' + String(day2.backgroundImgBlur));
setThemeMode('2', false);
const night = ThemeConfigStore.getDurConfig({});
rec('s3_get_dur_config', 'night=' + night.themeName + '|' + String(night.isNightTheme) + '|' + night.primaryColor + '|' + night.accentColor + '|' + night.backgroundColor + '|' + night.bottomBackground + '|' + String(night.backgroundImgPath) + '|' + String(night.backgroundImgBlur));
stubPrefsState.set(PreferKey.cNPrimary, 0xFF102030 | 0);
stubPrefsState.set(PreferKey.cNAccent, 0xFF405060 | 0);
stubPrefsState.set(PreferKey.cNBackground, 0xFF708090 | 0);
stubPrefsState.set(PreferKey.cNBBackground, 0xFFA0B0C0 | 0);
stubThemeSettings.backgroundImageDark = '/imgs/dark.png';
stubThemeSettings.backgroundImageDarkBlurring = 3;
const night2 = ThemeConfigStore.getDurConfig({});
rec('s3_get_dur_config', 'nightPrefs=' + night2.primaryColor + '|' + night2.accentColor + '|' + night2.backgroundColor + '|' + night2.bottomBackground + '|' + String(night2.backgroundImgPath) + '|' + String(night2.backgroundImgBlur));
setThemeMode('1', false);

// s4: configList default + save + addConfig
const defaults = ThemeConfigStore.configList;
rec('s4_config_list', 'defaultCount=' + String(defaults.length) + '|' + defaults.map((c: { themeName: string }): string => c.themeName).join(','));
rec('s4_config_list', 'pathEnds=' + String(ThemeConfigStore.configFilePath.endsWith('/themeConfig.json')) + '|exists=' + String(nodefs.existsSync(ThemeConfigStore.configFilePath)));
ThemeConfigStore.save();
const saved1 = nodefs.readFileSync(ThemeConfigStore.configFilePath, 'utf8');
rec('s4_config_list', 'save1=' + saved1);
const jsonNew = '\n {"themeName":"测试主题","isNightTheme":true,"primaryColor":"#112233","accentColor":"#445566","backgroundColor":"#778899","bottomBackground":"#AABBCC","backgroundImgPath":"/bg/x.png","backgroundImgBlur":4} \n';
rec('s4_config_list', 'addNew=' + String(ThemeConfigStore.addConfig(jsonNew)) + '|size=' + String(ThemeConfigStore.configList.length));
const saved2 = nodefs.readFileSync(ThemeConfigStore.configFilePath, 'utf8');
rec('s4_config_list', 'save2=' + saved2);
const jsonReplace = '{"themeName":"默认","isNightTheme":false,"primaryColor":"#010203","accentColor":"#040506","backgroundColor":"#070809","bottomBackground":"#0A0B0C"}';
rec('s4_config_list', 'replace=' + String(ThemeConfigStore.addConfig(jsonReplace)) + '|size=' + String(ThemeConfigStore.configList.length) + '|firstPrimary=' + ThemeConfigStore.configList[0].primaryColor);
const saved2b = nodefs.readFileSync(ThemeConfigStore.configFilePath, 'utf8');
rec('s4_config_list', 'replaceNoSave=' + String(saved2b === saved2));
rec('s4_config_list', 'badColor=' + String(ThemeConfigStore.addConfig('{"themeName":"坏","primaryColor":"zzz","accentColor":"#111111","backgroundColor":"#111111","bottomBackground":"#111111"}')) + '|size=' + String(ThemeConfigStore.configList.length));
rec('s4_config_list', 'badJson=' + String(ThemeConfigStore.addConfig('not-json')) + '|size=' + String(ThemeConfigStore.configList.length));
rec('s4_config_list', 'jsonArray=' + String(ThemeConfigStore.addConfig('[1,2]')) + '|size=' + String(ThemeConfigStore.configList.length));
ThemeConfigStore.save();
const saved3 = nodefs.readFileSync(ThemeConfigStore.configFilePath, 'utf8');
rec('s4_config_list', 'save3=' + saved3);

// s5: upConfig
const cfgFile = ThemeConfigStore.configFilePath;
nodefs.writeFileSync(cfgFile, '{broken');
const beforeSize = ThemeConfigStore.configList.length;
ThemeConfigStore.upConfig();
rec('s5_up_config', 'corruptNoop=' + String(ThemeConfigStore.configList.length === beforeSize));
nodefs.writeFileSync(cfgFile, '[{"themeName":"追加","isNightTheme":false,"primaryColor":"#111111","accentColor":"#222222","backgroundColor":"#333333","bottomBackground":"#444444"}]');
ThemeConfigStore.upConfig();
rec('s5_up_config', 'added=' + String(ThemeConfigStore.configList.length) + '|last=' + ThemeConfigStore.configList[ThemeConfigStore.configList.length - 1].themeName);
nodefs.writeFileSync(cfgFile, '[{"themeName":"追加","isNightTheme":true,"primaryColor":"#555555","accentColor":"#666666","backgroundColor":"#777777","bottomBackground":"#888888"}]');
const fileBeforeReplace = nodefs.readFileSync(cfgFile, 'utf8');
ThemeConfigStore.upConfig();
rec('s5_up_config', 'replaced=' + String(ThemeConfigStore.configList.length) + '|lastPrimary=' + ThemeConfigStore.configList[ThemeConfigStore.configList.length - 1].primaryColor + '|fileUnchanged=' + String(nodefs.readFileSync(cfgFile, 'utf8') === fileBeforeReplace));

// s6: getBgImage
setThemeMode('1', false);
const light = join(ROOT, 'files/bg-light.png');
nodefs.writeFileSync(light, 'img:photo');
const metrics = new DisplayMetrics();
metrics.widthPixels = 100;
metrics.heightPixels = 200;
stubThemeSettings.backgroundImageLight = light;
stubThemeSettings.backgroundImageBlurring = 0;
rec('s6_get_bg_image', 'light0=' + descOf(await ThemeConfigStore.getBgImage({}, metrics)));
stubThemeSettings.backgroundImageBlurring = 5;
rec('s6_get_bg_image', 'lightBlur=' + descOf(await ThemeConfigStore.getBgImage({}, metrics)));
stubThemeSettings.backgroundImageLight = null;
rec('s6_get_bg_image', 'lightNull=' + descOf(await ThemeConfigStore.getBgImage({}, metrics)));
stubThemeSettings.backgroundImageLight = '   ';
rec('s6_get_bg_image', 'lightBlank=' + descOf(await ThemeConfigStore.getBgImage({}, metrics)));
stubThemeSettings.backgroundImageLight = join(ROOT, 'files/missing.png');
stubThemeSettings.backgroundImageBlurring = 0;
rec('s6_get_bg_image', 'missing0=' + descOf(await ThemeConfigStore.getBgImage({}, metrics)));
stubThemeSettings.backgroundImageBlurring = 5;
rec('s6_get_bg_image', 'missingBlur=' + descOf(await ThemeConfigStore.getBgImage({}, metrics)));
setThemeMode('2', false);
const dark = join(ROOT, 'files/bg-dark.png');
nodefs.writeFileSync(dark, 'img:night');
stubThemeSettings.backgroundImageDark = dark;
stubThemeSettings.backgroundImageDarkBlurring = 2;
rec('s6_get_bg_image', 'dark=' + descOf(await ThemeConfigStore.getBgImage({}, metrics)));

// s7: clearBg
const bgDir = join(ROOT, 'files', 'backgroundImage');
const bgNDir = join(ROOT, 'files', 'backgroundImageNight');
nodefs.mkdirSync(bgDir, { recursive: true });
nodefs.mkdirSync(bgNDir, { recursive: true });
const keepLight = join(bgDir, 'keep.png');
const dropLight = join(bgDir, 'drop.png');
const keepDark = join(bgNDir, 'keepN.png');
const dropDark = join(bgNDir, 'dropN.png');
nodefs.writeFileSync(keepLight, 'img:keep');
nodefs.writeFileSync(dropLight, 'img:drop');
nodefs.writeFileSync(keepDark, 'img:keepN');
nodefs.writeFileSync(dropDark, 'img:dropN');
stubThemeSettings.backgroundImageLight = keepLight;
stubThemeSettings.backgroundImageDark = keepDark;
ThemeConfigStore.clearBg();
rec('s7_clear_bg', 'light=' + String(nodefs.existsSync(keepLight)) + '/' + String(nodefs.existsSync(dropLight)) + '|dark=' + String(nodefs.existsSync(keepDark)) + '/' + String(nodefs.existsSync(dropDark)));

// s8: Config 模型
const c1 = new ThemeConfigStoreConfig('Alpha', false, '#111111', '#222222', '#333333', '#444444', null, 0);
const c2 = new ThemeConfigStoreConfig('Alpha', false, '#111111', '#222222', '#333333', '#444444', null, 0);
const c3 = new ThemeConfigStoreConfig('Beta', false, '#111111', '#222222', '#333333', '#444444', null, 0);
const c4 = new ThemeConfigStoreConfig('Alpha', false, '#111111', '#222222', '#333333', '#444444', '/bg/x.png', 2);
rec('s8_config_model', 'eq=' + String(c1.equals(c2)) + '/' + String(c1.equals(c3)) + '/' + String(c1.equals(c4)) + '/' + String(c1.equals(null)));
rec('s8_config_model', 'hash=' + String(c1.hashCode()) + '/' + String(c2.hashCode()) + '/' + String(c3.hashCode()) + '/' + String(c4.hashCode()));
rec('s8_config_model', 'map=' + Array.from(c1.toMap().entries()).map((e: [string, string | boolean | number | string[] | null]): string => e[0] + '=' + String(e[1])).join(','));
rec('s8_config_model', 'map4=' + Array.from(c4.toMap().entries()).map((e: [string, string | boolean | number | string[] | null]): string => e[0] + '=' + String(e[1])).join(','));
flush();

const target = join(REPO, 'out', 'case', 'help-h3-themeconfig', 'actual.json');
mkdirSync(dirname(target), { recursive: true });
writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
process.stdout.write(JSON.stringify({ ok: true, scenarios: scenarios.length, pages: scenarios.reduce((n: number, s: { pages: Object[] }): number => n + s.pages.length, 0), target }) + '\n');