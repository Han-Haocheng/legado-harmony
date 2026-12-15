/**
 * 朗读配置内容。上游：ui/book/readaloud/config/ReadAloudConfigContent.kt（朗读设置页的主体内容）。
 *
 * 组件映射：
 *   SplicedColumnGroup（朗读引擎 / 语速 / 段落间隔）→ SettingsGroup
 *   SliderRow                               → SliderRow
 *   SwitchRow                               → SwitchRow
 *   DropdownListSettingItem                         → DropdownRow
 *
 * 功能点清单（字段全部来自 ReadAloudSettings，真实读写 AppConfigStore）：
 *   [x] 1. 语速（ttsSpeechRate，1-10）
 *   [x] 2. 段落间隔（ttsParagraphInterval，秒）
 *   [x] 3. 朗读时显示悬浮胶囊（showReadAloudCapsule）
 *   [x] 4. 胶囊自动收起（capsuleAutoCollapse）
 *   [x] 5. 退出阅读页继续朗读（keepReadAloudOnExit）
 *   [x] 6. 媒体键控制朗读（readAloudByMediaButton）
 *   [x] 7. 定时停止（ttsTimer 分钟数，0 = 关闭）
 *   [x] 8. 朗读引擎选择（ttsEngine）：数据源 = help/audio/ReadAloudEngineCatalog.ets（系统源能力项 +
 *          HttpTtsEngineRepository 的 HTTP 源清单，上游 ReadAloudDelegate.kt:142-178 的同一批来源），
 *          选择落 PreferKey.ttsEngine（上游 ReadAloudPlayerCoordinator.kt:424）
 *   [ ] 9. 音色选择与试听：由音色池页（CastVoicePoolScreen）承担，本内容块不重复
 *   [ ] 10. AI 语音分析（speechAnalysisMode / speechAnalysisReasoningLevel）：不可用 ——
 *          AI 侧分析器未接入朗读链路，选了也不生效
 *
 * 宿主：设置 → 朗读（ConfigRoutes.ALOUD → CastVoicePoolScreen 顶部）与音色池页共用。
 */
import { ReadAloudSettings } from '../../../../help/config/settings/ReadAloudSettings';
import { SettingsGateways } from '../../../../help/config/settings/SettingsGateways';
import { ReadAloudEngineCatalog, ReadAloudEngineEntry } from '../../../../help/audio/ReadAloudEngineCatalog';
import { ReadAloudDeps } from '../ReadAloudDeps';
import { HosColors, HosSpacing, HosType } from '../../../theme/HosTokens';
import { Logger } from '../../../../utils/AppLog';
import { SettingsGroup, DropdownRow, SwitchRow, SliderRow, AppToast } from '../../../common';

@Component
export struct ReadAloudConfigContent {
  @State private settings: ReadAloudSettings = new ReadAloudSettings();
  @State private loaded: boolean = false;
  /** 引擎清单（系统源 + HTTP 源）。空数组 = 还没加载出来，UI 不许当成「一个引擎都没有」。 */
  @State private engineEntries: ReadAloudEngineEntry[] = [];
  /** 清单加载失败原因（非空时在说明行直出，不静默）。 */
  @State private engineError: string = '';

  aboutToAppear(): void {
    try {
      this.settings = SettingsGateways.readAloud.currentSettings;
      this.loaded = true;
    } catch (error) {
      this.loaded = true;
      Logger.error('ReadAloudConfigContent.load failed: ' + (error as Error).message);
    }
    this.loadEngines();
  }

  /**
   * 引擎清单：ReadAloudDeps 已接线时取系统源 + HTTP 源（上游 ReadAloudDelegate.kt:142-178 syncConfiguredTtsVoices）；
   * 未接线（组合根未跑 / 数据层不可用）时 ReadAloudEngineCatalog.load(null) 只返回系统源项，不抛错。
   * 数据层抛错时把原因放进 engineError 并在说明行直出（不拿空列表冒充「没有引擎」）。
   */
  private async loadEngines(): Promise<void> {
    try {
      this.engineEntries = await ReadAloudEngineCatalog.load(ReadAloudDeps.shared().httpEngines);
      this.engineError = '';
    } catch (error) {
      this.engineEntries = [];
      this.engineError = (error as Error).message;
      Logger.error('ReadAloudConfigContent.loadEngines failed: ' + this.engineError);
    }
  }

