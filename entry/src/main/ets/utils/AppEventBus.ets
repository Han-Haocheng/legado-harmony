import { Logger } from './AppLog';
import { EventBus, AppEventType as EventBusEventType } from '../constant/EventBus';

/** 事件类型（定义在 constant/EventBus.ets；此处保留同名导出，既有 import 路径不变）。 */
export type AppEventType = EventBusEventType;

/**
 * 兼容别名：值全部来自 constant/EventBus.ets 单源（constant/AppEvent.ets 旧副本已删除）。
 * 既有消费方（bridge/BusSubscriptions.ets 等）仍按 `APP_EVENT_*` 导入，不在别处重复写字面量。
 */
export const APP_EVENT_ALOUD_STATE: AppEventType = EventBus.ALOUD_STATE;
export const APP_EVENT_AUDIO_BUFFER_PROGRESS: AppEventType = EventBus.AUDIO_BUFFER_PROGRESS;
export const APP_EVENT_AUDIO_DS: AppEventType = EventBus.AUDIO_DS;
export const APP_EVENT_AUDIO_PROGRESS: AppEventType = EventBus.AUDIO_PROGRESS;
export const APP_EVENT_AUDIO_SIZE: AppEventType = EventBus.AUDIO_SIZE;
export const APP_EVENT_AUDIO_SPEED: AppEventType = EventBus.AUDIO_SPEED;
export const APP_EVENT_AUDIO_STATE: AppEventType = EventBus.AUDIO_STATE;
export const APP_EVENT_AUDIO_SUB_TITLE: AppEventType = EventBus.AUDIO_SUB_TITLE;
export const APP_EVENT_BATTERY_CHANGED: AppEventType = EventBus.BATTERY_CHANGED;
export const APP_EVENT_NOTIFY_MAIN: AppEventType = EventBus.NOTIFY_MAIN;
export const APP_EVENT_READ_ALOUD_DS: AppEventType = EventBus.READ_ALOUD_DS;
export const APP_EVENT_SOURCE_CHANGED: AppEventType = EventBus.SOURCE_CHANGED;
export const APP_EVENT_TIME_CHANGED: AppEventType = EventBus.TIME_CHANGED;
export const APP_EVENT_TTS_PROGRESS: AppEventType = EventBus.TTS_PROGRESS;

