/**
 * 朗读配置内容（三 tab）。上游：ui/book/read/sheet/ReadAloudConfigContent.kt
 * （pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd，619 行；本端 issue #405 波2-b 补行）。
 *
 * 上游结构（三 tab + 分组）→ 本端映射：
 *   CardTabRow（:91-102，tab 标题三枚）      → 本文件 tabStrip()（标签行 + 条件内容；HDS 无页签条原语，
 *                                             HdsTabs 需定高而宿主是 Scroll，形态差异见 docs/known-deviations.md）
 *   HorizontalPager（:103-111）              → activeTab 条件渲染（宿主可传入 selectedTab）
 *   TinyDropdownSettingItem                  → DropdownRow
 *   TinySwitchSettingItem                    → SwitchRow
 *   TinyClickableSettingItem                 → NavRow
 *   TinySettingItem（展开型）                 → SettingsGroup + SwitchRow × N（「按符号」标点多选）
 *   SliderSettingItem（asPage 分支）          → SliderRow（本端宿主是整页，数值项就地铺开）
 *   SectionTitle                              → SettingsGroup 的 title
 *   SettingsHintText                          → SettingsHintText
 *
 * tab 索引与上游一致：0 = 常规（上游 :118-246）、1 = 引擎与音色（:247-442）、2 = 角色与配乐（:444-514）。
 *
 * 行清单（本端读数 + 上游锚点；★ = 本卡新增行，✓ = 本卡之前已有，登记 = 见 docs/known-deviations.md）：
 *   常规 tab
 *     ✓ 语速 ttsSpeechRate（本端既有行；上游值项在播放面板，不在本内容块）
 *     ✓ 定时停止 ttsTimer（同上）
 *     ✓ 媒体键控制朗读 readAloudByMediaButton（同上）
 *     ✓ 显示朗读悬浮胶囊 showReadAloudCapsule（上游 :147-154）
 *     ✓ 胶囊自动收起 capsuleAutoCollapse（上游 :157-164）
 *     ✓ 退出阅读页继续朗读 keepReadAloudOnExit（上游 :201-208）
 *     ✓ 朗读引擎选择 ttsEngine（上游 :252-256 的入口；本端 #396 落成内联下拉，子页不建）
 *     ★ 默认朗读界面 defaultInterface（:119-129）
 *     ★ 忽略音频焦点 ignoreAudioFocus（:176-183）
 *     ★ 来电时暂停朗读 pauseReadAloudWhilePhoneCalls（:184-192，开关随 ignoreAudioFocus 可用）
 *     ★ 朗读时保持唤醒 readAloudWakeLock（:193-200）
 *     ★ 媒体键按一下到下一章 mediaButtonPerNext（:210-217）
 *     ★ Android 媒体控制 androidMediaControlEnabled（:218-225）
 *     ★ 系统媒体控制兼容开关 systemMediaControlCompatibilityChange（:226-233）
 *     ★ 流式直读音频 streamReadAloudAudio（:234-241）
 *     ★ 胶囊外观入口 → ROUTE_CAST_CAPSULE_STYLE（:166-174）
 *     ★ 重置胶囊位置 capsuleOffsetX/Y = 0（:242-246）
 *     登记 播放器背景模式（:130-146，无本端偏好）、悬浮窗权限入口（:155-156）、电池优化入口（:209）
 *   引擎与音色 tab
 *     ✓ 朗读引擎 ttsEngine 下拉（本端 #396；上游入口 :252-256 的子页形态不建，避免两套入口）
 *     ★ TTS 缓存入口 → ROUTE_TTS_CACHE（:261-265）
 *     ★ 预下载段数 audioPreDownloadNum（:269-278）
 *     ★ 预合成并发 ttsPreSynthesisConcurrency（:279-291）
 *     ✓→★ 段落间隔 ttsParagraphInterval（本端既有行，按上游 :292-302 移到本 tab）
 *     ★ 音频缓存保留时长 audioCacheCleanTime（:303-313）
 *     ★ 语音分析方式 speechAnalysisMode（:340-355）
 *     ★ 推理等级 speechAnalysisReasoningLevel（:356-377）
 *     ★ 内容划分方式 contentSplitMode（:378-415）
 *     ★ 按符号划分的标点 contentSplitSymbols（:416-442，至少保留一个）
 *     登记 系统 TTS 配置（:257-260，本 SDK 无系统 TTS）、清空缓存（:334-337，缓存面缺口 dev:175）
 *   角色与配乐 tab
 *     ★ 使用多音色朗读 useMultiSpeaker（:448-455）
 *     ★ 多角色分配 multiRoleCast（:456-463）
 *     ★ 本书角色配音入口 → ROUTE_CAST_ROLES（:464-468）
 *     ★ 角色声音池入口 → ROUTE_CAST_VOICES（:469-477）
 *     ★ 背景音乐分配 bgmAssign（:480-487）
 *     ★ 背景音乐池入口 → ROUTE_CAST_EFFECTS(focus=bgm)（:488-496）
 *     登记 本章配乐总览（:500-506，阅读器浮层未建）、AI 识别配乐场景（:508-512，AI 未接入）
 *
 * 每行的 PreferKey 读写断言（行 → ReadAloudSettings 字段 → PreferKey）见 cases/readaloud-config-rows/：
 * 行侧按源码断言，字段侧按 help/config/settings/ReadAloudSettings.ets 的 read()/toPrefMap() 重放。
 * 本文件只做「行 + 对齐读写」，不造行为消费者（消费者归各归属卡；见 docs/known-deviations.md「朗读设置行」节）。
 *
 * 宿主：设置 → 朗读（ConfigRoutes.ALOUD）与音色池页（CastVoicePoolScreen）共用。
 */
