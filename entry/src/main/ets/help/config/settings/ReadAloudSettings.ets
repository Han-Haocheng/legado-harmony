/**
 * 上游 domain/model/settings/ReadAloudSettings.kt（109 行）的 Config 数据类。
 *
 * 字段名、类型、构造默认值逐项照抄上游；read() 对齐 ReadAloudSettingsRepository.kt 的
 * Preferences.toReadAloudSettings()（键缺失时的回退值 = 见各字段注释）；toPrefMap() 对齐
 * toPrefMap()。
 *
 * 生成器：help/config/verify/gen-settings.mjs（重新生成会覆盖本文件，手改请改 OVERRIDES）。
 */

import {
  compatDsBoolean, compatDsFloat, compatDsInt, compatDsString, compatDsStringSet, compatDsStringOrNull
} from '../ConfigPrefs';
import type { ConfigPrefs, ConfigValue } from '../ConfigPrefs';
import { PreferKey } from '../../../constant/PreferKey';
import { ReadAloudContentSplitMode } from './SettingsEnums';
import { PlaybackTimer } from './PlaybackTimer';

/** 上游 ReadAloudSettingsRepository.Companion.DEFAULT_INTERFACE_CLASSIC */
export const DEFAULT_INTERFACE_CLASSIC: string = 'classic';

export class ReadAloudSettings {
  /** ttsEngine */
  ttsEngine: string | null = null;
  /** 试听用的文本；null = 用内置默认。音色行长按试听按钮可改。 */
  voicePreviewText: string | null = null;
  /** ttsParagraphInterval */
  ttsParagraphInterval: number = 0;
  /** audioCacheCleanTime */
  audioCacheCleanTime: number = 10;
  /** ignoreAudioFocus */
  ignoreAudioFocus: boolean = false;
  /** mediaButtonOnExit */
  mediaButtonOnExit: boolean = true;
  /** readAloudByMediaButton */
  readAloudByMediaButton: boolean = false;
  /** pauseReadAloudWhilePhoneCalls */
  pauseReadAloudWhilePhoneCalls: boolean = false;
  /** readAloudWakeLock */
  readAloudWakeLock: boolean = false;
  /** 退出阅读界面时不停朗读，继续在后台/胶囊里播放。 */
  keepReadAloudOnExit: boolean = false;
  /** showReadAloudCapsule */
  showReadAloudCapsule: boolean = true;
  /** capsuleAutoCollapse */
  capsuleAutoCollapse: boolean = true;
  /** 相对屏幕底部中央默认中心的 dp 偏移；应用内外共用，尺寸/系统栏不参与。 */
  capsuleOffsetX: number = 0;
  /** capsuleOffsetY */
  capsuleOffsetY: number = 0;
  /** mediaButtonPerNext */
  mediaButtonPerNext: boolean = false;
  /** readAloudByPage */
  readAloudByPage: boolean = false;
  /** contentSplitMode */
  contentSplitMode: string = 'default';
  /** 「按符号」划分方式选中的标点；空集合表示使用默认句末标点。 */
  contentSplitSymbols: string[] = [];
  /** androidMediaControlEnabled */
  androidMediaControlEnabled: boolean = false;
  /** systemMediaControlCompatibilityChange */
  systemMediaControlCompatibilityChange: boolean = true;
  /** streamReadAloudAudio */
  streamReadAloudAudio: boolean = false;
  /** ttsTimer */
  ttsTimer: number = 0;
  /** 分钟定时到点后不立刻停，读完当前章再停。  只对 [ReadAloudTimerMode.Minute] 有意义：章节模式本身就是「读满 N 章后在章末停」， 不需要这个修饰。 / */
  finishCurrentChapterAfterTimer: boolean = false;
  /** timerMode */
  timerMode: string = 'minute';
  /** 章节定时：还剩几章；0 表示未开启。 */
  timerChapters: number = 0;
  /** ttsFollowSys */
  ttsFollowSys: boolean = true;
  /** ttsSpeechRate */
  ttsSpeechRate: number = 5;
  /** speechAnalysisMode */
  speechAnalysisMode: string = 'rule';
  /** Reasoning level for AI speech analysis (dialogue attribution / AI understanding). OFF by default: models that think by default (Zhipu GLM, …) return the JSON only in `reasoning_content` and the analysis fails, so thinking must be opted into explicitly. / */
  speechAnalysisReasoningLevel: string = 'off';
  /** useMultiSpeaker */
  useMultiSpeaker: boolean = true;
  /** 多角色分配：与 [useMultiSpeaker] 独立。开启后阅读器在对话开引号后渲染角色胶囊， 点击可手动分配角色；分配结果以 `<<角色名（声音池）>>` 标记写回章节正文。 / */
  multiRoleCast: boolean = false;
  /** 背景音乐分配：阅读器在正文段首渲染配乐胶囊，朗读时按场景换 BGM。 胶囊只是视觉 span——不向 semanticContent 注入任何字符，所以 TTS 念不到它。 / */
  bgmAssign: boolean = false;
  /** defaultInterface */
  defaultInterface: string = 'classic';
  /** contentSelectSpeakMode */
  contentSelectSpeakMode: number = 0;
  /** audioPreDownloadNum */
  audioPreDownloadNum: number = 10;
  /** ttsPreSynthesisConcurrency */
  ttsPreSynthesisConcurrency: number = 3;

