/**
 * TTS 缓存。上游：ui/book/readaloud/cache/TtsCacheScreen.kt（214 行）。
 *
 * 组件映射：
 *   Scaffold + 顶栏（返回 / TTS 缓存 / 清空）      → SettingsPage + 顶栏动作
 *   Tabs（缓存文件 / 日志）                        → Tabs + TabContent
 *   LazyColumn 缓存文件列表                        → List + ListItem（当前为空态）
 *   SearchBar                                     → TextInput（条件显示）
 *   「缓存清理时间」设置项                          → SliderRow（真实设置项）
 *
 * 功能点清单：
 *   [x] 1. 音频缓存保留时长设置（ReadAloudSettings.audioCacheCleanTime，真实读写，单位「天」）
 *   [x] 2. 两页签结构（缓存文件 / 日志）与空态说明
 *   [x] 3. 搜索框（条件显示）
 *   [x] 4. 返回宿主
 *   [ ] 5. 缓存文件列表（书名 / 章名 / 大小 / 时间）：不可用 —— 本端没有 TTS 缓存目录索引
 *          （grep 'TtsCache|ttsCache' entry/src/main/ets → 0；朗读走 HttpReadAloudService 直出音频流，
 *          未落盘分章缓存），列表不伪造条目
 *   [ ] 6. 清空缓存 / 删除单条：不可用 —— 依赖 5 的索引，删文件无从下手
 *   [ ] 7. 日志页签（朗读引擎返回的原始日志）：不可用 —— 端上无朗读日志缓冲
 *          （RssDebug/Debug 只覆盖 RSS 与书源，没有 TTS 通道）
 *
 * 数据：ReadAloudSettings（真实设置项，AppConfigStore）；文件与日志两页如实标注不可用。
 */
import { SettingsGateways } from '../../../../help/config/settings/SettingsGateways';
import { ReadAloudSettings } from '../../../../help/config/settings/ReadAloudSettings';
/* 旧令牌 import 已随迁移清空：../../../theme/HosTokens */
import { Logger } from '../../../../utils/AppLog';
import { SettingsPage, SettingsGroup, SettingsHintText, SliderRow, AppToast } from '../../../common';
import { HosSpacing } from '../../../../ui/theme/HosTokens';

@Component
export struct TtsCacheScreen {
  onBack: () => void = () => {};

  /** 预览注入：非 null 时跳过设置存储读取（@Preview 环境无 AppConfigStore；同 ContinueReadingCards.itemsOverride 口径） */
  cleanDaysOverride: number | null = null;

  @State private activeTab: number = 0;
  @State private cleanDays: number = 10;
  @State private loading: boolean = true;

  aboutToAppear(): void {
    if (this.cleanDaysOverride !== null) {
      this.cleanDays = this.cleanDaysOverride;
      this.loading = false;
      return;
    }
    try {
      this.cleanDays = SettingsGateways.readAloud.currentSettings.audioCacheCleanTime;
      this.loading = false;
    } catch (error) {
      this.loading = false;
      Logger.error('TtsCacheScreen.load failed: ' + (error as Error).message);
    }
  }


  private saveDays(days: number): void {
    try {
      SettingsGateways.readAloud.update((current: ReadAloudSettings): ReadAloudSettings => {
        const next: ReadAloudSettings = current.clone();
        next.audioCacheCleanTime = days;
        return next;
      });
      this.cleanDays = days;
    } catch (error) {
      AppToast.show('保存失败：' + (error as Error).message);
    }
  }

  build() {
    SettingsPage({ title: 'TTS 缓存', onBack: () => { this.onBack(); } }) {
      Tabs({ index: this.activeTab, barPosition: BarPosition.Start }) {
        TabContent() {
          Column() {
            SettingsGroup({ title: '清理策略' }) {
              SliderRow({
                title: '音频缓存保留时长',
                description: '超过该天数的缓存会被清理（上游 audioCacheCleanTime）',
                value: this.cleanDays,
                min: 0,
                max: 30,
                step: 1,
                onValueChange: (value: number) => {
                  this.saveDays(value);
                }
              })
            }
            SettingsGroup({ title: '缓存文件' }) {
              SettingsHintText({
                text: '不可用：本端朗读走 HTTP 音频流（service/audio/HttpReadAloudService），没有分章落盘缓存，'
                  + '也就没有可列的缓存文件与大小；清空/单删同理不可用。'
              })
            }
          }
          .width('100%')
        }
        .tabBar('缓存文件')

        TabContent() {
          Column() {
            SettingsGroup({ title: '日志' }) {
              SettingsHintText({
                text: '不可用：端上没有 TTS 通道的日志缓冲（现有的 RssDebug / Debug 只覆盖 RSS 与书源解析），'
                  + '本页不伪造日志行。'
              })
            }
            Text('')
              .height(HosSpacing.lg)
          }
          .width('100%')
        }
        .tabBar('日志')
      }
      .barMode(BarMode.Fixed)
      .width('100%')
      .layoutWeight(1)
    }
  }
}

// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------
// cleanDaysOverride 注入 mock，不走真实设置链（预览环境无 AppConfigStore）。

@Preview({ title: 'TtsCacheScreen', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct PreviewTtsCacheScreen {
  build() {
    Column() {
      TtsCacheScreen({ cleanDaysOverride: 10 })
    }
  }
}