/*
 * methods/ControlMethods.ets —— 长会话控制 2 点（issue #571 批 4c）。
 *
 * 契约表（形状取自 docs/flutter-contract-requirements.md；上游 pin UPSTREAM.lock = 2e2c63c）：
 * | 方法 | 入参 | 出参 | canonical / 上游依据（文件:行） |
 * |---|---|---|---|
 * | `readaloud.control` | `action:string, bookUrl?:string, params?:object` | `object(status,bookUrl,chapterIndex,chapterPosition,chapterLength,chapterTitle,paragraphText,timerMinutes,timerChapters,followReadAloudPosition,speechRate,followSystemRate,engineType,selectedVoiceId,effects,bound)` | 复用 `ReadAloudViewModel.dispatch`（ui/book/readaloud/ReadAloudViewModel.ets:340-383；同 ReadAloudRouteScreen.ets:79-95 同一入口）+ `ReadAloud` 门面（model/audio/ReadAloud.ets）；返回状态取 `readAloudSessionStore.state`（model/audio/ReadAloudSessionStore.ets）；`bindCastVoice` 复用 `cast.role.bind` 的 canonical 写路径（bridge/CastRoleBinding.ets）；状态经 `readAloudSessionStore.subscribe` → `publishTopic('readaloud.state')` |
 * | `audio.control` | `action:string, bookUrl:string, params?:object` | `object(status,position,duration,bookUrl,chapterIndex,chapterTitle,playMode,speed,timerMinutes,isLoading,canPrevious,canNext)` | bridge 持有单一 `AudioPlayViewModel`（`AppModule.buildAudioPlayViewModel()`，di/AppModule.ets:264；入口 `createAudioPlayViewModel`，feature/audio/AudioPlayWiring.ets:170）；先 `AppModule.books.getBook(bookUrl)` 回填 `AppModule.audioPlayBookLookup.setBook`，再 `vm.ensureBook(bookUrl, inBookshelf)`（同 `init` 语义）；动作映射 `AudioPlayViewModel.onIntent`（feature/audio/AudioPlayViewModel.ets:180-280）；返回取 `vm.state`；状态经 `vm.subscribeState` → `publishTopic('audio.state')` |
 *
 * 批 4c 口径：
 *   - `readaloud.control`：`action` 支持 `load / togglePlay / play / pause / resume / stop / prevParagraph /
 *     nextParagraph / prevChapter / nextChapter / selectChapter / setSpeechRate / setFollowSystemRate /
 *     setTimerMinutes / setTimerChapters / selectVoice / bindCastVoice`。`play` = 非 playing 时走
 *     TogglePlay（idle 起播 / paused 续播，playing 幂等无操作）；`pause` 只在 playing 时走 TogglePlay（暂停）；
 *     `resume` 同 play 口径（paused 走 aloud.resume、idle 走起播）；`togglePlay` 原样走 dispatch。
 *     `params` 字段名：setSpeechRate/setTimerMinutes/setTimerChapters → `value`；setFollowSystemRate → `flag`；
 *     selectVoice → `voiceId`；bindCastVoice → `roleId` + `voiceId`；selectChapter → `chapterIndex`。
 *     状态返回是 `readAloudSessionStore.state` 的投影（status/chapterIndex/chapterPosition/paragraphText 为主，
 *     另带 chapterTitle/chapterLength/timerMinutes/timerChapters/followReadAloudPosition）+ ViewModel 的
 *     bookUrl/speechRate/followSystemRate/engineType/selectedVoiceId + `effects`（dispatch 的 toast 文案，空=无）
 *     + `bound`（仅 bindCastVoice：true 落库 / false 角色不存在；其余动作 null）。
 *   - `bindCastVoice` 不在本文件写库：调 `bindCastRole`（与 `cast.role.bind` 共用 canonical）。
 *   - 起播（idle 且要开始）缺 bookUrl fail-closed；系统 TTS 无平台实现（ReadAloud.capability().available 恒 false）
 *     属既有缺口，本片只保证 HTTP TTS 源路径可点检（见 PR）。
 *   - `audio.control`：`action` 支持 `init / refresh / togglePlay / play / pause / stop / prevChapter /
 *     nextChapter / selectChapter / seek / setSpeed / setPlayMode / setTimer / setOpenCredits / setCloseCredits /
 *     setAudioGain / cycleBgMode / setCoverRatio / sourceEdited`（`previousChapter` 为 prevChapter 别名、
 *     `changePlayMode` 为 setPlayMode 别名）。`play`/`pause` 按 `state.isPlaying()` 决定是否走 TogglePlay
 *     （playing 时 play 无操作、非 playing 时 pause 无操作）；`setPlayMode` 走既有 CHANGE_PLAY_MODE（四态循环），
 *     返回 `playMode` 供调用方读当前值。`params` 字段名：selectChapter → `chapterIndex`；seek → `positionMs`；
 *     setSpeed → `speed`；setTimer → `minutes`；setOpenCredits/setCloseCredits → `seconds`；setAudioGain → `gainMb`；
 *     setCoverRatio → `coverRatio`；init → `inBookshelf`（可选，缺省 false）。
 *   - 已知缺口（本片验收限定状态机/命令面，播放/进度链另卡）：`AudioPlay.durPlayUrl` 无生产（loadPlayUrl 恒空返回，
 *     起播不会真的出声）；`AudioPlayService.handleProgress` / `setListener` 无调用者（进度/时长不推进，
 *     `audio.state` 的 position/duration 恒 0）。本片不修，PR 单列。
 */