  /**
   * 上游 Preferences.toReadAloudSettings()：键不存在 / 存储类型漂移时回落到与构造默认值相同的值。
   * 键名与回退值逐项对齐上游，不做二次归一化。
   */
  static read(prefs: ConfigPrefs): ReadAloudSettings {
    const s: ReadAloudSettings = new ReadAloudSettings();
    s.ttsEngine = compatDsStringOrNull(prefs, PreferKey.ttsEngine);
    s.voicePreviewText = compatDsStringOrNull(prefs, PreferKey.voicePreviewText);
    s.ttsParagraphInterval = compatDsInt(prefs, PreferKey.ttsParagraphInterval, 0);
    s.audioCacheCleanTime = compatDsInt(prefs, PreferKey.audioCacheCleanTime, 10);
    s.ignoreAudioFocus = compatDsBoolean(prefs, PreferKey.ignoreAudioFocus, false);
    s.mediaButtonOnExit = compatDsBoolean(prefs, PreferKey.mediaButtonOnExit, true);
    s.readAloudByMediaButton = compatDsBoolean(prefs, PreferKey.readAloudByMediaButton, false);
    s.pauseReadAloudWhilePhoneCalls = compatDsBoolean(prefs, PreferKey.pauseReadAloudWhilePhoneCalls, false);
    s.readAloudWakeLock = compatDsBoolean(prefs, PreferKey.readAloudWakeLock, false);
    s.keepReadAloudOnExit = compatDsBoolean(prefs, PreferKey.keepReadAloudOnExit, false);
    s.showReadAloudCapsule = compatDsBoolean(prefs, PreferKey.showReadAloudCapsule, true);
    s.capsuleAutoCollapse = compatDsBoolean(prefs, PreferKey.capsuleAutoCollapse, true);
    s.capsuleOffsetX = compatDsFloat(prefs, 'read_aloud_capsule_offset_x', 0);
    s.capsuleOffsetY = compatDsFloat(prefs, 'read_aloud_capsule_offset_y', 0);
    s.mediaButtonPerNext = compatDsBoolean(prefs, PreferKey.mediaButtonPerNext, false);
    s.readAloudByPage = compatDsBoolean(prefs, PreferKey.readAloudByPage, false);
    const storedSplitMode: string | null = compatDsStringOrNull(prefs, PreferKey.readAloudContentSplitMode);
    if (storedSplitMode !== null) {
      s.contentSplitMode = storedSplitMode;
    } else if (compatDsBoolean(prefs, 'readAloudContentSplitMigrated', false)) {
      s.contentSplitMode = ReadAloudContentSplitMode.Default;
    } else {
      s.contentSplitMode = compatDsBoolean(prefs, PreferKey.readAloudByPage, false)
        ? ReadAloudContentSplitMode.Page
        : ReadAloudContentSplitMode.Default;
    }
    s.contentSplitSymbols = compatDsStringSet(prefs, PreferKey.readAloudContentSplitSymbols, []);
    s.androidMediaControlEnabled = compatDsBoolean(prefs, PreferKey.readAloudAndroidMediaControl, false);
    s.systemMediaControlCompatibilityChange = compatDsBoolean(prefs, PreferKey.systemMediaControlCompatibilityChange, true);
    s.streamReadAloudAudio = compatDsBoolean(prefs, PreferKey.streamReadAloudAudio, false);
    s.ttsTimer = PlaybackTimer.normalize(compatDsInt(prefs, PreferKey.ttsTimer, 0));
    s.finishCurrentChapterAfterTimer = compatDsBoolean(prefs, PreferKey.finishCurrentChapterAfterTimer, false);
    s.timerMode = compatDsString(prefs, PreferKey.readAloudTimerMode, 'minute');
    s.timerChapters = PlaybackTimer.normalizeChapters(compatDsInt(prefs, PreferKey.readAloudTimerChapters, 0));
    s.ttsFollowSys = compatDsBoolean(prefs, PreferKey.ttsFollowSys, true);
    s.ttsSpeechRate = compatDsInt(prefs, PreferKey.ttsSpeechRate, 5);
    s.speechAnalysisMode = compatDsString(prefs, PreferKey.speechAnalysisMode, 'rule');
    s.speechAnalysisReasoningLevel = compatDsString(prefs, PreferKey.speechAnalysisReasoningLevel, 'off');
    s.useMultiSpeaker = compatDsBoolean(prefs, PreferKey.useMultiSpeaker, true);
    s.multiRoleCast = compatDsBoolean(prefs, PreferKey.multiRoleCast, false);
    s.bgmAssign = compatDsBoolean(prefs, PreferKey.bgmAssign, false);
    s.defaultInterface = compatDsString(prefs, PreferKey.defaultReadAloudInterface, DEFAULT_INTERFACE_CLASSIC);
    s.contentSelectSpeakMode = compatDsInt(prefs, PreferKey.contentSelectSpeakMod, 0);
    s.audioPreDownloadNum = compatDsInt(prefs, PreferKey.audioPreDownloadNum, 10);
    s.ttsPreSynthesisConcurrency = compatDsInt(prefs, PreferKey.ttsPreSynthesisConcurrency, 3);
    return s;
  }

