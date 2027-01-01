/*
 * BusSubscriptions.ets —— EventChannel('legado/bus/events') 的单流 + topic 复用（issue #511 B0）。
 *
 * 单流：ArkTS 只挂一个 EventSink，所有 topic 共用；Dart 侧按 payload.topic 分流。
 * topic 复用现有 AppEventBus 的 14 类事件常量（含 sourceChanged），不新造 AppEventBus 事件名；
 * 另有 6 个 **bridge 原生 topic**：`reader.progress`（issue #537）、`debug.event` / `search.progress`（issue #571 批 4a）、
 * `readaloud.state` / `audio.state`（issue #571 批 4c）、`ai.stream`（issue #571 批 4d）——
 * payload 由桥自己组装（不走 AppEventBus 的 payload 联合类型），因此不需要改 utils/AppEventBus.ets。
 * 订阅走 RPC（bus.subscribe / bus.unsubscribe），退订按 topic 粒度；sink 取消时全部退订。
 *
 * 事件帧向后兼容扩展（issue #571 批 4a）：bridge 原生 topic 的帧在 `{topic, seq, payload}` 之上恒带
 * `done:boolean` / `error:string|null`（publishTopic 的 done/error 缺省 false/null）；AppEventBus 产生的旧帧
 * 仍只有三字段，Dart 侧 BusEvent 对缺省帧按 done=false / error=null 解析。
 * 终帧语义：整 run 结束（含失败/被停止/被替换）发 done=true，失败时 error 填可读串（不替代 RPC err 信封）。
 */

import { EventSink } from '@ohos/flutter_ohos';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  APP_EVENT_ALOUD_STATE, APP_EVENT_AUDIO_BUFFER_PROGRESS, APP_EVENT_AUDIO_DS, APP_EVENT_AUDIO_PROGRESS,
  APP_EVENT_AUDIO_SIZE, APP_EVENT_AUDIO_SPEED, APP_EVENT_AUDIO_STATE, APP_EVENT_AUDIO_SUB_TITLE,
  APP_EVENT_BATTERY_CHANGED, APP_EVENT_NOTIFY_MAIN, APP_EVENT_READ_ALOUD_DS, APP_EVENT_SOURCE_CHANGED,
  APP_EVENT_TIME_CHANGED, APP_EVENT_TTS_PROGRESS,
  AloudStateEvent, AppEventBus, AppEventListener, AppEventPayload, AppEventType, AudioBufferProgressEvent,
  AudioDsEvent, AudioProgressEvent, AudioSizeEvent, AudioSpeedEvent, AudioStateEvent, AudioSubTitleEvent,
  BatteryChangedEvent, NotifyMainEvent, ReadAloudDsEvent, SourceChangedEvent, TimeChangedEvent, TtsProgressEvent
} from '../utils/AppEventBus';
import { BusMap } from './BusSpec';

const DOMAIN: number = 0x0000;
const TAG: string = 'LegadoBus';

/** bridge 原生 topic（payload 由桥组装，不经 AppEventBus 联合类型）：阅读进度上行后的下行广播（issue #537） */
export const READER_PROGRESS_TOPIC: string = 'reader.progress';
/** bridge 原生 topic：书源调试会话事件流（issue #571 批 4a；payload {sessionId, kind, payload:{message,timestamp,elapsedMillis}}） */
export const DEBUG_EVENT_TOPIC: string = 'debug.event';
/** bridge 原生 topic：多源搜索逐源完成 + 终帧（issue #571 批 4a；payload 带 runId 区分并发 run） */
export const SEARCH_PROGRESS_TOPIC: string = 'search.progress';
/** bridge 原生 topic：朗读会话状态上行（issue #571 批 4c；payload {status,chapterIndex,chapterPosition,paragraphText,chapterTitle,chapterLength,timerMinutes,timerChapters,followReadAloudPosition}） */
export const READALOUD_STATE_TOPIC: string = 'readaloud.state';
/** bridge 原生 topic：听书播放状态上行（issue #571 批 4c；payload {status,position,duration,bookUrl,chapterIndex,chapterTitle,playMode,speed,timerMinutes,isLoading,canPrevious,canNext}） */
export const AUDIO_STATE_TOPIC: string = 'audio.state';
/** bridge 原生 topic：AI 对话生成增量/终帧（issue #571 批 4d；增量 payload {runId,conversationId,delta}，终帧 payload {runId,conversationId,partsJson,error} 且帧 done=true） */
export const AI_STREAM_TOPIC: string = 'ai.stream';