import { AppModule } from '../../di/AppModule';
import { Book } from '../../data/entities/Book';
import { ReadAloud } from '../../model/audio/ReadAloud';
import { readAloudSessionStore } from '../../model/audio/ReadAloudSessionStore';
import { ReadAloudViewModel } from '../../ui/book/readaloud/ReadAloudViewModel';
import {
  ReadAloudEffect,
  ReadAloudIntent,
  ReadAloudIntentKind,
  ReadAloudSessionStatusKind,
  ReadAloudUiState
} from '../../ui/book/readaloud/ReadAloudContract';
import { AudioPlayViewModel } from '../../feature/audio/AudioPlayViewModel';
import {
  AudioPlayIntent,
  AudioPlayIntentType,
  AudioPlayUiState
} from '../../feature/audio/AudioPlayContract';
import { bindCastRole } from '../CastRoleBinding';
import { BusStateEvents, readAloudStatePayload } from '../BusStateEvents';
import { AUDIO_STATE_TOPIC, BusSubscriptions } from '../BusSubscriptions';
import {
  asBusMap,
  arktsCodeOf,
  BusErrorFn,
  BusHandler,
  BusMap,
  BusMethodSpec,
  BusOkFn,
  errorMessageOf,
  paramBool,
  paramInt,
  paramString
} from '../BusSpec';

/** 长会话控制的进程内单例：readaloud 单一 ViewModel、audio 单一 ViewModel + 上次状态签名（去重连续同值帧） */
class ControlState {
  static readAloudViewModel: ReadAloudViewModel | null = null;
  static readAloudLoaded: boolean = false;
  static audioViewModel: AudioPlayViewModel | null = null;
  static lastAudioState: string = '';
}

function objectArgsOf(params: BusMap): BusMap {
  const raw: Object | null | undefined = params.get('params');
  if (raw === undefined || raw === null) {
    return new Map<string, Object | null>();
  }
  const map: BusMap | null = asBusMap(raw);
  if (map === null) {
    throw new Error('params 需要 Map');
  }
  return map;
}

/** 严格数字读取（拒绝布尔/非数字串；空值与 NaN 返回 null 由调用方 fail-closed） */
function numberArg(args: BusMap, key: string): number | null {
  const value: Object | null | undefined = args.get(key);
  if (value === undefined || value === null) {
    return null;
  }
  if (typeof value === 'number') {
    const parsed: number = value as number;
    return Number.isFinite(parsed) ? parsed : null;
  }
  if (typeof value === 'string') {
    const parsed: number = Number(value as string);
    return Number.isFinite(parsed) ? parsed : null;
  }
  return null;
}

