// cases/misc-m2-logic-roots/src/scenarios.ts —— 其余逻辑根批 M-2（#727）重放：
// 与 harness/Main.kt 逐场景同构；被测逻辑 = .tmp/tree 下的 8 个产品真身 .ets（+ utils/ConfigurationExtensions）转 .ts。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const ETS = resolve(CASE_DIR, '.tmp/tree/entry/src/main/ets');

async function load(rel: string): Promise<any> {
  return await import(pathToFileURL(join(ETS, rel + '.ts')).href);
}

type Scenario = { scenario: string; pages: { text: string }[] };
const scenarios: Scenario[] = [];

function rec(name: string, text: string): void {
  let box: Scenario | undefined = undefined;
  for (const item of scenarios) if (item.scenario === name) box = item;
  if (box === undefined) {
    box = { scenario: name, pages: [] };
    scenarios.push(box);
  }
  box.pages.push({ text: text });
}

async function main(): Promise<void> {
  {
    const C = (await load('constant/ReadTipType')).ReadTipType;
    const s = 's01_read_tip_type';
    rec(s, 'tipNone=' + C.tipNone);
    rec(s, 'tipChapterTitle=' + C.tipChapterTitle);
    rec(s, 'tipTime=' + C.tipTime);
    rec(s, 'tipBattery=' + C.tipBattery);
    rec(s, 'tipPage=' + C.tipPage);
    rec(s, 'tipTotalProgress=' + C.tipTotalProgress);
    rec(s, 'tipPageAndTotal=' + C.tipPageAndTotal);
    rec(s, 'tipBookName=' + C.tipBookName);
    rec(s, 'tipTimeBattery=' + C.tipTimeBattery);
    rec(s, 'tipTimeBatteryPercentage=' + C.tipTimeBatteryPercentage);
    rec(s, 'tipBatteryPercentage=' + C.tipBatteryPercentage);
    rec(s, 'tipTotalProgress1=' + C.tipTotalProgress1);
    rec(s, 'tipChapterTitleArrow=' + C.tipChapterTitleArrow);
    rec(s, 'tipBatteryInside=' + C.tipBatteryInside);
    rec(s, 'tipBatteryIcon=' + C.tipBatteryIcon);
    rec(s, 'tipBatteryClassic=' + C.tipBatteryClassic);
    rec(s, 'tipTimeBatteryClassic=' + C.tipTimeBatteryClassic);
    rec(s, 'tipChapterTitleArrowClassic=' + C.tipChapterTitleArrowClassic);
    rec(s, 'tipCustom=' + C.tipCustom);
    rec(s, 'tipWholeBookPage=' + C.tipWholeBookPage);
    rec(s, 'tipWholeBookPageAndProgress=' + C.tipWholeBookPageAndProgress);
  }
  {
    const C = (await load('constant/SourceType')).SourceType;
    const s = 's02_source_type';
    rec(s, 'book=' + C.book);
    rec(s, 'rss=' + C.rss);
  }
  {
    const T = (await load('constant/Theme')).Theme;
    const keys: string[] = Object.keys(T);
    const keyOf = (v: number): string => {
      const found = keys.find((name) => T[name] === v);
      return found === undefined ? '<missing>' : found;
    };
    const s = 's03_theme';
    rec(s, 'values=' + keys.join(','));
    rec(s, 'ordinals=' + [T.Dark, T.Light, T.Auto].join(','));
    rec(s, 'name.Dark=' + keyOf(T.Dark));
    rec(s, 'name.Light=' + keyOf(T.Light));
    rec(s, 'name.Auto=' + keyOf(T.Auto));
    rec(s, 'valueOf.Dark.ordinal=' + T['Dark']);
    rec(s, 'valueOf.Light.ordinal=' + T['Light']);
    rec(s, 'valueOf.Auto.ordinal=' + T['Auto']);
  }
  {
    const MOD = await load('base/LegacyUiConfiguration');
    const P = MOD.LegacyUiConfigurationPolicy;
    const keys: string[] = Object.keys(P);
    const keyOf = (v: number): string => {
      const found = keys.find((name) => P[name] === v);
      return found === undefined ? '<missing>' : found;
    };
    const s = 's04_legacy_ui_policy';
    rec(s, 'values=' + keys.join(','));
    rec(s, 'ordinals=' + [P.HotApply, P.RebindViewTree, P.ControlledRecreate, P.ApplyOnNextOpen].join(','));
    rec(s, 'name.HotApply=' + keyOf(P.HotApply));
    rec(s, 'name.RebindViewTree=' + keyOf(P.RebindViewTree));
    rec(s, 'name.ControlledRecreate=' + keyOf(P.ControlledRecreate));
    rec(s, 'name.ApplyOnNextOpen=' + keyOf(P.ApplyOnNextOpen));

    const s5 = 's05_has_platform_night_mode_changed';
    const modes: string[] = ['0', '1', '2', ''];
    const prevs: (number | null)[] = [null, 0, 0x10, 0x20, 0x30, 0x01, 0x11, 0x21, 0x31, 0x40, 0x50];
    const news: number[] = [0, 0x10, 0x20, 0x30, 0x01, 0x11, 0x21, 0x31, 0x40, 0x50];
    for (const m of modes) {
      for (const p of prevs) {
        for (const n of news) {
          rec(s5, 'm=' + m + '|p=' + String(p) + '|n=' + n + '|changed=' + MOD.hasPlatformNightModeChanged(m, p, n));
        }
      }
    }
  }
  {
    const NSE = (await load('exception/NoStackTraceException')).NoStackTraceException;
    const EFE = (await load('exception/EmptyFileException')).EmptyFileException;
    const IBDE = (await load('exception/InvalidBooksDirException')).InvalidBooksDirException;
    const CE = (await load('exception/ConcurrentException')).ConcurrentException;
    const s = 's06_exceptions';
    function describe(tag: string, e: any): void {
      rec(s, tag + '.message=' + e.message);
      rec(s, tag + '.simpleName=' + e.name);
      rec(s, tag + '.isNSE=' + (e instanceof NSE));
      rec(s, tag + '.isException=' + (e instanceof Error));
      rec(s, tag + '.stackSize=' + (e.stack === '' ? 0 : 1));
      rec(s, tag + '.causeNull=' + (e.cause === undefined || e.cause === null));
      rec(s, tag + '.fillSame=' + (e.fillInStackTrace() === e));
      rec(s, tag + '.stackAfterFill=' + (e.stack === '' ? 0 : 1));
    }
    describe('nse', new NSE('boom'));
    describe('empty', new EFE('Unexpected empty File'));
    describe('invaliddir', new IBDE('bad dir'));
    const conc = new CE('wait 100', 100);
    describe('conc', conc);
    rec(s, 'conc.waitTime=' + conc.waitTime);
    const conc0 = new CE('wait 0', 0);
    rec(s, 'conc0.message=' + conc0.message);
    rec(s, 'conc0.waitTime=' + conc0.waitTime);
    const concNeg = new CE('wait -5', -5);
    rec(s, 'concNeg.message=' + concNeg.message);
    rec(s, 'concNeg.waitTime=' + concNeg.waitTime);
  }

  const target = join(REPO, 'out', 'case', 'misc-m2-logic-roots', 'actual.json');
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({
    ok: true,
    scenarios: scenarios.length,
    pages: scenarios.reduce((n: number, item: Scenario): number => n + item.pages.length, 0),
    target,
  }) + '\n');
}

main().catch((err: unknown): void => {
  process.stderr.write('scenarios(misc-m2-logic-roots): ' + String(err) + '\n');
  process.exit(1);
});