/**
 * AppEventBus —— 上游 EventBus（LiveEventBus / FlowEventBus）的 ArkTS 等价物。
 *
 * 上游对照（pin 2e2c63c3）：
 *   - 事件常量 app/src/main/java/io/legado/app/constant/EventBus.kt（37 个常量，实际投递 29 类）
 *   - 投递 app/src/main/java/io/legado/app/utils/EventBusExtensions.kt:16 `inline fun postEvent(tag, event)`
 *   - 备用投递 app/src/main/java/io/legado/app/utils/eventBus/FlowEventBus.kt:28 `FlowEventBus.post`
 *
 * ## 事件集（14 类：EventBus.kt:7-19 全 13 类 + 换源 1 类；事件名见 constant/EventBus.ets）
 *
 * | 事件 | 上游 payload 证据（pin） | 本端 payload |
 * |---|---|---|
 * | SOURCE_CHANGED | MangaReaderActionRepository.kt:100 等 postEvent(..., book.bookUrl) | SourceChangedEvent(bookUrl) |
 * | ALOUD_STATE | service/BaseReadAloudService.kt:385/743/766/786，payload=constant/Status.kt:4-6（STOP=0/PLAY=1/PAUSE=3） | AloudStateEvent(status) |
 * | TTS_PROGRESS | service/BaseReadAloudService.kt:811（progress）；消费端 ui/book/read/ReadBookViewModel.kt:1901 eventFlowSticky<Int> | TtsProgressEvent(progress) |
 * | AUDIO_DS | model/AudioPlay.kt:384（timer）/ service/AudioPlayService.kt:435（timeMinute），分钟 | AudioDsEvent(minutes) |
 * | READ_ALOUD_DS | service/BaseReadAloudService.kt:1236/1266/1272（timeMinute，Int）；消费端 ReadBookViewModel.kt:1870 eventFlow<Int> | ReadAloudDsEvent(minutes) |
 * | BATTERY_CHANGED | receiver/TimeBatteryReceiver.kt:26（level: Int，缺省 -1）；ReadBookViewModel.kt:1818 eventFlow<Int> | BatteryChangedEvent(level) |
 * | TIME_CHANGED | receiver/TimeBatteryReceiver.kt:22（空串，String）；ReadBookViewModel.kt:1812 eventFlow<String> | TimeChangedEvent(time) |
 * | AUDIO_SUB_TITLE | model/AudioPlay.kt:248（title: String） | AudioSubTitleEvent(title) |
 * | AUDIO_STATE | service/AudioPlayService.kt:190 等，payload=Status.STOP/PLAY/PAUSE（0/1/3） | AudioStateEvent(status) |
 * | AUDIO_PROGRESS | model/AudioPlay.kt:250 / service/AudioPlayService.kt:470（durChapterPos: Int） | AudioProgressEvent(progress) |
 * | AUDIO_BUFFER_PROGRESS | model/AudioPlay.kt:124（0）/ service/AudioPlayService.kt:469（bufferedPosition.toInt()） | AudioBufferProgressEvent(progress) |
 * | AUDIO_SIZE | model/AudioPlay.kt:249（durAudioSize）/ service/AudioPlayService.kt:381（duration.toInt()） | AudioSizeEvent(size) |
 * | AUDIO_SPEED | service/AudioPlayService.kt:351（playSpeed: Float） | AudioSpeedEvent(speed) |
 * | NOTIFY_MAIN | ui/config/themeConfig/ThemeConfigRouteScreen.kt:93（true，Boolean）；base/BaseComposeActivity.kt:201 observeEvent<Boolean> | NotifyMainEvent(value) |
 *
 * 上游其余 23 个事件名常量已随 constant/EventBus.ets 落 1:1 常量表（本批 M-1，见 cases/misc-m1-constants）；
 * 但它们仍不经本类投递：本仓已有通道（AUDIO_* 之外的朗读侧 listener、书架
 * AppStorage 'shelfRefreshTick'、本地网络 consumePermissionRequest）继续沿用，不在本类重复造。
 *
 * ## 与上游的形态差异（平台替身，不假装是上游语义）
 *
 * | 项 | 上游 | 本端 | 原因 |
 * |---|---|---|---|
 * | 线程 | LiveEventBus 走 LiveData.postValue -> 主线程异步；FlowEventBus 走 Main.immediate 协程 | 同步直接投递：post 返回时订阅者已全部执行完 | ArkTS 单线程 UI，没有 LiveData/协程生命周期；订阅者约定不许长时间阻塞 |
 * | 生命周期 | observe(owner) 随 Activity/Fragment 自动解绑（observeEvent/observeEventSticky） | 显式 subscribe 返回退订函数；页面在 aboutToDisappear 退订 | 鸿蒙 ArkUI 无 owner 概念，沿用本仓既有 listener 模式 |
 * | 类型 | LiveEventBus.get<T>(tag) 靠 reified 泛型，tag 与 payload 由调用方自律 | 每类事件一个 payload 类 + 联合 AppEventPayload；post 用 event.type 路由 | ArkTS 无结构类型，类身份（instanceof）是唯一可靠的收窄依据 |
 * | sticky | observeEventSticky / eventFlowSticky 补发最近一次值 | 不提供 sticky | 本仓没有需要补发状态的消费端；伪造 sticky 会把平台差异写成上游语义 |
 * | 延迟/顺序投递 | postDelay / postOrderly | 不提供 | 本仓无调用点；需要时再单独补，并补齐 timeout/取消语义 |
 *
 * ## 分发语义（对拍判据，脚本 .tmp-work/event-bus/oracle.mjs）
 *
 *   1. 同类型订阅者按注册顺序同步调用；post 返回 == 本轮全部（未被退订的）订阅者都执行完。
 *   2. post 开始时对订阅表做快照：post 期间新增的订阅者不收到本次事件，下一次 post 才收到。
 *   3. 退订立即生效：即使该订阅者已在本轮快照里，被退订后也不会再被调用。
 *   4. 订阅者抛错被隔离：记录日志后继续调用后续订阅者；post 不向调用方抛错；抛错的订阅者保留（下次仍会调用）。
 *   5. 嵌套 post 深度优先：订阅者内部 post 的事件先执行完内层，再继续外层。
 *
 * 已知边界：订阅回调里同步抛出的错误会被吞掉（只进 hilog），如果订阅者需要可观测的失败信号，
 * 自行 try/catch 并上报，不要依赖本类。
 */

/** 换源完成（上游 changeSource 末尾 `postEvent(EventBus.SOURCE_CHANGED, book.bookUrl)`）：payload 是书 URL。 */
export class SourceChangedEvent {
  readonly type: AppEventType;
  readonly bookUrl: string;

  constructor(bookUrl: string) {
    this.type = APP_EVENT_SOURCE_CHANGED;
    this.bookUrl = bookUrl;
  }
}

/**
 * 朗读状态（上游 service/BaseReadAloudService.kt:385/743/766/786）。
 * payload 是上游 constant/Status.kt:4-6 的 code：STOP=0 / PLAY=1 / PAUSE=3（不是本仓 ReadAloudSessionStatus 的字符串）。
 */
