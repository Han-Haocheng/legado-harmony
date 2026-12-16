/**
 * 视频设置面板 —— #434 的设置半边（#435 裁决①a：只接既有 1:1 键）。
 * 2026-12-16 用户批准新增「循环」开关（videoLoopEnabled）：上游无此键，键常量放本文件使用点，
 * 不进 PreferKey.ets / LocalPreferenceKeys.ets（两文件是 gen-settings.mjs 的生成物，手补的键会被再生成清掉；
 * 先例 ui/common/BookSheet.ets:55 LAST_TAB_KEY、HomepageSettingsRepository KEY_HOMEPAGE_SOURCE_HIDDEN）。
 *
 * 上游对照（pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd）：
 *   ui/book/video/VideoPlayerScreen.kt:1401-1455  VideoSettingsSheet = 四开关（自动播放 / 起始全屏 /
 *                                                弹幕 / 悬浮窗）+ 长按倍速滑杆
 *   ui/book/video/VideoPlayerScreen.kt:1355-1397  SpeedSheet = 播放速度（speedOptions 八档）
 *   model/VideoPlay.kt:166-192                    六个键的读写口径（本面板只用其中五个）
 *
 * 本卡口径：把 SpeedSheet 的「播放速度」收进本面板（接本屏既有的四档 speedIndex），长按倍速不接
 * （本屏没有长按手势消费点，见文末「未接线项」）；行族一律复用 ui/common/settings/** 的
 * SliderRow / SwitchRow，不手写第二套行。
 *
 * 键与存储口径（与上游 AppConfigStore 逐字一致；上游六键仍在 constant/PreferKey.ets:198-203）：
 *   videoLoopEnabled：本端新增键（上游 VideoPlay.kt:166-192 无循环键，2026-12-16 用户批准），常量名对齐
 *     videoXxx 布尔族；存储沿用同族 int 形态（compatDsBoolean 读、putInt(if (value) 1 else 0) 写），默认关。
 *   videoAutoPlay / videoStartFull / videoDanmakuShow / videoFloatingEnabled：
 *     上游 getInt(key) != 0，写 putInt(key, if (value) 1 else 0)（VideoPlay.kt:167-168 / 172-173 /
 *     186-187 / 191-192）；本端读取用 help/config/ConfigPrefs 的 compatDsBoolean（Boolean / "1" / 1
 *     三种存储形态都能读回），写入保持上游的 int 形态（1/0）。
 *   videoPlaySpeed：上游 getInt(key) ?: 100 的百分数（100 = 1.0x），写 putInt(key, (value * 100).toInt())
 *     （VideoPlay.kt:181-183）。本面板里只有它是 int 百分数形态，不是速度浮点。
 *
 * 消费者归属（本面板只做「行 + 对齐读写」，不造行为消费者）：
 *   videoPlaySpeed → 本屏 Video 构造参数 currentProgressRate（VideoPlayerScreen.ets，唯一消费点）
 *   videoAutoPlay / videoStartFull → #434 C6b 起真实消费：视频 onPrepared 后起播 / 首次准备完成后 requestFullscreen(true)；
 *     两处与消费点共用本文件的 readVideoAutoPlay / readVideoStartFull 读出口（不新起第二份读法）
 *   videoLoopEnabled → 消费点未接线：本卡只做「行 + 读写」，onFinish 播完回到开头的消费归 #434 视频主体的跟进卡
 *     （#483 已合入 main；本卡不碰 VideoPlayerScreen，避开同文件冲突）；读出口 readVideoLoop() 已备好，跟进卡直接用。
 *   videoDanmakuShow / videoFloatingEnabled → 消费点未接线：弹幕数据面未移植、悬浮窗需 PiP 能力（后续卡）。
 *
 * 未接线项：videoLongPressSpeed（上游 VideoPlay.kt:176-178，VideoSettingsSheet 的 press_speed 滑杆）
 *   本面板不接 —— 本屏没有长按手势，进面板只会是一条不生效的滑杆；只在该键位置用 SettingsHintText
 *   标注「待长按手势引入后启用」，留给需要它的卡（C6b 若引入长按手势再扩为六键）。
 *
 * 数据层不动：help/config/settings/** 不新增视频设置实体，六个键也不进 upstream-defaults.json
 * （该文件本来就没有这六个键；写入走 AppConfigStore 的既有单键路径，见 SettingsGateways.ets:11-12）。
 */
import { AppConfigStore } from '../../../help/config/AppConfigStore';
import { ConfigPrefs, compatDsBoolean, compatDsInt } from '../../../help/config/ConfigPrefs';
import { PreferKey } from '../../../constant/PreferKey';
import { AppToast, SettingsHintText, SettingsGroup, SliderRow, SwitchRow } from '../../common';
import { HosSpacing } from '../../theme/HosTokens';
import { Logger } from '../../../utils/AppLog';