import { ReadAloudSettings } from '../../../../help/config/settings/ReadAloudSettings';
import { SettingsGateways } from '../../../../help/config/settings/SettingsGateways';
import { ReadAloudEngineCatalog, ReadAloudEngineEntry } from '../../../../help/audio/ReadAloudEngineCatalog';
import { AiReasoningLevel, ReadAloudContentSplitMode } from '../../../../help/config/settings/SettingsEnums';
import { ReadAloudSplitSymbol } from '../../../../domain/model/readaloud/ReadAloudContentSplit';
import { ReadAloudDeps } from '../../../../service/audio/ReadAloudDeps';
import { MainNavigator } from '../../../../ui/main/MainNavigator';
import {
  CastPageParam, ROUTE_CAST_CAPSULE_STYLE, ROUTE_CAST_EFFECTS, ROUTE_CAST_ROLES, ROUTE_CAST_VOICES,
  ROUTE_TTS_CACHE, TtsCacheParam
} from '../../../main/MainNavKey';
import { HosColors, HosSpacing, HosType } from '../../../theme/HosTokens';
import { Logger } from '../../../../utils/AppLog';
import { SettingsGroup, DropdownRow, SwitchRow, SliderRow, NavRow, SettingsHintText, AppToast } from '../../../common';

/** 默认朗读界面（上游 ReadAloudSettingsRepository.DEFAULT_INTERFACE_CLASSIC = "classic"） */
const DEFAULT_INTERFACE_CLASSIC: string = 'classic';

@Component
export struct ReadAloudConfigContent {
  @State private settings: ReadAloudSettings = new ReadAloudSettings();
  @State private loaded: boolean = false;
  /** 引擎清单（系统源 + HTTP 源）。空数组 = 还没加载出来，UI 不许当成「一个引擎都没有」。 */
  @State private engineEntries: ReadAloudEngineEntry[] = [];
  /** 清单加载失败原因（非空时在说明行直出，不静默）。 */
  @State private engineError: string = '';
  /** 当前 tab：0 常规 / 1 引擎与音色 / 2 角色与配乐（上游 selectedTab 同口径） */
  @State private activeTab: number = 0;
  /**
   * 宿主给的 tab 初值（上游 :61-68 的 selectedTab：压进整屏页再回来要停原页）。
   * 默认 0；宿主未接管时由 activeTab 自持。
   */
  @Prop selectedTab: number = 0;
  onTabSelected: (index: number) => void = () => {};