  /**
   * 上游 toPrefMap()：字段 -> 持久化键。
   * 上游表里没有的字段这里同样没有（update 时不会被写入），缺口见 README。
   */
  toPrefMap(): Map<string, ConfigValue> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(PreferKey.ttsEngine, this.ttsEngine);
    values.set(PreferKey.voicePreviewText, this.voicePreviewText);
    values.set(PreferKey.ttsParagraphInterval, this.ttsParagraphInterval);
    values.set(PreferKey.audioCacheCleanTime, this.audioCacheCleanTime);
    values.set(PreferKey.ignoreAudioFocus, this.ignoreAudioFocus);
    values.set(PreferKey.mediaButtonOnExit, this.mediaButtonOnExit);
    values.set(PreferKey.readAloudByMediaButton, this.readAloudByMediaButton);
    values.set(PreferKey.pauseReadAloudWhilePhoneCalls, this.pauseReadAloudWhilePhoneCalls);
    values.set(PreferKey.readAloudWakeLock, this.readAloudWakeLock);
    values.set(PreferKey.keepReadAloudOnExit, this.keepReadAloudOnExit);
    values.set(PreferKey.showReadAloudCapsule, this.showReadAloudCapsule);
    values.set(PreferKey.capsuleAutoCollapse, this.capsuleAutoCollapse);
    values.set('read_aloud_capsule_offset_x', this.capsuleOffsetX);
    values.set('read_aloud_capsule_offset_y', this.capsuleOffsetY);
    values.set(PreferKey.mediaButtonPerNext, this.mediaButtonPerNext);
    values.set(PreferKey.readAloudByPage, this.readAloudByPage);
    values.set(PreferKey.readAloudContentSplitMode, this.contentSplitMode);
    values.set(PreferKey.readAloudContentSplitSymbols, this.contentSplitSymbols);
    values.set(PreferKey.readAloudAndroidMediaControl, this.androidMediaControlEnabled);
    values.set(PreferKey.systemMediaControlCompatibilityChange, this.systemMediaControlCompatibilityChange);
    values.set(PreferKey.streamReadAloudAudio, this.streamReadAloudAudio);
    values.set(PreferKey.ttsTimer, this.ttsTimer);
    values.set(PreferKey.finishCurrentChapterAfterTimer, this.finishCurrentChapterAfterTimer);
    values.set(PreferKey.readAloudTimerMode, this.timerMode);
    values.set(PreferKey.readAloudTimerChapters, this.timerChapters);
    values.set(PreferKey.ttsFollowSys, this.ttsFollowSys);
    values.set(PreferKey.ttsSpeechRate, this.ttsSpeechRate);
    values.set(PreferKey.speechAnalysisMode, this.speechAnalysisMode);
    values.set(PreferKey.speechAnalysisReasoningLevel, this.speechAnalysisReasoningLevel);
    values.set(PreferKey.useMultiSpeaker, this.useMultiSpeaker);
    values.set(PreferKey.multiRoleCast, this.multiRoleCast);
    values.set(PreferKey.bgmAssign, this.bgmAssign);
    values.set(PreferKey.defaultReadAloudInterface, this.defaultInterface);
    values.set(PreferKey.contentSelectSpeakMod, this.contentSelectSpeakMode);
    values.set(PreferKey.audioPreDownloadNum, this.audioPreDownloadNum);
    values.set(PreferKey.ttsPreSynthesisConcurrency, this.ttsPreSynthesisConcurrency);
    return values;
  }

  /** 上游 data class copy()：逐字段赋值（集合 / 对象引用共享，与上游浅拷贝一致）。 */
  clone(): ReadAloudSettings {
    const copy: ReadAloudSettings = new ReadAloudSettings();
    copy.ttsEngine = this.ttsEngine;
    copy.voicePreviewText = this.voicePreviewText;
    copy.ttsParagraphInterval = this.ttsParagraphInterval;
    copy.audioCacheCleanTime = this.audioCacheCleanTime;
    copy.ignoreAudioFocus = this.ignoreAudioFocus;
    copy.mediaButtonOnExit = this.mediaButtonOnExit;
    copy.readAloudByMediaButton = this.readAloudByMediaButton;
    copy.pauseReadAloudWhilePhoneCalls = this.pauseReadAloudWhilePhoneCalls;
    copy.readAloudWakeLock = this.readAloudWakeLock;
    copy.keepReadAloudOnExit = this.keepReadAloudOnExit;
    copy.showReadAloudCapsule = this.showReadAloudCapsule;
    copy.capsuleAutoCollapse = this.capsuleAutoCollapse;
    copy.capsuleOffsetX = this.capsuleOffsetX;
    copy.capsuleOffsetY = this.capsuleOffsetY;
    copy.mediaButtonPerNext = this.mediaButtonPerNext;
    copy.readAloudByPage = this.readAloudByPage;
    copy.contentSplitMode = this.contentSplitMode;
    copy.contentSplitSymbols = this.contentSplitSymbols;
    copy.androidMediaControlEnabled = this.androidMediaControlEnabled;
    copy.systemMediaControlCompatibilityChange = this.systemMediaControlCompatibilityChange;
    copy.streamReadAloudAudio = this.streamReadAloudAudio;
    copy.ttsTimer = this.ttsTimer;
    copy.finishCurrentChapterAfterTimer = this.finishCurrentChapterAfterTimer;
    copy.timerMode = this.timerMode;
    copy.timerChapters = this.timerChapters;
    copy.ttsFollowSys = this.ttsFollowSys;
    copy.ttsSpeechRate = this.ttsSpeechRate;
    copy.speechAnalysisMode = this.speechAnalysisMode;
    copy.speechAnalysisReasoningLevel = this.speechAnalysisReasoningLevel;
    copy.useMultiSpeaker = this.useMultiSpeaker;
    copy.multiRoleCast = this.multiRoleCast;
    copy.bgmAssign = this.bgmAssign;
    copy.defaultInterface = this.defaultInterface;
    copy.contentSelectSpeakMode = this.contentSelectSpeakMode;
    copy.audioPreDownloadNum = this.audioPreDownloadNum;
    copy.ttsPreSynthesisConcurrency = this.ttsPreSynthesisConcurrency;
    return copy;
  }
}
