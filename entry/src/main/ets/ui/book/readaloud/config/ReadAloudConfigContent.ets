/**
 * 朗读配置内容。上游：ui/book/readaloud/config/ReadAloudConfigContent.kt（朗读设置页的主体内容）。
 *
 * 组件映射：
 *   SplicedColumnGroup（朗读引擎 / 语速 / 段落间隔）→ SettingsGroup
 *   SliderSettingItem                               → SliderSettingItem
 *   SwitchSettingItem                               → SwitchSettingItem
 *   DropdownListSettingItem                         → DropdownSettingItem
 *
 * 功能点清单（字段全部来自 ReadAloudSettings，真实读写 AppConfigStore）：
 *   [x] 1. 语速（ttsSpeechRate，1-10）
 *   [x] 2. 段落间隔（ttsParagraphInterval，秒）
 *   [x] 3. 朗读时显示悬浮胶囊（showReadAloudCapsule）
 *   [x] 4. 胶囊自动收起（capsuleAutoCollapse）
 *   [x] 5. 退出阅读页继续朗读（keepReadAloudOnExit）
 *   [x] 6. 媒体键控制朗读（readAloudByMediaButton）
 *   [x] 7. 定时停止（ttsTimer 分钟数，0 = 关闭）
 *   [ ] 8. 朗读引擎选择（ttsEngine）：不可用 —— 引擎清单来自 help/readaloud 的引擎注册表，
 *          本端注册表未移植（grep 'ttsEngineList|EngineRegistry' → 0），下拉框没有数据源
 *   [ ] 9. 音色选择与试听：由音色池页（CastVoicePoolScreen）承担，本内容块不重复
 *   [ ] 10. AI 语音分析（speechAnalysisMode / speechAnalysisReasoningLevel）：不可用 ——
 *          AI 侧分析器未接入朗读链路，选了也不生效
 *
 * 宿主：设置 → 朗读（ConfigRoutes.ALOUD → CastVoicePoolScreen 顶部）与音色池页共用。
 */
import { ReadAloudSettings } from '../../../../help/config/settings/ReadAloudSettings';
import { SettingsGateways } from '../../../../help/config/settings/SettingsGateways';
import {
  SettingsGroup,
  SliderSettingItem,
  SwitchSettingItem
} from '../../../config/components/SettingItems';
import { HosColors, HosSpacing, HosType } from '../../../theme/HosTokens';
import { Logger } from '../../../../utils/AppLog';

@Component
export struct ReadAloudConfigContent {
  @State private settings: ReadAloudSettings = new ReadAloudSettings();
  @State private loaded: boolean = false;

  aboutToAppear(): void {
    try {
      this.settings = SettingsGateways.readAloud.currentSettings;
      this.loaded = true;
    } catch (error) {
      this.loaded = true;
      Logger.error('ReadAloudConfigContent.load failed: ' + (error as Error).message);
    }
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private save(transform: (current: ReadAloudSettings) => ReadAloudSettings): void {
    try {
      SettingsGateways.readAloud.update(transform);
      this.settings = SettingsGateways.readAloud.currentSettings;
    } catch (error) {
      this.toast('保存失败：' + (error as Error).message);
    }
  }

  build() {
    Column({ space: HosSpacing.md }) {
      if (!this.loaded) {
        Text('正在读取朗读设置…')
          .fontSize(HosType.body3)
          .fontColor(HosColors.textSecondary)
      }

      SettingsGroup({ title: '朗读行为' }) {
        SliderSettingItem({
          title: '语速',
          description: '1 最慢 / 10 最快（ttsSpeechRate）',
          value: this.settings.ttsSpeechRate,
          min: 1,
          max: 10,
          step: 1,
          onValueChange: (value: number) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.ttsSpeechRate = value;
              return next;
            });
          }
        })
        SliderSettingItem({
          title: '段落间隔（秒）',
          description: '0 = 连续朗读',
          value: this.settings.ttsParagraphInterval,
          min: 0,
          max: 10,
          step: 1,
          onValueChange: (value: number) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.ttsParagraphInterval = value;
              return next;
            });
          }
        })
        SliderSettingItem({
          title: '定时停止（分钟）',
          description: '0 = 不自动停止',
          value: this.settings.ttsTimer,
          min: 0,
          max: 120,
          step: 5,
          onValueChange: (value: number) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.ttsTimer = value;
              return next;
            });
          }
        })
      }

      SettingsGroup({ title: '胶囊与退出' }) {
        SwitchSettingItem({
          title: '显示朗读悬浮胶囊',
          description: '阅读时显示播放控制胶囊',
          checked: this.settings.showReadAloudCapsule,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.showReadAloudCapsule = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '胶囊自动收起',
          description: '无操作时自动折叠为小圆点',
          checked: this.settings.capsuleAutoCollapse,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.capsuleAutoCollapse = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '退出阅读页继续朗读',
          description: 'keepReadAloudOnExit',
          checked: this.settings.keepReadAloudOnExit,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.keepReadAloudOnExit = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '媒体键控制朗读',
          description: '蓝牙耳机/系统媒体键切章',
          checked: this.settings.readAloudByMediaButton,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.readAloudByMediaButton = value;
              return next;
            });
          }
        })
      }

      SettingsGroup({ title: '不可用项' }) {
        Text('朗读引擎选择不可用：端上没有引擎注册表（help/readaloud 引擎清单未移植），下拉无数据源。'
          + '音色与试听在「音色池」页；AI 语音分析未接入朗读链路，本页不提供开关。')
          .fontSize(HosType.caption)
          .fontColor(HosColors.textTertiary)
          .padding({ left: HosSpacing.lg, right: HosSpacing.lg, bottom: HosSpacing.md })
      }
    }
    .width('100%')
  }
}