export class AloudStateEvent {
  readonly type: AppEventType;
  readonly status: number;

  constructor(status: number) {
    this.type = APP_EVENT_ALOUD_STATE;
    this.status = status;
  }
}

/** 朗读进度（上游 BaseReadAloudService.kt:811 postEvent(TTS_PROGRESS, progress)；消费端按 Int 收）。 */
export class TtsProgressEvent {
  readonly type: AppEventType;
  readonly progress: number;

  constructor(progress: number) {
    this.type = APP_EVENT_TTS_PROGRESS;
    this.progress = progress;
  }
}

/** 听书定时（上游 AudioPlay.kt:384 / AudioPlayService.kt:435 传 timeMinute，单位分钟）。 */
export class AudioDsEvent {
  readonly type: AppEventType;
  readonly minutes: number;

  constructor(minutes: number) {
    this.type = APP_EVENT_AUDIO_DS;
    this.minutes = minutes;
  }
}

/** 朗读定时（上游 service/BaseReadAloudService.kt:1236/1266/1272 传 timeMinute，Int；消费端 ReadBookViewModel.kt:1870 按 Int 收）。 */
export class ReadAloudDsEvent {
  readonly type: AppEventType;
  readonly minutes: number;

  constructor(minutes: number) {
    this.type = APP_EVENT_READ_ALOUD_DS;
    this.minutes = minutes;
  }
}

/** 电量变化（上游 receiver/TimeBatteryReceiver.kt:26 postEvent(BATTERY_CHANGED, level)，level: Int，取不到时 -1）。 */
export class BatteryChangedEvent {
  readonly type: AppEventType;
  readonly level: number;

  constructor(level: number) {
    this.type = APP_EVENT_BATTERY_CHANGED;
    this.level = level;
  }
}

/** 时间变化（上游 receiver/TimeBatteryReceiver.kt:22 postEvent(TIME_CHANGED, 空串)，payload 是 String）。 */
export class TimeChangedEvent {
  readonly type: AppEventType;
  readonly time: string;

  constructor(time: string) {
    this.type = APP_EVENT_TIME_CHANGED;
    this.time = time;
  }
}

/** 听书字幕标题（上游 AudioPlay.kt:248 postEvent(AUDIO_SUB_TITLE, title)，title 是 String）。 */
export class AudioSubTitleEvent {
  readonly type: AppEventType;
  readonly title: string;

  constructor(title: string) {
    this.type = APP_EVENT_AUDIO_SUB_TITLE;
    this.title = title;
  }
}

/** 听书播放状态（上游 AudioPlayService.kt:190 等；payload 是 Status.STOP=0 / PLAY=1 / PAUSE=3）。 */
export class AudioStateEvent {
  readonly type: AppEventType;
  readonly status: number;

  constructor(status: number) {
    this.type = APP_EVENT_AUDIO_STATE;
    this.status = status;
  }
}

/** 听书播放进度（上游 AudioPlay.kt:250 / AudioPlayService.kt:470，durChapterPos: Int）。 */
export class AudioProgressEvent {
  readonly type: AppEventType;
  readonly progress: number;

  constructor(progress: number) {
    this.type = APP_EVENT_AUDIO_PROGRESS;
    this.progress = progress;
  }
}

/** 听书缓冲进度（上游 AudioPlay.kt:124 传 0；AudioPlayService.kt:469 bufferedPosition.toInt()）。 */
export class AudioBufferProgressEvent {
  readonly type: AppEventType;
  readonly progress: number;

  constructor(progress: number) {
    this.type = APP_EVENT_AUDIO_BUFFER_PROGRESS;
    this.progress = progress;
  }
}

/** 听书音频总长（上游 AudioPlay.kt:249 durAudioSize / AudioPlayService.kt:381 duration.toInt()）。 */
export class AudioSizeEvent {
  readonly type: AppEventType;
  readonly size: number;

  constructor(size: number) {
    this.type = APP_EVENT_AUDIO_SIZE;
    this.size = size;
  }
}

/** 听书倍速（上游 AudioPlayService.kt:351 postEvent(AUDIO_SPEED, playSpeed)，playSpeed 是 Float）。 */
export class AudioSpeedEvent {
  readonly type: AppEventType;
  readonly speed: number;

  constructor(speed: number) {
    this.type = APP_EVENT_AUDIO_SPEED;
    this.speed = speed;
  }
}

/** 主题/系统栏变更后通知主界面（上游 ThemeConfigRouteScreen.kt:93 postEvent(NOTIFY_MAIN, true)，Boolean；BaseComposeActivity.kt:201 按 Boolean 收）。 */
export class NotifyMainEvent {
  readonly type: AppEventType;
  readonly value: boolean;