/** 播放速度档位（本屏既有档位，非新增；上游 SpeedSheet 是八档，本端沿用屏内四档口径） */
export const VIDEO_SPEED_OPTIONS: number[] = [0.5, 1, 1.5, 2];

/** 上游 VideoPlay.playSpeed 的百分数口径：100 = 1.0x（model/VideoPlay.kt:181-183） */
export const VIDEO_SPEED_DEFAULT_PERCENT: number = 100;

/** 本端新增的「循环」键值（上游无此键；2026-12-16 用户批准）。不放 PreferKey.ets 的理由见文件头。 */
const KEY_VIDEO_LOOP: string = 'videoLoopEnabled';

function clampVideoSpeedIndex(index: number): number {
  if (index < 0) {
    return 0;
  }
  if (index >= VIDEO_SPEED_OPTIONS.length) {
    return VIDEO_SPEED_OPTIONS.length - 1;
  }
  return index;
}

/** 档位文案（本屏既有口径：0.5x / 1x / 1.5x / 2x） */
export function videoSpeedLabel(index: number): string {
  return VIDEO_SPEED_OPTIONS[clampVideoSpeedIndex(index)].toString() + 'x';
}

/** 上游 (value * 100).toInt() 的本端写法：档位 → 持久化百分数 */
export function videoSpeedPercentOf(index: number): number {
  return Math.round(VIDEO_SPEED_OPTIONS[clampVideoSpeedIndex(index)] * 100);
}

/** 上游 getInt(videoPlaySpeed) ?: 100 的反向：持久化百分数 → 最近档位（非档位值取最近，不丢弃） */
export function videoSpeedIndexOf(percent: number): number {
  let bestIndex: number = 0;
  let bestDiff: number = Math.abs(VIDEO_SPEED_OPTIONS[0] * 100 - percent);
  for (let i: number = 1; i < VIDEO_SPEED_OPTIONS.length; i++) {
    const diff: number = Math.abs(VIDEO_SPEED_OPTIONS[i] * 100 - percent);
    if (diff < bestDiff) {
      bestDiff = diff;
      bestIndex = i;
    }
  }
  return bestIndex;
}

/** 读当前档位（AppConfigStore 生效快照是内存查找，主线程无 IO）；未初始化 / 读不到 → 默认 1x */
export function readVideoSpeedIndex(): number {
  try {
    const prefs: ConfigPrefs = AppConfigStore.preferences;
    const percent: number = compatDsInt(prefs, PreferKey.videoPlaySpeed, VIDEO_SPEED_DEFAULT_PERCENT);
    return videoSpeedIndexOf(percent);
  } catch (error) {
    Logger.error('VideoSettingsPanel: 读 videoPlaySpeed 失败（回退 1x）：' + (error as Error).message);
    return videoSpeedIndexOf(VIDEO_SPEED_DEFAULT_PERCENT);
  }
}

/** #434 C6：videoAutoPlay / videoStartFull 的读出口（#434 C6b 起 VideoPlayerScreen 起播与起始全屏消费它）。
 *  读法与行内一致（compatDsBoolean：Boolean / "1" / 1 三种存储形态都能读回）；读失败与未初始化都回退 false
 *  （对上游 `getInt(key) != 0`）。 */
export function readVideoAutoPlay(): boolean {
  return readVideoSwitch(PreferKey.videoAutoPlay);
}

export function readVideoStartFull(): boolean {
  return readVideoSwitch(PreferKey.videoStartFull);
}

/** 本端新增键 videoLoopEnabled 的读出口（本卡未接消费点；跟进卡接 onFinish 时用本出口，不新起第二份读法） */
export function readVideoLoop(): boolean {
  return readVideoSwitch(KEY_VIDEO_LOOP);
}

function readVideoSwitch(key: string): boolean {
  try {
    const prefs: ConfigPrefs = AppConfigStore.preferences;
    return compatDsBoolean(prefs, key, false);
  } catch (error) {
    Logger.error('VideoSettingsPanel: 读视频开关失败（回退 false）：' + (error as Error).message);
    return false;
  }
}

/** 写 PreferKey.videoPlaySpeed（上游 VideoPlay.playSpeed setter 同口径）；失败提示但不阻断 UI */
export function writeVideoSpeedIndex(index: number): void {
  try {
    AppConfigStore.putInt(PreferKey.videoPlaySpeed, videoSpeedPercentOf(index));
  } catch (error) {
    AppToast.show('保存失败：' + (error as Error).message);
    Logger.error('VideoSettingsPanel: 写 videoPlaySpeed 失败：' + (error as Error).message);
  }
}

@Component
export struct VideoSettingsPanel {
  @State private playSpeedIndex: number = 1;
  @State private loopEnabled: boolean = false;
  @State private autoPlay: boolean = false;
  @State private startFull: boolean = false;
  @State private danmakuShow: boolean = false;
  @State private floatingEnabled: boolean = false;