const BUS_TOPICS: string[] = [
  APP_EVENT_SOURCE_CHANGED,
  APP_EVENT_ALOUD_STATE,
  APP_EVENT_TTS_PROGRESS,
  APP_EVENT_AUDIO_DS,
  APP_EVENT_READ_ALOUD_DS,
  APP_EVENT_BATTERY_CHANGED,
  APP_EVENT_TIME_CHANGED,
  APP_EVENT_AUDIO_SUB_TITLE,
  APP_EVENT_AUDIO_STATE,
  APP_EVENT_AUDIO_PROGRESS,
  APP_EVENT_AUDIO_BUFFER_PROGRESS,
  APP_EVENT_AUDIO_SIZE,
  APP_EVENT_AUDIO_SPEED,
  APP_EVENT_NOTIFY_MAIN,
  READER_PROGRESS_TOPIC,
  DEBUG_EVENT_TOPIC,
  SEARCH_PROGRESS_TOPIC,
  READALOUD_STATE_TOPIC,
  AUDIO_STATE_TOPIC,
  AI_STREAM_TOPIC
];

/** 上游 payload 类 -> 信封 Map 的逐类投影（topic 恒在，字段名与上游 payload 同名） */
function payloadOf(event: AppEventPayload): BusMap {
  const payload: BusMap = new Map<string, Object>();
  payload.set('topic', event.type);
  if (event.type === APP_EVENT_SOURCE_CHANGED) {
    const e: SourceChangedEvent = event as SourceChangedEvent;
    payload.set('bookUrl', e.bookUrl);
  } else if (event.type === APP_EVENT_ALOUD_STATE) {
    const e: AloudStateEvent = event as AloudStateEvent;
    payload.set('status', e.status);
  } else if (event.type === APP_EVENT_TTS_PROGRESS) {
    const e: TtsProgressEvent = event as TtsProgressEvent;
    payload.set('progress', e.progress);
  } else if (event.type === APP_EVENT_AUDIO_DS) {
    const e: AudioDsEvent = event as AudioDsEvent;
    payload.set('minutes', e.minutes);
  } else if (event.type === APP_EVENT_READ_ALOUD_DS) {
    const e: ReadAloudDsEvent = event as ReadAloudDsEvent;
    payload.set('minutes', e.minutes);
  } else if (event.type === APP_EVENT_BATTERY_CHANGED) {
    const e: BatteryChangedEvent = event as BatteryChangedEvent;
    payload.set('level', e.level);
  } else if (event.type === APP_EVENT_TIME_CHANGED) {
    const e: TimeChangedEvent = event as TimeChangedEvent;
    payload.set('time', e.time);
  } else if (event.type === APP_EVENT_AUDIO_SUB_TITLE) {
    const e: AudioSubTitleEvent = event as AudioSubTitleEvent;
    payload.set('title', e.title);
  } else if (event.type === APP_EVENT_AUDIO_STATE) {
    const e: AudioStateEvent = event as AudioStateEvent;
    payload.set('status', e.status);
  } else if (event.type === APP_EVENT_AUDIO_PROGRESS) {
    const e: AudioProgressEvent = event as AudioProgressEvent;
    payload.set('progress', e.progress);
  } else if (event.type === APP_EVENT_AUDIO_BUFFER_PROGRESS) {
    const e: AudioBufferProgressEvent = event as AudioBufferProgressEvent;
    payload.set('progress', e.progress);
  } else if (event.type === APP_EVENT_AUDIO_SIZE) {
    const e: AudioSizeEvent = event as AudioSizeEvent;
    payload.set('size', e.size);
  } else if (event.type === APP_EVENT_AUDIO_SPEED) {
    const e: AudioSpeedEvent = event as AudioSpeedEvent;
    payload.set('speed', e.speed);
  } else if (event.type === APP_EVENT_NOTIFY_MAIN) {
    const e: NotifyMainEvent = event as NotifyMainEvent;
    payload.set('value', e.value);
  }
  return payload;
}

export class BusSubscriptions {
  private static sink: EventSink | null = null;
  private static seq: number = 0;
  private static offs: Map<string, () => void> = new Map<string, () => void>();

  static knownTopics(): string[] {
    const out: string[] = [];
    for (let i = 0; i < BUS_TOPICS.length; i++) {
      out.push(BUS_TOPICS[i]);
    }
    return out;
  }

  static attachSink(sink: EventSink): void {
    BusSubscriptions.sink = sink;
    hilog.info(DOMAIN, TAG, 'events sink attached');
  }