// ===== readaloud.control =====

function readAloudViewModelOf(): ReadAloudViewModel {
  if (ControlState.readAloudViewModel === null) {
    ControlState.readAloudViewModel = new ReadAloudViewModel();
  }
  return ControlState.readAloudViewModel;
}

/**
 * 按需把 ViewModel 装到指定书上（load 一次）：首次调用或换书（bookUrl 非空且与已载书不同）时重载；
 * 空 bookUrl 且已载书时保留当前书（pause/resume 等控制不必重复带 bookUrl）。force = action 'load'。
 */
async function ensureReadAloudLoaded(vm: ReadAloudViewModel, requestedBookUrl: string,
  force: boolean): Promise<void> {
  const target: string = requestedBookUrl.length > 0 ? requestedBookUrl : vm.state.bookUrl;
  const needsLoad: boolean = force || !ControlState.readAloudLoaded
    || (requestedBookUrl.length > 0 && vm.state.bookUrl !== requestedBookUrl);
  if (!needsLoad) {
    return;
  }
  let title: string = '';
  if (target.length > 0) {
    const book: Book | null = await AppModule.books.getBook(target);
    title = book === null ? '' : book.name;
  }
  await vm.load(target, title);
  ControlState.readAloudLoaded = true;
}

function readAloudIntent(kind: string): ReadAloudIntent {
  const intent: ReadAloudIntent = new ReadAloudIntent();
  intent.kind = kind;
  return intent;
}

function collectReadAloudEffects(out: string[], effects: ReadAloudEffect[]): void {
  for (let i = 0; i < effects.length; i++) {
    const message: string = effects[i].message;
    if (message.length > 0) {
      out.push(message);
    }
  }
}

function readAloudControlPayload(vm: ReadAloudViewModel, effects: string[],
  bound: boolean | null): BusMap {
  const payload: BusMap = readAloudStatePayload(readAloudSessionStore.state);
  const state: ReadAloudUiState = vm.state;
  payload.set('bookUrl', state.bookUrl);
  payload.set('speechRate', state.speechRate);
  payload.set('followSystemRate', state.followSystemRate);
  payload.set('engineType', state.engineType);
  payload.set('selectedVoiceId', state.selectedVoiceId);
  payload.set('effects', effects);
  payload.set('bound', bound);
  return payload;
}

