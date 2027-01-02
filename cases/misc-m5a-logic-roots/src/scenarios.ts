// cases/misc-m5a-logic-roots/src/scenarios.ts —— 其余逻辑根批 M-5a（#749）重放：
// 与 harness/Main.kt 逐场景同构；被测逻辑 = .tmp/tree 下的产品真身 .ets 转 .ts
// （BookSourceCheckService / PlaybackCapsuleGatewayAdapter / BaseRuleViewModel + ImportState /
//  PlaybackCapsuleState / BookSourceCheckGateway / UseCases / IntentData / AppConst / StringExtensions /
//  ReadAloudSessionStore / ReadAloudTypes / SettingsEnums / ReadAloudSpeechModels；
//  边界 import 由 prepare 映射到 __stubs/*）。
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

async function main(): Promise<void> {
  const probeMod = await load('__stubs/probe');
  const probeState = probeMod.probe;
  const record = probeMod.record;
  const resetProbe = probeMod.resetProbe;
  const flush = (s: string): void => {
    for (const e of probeMod.flushEvents()) rec(s, e);
  };
  const SvcMod = await load('service/BookSourceCheckService');
  const AdapterMod = await load('service/playback/PlaybackCapsuleGatewayAdapter');
  const RuleMod = await load('base/BaseRuleViewModel');
  const ImportMod = await load('ui/widget/components/importComponents/ImportState');
  const StateMod = await load('domain/model/PlaybackCapsuleState');
  const GatewayMod = await load('domain/gateway/BookSourceCheckGateway');
  const UseCaseMod = await load('domain/usecase/BookSourceCheckUseCases');
  const StoreMod = await load('model/audio/ReadAloudSessionStore');
  const TypesMod = await load('model/audio/ReadAloudTypes');
  const AudioPlayMod = await load('__stubs/audio_play');
  const AudioPlayServiceMod = await load('__stubs/audio_play_service');
  const BaseReadAloudMod = await load('__stubs/base_read_aloud_service');
  const EventBusMod = await load('__stubs/event_bus');
  const BookMod = await load('__stubs/book');
  const StringsMod = await load('__stubs/__strings');
  const audioPlay = AudioPlayMod.audioPlay;
  const audioPlayService = AudioPlayServiceMod.audioPlayService;
  const BaseReadAloudService = BaseReadAloudMod.BaseReadAloudService;
  const AppEventBus = EventBusMod.AppEventBus;
  const Source = StateMod.PlaybackCapsuleSource;
  const States = GatewayMod.BookSourceCheckStatus;
  const Failure = GatewayMod.BookSourceCheckFailure;
  const SERVICE_STRINGS = StringsMod.SERVICE_STRINGS;

  const capsuleLine = (label: string, st: any): string => {
    const source = st.source === null ? 'null' : String(st.source);
    const cover = st.coverPath === null ? 'null' : String(st.coverPath);
    const origin = st.sourceOrigin === null ? 'null' : String(st.sourceOrigin);
    return label + ':source=' + source + ',bookUrl=' + st.bookUrl + ',bookName=' + st.bookName +
      ',author=' + st.author + ',coverPath=' + cover + ',sourceOrigin=' + origin +
      ',isPaused=' + st.isPaused + ',progress=' + st.progress.toFixed(4) +
      ',inBookshelf=' + st.inBookshelf + ',chapterTitle=' + st.chapterTitle +
      ',chapterIndex=' + st.chapterIndex;
  };

  const playback = (title: string, index: number, pos: number, len: number): any => {
    const info = new TypesMod.ReadAloudPlaybackInfo();
    info.chapterTitle = title;
    info.chapterIndex = index;
    info.chapterPosition = pos;
    info.chapterLength = len;
    return info;
  };

  class FakeGateway {
    private stateValue: any;
    listeners: Array<(s: any) => void> = [];
    onCheck: () => void = (): void => {};

    constructor(initial?: any) {
      this.stateValue = initial === undefined ? new GatewayMod.BookSourceCheckState() : initial;
    }

    get state(): any {
      return this.stateValue;
    }

    subscribe(listener: (s: any) => void): () => void {
      this.listeners.push(listener);
      listener(this.stateValue);
      return (): void => {
        const index = this.listeners.indexOf(listener);
        if (index >= 0) {
          this.listeners.splice(index, 1);
        }
      };
    }

    setState(next: any): void {
      this.stateValue = next;
      for (const listener of this.listeners.slice()) {
        listener(next);
      }
    }

    async check(sourceIds: Set<string>, keyword: string): Promise<void> {
      record('useCase.check:ids=' + Array.from(sourceIds).sort().join(',') + ',keyword=' + keyword);
      this.onCheck();
    }
  }

  const pendingText = (p: any): string => p.kind + ':' + p.code;

  class TsNotificationBuilder {
    channelId: string;
    icon: string = '';
    title: string = '';
    text: string = '';
    progressMax: number = 0;
    progress: number = 0;
    indeterminate: boolean = false;
    ongoing: boolean = false;
    onlyAlertOnce: boolean = false;
    autoCancel: boolean = false;
    visibility: number = 0;
    actions: string[] = [];
    contentIntent: any = null;

    constructor(channelId: string) {
      this.channelId = channelId;
    }

    setSmallIcon(icon: string): TsNotificationBuilder { this.icon = icon; return this; }
    setContentTitle(title: string): TsNotificationBuilder { this.title = title; return this; }
    setContentText(text: string): TsNotificationBuilder { this.text = text; return this; }
    setContentIntent(intent: any): TsNotificationBuilder { this.contentIntent = intent; return this; }
    setOnlyAlertOnce(v: boolean): TsNotificationBuilder { this.onlyAlertOnce = v; return this; }
    setOngoing(v: boolean): TsNotificationBuilder { this.ongoing = v; return this; }
    setVisibility(v: number): TsNotificationBuilder { this.visibility = v; return this; }
    addAction(icon: string, title: string, intent: any): TsNotificationBuilder {
      this.actions.push(title + '@' + pendingText(intent));
      return this;
    }
    setProgress(max: number, progress: number, indeterminate: boolean): TsNotificationBuilder {
      this.progressMax = max; this.progress = progress; this.indeterminate = indeterminate; return this;
    }
    clearActions(): TsNotificationBuilder { this.actions = []; return this; }
    setAutoCancel(v: boolean): TsNotificationBuilder { this.autoCancel = v; return this; }
    build(): any { return this; }
  }

  const notificationSnapshot = (b: any): string => {
    const actions = b.actions.join('|');
    const intent = b.contentIntent === null ? '' : pendingText(b.contentIntent);
    return 'channel=' + b.channelId + ',icon=' + b.icon + ',title=' + b.title + ',text=' + b.text +
      ',progress=' + b.progress + '/' + b.progressMax + '/' + b.indeterminate +
      ',ongoing=' + b.ongoing + ',onlyAlertOnce=' + b.onlyAlertOnce + ',autoCancel=' + b.autoCancel +
      ',visibility=' + b.visibility + ',actions=' + actions + ',contentIntent=' + intent;
  };

  class FakeHost {
    wakeHeld: boolean = false;
    wakeTag: string = '';

    newNotificationBuilder(channelId: string): TsNotificationBuilder {
      return new TsNotificationBuilder(channelId);
    }

    getString(resName: string, args?: Array<string | number>): string {
      const fmt = SERVICE_STRINGS[resName] === undefined ? ('#' + resName) : SERVICE_STRINGS[resName];
      if (args === undefined || args.length === 0) {
        return fmt;
      }
      let i = 0;
      return fmt.replace(/%[sd]/g, (): string => String(args[i++]));
    }

    notify(id: number, notification: any): void {
      record('notify:' + id + '|' + notificationSnapshot(notification));
    }

    cancel(id: number): void {
      record('cancel:' + id);
    }

    startForeground(id: number, notification: any): void {
      record('startForeground:' + id + '|' + notificationSnapshot(notification));
    }

    stopForeground(flag: number): void {
      record('stopForeground:' + flag);
    }

    stopSelf(): void {
      record('stopSelf');
    }

    acquireWakeLock(tag: string, level: string): void {
      this.wakeTag = tag;
      this.wakeHeld = true;
      record('wakeLock.acquire:' + tag + ':ref=false');
    }

    releaseWakeLock(): void {
      this.wakeHeld = false;
      record('wakeLock.release:' + this.wakeTag);
    }

    isWakeLockHeld(): boolean {
      return this.wakeHeld;
    }

    activityPendingIntent(code: string): any {
      return { kind: 'activity', code: code + ':bookSourceManage' };
    }

    servicePendingIntent(action: string): any {
      return { kind: 'service', code: action };
    }
  }

  class CaptureContext {
    lastIntent: any = null;

    startForegroundService(intent: any): void {
      this.lastIntent = intent;
      record('context.startForegroundService:' + intent.action);
    }

    startService(intent: any): void {
      this.lastIntent = intent;
      record('context.startService:' + intent.action);
    }
  }

  const newService = (gateway: FakeGateway): any => {
    const useCase = new UseCaseMod.StartBookSourceCheckUseCase(gateway);
    return new SvcMod.BookSourceCheckService(gateway, useCase, new FakeHost());
  };

  // ---------------- BookSourceCheckService ----------------
  {
    const s = 's01_service_create_idle';
    resetProbe();
    AppEventBus.clear();
    const service = newService(new FakeGateway());
    service.onCreate();
    flush(s);
  }
  {
    const s = 's02_service_create_running_state';
    resetProbe();
    AppEventBus.clear();
    const gateway = new FakeGateway();
    gateway.setState(new GatewayMod.BookSourceCheckState(true, 10, 3, '源A'));
    const service = newService(gateway);
    service.onCreate();
    flush(s);
  }
  {
    const s = 's03_service_start_completed';
    resetProbe();
    AppEventBus.clear();
    const gateway = new FakeGateway();
    gateway.onCheck = (): void => {
      gateway.setState(new GatewayMod.BookSourceCheckState(false, 2, 2, '', new Map([
        ['s1', new GatewayMod.BookSourceCheckResult(States.SUCCEEDED)],
        ['s2', new GatewayMod.BookSourceCheckResult(States.FAILED, Failure.CHECK_FAILED)],
      ])));
    };
    const service = newService(gateway);
    service.onCreate();
    flush(s);
    const context = new CaptureContext();
    SvcMod.BookSourceCheckService.start(context, new Set(['s2', 's1']), 'kw');
    flush(s);
    const ret = service.onStartCommand(context.lastIntent, 0, 1);
    await service.whenCheckSettled();
    flush(s);
    rec(s, 'return=' + ret);
  }
  {
    const s = 's04_service_start_cancelled';
    resetProbe();
    AppEventBus.clear();
    const gateway = new FakeGateway();
    gateway.onCheck = (): void => {
      gateway.setState(new GatewayMod.BookSourceCheckState(false, 3, 3, '', new Map([
        ['s1', new GatewayMod.BookSourceCheckResult(States.SUCCEEDED)],
        ['s2', new GatewayMod.BookSourceCheckResult(States.SUCCEEDED)],
        ['s3', new GatewayMod.BookSourceCheckResult(States.CANCELLED)],
      ])));
    };
    const service = newService(gateway);
    service.onCreate();
    flush(s);
    const context = new CaptureContext();
    SvcMod.BookSourceCheckService.start(context, new Set(['s1', 's2', 's3']), 'a b');
    flush(s);
    const ret = service.onStartCommand(context.lastIntent, 0, 1);
    await service.whenCheckSettled();
    flush(s);
    rec(s, 'return=' + ret);
  }
  {
    const s = 's05_service_start_missing_request';
    resetProbe();
    AppEventBus.clear();
    const service = newService(new FakeGateway());
    service.onCreate();
    flush(s);
    const missingIntent = new SvcMod.BookSourceCheckIntent('start')
      .putExtra('bookSourceCheckRequestKey', 'missing-key');
    const ret1 = service.onStartCommand(missingIntent, 0, 1);
    await service.whenCheckSettled();
    flush(s);
    rec(s, 'missing.return=' + ret1);
    const ret2 = service.onStartCommand(null, 0, 2);
    await service.whenCheckSettled();
    flush(s);
    rec(s, 'null.return=' + ret2);
  }
  {
    const s = 's06_service_start_ignored_when_running';
    resetProbe();
    AppEventBus.clear();
    const gateway = new FakeGateway();
    gateway.setState(new GatewayMod.BookSourceCheckState(true, 5, 1, '源B'));
    const service = newService(gateway);
    service.onCreate();
    flush(s);
    const context = new CaptureContext();
    SvcMod.BookSourceCheckService.start(context, new Set(['s1']), 'kw');
    flush(s);
    const ret = service.onStartCommand(context.lastIntent, 0, 1);
    await service.whenCheckSettled();
    flush(s);
    rec(s, 'return=' + ret);
  }
  {
    const s = 's07_service_stop_action';
    resetProbe();
    AppEventBus.clear();
    const service = newService(new FakeGateway());
    service.onCreate();
    flush(s);
    const ret1 = service.onStartCommand(new SvcMod.BookSourceCheckIntent('stop'), 0, 1);
    await service.whenCheckSettled();
    flush(s);
    rec(s, 'stop.return=' + ret1);
    const ret2 = service.onStartCommand(new SvcMod.BookSourceCheckIntent('unknown'), 0, 2);
    await service.whenCheckSettled();
    flush(s);
    rec(s, 'unknown.return=' + ret2);
  }
  {
    const s = 's08_service_destroy';
    resetProbe();
    AppEventBus.clear();
    const service = newService(new FakeGateway());
    service.onCreate();
    flush(s);
    service.onDestroy();
    flush(s);
    const gateway2 = new FakeGateway();
    gateway2.onCheck = (): void => {
      gateway2.setState(new GatewayMod.BookSourceCheckState(false, 1, 1, '', new Map([
        ['a', new GatewayMod.BookSourceCheckResult(States.SUCCEEDED)],
      ])));
    };
    const service2 = newService(gateway2);
    service2.onCreate();
    flush(s);
    const context = new CaptureContext();
    SvcMod.BookSourceCheckService.start(context, new Set(['a']), '');
    flush(s);
    service2.onStartCommand(context.lastIntent, 0, 1);
    await service2.whenCheckSettled();
    flush(s);
    service2.onDestroy();
    flush(s);
  }

  // ---------------- PlaybackCapsuleGatewayAdapter ----------------
  {
    const s = 's09_capsule_readaloud_projection';
    resetProbe();
    AppEventBus.clear();
    BaseReadAloudService.isRun = false;
    BaseReadAloudService.pause = false;
    audioPlayService.isRun = false;
    audioPlay.book = null;
    let readAloudBook: any = null;
    const store = new StoreMod.ReadAloudSessionStore();
    const adapter = new AdapterMod.PlaybackCapsuleGatewayAdapter(store, () => readAloudBook);
    BaseReadAloudService.isRun = true;
    readAloudBook = new BookMod.Book('ra-url', '朗读书', '作者甲', 'originRA', 'cover.png', null);
    store.setStatus(TypesMod.ReadAloudSessionStatus.Paused);
    store.updatePlayback(playback('第一章', 2, 50, 200));
    AppEventBus.post(EventBusMod.APP_EVENT_ALOUD_STATE);
    rec(s, capsuleLine('initial', adapter.state));
    store.setStatus(TypesMod.ReadAloudSessionStatus.Playing);
    rec(s, capsuleLine('playing', adapter.state));
    store.setStatus(TypesMod.ReadAloudSessionStatus.Paused);
    store.updatePlayback(playback('第二章', 3, 300, 200));
    rec(s, capsuleLine('clampHigh', adapter.state));
    store.updatePlayback(playback('第二章', 3, 5, 0));
    rec(s, capsuleLine('clampZeroLen', adapter.state));
    store.updatePlayback(playback('第二章', 3, -5, 100));
    rec(s, capsuleLine('clampLow', adapter.state));
  }
  {
    const s = 's10_capsule_audio_book_projection';
    resetProbe();
    AppEventBus.clear();
    BaseReadAloudService.isRun = false;
    BaseReadAloudService.pause = true;
    audioPlayService.isRun = false;
    audioPlay.book = new BookMod.Book('ab-url', '听书书', '作者乙', 'originAB', null, 'cc.png');
    audioPlay.status = 0;
    audioPlay.durChapterPos = 50;
    audioPlay.durAudioSize = 200;
    audioPlay.inBookshelf = true;
    audioPlay.durChapter = new BookMod.BookChapter('ab-url', 3, '第三章');
    audioPlay.durChapterIndex = 3;
    const store = new StoreMod.ReadAloudSessionStore();
    const adapter = new AdapterMod.PlaybackCapsuleGatewayAdapter(store, () => null);
    rec(s, capsuleLine('initial', adapter.state));
    await adapter.prepareAudioBook('ab-url');
    rec(s, capsuleLine('prepared', adapter.state));
    audioPlay.status = 1;
    await adapter.setSessionAvailable(Source.AudioBook, true);
    rec(s, capsuleLine('availablePlaying', adapter.state));
    audioPlay.status = 3;
    AppEventBus.post(EventBusMod.APP_EVENT_AUDIO_STATE);
    rec(s, capsuleLine('pausedStatus', adapter.state));
    audioPlay.durChapter = new BookMod.BookChapter('other-url', 4, '第四章');
    audioPlay.durChapterIndex = 4;
    AppEventBus.post(EventBusMod.APP_EVENT_AUDIO_STATE);
    rec(s, capsuleLine('chapterMismatch', adapter.state));
    audioPlay.status = 0;
    await adapter.setSessionAvailable(Source.AudioBook, false);
    rec(s, capsuleLine('unavailable', adapter.state));
    await adapter.prepareAudioBook('ab-url');
    rec(s, capsuleLine('reprepared', adapter.state));
    audioPlay.book = new BookMod.Book('ab3', '听书三', '作者丙', 'originC', 'plain.png', null);
    AppEventBus.post(EventBusMod.APP_EVENT_AUDIO_STATE);
    rec(s, capsuleLine('staleRetained', adapter.state));
    await adapter.setSessionAvailable(Source.AudioBook, true);
    rec(s, capsuleLine('newBookAvailable', adapter.state));
    flush(s);
  }
  {
    const s = 's11_capsule_prepared_availability_flow';
    resetProbe();
    AppEventBus.clear();
    BaseReadAloudService.isRun = false;
    audioPlayService.isRun = true;
    audioPlay.book = new BookMod.Book('ab-url', '听书书', '作者乙', 'originAB', 'c1.png', null);
    audioPlay.status = 1;
    audioPlay.durChapterPos = 25;
    audioPlay.durAudioSize = 100;
    audioPlay.inBookshelf = false;
    audioPlay.durChapter = null;
    audioPlay.durChapterIndex = 0;
    const store = new StoreMod.ReadAloudSessionStore();
    const adapter = new AdapterMod.PlaybackCapsuleGatewayAdapter(store, () => null);
    rec(s, capsuleLine('initRunning', adapter.state));
    await adapter.prepareAudioBook('ab-url');
    rec(s, capsuleLine('preparedSame', adapter.state));
    await adapter.setSessionAvailable(Source.AudioBook, false);
    rec(s, capsuleLine('afterFalse', adapter.state));
    await adapter.prepareAudioBook('ab-url');
    rec(s, capsuleLine('reprepare', adapter.state));
    await adapter.setSessionAvailable(Source.AudioBook, true);
    rec(s, capsuleLine('available', adapter.state));
    audioPlay.book = new BookMod.Book('ab-new', '听书新', '作者丁', 'originNEW', 'c2.png', null);
    await adapter.setSessionAvailable(Source.AudioBook, true);
    rec(s, capsuleLine('noEmitStale', adapter.state));
    AppEventBus.post(EventBusMod.APP_EVENT_AUDIO_STATE);
    rec(s, capsuleLine('afterEvent', adapter.state));
    await adapter.setSessionAvailable(Source.AudioBook, false);
    rec(s, capsuleLine('mismatchPrepared', adapter.state));
  }
  {
    const s = 's12_capsule_select_and_fade';
    resetProbe();
    AppEventBus.clear();
    BaseReadAloudService.isRun = true;
    BaseReadAloudService.pause = false;
    audioPlayService.isRun = true;
    const raBook = new BookMod.Book('ra-url', '朗读书', '作者甲', 'originRA', 'ra.png', null);
    audioPlay.book = new BookMod.Book('ab-url', '听书书', '作者乙', 'originAB', 'ab.png', null);
    audioPlay.status = 1;
    audioPlay.durChapterPos = 50;
    audioPlay.durAudioSize = 200;
    audioPlay.inBookshelf = true;
    audioPlay.durChapter = null;
    audioPlay.durChapterIndex = 5;
    const store = new StoreMod.ReadAloudSessionStore();
    store.setStatus(TypesMod.ReadAloudSessionStatus.Playing);
    store.updatePlayback(playback('朗读章', 1, 25, 100));
    const adapter = new AdapterMod.PlaybackCapsuleGatewayAdapter(store, () => raBook);
    rec(s, capsuleLine('bothPlaying', adapter.state));
    store.setStatus(TypesMod.ReadAloudSessionStatus.Paused);
    AppEventBus.post(EventBusMod.APP_EVENT_AUDIO_STATE);
    rec(s, capsuleLine('audioPlaying', adapter.state));
    audioPlay.status = 3;
    AppEventBus.post(EventBusMod.APP_EVENT_AUDIO_STATE);
    rec(s, capsuleLine('bothPausedKeepCurrent', adapter.state));
    BaseReadAloudService.isRun = false;
    AppEventBus.post(EventBusMod.APP_EVENT_ALOUD_STATE);
    rec(s, capsuleLine('readAloudStopped', adapter.state));
    await adapter.setSessionAvailable(Source.AudioBook, false);
    rec(s, capsuleLine('fadeOut', adapter.state));
    await adapter.prepareAudioBook('ab-url');
    rec(s, capsuleLine('reprepared', adapter.state));
  }
  {
    const s = 's13_capsule_toggle_and_stop';
    resetProbe();
    AppEventBus.clear();
    BaseReadAloudService.isRun = false;
    BaseReadAloudService.pause = false;
    audioPlayService.isRun = false;
    audioPlay.book = null;
    let raBook: any = null;
    const store = new StoreMod.ReadAloudSessionStore();
    const adapter = new AdapterMod.PlaybackCapsuleGatewayAdapter(store, () => raBook);
    BaseReadAloudService.isRun = true;
    BaseReadAloudService.pause = false;
    raBook = new BookMod.Book('ra-url', '朗读书', '作者甲', 'originRA', null, null);
    store.setStatus(TypesMod.ReadAloudSessionStatus.Playing);
    store.updatePlayback(playback('第一章', 2, 0, 100));
    rec(s, capsuleLine('ra', adapter.state));
    await adapter.togglePause(Source.ReadAloud);
    flush(s);
    BaseReadAloudService.pause = true;
    await adapter.togglePause(Source.ReadAloud);
    flush(s);
    await adapter.togglePause(Source.AudioBook);
    rec(s, 'toggleWrongSource.events=' + probeState.events.length);
    probeState.events.length = 0;
    await adapter.stop(Source.AudioBook);
    rec(s, 'stopWrongSource.events=' + probeState.events.length);
    probeState.events.length = 0;
    await adapter.stop(Source.ReadAloud);
    flush(s);

    resetProbe();
    AppEventBus.clear();
    BaseReadAloudService.isRun = false;
    audioPlayService.isRun = false;
    audioPlay.book = new BookMod.Book('ab-url', '听书书', '作者乙', 'originAB', null, null);
    audioPlay.status = 1;
    audioPlay.durChapterPos = 50;
    audioPlay.durAudioSize = 200;
    audioPlay.inBookshelf = true;
    audioPlay.durChapter = null;
    audioPlay.durChapterIndex = 7;
    const store2 = new StoreMod.ReadAloudSessionStore();
    const adapter2 = new AdapterMod.PlaybackCapsuleGatewayAdapter(store2, () => null);
    await adapter2.prepareAudioBook('ab-url');
    rec(s, capsuleLine('abPrepared', adapter2.state));
    await adapter2.togglePause(Source.AudioBook);
    flush(s);
    await adapter2.setSessionAvailable(Source.AudioBook, true);
    rec(s, capsuleLine('abAvailable', adapter2.state));
    await adapter2.togglePause(Source.AudioBook);
    flush(s);
    audioPlayService.isRun = true;
    await adapter2.togglePause(Source.AudioBook);
    flush(s);
    audioPlay.status = 3;
    await adapter2.togglePause(Source.AudioBook);
    flush(s);
    audioPlay.status = 0;
    audioPlayService.isRun = false;
    await adapter2.togglePause(Source.AudioBook);
    flush(s);
    await adapter2.stop(Source.AudioBook);
    flush(s);
    rec(s, capsuleLine('abStopped', adapter2.state));
    await adapter2.togglePause(Source.AudioBook);
    rec(s, 'postStopToggle.events=' + probeState.events.length);
    probeState.events.length = 0;
  }

  // ---------------- BaseRuleViewModel ----------------
  class RuleEntity {
    id: string;
    name: string;
    group: string;
    value: number;
    constructor(id: string, name: string, group: string, value: number) {
      this.id = id; this.name = name; this.group = group; this.value = value;
    }
  }

  class RuleItem {
    id: string;
    entity: RuleEntity;
    constructor(id: string, entity: RuleEntity) {
      this.id = id; this.entity = entity;
    }
  }

  class RuleListState {
    items: any[];
    selectedIds: string[];
    searchKey: string;
    isSearch: boolean;
    isLoading: boolean;
    constructor(items: any[], selectedIds: string[], searchKey: string, isSearch: boolean, isLoading: boolean) {
      this.items = items; this.selectedIds = selectedIds; this.searchKey = searchKey;
      this.isSearch = isSearch; this.isLoading = isLoading;
    }
  }

  class FakePlatform {
    openUriStream(uri: string): any {
      record('outputStream.open:' + uri);
      if (probeState.refuseOutputStream) {
        return null;
      }
      const state = probeState;
      return {
        bufferedWriter(): any {
          let buffer = '';
          return {
            write(text: string): void { buffer += text; },
            flush(): void {},
            close(): void { state.lastWritten = buffer; record('outputStream.close'); },
          };
        },
        close(): void { record('outputStream.close'); },
      };
    }

    async readTextFromUri(uri: string): Promise<string> {
      record('readText:' + uri);
      return probeState.uriText;
    }

    async fetchHttpText(url: string, uaHeader: string | null): Promise<string> {
      record('http.url=' + url + ',ua=' + (uaHeader === null ? 'default' : uaHeader));
      return probeState.httpResponse;
    }
  }

  class FakeRuleVm extends RuleMod.BaseRuleViewModel {
    dataFlow: any;
    oldRules: Map<string, RuleEntity> = new Map();
    parseHandler: (text: string) => RuleEntity[] = (_text: string): RuleEntity[] => [];
    generateHandler: (entities: RuleEntity[]) => string =
      (entities: RuleEntity[]): string => entities.map((e: RuleEntity): string => e.id + ':' + e.value).join(';');
    generateFail: boolean = false;
    onParse: () => void = (): void => {};

    constructor(dataFlow: any, initialState: RuleListState, uploadRepository: any, platform: any) {
      super(initialState, uploadRepository, platform);
      this.dataFlow = dataFlow;
    }

    rawDataFlow(): RuleEntity[] { return this.dataFlow.value; }

    filterData(data: RuleEntity[], key: string): RuleEntity[] {
      return data.filter((it: RuleEntity): boolean => it.name.includes(key) || it.group === key);
    }

    composeUiState(items: any[], selectedIds: Set<string>, isSearch: boolean, isUploading: boolean,
      importState: any): RuleListState {
      return new RuleListState(items, Array.from(selectedIds), '', isSearch, isUploading);
    }

    toUiItem(entity: RuleEntity): RuleItem { return new RuleItem(entity.id, entity); }

    async generateJson(entities: RuleEntity[]): Promise<string> {
      if (this.generateFail) {
        throw new Error('gen boom');
      }
      return this.generateHandler(entities);
    }

    parseImportRules(text: string): RuleEntity[] {
      this.onParse();
      return this.parseHandler(text);
    }

    hasChanged(newRule: RuleEntity, oldRule: RuleEntity): boolean { return newRule.value !== oldRule.value; }

    async findOldRule(newRule: RuleEntity): Promise<RuleEntity | null> {
      const old = this.oldRules.get(newRule.id);
      return old === undefined ? null : old;
    }

    saveImportedRules(): void {}

    ruleItemToEntity(item: RuleItem): RuleEntity { return item.entity; }

    uploadingProbe(): boolean { return this._isUploading; }
  }

  class FakeUploadRepo {
    fail: boolean = false;
    result: string = 'https://upload.example/abc';
    vm: any = null;

    async upload(fileName: string, file: string, contentType: string): Promise<string> {
      record('upload:' + fileName + ':' + contentType + ':' + file);
      record('duringUpload.uploading=' + (this.vm === null ? 'null' : String(this.vm.uploadingProbe())));
      if (this.fail) {
        throw new Error('upload boom');
      }
      return this.result;
    }
  }

  const importKind = (state: any): string => {
    const kind: string = state.kind;
    if (kind === 'Error') {
      return 'Error:' + state.msg;
    }
    return kind;
  };

  const ruleLine = (label: string, vm: any): string => {
    const st = vm.uiState;
    const selected = st.selectedIds.map((x: any): string => String(x)).sort().join(',');
    const ids = st.items.map((x: any): string => x.id).join(',');
    return label + ':items=' + ids + ',selected=' + selected + ',search=' + st.isSearch +
      ',uploading=' + st.isLoading + ',import=' + importKind(vm.importState);
  };

  const itemLines = (importState: any): string => {
    if (importState.kind !== 'Success') {
      return 'kind=' + importKind(importState);
    }
    const parts = importState.items.map((item: any): string =>
      item.data.id + ':' + item.status + ':sel=' + item.isSelected +
        ':old=' + (item.oldData === null ? 'null' : item.oldData.id) +
        ':oldValue=' + (item.oldData === null ? 'null' : String(item.oldData.value)) +
        ':value=' + String(item.data.value));
    return 'kind=' + importKind(importState) + ',source=' + importState.source +
      ',version=' + importState.version + ',items=' + parts.join('|');
  };

  const eventLines = (vm: any): string => {
    const evs = vm.drainEvents();
    return evs.map((e: any): string => 'snackbar:' + e.message + '|action=' +
      (e.actionLabel === null ? 'null' : e.actionLabel) + '|url=' +
      (e.url === null ? 'null' : e.url)).join('||');
  };

  const initialRuleState = (): RuleListState => new RuleListState([], [], '', false, false);

  const e1 = new RuleEntity('r1', 'alpha', 'g1', 1);
  const e2 = new RuleEntity('r2', 'beta', 'g1', 2);
  const e3 = new RuleEntity('r3', 'gamma', 'g2', 3);

  {
    const s = 's14_rule_ui_state_filter_search_select';
    resetProbe();
    AppEventBus.clear();
    const data = { value: [e1, e2, e3] };
    const vm = new FakeRuleVm(data, initialRuleState(), null, new FakePlatform());
    rec(s, ruleLine('initial', vm));
    vm.setSearchKey('alp');
    rec(s, ruleLine('search_alp', vm));
    vm.setSearchKey(null);
    rec(s, ruleLine('search_null', vm));
    vm.setGroupFilter('g2');
    rec(s, ruleLine('group_g2', vm));
    vm.setGroupFilter(null);
    rec(s, ruleLine('group_null', vm));
    vm.setSearchMode(true);
    rec(s, ruleLine('searchMode_true', vm));
    vm.setSearchKey('beta');
    rec(s, ruleLine('search_beta', vm));
    vm.setSearchMode(false);
    rec(s, ruleLine('searchMode_false_clears_key', vm));
    vm.toggleSelection('r1');
    rec(s, ruleLine('toggle_r1', vm));
    vm.toggleSelection('r2');
    rec(s, ruleLine('toggle_r2', vm));
    vm.toggleSelection('r1');
    rec(s, ruleLine('toggle_r1_again', vm));
    vm.setSelection(new Set(['r3']));
    rec(s, ruleLine('setSelection_r3', vm));
    vm.moveItemInList(0, 2);
    rec(s, ruleLine('move_0_to_2', vm));
    vm.setSearchKey('ga');
    rec(s, ruleLine('search_ga_resets_local', vm));
    vm.moveItemInList(0, 1);
    rec(s, ruleLine('move_invalid_out_of_range', vm));
    vm.moveItemInList(-1, 0);
    rec(s, ruleLine('move_invalid_negative', vm));
    vm.setSearchKey(null);
    data.value = [e3, e1];
    rec(s, ruleLine('data_updated', vm));
  }
  {
    const s = 's15_rule_import_state_machine';
    resetProbe();
    AppEventBus.clear();
    const data = { value: [e1, e2, e3] };
    const vm = new FakeRuleVm(data, initialRuleState(), null, new FakePlatform());
    vm.oldRules.set('r1', new RuleEntity('r1', 'alpha', 'g1', 1));
    vm.oldRules.set('r2', new RuleEntity('r2', 'beta-old', 'g1', 20));
    vm.parseHandler = (_text: string): RuleEntity[] => [e1, e2, e3];
    vm.onParse = (): void => { rec(s, 'duringParse.import=' + importKind(vm.importState)); };
    await vm.importSource('plain-json');
    rec(s, itemLines(vm.importState));
    rec(s, 'afterImport.ui=' + ruleLine('', vm));
    vm.toggleImportSelection(0);
    rec(s, itemLines(vm.importState));
    vm.toggleImportAll(false);
    rec(s, itemLines(vm.importState));
    vm.toggleImportAll(true);
    rec(s, itemLines(vm.importState));
    vm.updateImportItem(1, new RuleEntity('r2', 'beta', 'g1', 22));
    rec(s, itemLines(vm.importState));
    vm.updateImportItem(5, e1);
    rec(s, itemLines(vm.importState));
    vm.updateImportItem(-1, e1);
    rec(s, itemLines(vm.importState));
    vm.cancelImport();
    rec(s, 'afterCancel.import=' + importKind(vm.importState));
    vm.parseHandler = (_text: string): RuleEntity[] => { throw new Error('bad json'); };
    await vm.importSource('  bad  ');
    rec(s, itemLines(vm.importState));
    vm.parseHandler = (_text: string): RuleEntity[] => [e1];
    vm.oldRules.clear();
    probeState.events.length = 0;
    probeState.httpResponse = '[rules]';
    await vm.importSource('https://example.com/rules.json#requestWithoutUA');
    flush(s);
    rec(s, itemLines(vm.importState));
    probeState.events.length = 0;
    await vm.importSource('HTTPS://example.com/plain.json');
    flush(s);
    rec(s, itemLines(vm.importState));
    probeState.events.length = 0;
    probeState.uriText = '[uri-rules]';
    await vm.importSource('content://rules/1');
    flush(s);
    rec(s, itemLines(vm.importState));
    probeState.events.length = 0;
    probeState.uriText = '[file-rules]';
    await vm.importSource('file:///tmp/rules.json');
    flush(s);
    rec(s, itemLines(vm.importState));
  }
  {
    const s = 's16_rule_export_upload';
    resetProbe();
    AppEventBus.clear();
    const data = { value: [e1, e2, e3] };
    const repo = new FakeUploadRepo();
    const vm = new FakeRuleVm(data, initialRuleState(), repo, new FakePlatform());
    repo.vm = vm;
    vm.generateHandler = (entities: RuleEntity[]): string =>
      'JSON[' + entities.map((e: RuleEntity): string => e.id + ':' + e.value).join(',') + ']';
    probeState.events.length = 0;
    await vm.exportToUri('content://export/out', vm.uiState.items, new Set(['r2']));
    flush(s);
    rec(s, 'written=' + probeState.lastWritten);
    rec(s, 'events=' + eventLines(vm));
    await vm.exportToUri('content://export/out2', vm.uiState.items, new Set());
    rec(s, 'emptySelection.probeEvents=' + probeState.events.length);
    probeState.events.length = 0;
    rec(s, 'emptySelection.events=' + eventLines(vm));
    await vm.exportToUri('content://export/out3', vm.uiState.items, new Set(['nope']));
    probeState.events.length = 0;
    rec(s, 'unknownSelection.events=' + eventLines(vm));
    probeState.refuseOutputStream = true;
    await vm.exportToUri('content://export/out4', vm.uiState.items, new Set(['r1']));
    flush(s);
    probeState.refuseOutputStream = false;
    rec(s, 'refusedStream.events=' + eventLines(vm));
    vm.generateFail = true;
    probeState.events.length = 0;
    await vm.exportToUri('content://export/out5', vm.uiState.items, new Set(['r1']));
    flush(s);
    rec(s, 'generateFail.probeEvents=' + probeState.events.length);
    probeState.events.length = 0;
    rec(s, 'generateFail.events=' + eventLines(vm));
    vm.generateFail = false;
    probeState.events.length = 0;
    await vm.uploadSelectedRules(new Set(), vm.uiState.items);
    flush(s);
    rec(s, 'upload_emptySelection.events=' + eventLines(vm));
    rec(s, ruleLine('upload_emptySelection.ui', vm));
    probeState.events.length = 0;
    await vm.uploadSelectedRules(new Set(['r1', 'r3']), vm.uiState.items);
    flush(s);
    rec(s, 'upload_ok.events=' + eventLines(vm));
    rec(s, ruleLine('upload_ok.ui', vm));
    probeState.events.length = 0;
    await vm.uploadSelectedRules(new Set(['nope']), vm.uiState.items);
    flush(s);
    rec(s, 'upload_noMatchingRule.events=' + eventLines(vm));
    probeState.events.length = 0;
    repo.fail = true;
    await vm.uploadSelectedRules(new Set(['r1']), vm.uiState.items);
    flush(s);
    rec(s, 'upload_fail.events=' + eventLines(vm));
    rec(s, ruleLine('upload_fail.ui', vm));
    repo.fail = false;
    const vmNoRepo = new FakeRuleVm(data, initialRuleState(), null, new FakePlatform());
    probeState.events.length = 0;
    await vmNoRepo.uploadSelectedRules(new Set(['r1']), vmNoRepo.uiState.items);
    flush(s);
    rec(s, 'upload_noRepo.events=' + eventLines(vmNoRepo));
  }

  const target = join(REPO, 'out', 'case', 'misc-m5a-logic-roots', 'actual.json');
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
  process.stderr.write('scenarios(misc-m5a-logic-roots): ' + String(err) + '\n');
  process.exit(1);
});