  /** sink 取消：退掉全部 topic，Dart 侧无需显式 unsubscribe 也能干净收尾 */
  static detachSink(): void {
    BusSubscriptions.offs.forEach((off: () => void): void => {
      off();
    });
    BusSubscriptions.offs.clear();
    BusSubscriptions.subs.clear();
    BusSubscriptions.sink = null;
    hilog.info(DOMAIN, TAG, 'events sink detached');
  }

  static subscribe(topics: string[]): string[] {
    const accepted: string[] = [];
    for (let i = 0; i < topics.length; i++) {
      const topic: string = topics[i];
      if (!BusSubscriptions.isKnownTopic(topic)) {
        continue;
      }
      if (BusSubscriptions.subs.has(topic)) {
        accepted.push(topic);
        continue;
      }
      if (BusSubscriptions.isBridgeNativeTopic(topic)) {
        // bridge 原生 topic：不由 AppEventBus 产生，只登记订阅（下行由 publishTopic 直接推）
        BusSubscriptions.subs.add(topic);
        accepted.push(topic);
        continue;
      }
      const listener: AppEventListener = (event: AppEventPayload): void => {
        BusSubscriptions.publish(event);
      };
      BusSubscriptions.offs.set(topic, AppEventBus.subscribe(topic as AppEventType, listener));
      BusSubscriptions.subs.add(topic);
      accepted.push(topic);
    }
    return accepted;
  }

  static unsubscribe(topics: string[]): string[] {
    const removed: string[] = [];
    for (let i = 0; i < topics.length; i++) {
      const topic: string = topics[i];
      if (!BusSubscriptions.subs.has(topic)) {
        continue;
      }
      const off: (() => void) | undefined = BusSubscriptions.offs.get(topic);
      if (off !== undefined) {
        off();
        BusSubscriptions.offs.delete(topic);
      }
      BusSubscriptions.subs.delete(topic);
      removed.push(topic);
    }
    return removed;
  }

  static subscribedTopics(): string[] {
    const out: string[] = [];
    BusSubscriptions.subs.forEach((topic: string): void => {
      out.push(topic);
    });
    return out;
  }

  /** 已订阅 topic（含 bridge 原生）；offs 只记需要 AppEventBus 退订的那些 */
  private static subs: Set<string> = new Set<string>();

  /** bridge 原生 topic 集合：订阅只登记，不挂 AppEventBus（下行由 publishTopic 直接推） */
  private static isBridgeNativeTopic(topic: string): boolean {
    return topic === READER_PROGRESS_TOPIC || topic === DEBUG_EVENT_TOPIC
      || topic === SEARCH_PROGRESS_TOPIC || topic === READALOUD_STATE_TOPIC
      || topic === AUDIO_STATE_TOPIC || topic === AI_STREAM_TOPIC;
  }

  /**
   * bridge 原生 topic 的下行投递（issue #537；批 4a 扩容）：帧 = {topic, seq, payload, done, error}，
   * payload 由调用方组装，不经过 AppEventBus 的 payloadOf 联合类型。
   * done / error 缺省 false / null；整 run 结束发 done=true（失败时 error 填可读串）。
   * 返回 false = 当前没有 EventSink（丢弃，B0 无重放语义，与 publish() 一致）。
   */
  static publishTopic(topic: string, payload: BusMap, done: boolean = false,
    error: string | null = null): boolean {
    const sink: EventSink | null = BusSubscriptions.sink;
    if (sink === null) {
      return false;
    }
    const frame: BusMap = new Map<string, Object | null>();
    BusSubscriptions.seq = BusSubscriptions.seq + 1;
    frame.set('topic', topic);
    frame.set('seq', BusSubscriptions.seq);
    frame.set('payload', payload);
    frame.set('done', done);
    frame.set('error', error);
    sink.success(frame as Object);
    return true;
  }

  private static isKnownTopic(topic: string): boolean {
    for (let i = 0; i < BUS_TOPICS.length; i++) {
      if (BUS_TOPICS[i] === topic) {
        return true;
      }
    }
    return false;
  }

  /** 推给 Dart：{ topic, seq, payload }；sink 不在时丢弃并记日志（不缓存，B0 无重放语义） */
  private static publish(event: AppEventPayload): void {
    const sink: EventSink | null = BusSubscriptions.sink;
    if (sink === null) {
      return;
    }
    const frame: BusMap = new Map<string, Object>();
    BusSubscriptions.seq = BusSubscriptions.seq + 1;
    frame.set('topic', event.type);
    frame.set('seq', BusSubscriptions.seq);
    frame.set('payload', payloadOf(event));
    sink.success(frame as Object);
  }
}