async function runReadAloudControl(params: BusMap): Promise<BusMap> {
  const action: string = (paramString(params, 'action') ?? '').trim();
  if (action === '') {
    throw new Error('readaloud.control 需要 action');
  }
  const bookUrlParam: string = (paramString(params, 'bookUrl') ?? '').trim();
  const args: BusMap = objectArgsOf(params);
  const vm: ReadAloudViewModel = readAloudViewModelOf();
  BusStateEvents.ensureAttached();
  await ensureReadAloudLoaded(vm, bookUrlParam, action === 'load');
  const bookUrl: string = bookUrlParam.length > 0 ? bookUrlParam : vm.state.bookUrl;
  const effects: string[] = [];
  let bound: boolean | null = null;

  if (action === 'load') {
    // ensureReadAloudLoaded(force=true) 已完成重载
  } else if (action === 'togglePlay' || action === 'play' || action === 'resume') {
    const shouldDispatch: boolean = action === 'togglePlay'
      || vm.state.status !== ReadAloudSessionStatusKind.Playing;
    if (shouldDispatch) {
      const starting: boolean = vm.state.status !== ReadAloudSessionStatusKind.Playing
        && vm.state.status !== ReadAloudSessionStatusKind.Paused;
      if (starting && bookUrl.length === 0) {
        throw new Error('readaloud.control ' + action + ' 开始朗读需要 bookUrl');
      }
      const list: ReadAloudEffect[] = await vm.dispatch(readAloudIntent(ReadAloudIntentKind.TogglePlay));
      collectReadAloudEffects(effects, list);
    }
  } else if (action === 'pause') {
    if (vm.state.status === ReadAloudSessionStatusKind.Playing) {
      const list: ReadAloudEffect[] = await vm.dispatch(readAloudIntent(ReadAloudIntentKind.TogglePlay));
      collectReadAloudEffects(effects, list);
    }
  } else if (action === 'stop') {
    ReadAloud.shared().stop();
  } else if (action === 'prevParagraph') {
    collectReadAloudEffects(effects, await vm.dispatch(readAloudIntent(ReadAloudIntentKind.PrevParagraph)));
  } else if (action === 'nextParagraph') {
    collectReadAloudEffects(effects, await vm.dispatch(readAloudIntent(ReadAloudIntentKind.NextParagraph)));
  } else if (action === 'prevChapter') {
    collectReadAloudEffects(effects, await vm.dispatch(readAloudIntent(ReadAloudIntentKind.PrevChapter)));
  } else if (action === 'nextChapter') {
    collectReadAloudEffects(effects, await vm.dispatch(readAloudIntent(ReadAloudIntentKind.NextChapter)));
  } else if (action === 'selectChapter') {
    const index: number | null = paramInt(args, 'chapterIndex');
    if (index === null) {
      throw new Error('readaloud.control selectChapter 需要 params.chapterIndex');
    }
    await ReadAloud.shared().selectChapter(index);
  } else if (action === 'setSpeechRate') {
    const value: number | null = numberArg(args, 'value');
    if (value === null) {
      throw new Error('readaloud.control setSpeechRate 需要 params.value 数字');
    }
    const intent: ReadAloudIntent = readAloudIntent(ReadAloudIntentKind.SetSpeechRate);
    intent.value = value;
    collectReadAloudEffects(effects, await vm.dispatch(intent));
  } else if (action === 'setFollowSystemRate') {
    const flag: boolean | null = paramBool(args, 'flag');
    if (flag === null) {
      throw new Error('readaloud.control setFollowSystemRate 需要 params.flag 布尔');
    }
    const intent: ReadAloudIntent = readAloudIntent(ReadAloudIntentKind.SetFollowSystemRate);
    intent.flag = flag;
    collectReadAloudEffects(effects, await vm.dispatch(intent));
  } else if (action === 'setTimerMinutes') {
    const value: number | null = numberArg(args, 'value');
    if (value === null) {
      throw new Error('readaloud.control setTimerMinutes 需要 params.value 数字');
    }
    const intent: ReadAloudIntent = readAloudIntent(ReadAloudIntentKind.SetTimerMinutes);
    intent.value = value;
    collectReadAloudEffects(effects, await vm.dispatch(intent));
  } else if (action === 'setTimerChapters') {
    const value: number | null = numberArg(args, 'value');
    if (value === null) {
      throw new Error('readaloud.control setTimerChapters 需要 params.value 数字');
    }
    const intent: ReadAloudIntent = readAloudIntent(ReadAloudIntentKind.SetTimerChapters);
    intent.value = value;
    collectReadAloudEffects(effects, await vm.dispatch(intent));
  } else if (action === 'selectVoice') {
    const voiceId: string = (paramString(args, 'voiceId') ?? '').trim();
    if (voiceId === '') {
      throw new Error('readaloud.control selectVoice 需要 params.voiceId');
    }
    const intent: ReadAloudIntent = readAloudIntent(ReadAloudIntentKind.SelectVoice);
    intent.text = voiceId;
    collectReadAloudEffects(effects, await vm.dispatch(intent));
  } else if (action === 'bindCastVoice') {
    const roleId: string = (paramString(args, 'roleId') ?? '').trim();
    const voiceId: string = (paramString(args, 'voiceId') ?? '').trim();
    if (roleId === '' || voiceId === '') {
      throw new Error('readaloud.control bindCastVoice 需要 params.roleId 与 params.voiceId');
    }
    if (bookUrl.length === 0) {
      throw new Error('readaloud.control bindCastVoice 需要 bookUrl');
    }
    bound = await bindCastRole(bookUrl, roleId, voiceId);
    effects.push(bound ? '已绑定' : '角色不存在');
  } else {
    throw new Error('readaloud.control 未知 action：' + action);
  }

  return readAloudControlPayload(vm, effects, bound);
}

class ReadAloudControlHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    const raw: Object | null | undefined = params.get('params');
    if (raw !== undefined && raw !== null && asBusMap(raw) === null) {
      err('BUS_BAD_REQUEST', 'readaloud.control 的 params 需要 Map', null);
      return;
    }
    runReadAloudControl(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

// ===== audio.control =====

function audioStateSignature(state: AudioPlayUiState): string {
  return state.status.toString() + '|' + state.bookUrl + '|' + state.chapterIndex.toString() + '|'
    + state.chapterTitle + '|' + state.position.toString() + '|' + state.duration.toString() + '|'
    + state.playMode.toString() + '|' + state.speed.toString() + '|' + state.timerMinutes.toString()
    + '|' + (state.isLoading ? '1' : '0') + '|' + (state.canPrevious ? '1' : '0')
    + '|' + (state.canNext ? '1' : '0');
}

function audioStatePayload(state: AudioPlayUiState): BusMap {
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('status', state.status);
  payload.set('position', state.position);
  payload.set('duration', state.duration);
  payload.set('bookUrl', state.bookUrl);
  payload.set('chapterIndex', state.chapterIndex);
  payload.set('chapterTitle', state.chapterTitle);
  payload.set('playMode', state.playMode);
  payload.set('speed', state.speed);
  payload.set('timerMinutes', state.timerMinutes);
  payload.set('isLoading', state.isLoading);
  payload.set('canPrevious', state.canPrevious);
  payload.set('canNext', state.canNext);
  return payload;
}

/** audio.state 上行：连续同值状态去重（coordinator refresh + onIntent refresh 会连发同一状态），变化才 publish */
function publishAudioState(state: AudioPlayUiState): void {
  const signature: string = audioStateSignature(state);
  if (signature === ControlState.lastAudioState) {
    return;
  }
  ControlState.lastAudioState = signature;
  BusSubscriptions.publishTopic(AUDIO_STATE_TOPIC, audioStatePayload(state));
}

function audioViewModelOf(): AudioPlayViewModel {
  if (ControlState.audioViewModel === null) {
    const vm: AudioPlayViewModel = AppModule.buildAudioPlayViewModel();
    ControlState.audioViewModel = vm;
    vm.subscribeState((state: AudioPlayUiState): void => {
      publishAudioState(state);
    });
  }
  return ControlState.audioViewModel;
}

async function runAudioControl(params: BusMap): Promise<BusMap> {
  const action: string = (paramString(params, 'action') ?? '').trim();
  if (action === '') {
    throw new Error('audio.control 需要 action');
  }
  const bookUrl: string = (paramString(params, 'bookUrl') ?? '').trim();
  if (bookUrl === '') {
    throw new Error('audio.control 需要 bookUrl');
  }
  const args: BusMap = objectArgsOf(params);
  const book: Book | null = await AppModule.books.getBook(bookUrl);
  if (book === null) {
    throw new Error('audio.control 书籍不存在：' + bookUrl);
  }
  AppModule.audioPlayBookLookup.setBook(book);
  const vm: AudioPlayViewModel = audioViewModelOf();
  await vm.ensureBook(bookUrl, paramBool(args, 'inBookshelf') ?? false);
  const state: AudioPlayUiState = vm.state;

  if (action === 'init') {
    // ensureBook 已覆盖 init 语义（单一 VM 跨书复用）
  } else if (action === 'refresh') {
    vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.REFRESH));
  } else if (action === 'togglePlay') {
    vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.TOGGLE_PLAY));
  } else if (action === 'play') {
    if (!state.isPlaying()) {
      vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.TOGGLE_PLAY));
    }
  } else if (action === 'pause') {
    if (state.isPlaying()) {
      vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.TOGGLE_PLAY));
    }
  } else if (action === 'stop') {
    vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.STOP));
  } else if (action === 'prevChapter' || action === 'previousChapter') {
    vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.PREVIOUS_CHAPTER));
  } else if (action === 'nextChapter') {
    vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.NEXT_CHAPTER));
  } else if (action === 'selectChapter') {
    const index: number | null = paramInt(args, 'chapterIndex');
    if (index === null) {
      throw new Error('audio.control selectChapter 需要 params.chapterIndex');
    }
    vm.onIntent(AudioPlayIntent.selectChapter(index));
  } else if (action === 'seek') {
    const positionMs: number | null = numberArg(args, 'positionMs');
    if (positionMs === null) {
      throw new Error('audio.control seek 需要 params.positionMs 数字');
    }
    vm.onIntent(AudioPlayIntent.seekTo(positionMs));
  } else if (action === 'setSpeed') {
    const speed: number | null = numberArg(args, 'speed');
    if (speed === null) {
      throw new Error('audio.control setSpeed 需要 params.speed 数字');
    }
    vm.onIntent(AudioPlayIntent.setSpeed(speed));
  } else if (action === 'setPlayMode' || action === 'changePlayMode') {
    vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.CHANGE_PLAY_MODE));
  } else if (action === 'setTimer') {
    const minutes: number | null = numberArg(args, 'minutes');
    if (minutes === null) {
      throw new Error('audio.control setTimer 需要 params.minutes 数字');
    }
    vm.onIntent(AudioPlayIntent.setTimer(minutes));
  } else if (action === 'setOpenCredits') {
    const seconds: number | null = numberArg(args, 'seconds');
    if (seconds === null) {
      throw new Error('audio.control setOpenCredits 需要 params.seconds 数字');
    }
    vm.onIntent(AudioPlayIntent.setOpenCredits(seconds));
  } else if (action === 'setCloseCredits') {
    const seconds: number | null = numberArg(args, 'seconds');
    if (seconds === null) {
      throw new Error('audio.control setCloseCredits 需要 params.seconds 数字');
    }
    vm.onIntent(AudioPlayIntent.setCloseCredits(seconds));
  } else if (action === 'setAudioGain') {
    const gainMb: number | null = numberArg(args, 'gainMb');
    if (gainMb === null) {
      throw new Error('audio.control setAudioGain 需要 params.gainMb 数字');
    }
    vm.onIntent(AudioPlayIntent.setAudioGain(gainMb));
  } else if (action === 'cycleBgMode') {
    vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.CYCLE_BG_MODE));
  } else if (action === 'setCoverRatio') {
    const coverRatio: number | null = numberArg(args, 'coverRatio');
    if (coverRatio === null) {
      throw new Error('audio.control setCoverRatio 需要 params.coverRatio 数字');
    }
    vm.onIntent(AudioPlayIntent.setCoverRatio(coverRatio));
  } else if (action === 'sourceEdited') {
    vm.onIntent(AudioPlayIntent.simple(AudioPlayIntentType.SOURCE_EDITED));
  } else {
    throw new Error('audio.control 未知 action：' + action);
  }

  return audioStatePayload(vm.state);
}

class AudioControlHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    const raw: Object | null | undefined = params.get('params');
    if (raw !== undefined && raw !== null && asBusMap(raw) === null) {
      err('BUS_BAD_REQUEST', 'audio.control 的 params 需要 Map', null);
      return;
    }
    runAudioControl(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function controlMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'readaloud.control', params: 'action:string, bookUrl:string?, params:object?', returns: 'object(status,bookUrl,chapterIndex,chapterPosition,chapterLength,chapterTitle,paragraphText,timerMinutes,timerChapters,followReadAloudPosition,speechRate,followSystemRate,engineType,selectedVoiceId,effects,bound)', handler: new ReadAloudControlHandler() },
    { name: 'audio.control', params: 'action:string, bookUrl:string, params:object?', returns: 'object(status,position,duration,bookUrl,chapterIndex,chapterTitle,playMode,speed,timerMinutes,isLoading,canPrevious,canNext)', handler: new AudioControlHandler() }
  ];
}