  aboutToAppear(): void {
    this.activeTab = this.selectedTab;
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
   * 引擎清单：ReadAloudDeps 已接线时取系统源 + HTTP 源（上游 ui/book/read/ReadAloudDelegate.kt:142-178）；
   * 未接线（组合根未跑 / 数据层不可用）时 ReadAloudEngineCatalog.load(null) 只返回系统源项，不抛错。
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

  /** 唯一保存路径：SettingsGateways.readAloud.update（读回同一份 AppConfigStore）。 */
  private save(transform: (current: ReadAloudSettings) => ReadAloudSettings): void {
    try {
      SettingsGateways.readAloud.update(transform);
      this.settings = SettingsGateways.readAloud.currentSettings;
    } catch (error) {
      AppToast.show('保存失败：' + (error as Error).message);
    }
  }

  // ── 「按符号」划分（上游 :416-442）：未保存过标点时实际生效的是默认句末标点，界面必须显示同一集合 ──
  private selectedSymbols(): string[] {
    return this.settings.contentSplitSymbols.length > 0
      ? this.settings.contentSplitSymbols
      : ['。', '！', '？', '…'];
  }

  private symbolChecked(symbol: string): boolean {
    return this.selectedSymbols().indexOf(symbol) >= 0;
  }

  /** 至少保留一个标点：全部取消会让「按符号」退化成整段（上游 :428-430）。 */
  private toggleSymbol(symbol: string, checked: boolean): void {
    const current: string[] = this.selectedSymbols();
    const next: string[] = [];
    for (let i = 0; i < current.length; i++) {
      if (current[i] !== symbol) {
        next.push(current[i]);
      }
    }
    if (checked) {
      next.push(symbol);
    }
    if (next.length === 0) {
      return;
    }
    this.save((cur: ReadAloudSettings): ReadAloudSettings => {
      const updated: ReadAloudSettings = cur.clone();
      updated.contentSplitSymbols = next;
      return updated;
    });
  }

  /** 标点展示名（上游 symbolLabelRes :571-586 的同口径中文名）。 */
  private symbolLabel(symbol: string): string {
    if (symbol === '。') {
      return '句号 。';
    }
    if (symbol === '！') {
      return '叹号 ！';
    }
    if (symbol === '？') {
      return '问号 ？';
    }
    if (symbol === '…') {
      return '省略号 …';
    }
    if (symbol === '；') {
      return '分号 ；';
    }
    if (symbol === '，') {
      return '逗号 ，';
    }
    if (symbol === '、') {
      return '顿号 、';
    }
    if (symbol === '：') {
      return '冒号 ：';
    }
    if (symbol === '.') {
      return '半角句点 .';
    }
    if (symbol === '!') {
      return '半角叹号 !';
    }
    if (symbol === '?') {
      return '半角问号 ?';
    }
    if (symbol === ';') {
      return '半角分号 ;';
    }
    if (symbol === ',') {
      return '半角逗号 ,';
    }
    if (symbol === ':') {
      return '半角冒号 :';
    }
    return symbol;
  }

  private symbolSummary(): string {
    return '已选：' + this.selectedSymbols().join(' ');
  }

  private splitModeDescription(mode: string): string {
    if (mode === ReadAloudContentSplitMode.Paragraph) {
      return '整段即一个朗读单元';
    }
    if (mode === ReadAloudContentSplitMode.Page) {
      return '整页即一个朗读单元';
    }
    if (mode === ReadAloudContentSplitMode.Symbols) {
      return '按选中的标点切分，标点留在单元末尾';
    }
    return '跟随多角色开关：开=按句末标点切，关=整段';
  }

  build() {
    Column() {
      if (!this.loaded) {
        Text('正在读取朗读设置…')
          .fontSize(HosType.body3)
          .fontColor(HosColors.textSecondary)
      }
      this.tabStrip()
      if (this.activeTab === 0) {
        this.generalTab()
      } else if (this.activeTab === 1) {
        this.engineTab()
      } else {
        this.castTab()
      }
    }
    .width('100%')
  }

  /**
   * 三 tab 标签行（上游 CardTabRow :91-102）。
   * 形态差异（登记 docs/known-deviations.md）：HDS 只有 HdsTabs（需定高），本内容宿主是 Scroll，
   * 故用「标签行 + 条件内容」，语义（三项、当前项高亮、点击切换、索引归宿主）与上游一致。
   */
  @Builder
  tabStrip() {
    Row() {
      this.tabLabel('常规', 0)
      this.tabLabel('引擎与音色', 1)
      this.tabLabel('角色与配乐', 2)
    }
    .width('100%')
    .padding({ left: HosSpacing.sm, right: HosSpacing.sm, bottom: HosSpacing.xs })
  }

  @Builder
  tabLabel(title: string, index: number) {
    Text(title)
      .fontSize(HosType.subtitle1)
      .fontColor(index === this.activeTab ? HosColors.emphasize : HosColors.textSecondary)
      .border({ width: { bottom: index === this.activeTab ? 2 : 0 }, color: HosColors.emphasize })
      .padding({ top: HosSpacing.md, bottom: HosSpacing.sm, left: HosSpacing.md, right: HosSpacing.md })
      .onClick(() => {
        this.activeTab = index;
        this.onTabSelected(index);
      })
  }

  // ───────────────────────────── tab 0：常规（上游 :118-246） ─────────────────────────────
  @Builder
  generalTab() {
    Column({ space: HosSpacing.sectionGap }) {
      SettingsGroup({ title: '朗读界面' }) {
        DropdownRow({
          title: '默认朗读界面',
          description: '进入朗读时用哪个界面（defaultInterface）',
          selectedValue: this.settings.defaultInterface,
          displayEntries: ['经典阅读页', '听书播放页'],
          entryValues: ['classic', 'player'],
          onValueChange: (value: string) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.defaultInterface = value.length > 0 ? value : DEFAULT_INTERFACE_CLASSIC;
              return next;
            });
          }
        })
      }