  /** 改档回调：宿主据此同步内存态；持久化已由本面板写 PreferKey.videoPlaySpeed */
  onSpeedIndexChange: (index: number) => void = () => {};

  aboutToAppear(): void {
    this.playSpeedIndex = readVideoSpeedIndex();
    this.loopEnabled = readVideoLoop();
    // #434 C6：起播 / 起始全屏两个键走与消费点同一读出口（readVideoAutoPlay / readVideoStartFull）
    this.autoPlay = readVideoAutoPlay();
    this.startFull = readVideoStartFull();
    try {
      const prefs: ConfigPrefs = AppConfigStore.preferences;
      this.danmakuShow = compatDsBoolean(prefs, PreferKey.videoDanmakuShow, false);
      this.floatingEnabled = compatDsBoolean(prefs, PreferKey.videoFloatingEnabled, false);
    } catch (error) {
      Logger.error('VideoSettingsPanel: 读视频开关失败（保持默认关）：' + (error as Error).message);
    }
  }

  /** 速度档：本文件 writeVideoSpeedIndex 是 videoPlaySpeed 的唯一写点 */
  private applySpeedIndex(index: number): void {
    this.playSpeedIndex = index;
    writeVideoSpeedIndex(index);
    this.onSpeedIndexChange(index);
  }

  /** Boolean 型键的唯一写路径：上游 putInt(key, if (value) 1 else 0) 逐字对齐 */
  private writeSwitch(key: string, value: boolean): void {
    try {
      AppConfigStore.putInt(key, value ? 1 : 0);
    } catch (error) {
      AppToast.show('保存失败：' + (error as Error).message);
    }
  }

  build() {
    Column({ space: HosSpacing.sectionGap }) {
      SettingsGroup({ title: '视频播放' }) {
        SliderRow({
          title: '播放速度',
          description: '视频播放速度（videoPlaySpeed，上游存 int 百分数：100 = 1x）',
          value: this.playSpeedIndex,
          min: 0,
          max: VIDEO_SPEED_OPTIONS.length - 1,
          step: 1,
          rowKey: 'videoPlaySpeed',
          formatValue: (value: number): string => videoSpeedLabel(Math.round(value)),
          onValueChange: (value: number): void => {
            this.applySpeedIndex(Math.round(value));
          }
        })
        SettingsHintText({
          text: '长按加速（videoLongPressSpeed）：待长按手势引入后启用'
        })
        SwitchRow({
          title: '循环',
          description: '播放结束回到开头（videoLoopEnabled）；消费点接线中：onFinish 回到开头由 #434 视频主体的跟进卡接（本卡不碰 VideoPlayerScreen）',
          checked: this.loopEnabled,
          rowKey: KEY_VIDEO_LOOP,
          onCheckedChange: (value: boolean): void => {
            this.loopEnabled = value;
            this.writeSwitch(KEY_VIDEO_LOOP, value);
          }
        })
        SwitchRow({
          title: '自动播放',
          description: '进入播放页自动起播（videoAutoPlay）；#434 C6b 起真实消费：视频准备完成后起播',
          checked: this.autoPlay,
          rowKey: 'videoAutoPlay',
          onCheckedChange: (value: boolean): void => {
            this.autoPlay = value;
            this.writeSwitch(PreferKey.videoAutoPlay, value);
          }
        })
        SwitchRow({
          title: '起始全屏',
          description: '进入播放页直接全屏（videoStartFull）；#434 C6b 起真实消费：首次准备完成后请求全屏，退出走组件自带控制器',
          checked: this.startFull,
          rowKey: 'videoStartFull',
          onCheckedChange: (value: boolean): void => {
            this.startFull = value;
            this.writeSwitch(PreferKey.videoStartFull, value);
          }
        })
        SwitchRow({
          title: '弹幕',
          description: '显示弹幕（videoDanmakuShow）；弹幕数据面未移植，本键先只落偏好',
          checked: this.danmakuShow,
          rowKey: 'videoDanmakuShow',
          onCheckedChange: (value: boolean): void => {
            this.danmakuShow = value;
            this.writeSwitch(PreferKey.videoDanmakuShow, value);
          }
        })
        SwitchRow({
          title: '悬浮窗',
          description: '允许悬浮小窗播放（videoFloatingEnabled）；鸿蒙侧 PiP 能力未接入，本键先只落偏好',
          checked: this.floatingEnabled,
          rowKey: 'videoFloatingEnabled',
          onCheckedChange: (value: boolean): void => {
            this.floatingEnabled = value;
            this.writeSwitch(PreferKey.videoFloatingEnabled, value);
          }
        })
      }
    }
    .width('100%')
  }
}
