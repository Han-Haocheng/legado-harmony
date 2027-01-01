// cases/readaloud-system-tts-synth/src/scenarios.ts —— stages[1]：15 场景重放（SystemTtsFileSynthesizer 平台替身合成流程）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = join(fileURLToPath(import.meta.url), '..');
const REPO = join(HERE, '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

type Page = { text: string };
type Scenario = { scenario: string; pages: Page[] };

const ets = 'file://' + TREE + '/entry/src/main/ets';
const S = await import(ets + '/help/readaloud/playback/SystemTtsFileSynthesizer.ts');
const P = await import(ets + '/help/readaloud/playback/SystemTtsFilePlatform.ts');
const LOGM = await import(ets + '/utils/AppLog.ts');
const FILEIO = await import(ets + '/stubs/KitCoreFile.ts');
const ARKTS = await import(ets + '/stubs/KitArkTs.ts');
const Synth = S.SystemTtsFileSynthesizer;
const Platform = P.SystemTtsFilePlatform;
const Voice = P.SystemTtsFileVoice;
const Logger = LOGM.Logger;

const plans = new Map<string, any>();
const created: any[] = [];

class FakeEngine {
  name: string;
  plan: any;
  listener: any = null;
  events: string = '';
  stopped: number = 0;
  shutdowns: number = 0;
  voicesCalls: number = 0;
  synthCalls: number = 0;

  constructor(name: string, plan: any) {
    this.name = name;
    this.plan = plan;
  }

  log(line: string): void {
    this.events += (this.events.length > 0 ? '; ' : '') + line;
  }
  setOnUtteranceProgressListener(listener: any): void {
    this.listener = listener;
    this.log('listener');
  }
  voices(): any[] {
    this.voicesCalls += 1;
    this.log('voices#' + this.voicesCalls);
    if (this.plan.voicesSeq !== undefined) {
      const seq = this.plan.voicesSeq;
      const idx = Math.min(this.voicesCalls - 1, seq.length - 1);
      return seq[idx];
    }
    return this.plan.voices ?? [];
  }
  setVoice(voice: any): number {
    this.log('setVoice:' + voice.name);
    return this.plan.setVoiceResult ?? 0;
  }
  setSpeechRate(rate: number): number {
    this.log('rate:' + rate);
    return this.plan.rateResult ?? 0;
  }
  setPitch(pitch: number): number {
    this.log('pitch:' + pitch);
    return this.plan.pitchResult ?? 0;
  }
  synthesizeToFile(text: string, output: string, utteranceId: string): number {
    this.synthCalls += 1;
    this.log('synth:' + text + '->' + output + '@' + utteranceId);
    if (typeof this.plan.onSynth === 'function') {
      this.plan.onSynth(this, text, output, utteranceId);
    }
    return this.plan.synthResult ?? 0;
  }
  stop(): void {
    this.stopped += 1;
    this.log('stop');
  }
  shutdown(): void {
    this.shutdowns += 1;
    this.log('shutdown');
  }
}

const factory = {
  create(engine: string, listener: (status: number) => void): any {
    const plan = plans.get(engine) ?? {};
    const eng = new FakeEngine(engine, plan);
    created.push(eng);
    if (plan.syncInit === true) {
      listener(plan.initStatus ?? 0);
    } else if (plan.noInit !== true) {
      const status = plan.initStatus ?? 0;
      setTimeout(() => listener(status), plan.initDelayMs ?? 0);
    }
    return eng;
  },
};

function writeOk(eng: any, _text: string, output: string, utteranceId: string): void {
  FILEIO.fileTable.set(output, new Uint8Array([1, 2, 3]));
  setTimeout(() => eng.listener.onDone(utteranceId), 0);
}

function reset(): void {
  plans.clear();
  created.length = 0;
  FILEIO.fileTable.clear();
  FILEIO.dirTable.clear();
  FILEIO.dirTable.add('/');
  ARKTS.uuidState.seq = 0;
  Logger.clear();
}
function logs(): string {
  const lines = Logger.snapshot().map((l: string) => l.replace(/^\[[^\]]+\]\[[A-Z]\] /, ''));
  return 'LOGS[' + lines.join(' || ') + ']';
}
function clearLogs(): void {
  Logger.clear();
}
function fileInfo(path: string): string {
  const bytes = FILEIO.fileTable.get(path);
  if (bytes === undefined) return 'FILE ' + path + ' absent';
  return 'FILE ' + path + ' hex=' + Buffer.from(bytes).toString('hex') + ' len=' + bytes.length;
}
function engEvents(eng: any): string {
  return eng.name + '{' + eng.events + '} stop=' + eng.stopped + ' shutdown=' + eng.shutdowns +
    ' voices=' + eng.voicesCalls + ' synth=' + eng.synthCalls;
}

