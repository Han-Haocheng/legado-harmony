// cases/misc-m3-logic-roots/src/scenarios.ts —— 其余逻辑根批 M-3（#734）重放：
// 与 harness/Main.kt 逐场景同构；被测逻辑 = .tmp/tree 下的产品真身 .ets 转 .ts
// （SystemTtsSpeechWindow / AppConst / NoBooksDirException / NetworkChangedListener / TimeBatteryReceiver
//  + AppEventBus/AppLog/AppEvent 依赖；with __stubs/__ua_name 与 __perf_stub 两个边界替身）。
process.env.TZ = 'UTC';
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

class FakeHost {
  sdk: number;
  cbReg: number = 0;
  cbUnreg: number = 0;
  ctxReg: number = 0;
  ctxUnreg: number = 0;
  lastCallback: any = null;
  lastReceiver: any = null;
  lastFilter: any = null;

  constructor(sdk: number) {
    this.sdk = sdk;
  }

  sdkInt(): number {
    return this.sdk;
  }

  registerDefaultNetworkCallback(cb: any): void {
    this.cbReg++;
    this.lastCallback = cb;
  }

  unregisterNetworkCallback(cb: any): void {
    this.cbUnreg++;
  }

  registerReceiver(receiver: any, filter: any): void {
    this.ctxReg++;
    this.lastReceiver = receiver;
    this.lastFilter = filter;
  }

  unregisterReceiver(receiver: any): void {
    this.ctxUnreg++;
  }
}