      SettingsGroup({ title: '播放行为' }) {
        SwitchRow({
          title: '忽略音频焦点',
          description: '朗读时不因其它应用发声而暂停（ignoreAudioFocus）',
          checked: this.settings.ignoreAudioFocus,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.ignoreAudioFocus = value;
              return next;
            });
          }
        })
        SwitchRow({
          title: '来电时暂停朗读',
          description: '仅在「忽略音频焦点」开启时有意义（pauseReadAloudWhilePhoneCalls）',
          checked: this.settings.pauseReadAloudWhilePhoneCalls,
          switchEnabled: this.settings.ignoreAudioFocus,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.pauseReadAloudWhilePhoneCalls = value;
              return next;
            });
          }
        })
        SwitchRow({
          title: '朗读时保持唤醒',
          description: '朗读期间不让设备休眠（readAloudWakeLock）',
          checked: this.settings.readAloudWakeLock,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.readAloudWakeLock = value;
              return next;
            });
          }
        })
        SwitchRow({
          title: '退出阅读页继续朗读',
          description: '退出后不停朗读，继续在后台播放（keepReadAloudOnExit）',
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
          description: '蓝牙耳机/系统媒体键切章（readAloudByMediaButton）',
          checked: this.settings.readAloudByMediaButton,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.readAloudByMediaButton = value;
              return next;
            });
          }
        })
        SwitchRow({
          title: '媒体键按一下到下一章',
          description: '下一曲键切到下一章，而不是下一段（mediaButtonPerNext）',
          checked: this.settings.mediaButtonPerNext,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.mediaButtonPerNext = value;
              return next;
            });
          }
        })
        SwitchRow({
          title: '系统媒体控制兼容开关',
          description: '系统媒体面板/锁屏控制位的兼容口径（systemMediaControlCompatibilityChange）',
          checked: this.settings.systemMediaControlCompatibilityChange,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.systemMediaControlCompatibilityChange = value;
              return next;
            });
          }
        })
        SwitchRow({
          title: 'Android 媒体控制',
          description: '上游 MediaSession 媒体控制位（androidMediaControlEnabled）；本端只对齐读写',
          checked: this.settings.androidMediaControlEnabled,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.androidMediaControlEnabled = value;
              return next;
            });
          }
        })
        SwitchRow({
          title: '流式直读音频',
          description: '边合成边播（streamReadAloudAudio）；本端 HTTP 链路本身就是逐句流式',
          checked: this.settings.streamReadAloudAudio,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.streamReadAloudAudio = value;
              return next;
            });
          }
        })
      }

      SettingsGroup({ title: '播放节奏' }) {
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
          title: '定时停止（分钟）',
          description: '0 = 不自动停止（ttsTimer）',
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

      SettingsGroup({ title: '胶囊' }) {
        SwitchRow({
          title: '显示朗读悬浮胶囊',
          description: '阅读时显示播放控制胶囊（showReadAloudCapsule）',
          checked: this.settings.showReadAloudCapsule,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.showReadAloudCapsule = value;
              return next;
            });
          }
        })
        if (this.settings.showReadAloudCapsule) {
          SwitchRow({
            title: '胶囊自动收起',
            description: '无操作时自动折叠为小圆点（capsuleAutoCollapse）',
            checked: this.settings.capsuleAutoCollapse,
            onCheckedChange: (value: boolean) => {
              this.save((current: ReadAloudSettings): ReadAloudSettings => {
                const next: ReadAloudSettings = current.clone();
                next.capsuleAutoCollapse = value;
                return next;
              });
            }
          })
          // 胶囊的圆角/背景/头像形状只在胶囊开着时才有意义（上游 :165-175）
          NavRow({
            title: '胶囊外观',
            description: '角色/未分配/配乐三类胶囊的圆角、底色与头像形状',
            onClickAction: () => {
              MainNavigator.navigateToRoute(ROUTE_CAST_CAPSULE_STYLE, new CastPageParam());
            }
          })
        }
        NavRow({
          title: '重置胶囊位置',
          description: '把胶囊偏移恢复为底部中央（capsuleOffsetX = 0 / capsuleOffsetY = 0）',
          onClickAction: () => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.capsuleOffsetX = 0;
              next.capsuleOffsetY = 0;
              return next;
            });
            AppToast.show('胶囊位置已重置');
          }
        })
      }

      SettingsGroup({ title: '不可用项（登记）' }) {
        SettingsHintText({
          text: '播放器背景模式（上游 read_aloud_player_background）本端没有对应偏好；悬浮窗权限入口与电池优化入口是 Android 平台面（本站不建）。三者登记见 docs/known-deviations.md「朗读设置行（#405）」节。'
        })
      }
    }
  }

  // ───────────────────────── tab 1：引擎与音色（上游 :247-442） ─────────────────────────
  @Builder
  engineTab() {
    Column({ space: HosSpacing.sectionGap }) {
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
        NavRow({
          title: 'TTS 缓存',
          description: '缓存保留时长与缓存/日志页（audioCacheCleanTime 同源）',
          onClickAction: () => {
            MainNavigator.navigateToRoute(ROUTE_TTS_CACHE, new TtsCacheParam());
          }
        })
      }

      SettingsGroup({ title: '播放与合成' }) {
        SliderRow({
          title: '预下载段数',
          description: '当前段之前预取的段数（audioPreDownloadNum）',
          value: this.settings.audioPreDownloadNum,
          min: 0,
          max: 100,
          step: 1,
          onValueChange: (value: number) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.audioPreDownloadNum = value;
              return next;
            });
          }
        })
        SliderRow({
          title: '预合成并发',
          description: '同时合成的段数（ttsPreSynthesisConcurrency）',
          value: this.settings.ttsPreSynthesisConcurrency,
          min: 1,
          max: 8,
          step: 1,
          onValueChange: (value: number) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.ttsPreSynthesisConcurrency = value;
              return next;
            });
          }
        })
        SliderRow({
          title: '段落间隔（秒）',
          description: '段与段之间的停顿；0 = 连续朗读（ttsParagraphInterval）',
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
          title: '音频缓存保留时长（天）',
          description: '超过该天数的缓存会被清理；0 = 不清理（audioCacheCleanTime）',
          value: this.settings.audioCacheCleanTime,
          min: 0,
          max: 30,
          step: 1,
          onValueChange: (value: number) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.audioCacheCleanTime = value;
              return next;
            });
          }
        })
      }

      SettingsGroup({ title: '语音分析' }) {
        DropdownRow({
          title: '语音分析方式',
          description: '决定「谁在说话」的判定口径（speechAnalysisMode）',
          selectedValue: this.settings.speechAnalysisMode,
          displayEntries: ['规则', '规则 + AI', 'AI 理解'],
          entryValues: ['rule', 'rule_with_ai', 'ai_understanding'],
          onValueChange: (value: string) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.speechAnalysisMode = value;
              return next;
            });
          }
        })
        DropdownRow({
          title: '推理等级',
          description: 'AI 语音分析的思考深度（speechAnalysisReasoningLevel；默认 off）',
          selectedValue: this.settings.speechAnalysisReasoningLevel,
          displayEntries: ['关闭思考', '自动', '低', '中', '高', '很高', '最高'],
          entryValues: [AiReasoningLevel.OFF, AiReasoningLevel.AUTO, AiReasoningLevel.LOW,
            AiReasoningLevel.MEDIUM, AiReasoningLevel.HIGH, AiReasoningLevel.XHIGH, AiReasoningLevel.MAX],
          onValueChange: (value: string) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.speechAnalysisReasoningLevel = value;
              return next;
            });
          }
        })
      }

      SettingsGroup({ title: '内容划分' }) {
        DropdownRow({
          title: '划分方式',
          description: this.splitModeDescription(this.settings.contentSplitMode),
          selectedValue: this.settings.contentSplitMode,
          displayEntries: ['默认', '整段', '整页', '按符号'],
          entryValues: [ReadAloudContentSplitMode.Default, ReadAloudContentSplitMode.Paragraph,
            ReadAloudContentSplitMode.Page, ReadAloudContentSplitMode.Symbols],
          onValueChange: (value: string) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.contentSplitMode = ReadAloudContentSplitMode.fromStorage(value);
              return next;
            });
          }
        })
      }

      // 「按符号」选中项列表（上游 :416-442 的展开型行；本端常显为独立分组，至少保留一个标点）
      if (this.settings.contentSplitMode === ReadAloudContentSplitMode.Symbols) {
        SettingsGroup({ title: '按符号划分的标点（' + this.symbolSummary() + '）' }) {
          ForEach(ReadAloudSplitSymbol.entries(), (symbol: ReadAloudSplitSymbol) => {
            SwitchRow({
              title: this.symbolLabel(symbol.symbol),
              description: '符号 ' + symbol.symbol,
              checked: this.symbolChecked(symbol.symbol),
              onCheckedChange: (value: boolean) => {
                this.toggleSymbol(symbol.symbol, value);
              }
            })
          }, (symbol: ReadAloudSplitSymbol) => symbol.symbol)
        }
      }

      SettingsGroup({ title: '不可用项（登记）' }) {
        SettingsHintText({
          text: '系统 TTS 配置（上游 sys_tts_config）不建：本 SDK 无系统 TTS（#356 已核）；引擎与音色独立子页不建：本端引擎下拉已内联本页（#396），再开一页等于同一能力两套入口；清空缓存（上游 clear_cache）待缓存落盘面补齐（docs/known-deviations.md:175）。'
        })
      }
    }
  }

  // ─────────────────────── tab 2：角色与配乐（上游 :444-514） ───────────────────────
  @Builder
  castTab() {
    Column({ space: HosSpacing.sectionGap }) {
      SettingsGroup({ title: '角色' }) {
        SwitchRow({
          title: '使用多音色朗读',
          description: '按角色分配音色（useMultiSpeaker）',
          checked: this.settings.useMultiSpeaker,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.useMultiSpeaker = value;
              return next;
            });
          }
        })
        SwitchRow({
          title: '多角色分配',
          description: '对话开引号后渲染角色胶囊，可手动分配（multiRoleCast）',
          checked: this.settings.multiRoleCast,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.multiRoleCast = value;
              return next;
            });
          }
        })
        NavRow({
          title: '本书角色配音',
          description: '为本书的角色逐个指定音色（角色列表）',
          onClickAction: () => {
            MainNavigator.navigateToRoute(ROUTE_CAST_ROLES, new CastPageParam());
          }
        })
        NavRow({
          title: '角色声音池',
          description: '按引擎分组的音色；启用 = 进朗读候选，排除 = 用户主动排除',
          onClickAction: () => {
            MainNavigator.navigateToRoute(ROUTE_CAST_VOICES, new CastPageParam());
          }
        })
      }

      SettingsGroup({ title: '背景音乐' }) {
        SwitchRow({
          title: '背景音乐分配',
          description: '正文段首渲染配乐胶囊，朗读时按场景换 BGM（bgmAssign）',
          checked: this.settings.bgmAssign,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.bgmAssign = value;
              return next;
            });
          }
        })
        NavRow({
          title: '背景音乐池',
          description: '朗读时按段落插入的 BGM（与本端变声器共用 CastEffectBgmScreen，focus=bgm）',
          onClickAction: () => {
            const param: CastPageParam = new CastPageParam();
            param.focus = 'bgm';
            MainNavigator.navigateToRoute(ROUTE_CAST_EFFECTS, param);
          }
        })
      }

      SettingsGroup({ title: '不可用项（登记）' }) {
        SettingsHintText({
          text: '本章配乐总览（上游 cast_bgm_scene_table）与 AI 识别配乐场景（ai_scene_assign_entry）是阅读器正文内浮层 + AI 链路，本端未建；入口不画，登记见 docs/known-deviations.md「朗读设置行（#405）」节。'
        })
      }
    }
  }
}