async function main(): Promise<void> {
  const out: Scenario[] = [];
  const push = (scenario: string, pages: string[]): void => {
    out.push({ scenario, pages: pages.map((text) => ({ text })) });
  };

  // 01 平台未注册：显式失败 + 三处日志（平台缺失 / 初始化未回调 / 引擎起不来）
  {
    reset();
    Platform.unregister();
    const s = new Synth();
    const r = await s.synthesize('engineA', '', '你好', 'mem/b9/none.wav', 1);
    push('01 平台未注册显式失败', ['RET ' + r, logs(), 'CREATED ' + created.length, fileInfo('mem/b9/none.wav')]);
  }

  // 02 整句合成成功：参数透传、父目录创建、旧文件被删后覆盖写、返回 true
  {
    reset();
    FILEIO.fileTable.set('mem/b9/out.wav', new Uint8Array([9, 9, 9, 9]));
    plans.set('engineA', { initStatus: 0, voices: [], onSynth: writeOk });
    Platform.register(factory, 'FakeTTS');
    const s = new Synth();
    const r = await s.synthesize('engineA', '', '你好', 'mem/b9/out.wav', 1.5, 0.8);
    push('02 整句合成成功与参数透传', [
      'RET ' + r, logs(), engEvents(created[0]), fileInfo('mem/b9/out.wav'),
      'DIR mem/b9=' + FILEIO.dirTable.has('mem/b9'), 'CREATED ' + created.length,
    ]);
  }

  // 03 初始化回调失败（status=-1）：shutdown 旧实例，返回 false
  {
    reset();
    plans.set('engineA', { initStatus: -1 });
    Platform.register(factory, 'FakeTTS');
    const s = new Synth();
    const r = await s.synthesize('engineA', 'v1', '你好', 'mem/b9/initfail.wav', 1);
    push('03 初始化失败', ['RET ' + r, logs(), engEvents(created[0]), fileInfo('mem/b9/initfail.wav')]);
  }

  // 04 初始化超时（注入 1000ms）：超时取消触发 shutdown，返回 false
  {
    reset();
    plans.set('engineA', { noInit: true });
    Platform.register(factory, 'FakeTTS');
    const s = new Synth(1000, 1000);
    const r = await s.synthesize('engineA', '', '你好', 'mem/b9/inittimeout.wav', 1);
    push('04 初始化超时', ['RET ' + r, logs(), engEvents(created[0]), fileInfo('mem/b9/inittimeout.wav')]);
  }

  // 05 指定音色命中 + 后续默认音色复用引擎（音色表只枚举一次）
  {
    reset();
    plans.set('engineA', { voices: [new Voice('v1'), new Voice('v2')], onSynth: writeOk });
    Platform.register(factory, 'FakeTTS');
    const s = new Synth();
    const r1 = await s.synthesize('engineA', 'v2', '第一句', 'mem/b9/v2.wav', 1.25);
    const ev1 = created[0].events;
    created[0].events = '';
    const r2 = await s.synthesize('engineA', '', '第二句', 'mem/b9/default.wav', 1);
    push('05 音色命中与引擎复用', [
      'RET1 ' + r1, 'EV1 ' + ev1, 'RET2 ' + r2, 'EV2 ' + created[0].events,
      'CREATED ' + created.length, fileInfo('mem/b9/v2.wav'), fileInfo('mem/b9/default.wav'),
    ]);
  }

  // 06 音色不在音色表：枚举到 N 个，不调 setVoice/rate/synth
  {
    reset();
    plans.set('engineA', { voices: [new Voice('v1'), new Voice('v2')] });
    Platform.register(factory, 'FakeTTS');
    const s = new Synth();
    const r = await s.synthesize('engineA', 'nope', '你好', 'mem/b9/nf.wav', 1);
    push('06 音色不存在', ['RET ' + r, logs(), engEvents(created[0]), fileInfo('mem/b9/nf.wav')]);
  }

  // 07 setVoice 返回 ERROR：拒绝切音色，返回 false
  {
    reset();
    plans.set('engineA', { voices: [new Voice('v1')], setVoiceResult: -1 });
    Platform.register(factory, 'FakeTTS');
    const s = new Synth();
    const r = await s.synthesize('engineA', 'v1', '你好', 'mem/b9/sv.wav', 1);
    push('07 setVoice 拒绝', ['RET ' + r, logs(), engEvents(created[0]), fileInfo('mem/b9/sv.wav')]);
  }

  // 08 空音色表不缓存：首次空表失败，二次枚举到表成功，三次走缓存不再枚举
  {
    reset();
    plans.set('engineA', { voicesSeq: [[], [new Voice('v1')]], onSynth: writeOk });
    Platform.register(factory, 'FakeTTS');
    const s = new Synth();
    const r1 = await s.synthesize('engineA', 'v1', 'a', 'mem/b9/ec1.wav', 1);
    const ev1 = created[0].events;
    created[0].events = '';
    const l1 = logs();
    clearLogs();
    const r2 = await s.synthesize('engineA', 'v1', 'a', 'mem/b9/ec2.wav', 1);
    const ev2 = created[0].events;
    created[0].events = '';
    const r3 = await s.synthesize('engineA', 'v1', 'b', 'mem/b9/ec3.wav', 1);
    push('08 空音色表不缓存', [
      'RET1 ' + r1, 'EV1 ' + ev1, l1,
      'RET2 ' + r2, 'EV2 ' + ev2, 'LOGS2 ' + logs(),
      'RET3 ' + r3, 'EV3 ' + created[0].events,
      fileInfo('mem/b9/ec2.wav'), fileInfo('mem/b9/ec3.wav'),
    ]);
  }

  // 09 setSpeechRate / setPitch 返回 ERROR：拒绝设置语速/音高（短路）
  {
    reset();
    plans.set('engineA', { rateResult: -1 });
    plans.set('engineB', { pitchResult: -1 });
    Platform.register(factory, 'FakeTTS');
    const s = new Synth();
    const rA = await s.synthesize('engineA', '', 't', 'mem/b9/rate.wav', 1.5, 1.1);
    const evA = created[0].events;
    const lA = logs();
    clearLogs();
    const rB = await s.synthesize('engineB', '', 'u', 'mem/b9/pitch.wav', 1, 1.2);
    const evB = created[1].events;
    push('09 语速音高被拒', [
      'RETA ' + rA, 'EVA ' + evA, lA,
      'RETB ' + rB, 'EVB ' + evB, logs(),
      fileInfo('mem/b9/rate.wav'), fileInfo('mem/b9/pitch.wav'),
    ]);
  }

  // 10 synthesizeToFile 直接返回 ERROR
  {
    reset();
    plans.set('engineA', { synthResult: -1 });
    Platform.register(factory, 'FakeTTS');
    const s = new Synth();
    const r = await s.synthesize('engineA', '', '你好', 'mem/b9/err.wav', 1);
    push('10 synthesizeToFile 返回 ERROR', ['RET ' + r, logs(), engEvents(created[0]), fileInfo('mem/b9/err.wav')]);
  }

  // 11 onDone 但没写出文件 / 写出 0 字节：判失败
  {
    reset();
    plans.set('engineA', { onSynth: (eng: any, _t: string, _o: string, id: string) => {
      setTimeout(() => eng.listener.onDone(id), 0);
    } });
    plans.set('engineB', { onSynth: (eng: any, _t: string, output: string, id: string) => {
      FILEIO.fileTable.set(output, new Uint8Array(0));
      setTimeout(() => eng.listener.onDone(id), 0);
    } });
    Platform.register(factory, 'FakeTTS');
    const s = new Synth();
    const rA = await s.synthesize('engineA', '', '你好', 'mem/b9/nofile.wav', 1);
    const lA = logs();
    clearLogs();
    const rB = await s.synthesize('engineB', '', '你好', 'mem/b9/zero.wav', 1);
    push('11 onDone 未写出文件', [
      'RETA ' + rA, lA, fileInfo('mem/b9/nofile.wav'),
      'RETB ' + rB, logs(), fileInfo('mem/b9/zero.wav'),
    ]);
  }

  // 12 onError 无码 / 带 errorCode
  {
    reset();
    plans.set('engineA', { onSynth: (eng: any, _t: string, _o: string, id: string) => {
      setTimeout(() => eng.listener.onError(id), 0);
    } });
    plans.set('engineB', { onSynth: (eng: any, _t: string, _o: string, id: string) => {
      setTimeout(() => eng.listener.onErrorWithCode(id, 7), 0);
    } });
    Platform.register(factory, 'FakeTTS');
    const s = new Synth();
    const rA = await s.synthesize('engineA', '', '你好', 'mem/b9/e1.wav', 1);
    const lA = logs();
    clearLogs();
    const rB = await s.synthesize('engineB', '', '你好', 'mem/b9/e2.wav', 1);
    push('12 onError 两种回调', [
      'RETA ' + rA, lA,
      'RETB ' + rB, logs(),
      fileInfo('mem/b9/e1.wav'), fileInfo('mem/b9/e2.wav'),
    ]);
  }

  // 13 合成超时（注入 1000ms，引擎不回调）：超时按失败处理
  {
    reset();
    plans.set('engineA', { onSynth: undefined });
    Platform.register(factory, 'FakeTTS');
    const s = new Synth(1000, 1000);
    const r = await s.synthesize('engineA', '', '你好', 'mem/b9/timeout.wav', 1);
    push('13 合成超时', ['RET ' + r, logs(), engEvents(created[0]), fileInfo('mem/b9/timeout.wav')]);
  }

  // 14 换引擎先 close 旧实例 / close 后重建 / 返回字符串路径不建父目录也成功
  {
    reset();
    plans.set('engineA', { onSynth: writeOk });
    plans.set('engineB', { onSynth: writeOk });
    Platform.register(factory, 'FakeTTS');
    const s = new Synth();
    const rA = await s.synthesize('engineA', '', 'a', 'mem/b9/ea.wav', 1);
    const rB = await s.synthesize('engineB', '', 'b', 'mem/b9/eb.wav', 1);
    const evA0 = created[0].events;
    const evB0 = created[1].events;
    const rA2 = await s.synthesize('engineA', '', 'c', 'rootA.wav', 1);
    const evB1 = created[1].events;
    const evA1before = created[2].events;
    await s.close();
    push('14 换引擎与 close', [
      'RETA ' + rA, 'RETB ' + rB, 'RETA2 ' + rA2,
      'EVA0 ' + evA0, 'EVB0 ' + evB0, 'EVB1 ' + evB1, 'EVA1 ' + evA1before,
      'EVA1_CLOSED ' + created[2].events,
      'CREATED ' + created.length, logs(), fileInfo('rootA.wav'),
    ]);
  }

  // 15 并发两句串行化：第二句必须等第一句 onDone 后才开始合成
  {
    reset();
    plans.set('engineA', { onSynth: (eng: any, _t: string, output: string, id: string) => {
      FILEIO.fileTable.set(output, new Uint8Array([7]));
      eng.log('onDone-scheduled:' + id.slice(-2));
      setTimeout(() => {
        eng.log('onDone:' + id.slice(-2));
        eng.listener.onDone(id);
      }, 20);
    } });
    Platform.register(factory, 'FakeTTS');
    const s = new Synth();
    const p1 = s.synthesize('engineA', '', '第一', 'mem/b9/s1.wav', 1);
    const p2 = s.synthesize('engineA', '', '第二', 'mem/b9/s2.wav', 1);
    const both = await Promise.all([p1, p2]);
    push('15 并发串行化', [
      'RET ' + both.join(','), engEvents(created[0]), 'CREATED ' + created.length,
    ]);
  }

  const target = join(REPO, 'out', 'case', 'readaloud-system-tts-synth', 'actual.json');
  mkdirSync(join(REPO, 'out', 'case', 'readaloud-system-tts-synth'), { recursive: true });
  writeFileSync(target, JSON.stringify(out, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: out.length, pages: out.reduce((n, s) => n + s.pages.length, 0), target }) + '\n');
}

await main();