async function main(): Promise<void> {
  {
    const M = await load('service/SystemTtsSpeechWindow');
    const s = 's01_speech_window_constants';
    rec(s, 'SPEECH_WINDOW_DEPTH=' + M.SPEECH_WINDOW_DEPTH);
  }
  {
    const M = await load('service/SystemTtsSpeechWindow');
    const CueSpeechState = M.CueSpeechState;
    const s = 's02_cue_state';
    const state = new CueSpeechState('engine-1', 'voice-zh', 1.25, 0.5);
    rec(s, 'engineId=' + state.engineId);
    rec(s, 'voiceName=' + state.voiceName);
    rec(s, 'rate=' + state.rate);
    rec(s, 'pitch=' + state.pitch);
    const copy = state.clone();
    rec(s, 'copy.engineId=' + copy.engineId);
    rec(s, 'copy.rate=' + copy.rate);
  }
  {
    const M = await load('service/SystemTtsSpeechWindow');
    const CueSpeechState = M.CueSpeechState;
    const canSpeakInSameEngineState = M.canSpeakInSameEngineState;
    const s = 's03_can_speak_same_engine_state';
    const base = new CueSpeechState('e1', 'v1', 1.0, 1.0);
    const check = (label: string, next: any): void => {
      rec(s, label + '=' + canSpeakInSameEngineState(base, next));
    };
    check('same', new CueSpeechState('e1', 'v1', 1.0, 1.0));
    check('engineDiff', new CueSpeechState('e2', 'v1', 1.0, 1.0));
    check('voiceDiff', new CueSpeechState('e1', 'v2', 1.0, 1.0));
    check('rateDiffSmall', new CueSpeechState('e1', 'v1', 1.0005, 1.0));
    check('rateDiffBig', new CueSpeechState('e1', 'v1', 1.002, 1.0));
    check('rateDiffExactEpsilon', new CueSpeechState('e1', 'v1', 1.001, 1.0));
    check('rateDiffBelowEpsilon', new CueSpeechState('e1', 'v1', 1.0009, 1.0));
    check('rateDiffNegativeSmall', new CueSpeechState('e1', 'v1', 0.9995, 1.0));
    check('pitchDiffSmall', new CueSpeechState('e1', 'v1', 1.0, 1.0005));
    check('pitchDiffBig', new CueSpeechState('e1', 'v1', 1.0, 1.002));
    check('pitchDiffExactEpsilon', new CueSpeechState('e1', 'v1', 1.0, 1.001));
    check('bothDiffSmall', new CueSpeechState('e1', 'v1', 1.0005, 0.9995));
  }
  {
    const M = await load('service/SystemTtsSpeechWindow');
    const SystemTtsSpeechWindow = M.SystemTtsSpeechWindow;
    const s = 's04_speech_window';
    const w = new SystemTtsSpeechWindow();
    rec(s, 'initial.session=' + w.session);
    rec(s, 'initial.size=' + w.size);
    rec(s, 'initial.isFull=' + w.isFull);
    rec(s, 'initial.hasPending=' + w.hasPending);
    rec(s, 'initial.contains0=' + w.contains(0));
    rec(s, 'initial.complete0=' + w.complete(0));
    w.add(1);
    rec(s, 'add1.size=' + w.size);
    rec(s, 'add1.contains1=' + w.contains(1));
    rec(s, 'add1.hasPending=' + w.hasPending);
    rec(s, 'add1.isFull=' + w.isFull);
    w.add(1);
    rec(s, 'add1again.size=' + w.size);
    w.add(2);
    w.add(3);
    rec(s, 'add3.size=' + w.size);
    rec(s, 'add3.isFull=' + w.isFull);
    w.add(4);
    rec(s, 'add4.size=' + w.size);
    rec(s, 'add4.isFull=' + w.isFull);
    rec(s, 'complete2.first=' + w.complete(2));
    rec(s, 'complete2.second=' + w.complete(2));
    rec(s, 'afterComplete.size=' + w.size);
    rec(s, 'afterComplete.contains2=' + w.contains(2));
    w.reset(7);
    rec(s, 'reset.session=' + w.session);
    rec(s, 'reset.size=' + w.size);
    w.add(5);
    rec(s, 'reset.add5.contains5=' + w.contains(5));
    w.clear();
    rec(s, 'clear.session=' + w.session);
    rec(s, 'clear.size=' + w.size);
    rec(s, 'clear.complete5=' + w.complete(5));
    const w2 = new SystemTtsSpeechWindow(2);
    w2.add(10);
    w2.add(11);
    rec(s, 'cap2.size=' + w2.size);
    rec(s, 'cap2.isFull=' + w2.isFull);
    w2.add(12);
    rec(s, 'cap2.add12.size=' + w2.size);
    rec(s, 'cap2.add12.isFull=' + w2.isFull);
  }
  {
    const M = await load('constant/AppConst');
    const AppConst = M.AppConst;
    const AV = M.AppVariant;
    const AppInfo = M.AppInfo;
    const keys: string[] = Object.keys(AV);
    const variantName = (v: number): string => {
      const found = keys.find((name) => AV[name] === v);
      return found === undefined ? '<missing>' : found;
    };
    const s = 's05_app_const';
    rec(s, 'APP_TAG=' + AppConst.APP_TAG);
    rec(s, 'channelIdDownload=' + AppConst.channelIdDownload);
    rec(s, 'channelIdBookSourceCheck=' + AppConst.channelIdBookSourceCheck);
    rec(s, 'channelIdReadAloud=' + AppConst.channelIdReadAloud);
    rec(s, 'channelIdWeb=' + AppConst.channelIdWeb);
    rec(s, 'UA_NAME=' + AppConst.UA_NAME);
    rec(s, 'MAX_THREAD=' + AppConst.MAX_THREAD);
    rec(s, 'DEFAULT_WEBDAV_ID=' + AppConst.DEFAULT_WEBDAV_ID);
    rec(s, 'imagePathKey=' + AppConst.imagePathKey);
    rec(s, 'authority=' + AppConst.authority);
    rec(s, 'menuViewNames=' + AppConst.menuViewNames.join(','));
    rec(s, 'charsets=' + AppConst.charsets.join(','));
    rec(s, 'timeFormat.pattern=' + AppConst.timeFormat.pattern);
    rec(s, 'dateFormat.pattern=' + AppConst.dateFormat.pattern);
    rec(s, 'fileNameFormat.pattern=' + AppConst.fileNameFormat.pattern);
    const stamps: number[] = [0, 946684800000, 978307199000, 1000000000000, 1700000000000, 1735689600000];
    for (const ms of stamps) {
      const date: Date = new Date(ms);
      rec(s, 'fmt.' + ms + '.time=' + AppConst.timeFormat.format(date));
      rec(s, 'fmt.' + ms + '.date=' + AppConst.dateFormat.format(date));
      rec(s, 'fmt.' + ms + '.file=' + AppConst.fileNameFormat.format(date));
    }
    rec(s, 'AppVariant.values=' + keys.join(','));
    rec(s, 'AppVariant.ordinals=' + [AV.OFFICIAL, AV.BETA_RELEASE, AV.ALL, AV.UNKNOWN].join(','));
    rec(s, 'AppVariant.valueOf.BETA_RELEASE.ordinal=' + AV.BETA_RELEASE);
    const defaultInfo = new AppInfo();
    rec(s, 'AppInfo.default.versionCode=' + defaultInfo.versionCode);
    rec(s, 'AppInfo.default.versionName=[' + defaultInfo.versionName + ']');
    rec(s, 'AppInfo.default.appVariant=' + variantName(defaultInfo.appVariant));
    const info = new AppInfo(7, '1.2.3', AV.BETA_RELEASE);
    rec(s, 'AppInfo.custom.versionCode=' + info.versionCode);
    rec(s, 'AppInfo.custom.versionName=' + info.versionName);
    rec(s, 'AppInfo.custom.appVariant=' + variantName(info.appVariant));
  }
  {
    const NBE = (await load('exception/NoBooksDirException')).NoBooksDirException;
    const NSE = (await load('exception/NoStackTraceException')).NoStackTraceException;
    const s = 's06_no_books_dir_exception';
    const e: any = new NBE();
    rec(s, 'message=' + e.message);
    rec(s, 'simpleName=' + e.name);
    rec(s, 'isNSE=' + (e instanceof NSE));
    rec(s, 'isException=' + (e instanceof Error));
    rec(s, 'stackSize=' + (e.stack === '' ? 0 : 1));
    rec(s, 'causeNull=' + (e.cause === undefined || e.cause === null));
    rec(s, 'fillSame=' + (e.fillInStackTrace() === e));
    rec(s, 'stackAfterFill=' + (e.stack === '' ? 0 : 1));
  }
  {
    const NM = await load('receiver/NetworkChangedListener');
    const NL = NM.NetworkChangedListener;
    const NetworkHandle = NM.NetworkHandle;
    const NetIntent = NM.NetworkChangedIntent;
    const NetContext = NM.NetworkChangedContext;
    const s = 's07_network_changed_listener';
    {
      const port = new FakeHost(30);
      const listener = new NL(port);
      let hits = 0;
      listener.onNetworkChanged = (): void => {
        hits++;
      };
      listener.register();
      rec(s, 'cb.register:cbReg=' + port.cbReg + ',ctxReg=' + port.ctxReg + ',hits=' + hits);
      port.lastCallback.onAvailable(new NetworkHandle(1));
      rec(s, 'cb.available:hits=' + hits);
      port.lastCallback.onLost(new NetworkHandle(1));
      rec(s, 'cb.lost:hits=' + hits);
      listener.register();
      rec(s, 'cb.registerAgain:cbReg=' + port.cbReg + ',ctxReg=' + port.ctxReg);
      listener.unRegister();
      rec(s, 'cb.unregister:cbUnreg=' + port.cbUnreg + ',ctxUnreg=' + port.ctxUnreg + ',hits=' + hits);
      listener.unRegister();
      rec(s, 'cb.unregisterAgain:cbUnreg=' + port.cbUnreg + ',ctxUnreg=' + port.ctxUnreg);
      port.lastCallback.onAvailable(new NetworkHandle(2));
      rec(s, 'cb.availableAfterUnregister:hits=' + hits);
    }
    {
      const port = new FakeHost(23);
      const listener = new NL(port);
      let hits = 0;
      listener.onNetworkChanged = (): void => {
        hits++;
      };
      listener.register();
      rec(s, 'legacy.register:cbReg=' + port.cbReg + ',ctxReg=' + port.ctxReg + ',hits=' + hits);
      rec(s, 'legacy.filter=' + port.lastFilter.actions.join(','));
      port.lastReceiver.onReceive(new NetContext(''), new NetIntent(''));
      rec(s, 'legacy.receive:hits=' + hits);
      listener.register();
      rec(s, 'legacy.registerAgain:ctxReg=' + port.ctxReg);
      listener.unRegister();
      rec(s, 'legacy.unregister:cbUnreg=' + port.cbUnreg + ',ctxUnreg=' + port.ctxUnreg);
      listener.unRegister();
      rec(s, 'legacy.unregisterAgain:ctxUnreg=' + port.ctxUnreg);
      port.lastReceiver.onReceive(new NetContext(''), new NetIntent(''));
      rec(s, 'legacy.receiveAfterUnregister:hits=' + hits);
    }
    {
      const port = new FakeHost(30);
      const listener = new NL(port);
      listener.register();
      port.lastCallback.onAvailable(new NetworkHandle(1));
      rec(s, 'nullCallback:cbReg=' + port.cbReg + ',ctxReg=' + port.ctxReg);
    }
    {
      const port = new FakeHost(30);
      const listener = new NL(port);
      let hits = 0;
      listener.onNetworkChanged = (): void => {
        hits++;
      };
      listener.register();
      port.sdk = 23;
      listener.unRegister();
      rec(s, 'sdkFlip30to23:cbReg=' + port.cbReg + ',cbUnreg=' + port.cbUnreg + ',ctxReg=' + port.ctxReg + ',ctxUnreg=' + port.ctxUnreg);
      port.lastCallback.onAvailable(new NetworkHandle(1));
      rec(s, 'sdkFlip30to23.availableAfterUnregister:hits=' + hits);
    }
    {
      const port = new FakeHost(23);
      const listener = new NL(port);
      let hits = 0;
      listener.onNetworkChanged = (): void => {
        hits++;
      };
      listener.register();
      port.sdk = 30;
      listener.unRegister();
      rec(s, 'sdkFlip23to30:cbReg=' + port.cbReg + ',cbUnreg=' + port.cbUnreg + ',ctxReg=' + port.ctxReg + ',ctxUnreg=' + port.ctxUnreg);
      port.lastReceiver.onReceive(new NetContext(''), new NetIntent(''));
      rec(s, 'sdkFlip23to30.receiverStillFires:hits=' + hits);
    }
  }
  {
    const TB = await load('receiver/TimeBatteryReceiver');
    const B = await load('utils/AppEventBus');
    const s = 's08_time_battery_receiver';
    const events: string[] = [];
    B.AppEventBus.subscribe(B.APP_EVENT_TIME_CHANGED, (e: any): void => {
      events.push('timeChanged:' + e.time);
    });
    B.AppEventBus.subscribe(B.APP_EVENT_BATTERY_CHANGED, (e: any): void => {
      events.push('batteryChanged:' + e.level);
    });
    const receiver = new TB.TimeBatteryReceiver();
    rec(s, 'filter=' + receiver.filter.actions.join(','));
    const ctx = new TB.TimeBatteryContext();
    receiver.onReceive(ctx, new TB.TimeBatteryIntent(TB.TIME_TICK_ACTION));
    rec(s, 'afterTick=' + events.join('|'));
    const extras42 = new Map<string, number>();
    extras42.set('level', 42);
    receiver.onReceive(ctx, new TB.TimeBatteryIntent(TB.BATTERY_CHANGED_ACTION, extras42));
    rec(s, 'afterBattery42=' + events.join('|'));
    receiver.onReceive(ctx, new TB.TimeBatteryIntent(TB.BATTERY_CHANGED_ACTION));
    rec(s, 'afterBatteryDefault=' + events.join('|'));
    receiver.onReceive(ctx, new TB.TimeBatteryIntent('io.legado.app.UNKNOWN'));
    rec(s, 'afterUnknown=' + events.join('|'));
    const extras0 = new Map<string, number>();
    extras0.set('level', 0);
    receiver.onReceive(ctx, new TB.TimeBatteryIntent(TB.BATTERY_CHANGED_ACTION, extras0));
    rec(s, 'afterBattery0=' + events.join('|'));
  }

  const target = join(REPO, 'out', 'case', 'misc-m3-logic-roots', 'actual.json');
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
  process.stderr.write('scenarios(misc-m3-logic-roots): ' + String(err) + '\n');
  process.exit(1);
});
