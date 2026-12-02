/**
 * AppEvent —— 事件名常量与类型联合（上游 constant/EventBus.kt 的收窄子集）。
 *
 * 本卡收 14 类：EventBus.kt:7-19 的全部 13 个常量（听书/朗读/系统信号）+ SOURCE_CHANGED(:27)。
 * 值逐字对齐上游常量值（不是 Kotlin 常量名的大驼峰）：
 *   ALOUD_STATE           :7  "aloud_state"
 *   TTS_PROGRESS          :8  "ttsStart"           （注意值是 ttsStart 不是 ttsProgress）
 *   AUDIO_DS              :9  "audioDs"
 *   READ_ALOUD_DS         :10 "readAloudDs"
 *   BATTERY_CHANGED       :11 "batteryChanged"
 *   TIME_CHANGED          :12 "timeChanged"
 *   AUDIO_SUB_TITLE       :13 "audioSubTitle"
 *   AUDIO_STATE           :14 "audioState"
 *   AUDIO_PROGRESS        :15 "audioProgress"
 *   AUDIO_BUFFER_PROGRESS :16 "audioBufferProgress"
 *   AUDIO_SIZE            :17 "audioSize"
 *   AUDIO_SPEED           :18 "audioSpeed"
 *   NOTIFY_MAIN           :19 "notifyMain"
 *   SOURCE_CHANGED        :27 "sourceChanged"      （换源广播，上一卡已接）
 *
 * 上游共 37 个常量（EventBus.kt），其余 23 个（UP_ 开头 / WEB_SERVICE / SAVE_CONTENT 等）不在本卡范围，
 * 等对应控制层接入时再按 AppEventBus.ets 末尾三步扩。
 * 新增事件时：先在本文件加字面量与常量，再在 AppEventBus.ets 加 payload 类并并入 AppEventPayload 联合。
 */
export type AppEventType =
  | 'aloud_state'
  | 'ttsStart'
  | 'audioDs'
  | 'readAloudDs'
  | 'batteryChanged'
  | 'timeChanged'
  | 'audioSubTitle'
  | 'audioState'
  | 'audioProgress'
  | 'audioBufferProgress'
  | 'audioSize'
  | 'audioSpeed'
  | 'notifyMain'
  | 'sourceChanged';

/** 上游 constant/EventBus.kt:7 const val ALOUD_STATE = "aloud_state" */
export const APP_EVENT_ALOUD_STATE: AppEventType = 'aloud_state';

/** 上游 constant/EventBus.kt:8 const val TTS_PROGRESS = "ttsStart" */
export const APP_EVENT_TTS_PROGRESS: AppEventType = 'ttsStart';

/** 上游 constant/EventBus.kt:9 const val AUDIO_DS = "audioDs" */
export const APP_EVENT_AUDIO_DS: AppEventType = 'audioDs';

/** 上游 constant/EventBus.kt:10 const val READ_ALOUD_DS = "readAloudDs" */
export const APP_EVENT_READ_ALOUD_DS: AppEventType = 'readAloudDs';

/** 上游 constant/EventBus.kt:11 const val BATTERY_CHANGED = "batteryChanged" */
export const APP_EVENT_BATTERY_CHANGED: AppEventType = 'batteryChanged';

/** 上游 constant/EventBus.kt:12 const val TIME_CHANGED = "timeChanged" */
export const APP_EVENT_TIME_CHANGED: AppEventType = 'timeChanged';

/** 上游 constant/EventBus.kt:13 const val AUDIO_SUB_TITLE = "audioSubTitle" */
export const APP_EVENT_AUDIO_SUB_TITLE: AppEventType = 'audioSubTitle';

/** 上游 constant/EventBus.kt:14 const val AUDIO_STATE = "audioState" */
export const APP_EVENT_AUDIO_STATE: AppEventType = 'audioState';

/** 上游 constant/EventBus.kt:15 const val AUDIO_PROGRESS = "audioProgress" */
export const APP_EVENT_AUDIO_PROGRESS: AppEventType = 'audioProgress';

/** 上游 constant/EventBus.kt:16 const val AUDIO_BUFFER_PROGRESS = "audioBufferProgress" */
export const APP_EVENT_AUDIO_BUFFER_PROGRESS: AppEventType = 'audioBufferProgress';

/** 上游 constant/EventBus.kt:17 const val AUDIO_SIZE = "audioSize" */
export const APP_EVENT_AUDIO_SIZE: AppEventType = 'audioSize';

/** 上游 constant/EventBus.kt:18 const val AUDIO_SPEED = "audioSpeed" */
export const APP_EVENT_AUDIO_SPEED: AppEventType = 'audioSpeed';

/** 上游 constant/EventBus.kt:19 const val NOTIFY_MAIN = "notifyMain" */
export const APP_EVENT_NOTIFY_MAIN: AppEventType = 'notifyMain';

/** 上游 constant/EventBus.kt:27 const val SOURCE_CHANGED = "sourceChanged" */
export const APP_EVENT_SOURCE_CHANGED: AppEventType = 'sourceChanged';