  /** 当前选择：null 偏好 = 空串（系统缺省引擎），与 entryValues 同一口径（上游缺省项 engineId = ""）。 */
  private selectedEngineValue(): string {
    return this.settings.ttsEngine !== null ? this.settings.ttsEngine : '';
  }

  /** 落库值列表（与 selectedEngineValue 同口径）。 */
  private engineValues(): string[] {
    const values: string[] = [];
    for (const entry of this.engineEntries) {
      const value: string | null = ReadAloudEngineCatalog.toPreferenceValue(entry);
      values.push(value !== null ? value : '');
    }
    return values;
  }

  /** 展示名列表；不可用项把「不可用」写上（原因放 description，不静默隐藏也不冒充可用）。 */
  private engineLabels(): string[] {
    const labels: string[] = [];
    for (const entry of this.engineEntries) {
      labels.push(entry.available ? entry.displayName : entry.displayName + '（不可用）');
    }
    return labels;
  }

  /** 下拉说明：选中项不可用时直出原因；清单为空时给出「加载中 / 未接线 / 加载失败」的一句话。 */
  private engineDescription(): string {
    if (this.engineEntries.length === 0) {
      if (this.engineError.length > 0) {
        return '引擎清单加载失败：' + this.engineError;
      }
      return '引擎清单加载中（未接线时只有系统引擎项）';
    }
    for (const entry of this.engineEntries) {
      const value: string | null = ReadAloudEngineCatalog.toPreferenceValue(entry);
      const sameValue: boolean = (value !== null ? value : '') === this.selectedEngineValue();
      if (sameValue && !entry.available) {
        return entry.reason;
      }
    }
    return '选择后落 PreferKey.ttsEngine（appTtsEngine）；系统语音合成是否可用由服务端能力项给出';
  }

  /** 选择引擎：写 PreferKey.ttsEngine（同一键的写入点见上游 ReadAloudPlayerCoordinator.kt:424）。 */
  private selectEngine(value: string): void {
    this.save((current: ReadAloudSettings): ReadAloudSettings => {
      const next: ReadAloudSettings = current.clone();
      next.ttsEngine = value.length > 0 ? value : null;
      return next;
    });
  }


  private save(transform: (current: ReadAloudSettings) => ReadAloudSettings): void {
    try {
      SettingsGateways.readAloud.update(transform);
      this.settings = SettingsGateways.readAloud.currentSettings;
    } catch (error) {
      AppToast.show('保存失败：' + (error as Error).message);
    }
  }

  build() {
    Column({ space: HosSpacing.md }) {
      if (!this.loaded) {
        Text('正在读取朗读设置…')
          .fontSize(HosType.body3)
          .fontColor(HosColors.textSecondary)
      }

      SettingsGroup({ title: '朗读引擎' }) {
        DropdownRow({
          title: '朗读引擎',
          description: this.engineDescription(),
          selectedValue: this.selectedEngineValue(),
          displayEntries: this.engineLabels(),
          entryValues: this.engineValues(),
          onValueChange: (value: string) => {
            this.selectEngine(value);
          }
        })
      }

      SettingsGroup({ title: '朗读行为' }) {
        SliderRow({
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
        SliderRow({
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
        SliderRow({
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
        SwitchRow({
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
        SwitchRow({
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
        SwitchRow({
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
        SwitchRow({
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
        Text('音色与试听在「音色池」页；AI 语音分析未接入朗读链路，本页不提供开关。')
          .fontSize(HosType.caption)
          .fontColor(HosColors.separator)
          .padding({ left: HosSpacing.lg, right: HosSpacing.lg, bottom: HosSpacing.md })
      }
    }
    .width('100%')
  }
}