  constructor(value: boolean) {
    this.type = APP_EVENT_NOTIFY_MAIN;
    this.value = value;
  }
}

/** 全量事件 payload 联合：新增事件时把新类加进来（见文件末尾三步）。 */
export type AppEventPayload = SourceChangedEvent | AloudStateEvent | TtsProgressEvent | AudioDsEvent
  | ReadAloudDsEvent | BatteryChangedEvent | TimeChangedEvent | AudioSubTitleEvent | AudioStateEvent
  | AudioProgressEvent | AudioBufferProgressEvent | AudioSizeEvent | AudioSpeedEvent | NotifyMainEvent;

/** 订阅回调。参数是 10 类事件的联合，订阅方按 event.type / instanceof 收窄到具体 payload 类。 */
export type AppEventListener = (event: AppEventPayload) => void;

/**
 * 一次订阅的登记项。
 * 退订按对象身份从订阅表移除，因此同一个函数重复订阅会得到两条独立登记、可分别退订；
 * active 标记让「投递过程中的退订」对已拍下的快照同样生效。
 */
class AppEventBinding {
  readonly listener: AppEventListener;
  active: boolean = true;

  constructor(listener: AppEventListener) {
    this.listener = listener;
  }
}

export class AppEventBus {
  private static bindings: Map<AppEventType, AppEventBinding[]> = new Map<AppEventType, AppEventBinding[]>();

  /**
   * 订阅一类事件，返回退订函数（幂等：重复调用只退订一次）。
   * 用法：`const off = AppEventBus.subscribe(APP_EVENT_ALOUD_STATE, (e: AppEventPayload): void => {...})`。
   */
  static subscribe(type: AppEventType, listener: AppEventListener): () => void {
    const list: AppEventBinding[] = AppEventBus.listFor(type);
    const binding: AppEventBinding = new AppEventBinding(listener);
    list.push(binding);
    return (): void => {
      AppEventBus.unsubscribe(type, binding);
    };
  }

  /** 同步投递一类事件；返回时本轮应通知的订阅者都已执行完。 */
  static post(event: AppEventPayload): void {
    const list: AppEventBinding[] | undefined = AppEventBus.bindings.get(event.type);
    if (list === undefined) {
      return;
    }
    // 快照：post 期间新增的订阅者不收到本次事件
    const snapshot: AppEventBinding[] = list.slice();
    for (let i = 0; i < snapshot.length; i++) {
      const binding: AppEventBinding = snapshot[i];
      // 退订立即生效：本轮快照里已被退订的订阅者不再调用
      if (!binding.active) {
        continue;
      }
      try {
        binding.listener(event);
      } catch (err) {
        const reason: string = err instanceof Error ? err.message : String(err);
        AppEventBus.reportListenerError(event.type, i, reason);
      }
    }
  }

  /** 清空全部订阅（宿主退出/测试隔离用；与上游进程结束等价）。 */
  static clear(): void {
    AppEventBus.bindings.forEach((list: AppEventBinding[]): void => {
      for (let i = 0; i < list.length; i++) {
        list[i].active = false;
      }
    });
    AppEventBus.bindings.clear();
  }

  private static listFor(type: AppEventType): AppEventBinding[] {
    const existing: AppEventBinding[] | undefined = AppEventBus.bindings.get(type);
    if (existing !== undefined) {
      return existing;
    }
    const created: AppEventBinding[] = [];
    AppEventBus.bindings.set(type, created);
    return created;
  }

  private static unsubscribe(type: AppEventType, binding: AppEventBinding): void {
    binding.active = false;
    const list: AppEventBinding[] | undefined = AppEventBus.bindings.get(type);
    if (list === undefined) {
      return;
    }
    const index: number = list.indexOf(binding);
    if (index >= 0) {
      list.splice(index, 1);
    }
    if (list.length === 0) {
      AppEventBus.bindings.delete(type);
    }
  }

  /** 单个订阅者异常隔离：只记日志，不向 post 调用方抛出，也不自动退订。 */
  private static reportListenerError(type: AppEventType, index: number, reason: string): void {
    Logger.error(`AppEventBus: listener #${index} for "${type}" threw: ${reason}`);
  }
}

/*
 * 新增一类事件（也不要重构本类）：
 *   1) 在 constant/EventBus.ets 的 AppEventType 里加字面量，并补对应的 EventBus 常量（名/值 1:1 对齐上游 EventBus.kt）与
 *      本文件里的 `APP_EVENT_<NAME>` 兼容别名；
 *   2) 在本文件加一个 payload 类（readonly type + readonly 字段 + 构造赋值）；
 *   3) 把该类并进 `AppEventPayload` 联合；订阅方用 `event.type` / `instanceof` 收窄。
 */
