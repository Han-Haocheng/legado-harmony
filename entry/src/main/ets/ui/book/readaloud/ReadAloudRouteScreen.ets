/**
 * 朗读页（上游 ui/book/readaloud/ReadAloudPlayerScreen.kt 773 行的鸿蒙首版）。
 *
 * 上游那 15,869 行里，本页只搬「用户可感知的主干」：
 *   能力边界横幅 / 引擎信息 / 播放控制（上一章·上一段·播放暂停·下一段·下一章）/
 *   语速 / 定时（分钟 + 章节）/ 音色选择 / 角色绑定 / 听书下载进度。
 * 未搬：多角色分配树（cast/ 6,924 行）、云端凭据管理（cloudtts/ 2,886 行）、
 * 胶囊悬浮窗（ReadAloudBarCapsule）、morph 动效（579 行）、下载缓存管理页（cache/ 510 行）。
 * 逐项原因见 help/audio/INVENTORY.md §5。
 *
 * 平台边界必须显式呈现：本 SDK（OpenHarmony 26.0.0）没有系统语音合成 API，
 * 所以「系统音色」在这里是只读说明 + 不可选，绝不放一个点了没反应的开关。
 * 能力状态来自 ReadAloud.capability()（见 help/audio/TtsEnginePort.ets）。
 */
import { ReadTheme } from '../../../common/Constants';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import {
  ReadAloudCastItem,
  ReadAloudEffect,
  ReadAloudIntent,
  ReadAloudIntentKind,
  ReadAloudSessionStatusKind,
  ReadAloudUiState,
  ReadAloudVoiceItem,
} from './ReadAloudContract';
import { ReadAloudViewModel } from './ReadAloudViewModel';
import { AppModule } from '../../../di/AppModule';
import { CastCharacterDao } from '../../../data/dao/CastCharacterDao';
import { ReadAloudVoiceDao } from '../../../data/dao/ReadAloudVoiceDao';
import { RegexCastRuleDao } from '../../../data/dao/RegexCastRuleDao';
import { VoiceEffectDao } from '../../../data/dao/VoiceEffectDao';
import { BgmSceneDao } from '../../../data/dao/BgmSceneDao';
import { CloudTtsEngineRepository } from '../../../data/repository/CloudTtsEngineRepository';
import { HosColors, HosType, HosRadius } from '../../theme/HosTokens';
import { AppToast } from '../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/** 底部面板：0 无 / 1 音色 / 2 定时。 */
const SHEET_NONE: number = 0;
const SHEET_VOICE: number = 1;
const SHEET_TIMER: number = 2;

@Component
export struct ReadAloudRouteScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State s: ReadAloudUiState = new ReadAloudUiState();
  @State activeSheet: number = SHEET_NONE;
  @Prop bookUrl: string = '';
  @Prop bookTitle: string = '';
  /** 打开时自动起播（阅读页「听书」入口的语义） */
  @Prop autoPlay: boolean = false;
  onBack: () => void = () => {};
  /** 子页入口（导航由 MainNavGraph 接线；本页只往外抛，不碰 ui/main）。 */
  onOpenCastRoles: () => void = () => {};
  onOpenCastVoices: () => void = () => {};
  onOpenCastRegex: () => void = () => {};
  /**
   * 变声器与背景音乐页。集成接线（agent-4）：上游该页按章节配 BGM/变声器，
   * 路由里要带 chapterIndex（MainRouteCastEffect… 的上游等价物在阅读页内），
   * 这里把当前朗读章节交出去；未开始时为 -1。
   */
  onOpenCastEffects: (chapterIndex: number) => void = () => {};
  onOpenCloudTts: () => void = () => {};
  private vm: ReadAloudViewModel = new ReadAloudViewModel();

  aboutToAppear(): void {
    this.vm.setNotifier(() => {
      this.s = this.vm.snapshot();
    })
    this.reload();
  }

  aboutToDisappear(): void {
    this.vm.dispose();
  }

  private async reload(): Promise<void> {
    await this.vm.load(this.bookUrl, this.bookTitle);
    this.s = this.vm.snapshot();
    if (this.autoPlay && this.s.status === ReadAloudSessionStatusKind.Idle &&
      this.s.foregroundAvailable) {
      await this.send(ReadAloudIntentKind.TogglePlay);
    }
  }

  private async send(kind: string, value: number = 0, text: string = '', flag: boolean = false,
    value2: number = 0, text2: string = ''): Promise<void> {
    const intent = new ReadAloudIntent();
    intent.kind = kind;
    intent.value = value;
    intent.text = text;
    intent.flag = flag;
    intent.value2 = value2;
    intent.text2 = text2;
    const effects: ReadAloudEffect[] = await this.vm.dispatch(intent);
    this.s = this.vm.snapshot();
    this.applyEffects(effects);
  }

  private applyEffects(effects: ReadAloudEffect[]): void {
    for (const effect of effects) {
      if (effect.kind === 'toast' && effect.message.length > 0) {
        AppToast.show(effect.message);
      }
    }
  }


  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  private renderRate(): string {
    const speed: number = (this.s.speechRate + 5) / 10;
    return speed.toFixed(1) + 'x';
  }

  private voiceNameOf(voiceId: string): string {
    for (const item of this.s.voices) {
      if (item.id === voiceId) {
        return item.displayName;
      }
    }
    return voiceId.length === 0 ? '未绑定' : voiceId;
  }

  private selectedVoiceName(): string {
    return this.voiceNameOf(this.s.selectedVoiceId);
  }

  private engineBadge(): string {
    if (this.s.engineType === 'http') {
      return 'HTTP TTS';
    }
    if (this.s.engineType === 'cloud_tts') {
      return '云端 TTS';
    }
    return '系统 TTS';
  }

  private hasSystemVoice(): boolean {
    for (const item of this.s.voices) {
      if (item.engineType === 'system') {
        return true;
      }
    }
    return false;
  }

  private voiceSubtitle(item: ReadAloudVoiceItem): string {
    let engine: string = item.engineType;
    if (item.engineType === 'http') {
      engine = 'HTTP 源 ' + item.engineId;
    } else if (item.engineType === 'system') {
      engine = '系统音色（本 SDK 不可用）';
    }
    if (item.excluded) {
      return engine + ' · 已排除';
    }
    if (!item.available) {
      return engine + ' · 不可用';
    }
    if (!item.enabled) {
      return engine + ' · 已停用';
    }
    return engine;
  }

  private sheetHeight(): number {
    return this.activeSheet === SHEET_TIMER ? 360 : 520;
  }

  build() {
    Column() {
      this.topBar()
      Scroll() {
        Column({ space: KitTheme.spacing.md }) {
          this.capabilityBanner()
          if (!this.s.depsReady) {
            this.depsBanner()
          }
          this.playerCard()
          this.rateCard()
          this.timerCard()
          this.voiceCard()
          this.castCard()
          this.entriesCard()
          this.downloadCard()
          Blank().height(24)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
    .bindSheet(this.activeSheet !== SHEET_NONE, this.sheetContent(), {
      height: this.sheetHeight(),
      dragBar: true,
      showClose: false,
      onDisappear: () => {
        this.activeSheet = SHEET_NONE;
      }
    })
  }

  @Builder
  topBar() {
    Row() {
      Button('返回')
        .fontSize(HosType.body2)
        .constraintSize({ minHeight: 36 })
        .backgroundColor(this.colors().surface)
        .fontColor(this.colors().text)
        .onClick(() => {
          this.onBack();
        })
      Column() {
        Text('朗读')
          .fontSize(HosType.title4)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
        if (this.s.bookTitle.length > 0) {
          Text(this.s.bookTitle)
            .fontSize(HosType.caption)
            .fontColor(this.colors().subText)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)
      Text(this.s.statusLabel)
        .fontSize(HosType.body3)
        .fontColor(this.colors().subText)
        .width(56)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
  }

  @Builder
  capabilityBanner() {
    if (this.s.engineType === 'system' && !this.s.systemTtsAvailable) {
      Column({ space: KitTheme.spacing.xs }) {
        Text('系统语音合成在本设备不可用')
          .fontSize(HosType.body2)
          .fontWeight(FontWeight.Medium)
          .fontColor(KitTheme.scheme(this.kitRevision).error)
          .width('100%')
        Text(this.s.systemTtsReason.length > 0 ? this.s.systemTtsReason
          : '当前构建 SDK 不提供语音合成 API')
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).error)
          .width('100%')
        Text('可用路径：选择 HTTP TTS 源与音色后，朗读走源合成 + 本地播放。')
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).error)
          .width('100%')
      }
      .width('100%')
      .padding(12)
      .backgroundColor(KitTheme.scheme(this.kitRevision).surfaceContainerLow)
      .borderRadius(KitTheme.radius.md)
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  depsBanner() {
    Column({ space: KitTheme.spacing.xs }) {
      Text('数据层未接线')
        .fontSize(HosType.body2)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.colors().text)
        .width('100%')
      Text('音色/角色需要 ReadAloudDeps.configure(voiceDao, castDao, httpSourceStore, chapterLoader, context)。')
        .fontSize(HosType.caption)
        .fontColor(this.colors().subText)
        .width('100%')
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(KitTheme.radius.md)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  cardHeader(title: string, action: string) {
    Row() {
      Text(title)
        .fontSize(HosType.body2)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.colors().text)
        .layoutWeight(1)
      if (action.length > 0) {
        Text(action)
          .fontSize(HosType.caption)
          .fontColor(this.colors().accent)
      }
    }
    .width('100%')
  }

  @Builder
  playerCard() {
    Column({ space: KitTheme.spacing.sm }) {
      this.cardHeader(this.s.chapterIndex >= 0
        ? ('第 ' + (this.s.chapterIndex + 1).toString() + ' 章') : '未开始', this.engineBadge());
      if (this.s.chapterTitle.length > 0) {
        Text(this.s.chapterTitle)
          .fontSize(HosType.body2)
          .fontColor(this.colors().text)
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      if (this.s.currentText.length > 0) {
        Text(this.s.currentText)
          .fontSize(HosType.body3)
          .fontColor(this.colors().subText)
          .width('100%')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      Progress({ value: this.s.progressFraction * 100, total: 100, type: ProgressType.Linear })
        .width('100%')
        .height(4)
        .color(this.colors().accent)
      Row({ space: KitTheme.spacing.sm }) {
        this.controlButton('上一章', () => {
          this.send(ReadAloudIntentKind.PrevChapter);
        })
        this.controlButton('上一段', () => {
          this.send(ReadAloudIntentKind.PrevParagraph);
        })
        Button(this.s.status === ReadAloudSessionStatusKind.Playing ? '暂停' : '播放')
          .fontSize(HosType.body2)
          .constraintSize({ minHeight: 38 })
          .layoutWeight(1)
          .backgroundColor(this.colors().accent)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
          .enabled(this.s.foregroundAvailable)
          .onClick(() => {
            this.send(ReadAloudIntentKind.TogglePlay);
          })
        this.controlButton('下一段', () => {
          this.send(ReadAloudIntentKind.NextParagraph);
        })
        this.controlButton('下一章', () => {
          this.send(ReadAloudIntentKind.NextChapter);
        })
      }
      .width('100%')
      if (!this.s.foregroundAvailable) {
        Text('系统 TTS 不可用：请先选择 HTTP TTS 源与音色')
          .fontSize(HosType.caption)
          .fontColor(this.colors().subText)
          .width('100%')
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  controlButton(label: string, action: () => void) {
    Button(label)
      .fontSize(HosType.body3)
      .constraintSize({ minHeight: 38 })
      .backgroundColor(HosColors.transparent)
      .fontColor(this.colors().text)
      .onClick(() => {
        action();
      })
  }

  @Builder
  rateCard() {
    Column({ space: KitTheme.spacing.xs }) {
      this.cardHeader('语速', this.s.followSystemRate ? '跟随系统' : this.renderRate());
      Row() {
        Slider({ value: this.s.speechRate, min: 0, max: 80, step: 1, style: SliderStyle.OutSet })
          .layoutWeight(1)
          .selectedColor(this.colors().accent)
          .enabled(!this.s.followSystemRate)
          .onChange((value: number, mode: SliderChangeMode) => {
            if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
              this.send(ReadAloudIntentKind.SetSpeechRate, value);
            }
          })
        Text(this.renderRate())
          .fontSize(HosType.body2)
          .fontColor(this.colors().accent)
          .width(56)
          .textAlign(TextAlign.End)
      }
      .width('100%')
      Row() {
        Text('跟随系统语速')
          .fontSize(HosType.body3)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.s.followSystemRate })
          .onChange((isOn: boolean) => {
            this.send(ReadAloudIntentKind.SetFollowSystemRate, 0, '', isOn);
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  timerCard() {
    Row() {
      Column({ space: KitTheme.spacing.xs }) {
        Text('定时')
          .fontSize(HosType.body2)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
        Text(this.s.timerMinutes > 0
          ? (this.s.timerMinutes.toString() + ' 分钟后停')
          : (this.s.timerChapters > 0
            ? ('再读 ' + this.s.timerChapters.toString() + ' 章后停') : '未设置'))
          .fontSize(HosType.caption)
          .fontColor(this.colors().subText)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Text('设置')
        .fontSize(HosType.body3)
        .fontColor(this.colors().accent)
        .onClick(() => {
          this.activeSheet = SHEET_TIMER;
        })
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
  }

  @Builder
  voiceCard() {
    Row() {
      Column({ space: KitTheme.spacing.xs }) {
        Text('音色')
          .fontSize(HosType.body2)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
        Text(this.selectedVoiceName())
          .fontSize(HosType.caption)
          .fontColor(this.colors().subText)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Text(this.s.voices.length > 0 ? '选择' : '无可用音色')
        .fontSize(HosType.body3)
        .fontColor(this.s.voices.length > 0 ? this.colors().accent : this.colors().subText)
        .onClick(() => {
          if (this.s.voices.length > 0) {
            this.activeSheet = SHEET_VOICE;
          } else {
            AppToast.show('没有音色：先导入 HTTP TTS 源或其音色目录');
          }
        })
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
  }

  @Builder
  castCard() {
    Column({ space: KitTheme.spacing.sm }) {
      this.cardHeader('角色绑定', this.s.casts.length.toString() + ' 个角色');
      if (this.s.casts.length === 0) {
        Text('这本书还没有角色记录。上游由多角色识别或手动分配产生；本端多角色识别未移植。')
          .fontSize(HosType.caption)
          .fontColor(this.colors().subText)
          .width('100%')
      } else {
        ForEach(this.s.casts, (item: ReadAloudCastItem) => {
          Row({ space: KitTheme.spacing.sm }) {
            Column({ space: KitTheme.spacing.xs }) {
              Text(item.name.length > 0 ? item.name : item.id)
                .fontSize(HosType.body3)
                .fontColor(this.colors().text)
              Text('音色：' + this.voiceNameOf(item.voiceId))
                .fontSize(HosType.caption)
                .fontColor(this.colors().subText)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Text('绑定当前音色')
              .fontSize(HosType.caption)
              .fontColor(this.colors().accent)
              .onClick(() => {
                this.send(ReadAloudIntentKind.BindCastVoice, 0, item.id, false, 0,
                  this.s.selectedVoiceId);
              })
          }
          .width('100%')
        }, (item: ReadAloudCastItem) => item.id);
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Start)
  }


  /** 子页可用性探针：DAO 未接线（AppModule 未初始化）时入口置灰并给原因。 */
  private castDao(): CastCharacterDao | null {
    try {
      return AppModule.castCharacters;
    } catch (e) {
      return null;
    }
  }

  private voiceDao(): ReadAloudVoiceDao | null {
    try {
      return AppModule.readAloudVoices;
    } catch (e) {
      return null;
    }
  }

  private regexDao(): RegexCastRuleDao | null {
    try {
      return AppModule.regexCastRules;
    } catch (e) {
      return null;
    }
  }

  private effectDao(): VoiceEffectDao | null {
    try {
      return AppModule.voiceEffects;
    } catch (e) {
      return null;
    }
  }

  private bgmDao(): BgmSceneDao | null {
    try {
      return AppModule.bgmScenes;
    } catch (e) {
      return null;
    }
  }

  /** 云端引擎入口探针：与上游 ViewModel 同层，探仓储而不是 DAO。 */
  private cloudTtsRepo(): CloudTtsEngineRepository | null {
    try {
      return AppModule.cloudTtsEngineRepository;
    } catch (e) {
      return null;
    }
  }

  private rolesEntryEnabled(): boolean {
    return this.castDao() !== null && this.voiceDao() !== null && this.s.bookUrl.length > 0;
  }

  private rolesEntryReason(): string {
    if (this.castDao() === null || this.voiceDao() === null) {
      return '数据层未接线（AppModule 未初始化）';
    }
    if (this.s.bookUrl.length === 0) {
      return '需要从阅读页带着书籍进入';
    }
    return '';
  }

  @Builder
  entryGroup(title: string) {
    Text(title)
      .fontSize(HosType.body3)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.colors().subText)
      .width('100%')
      .padding({ top: 6 })
  }

  @Builder
  entryRow(title: string, subtitle: string, enabled: boolean, reason: string, action: () => void) {
    Column({ space: KitTheme.spacing.xs }) {
      Row() {
        Column({ space: KitTheme.spacing.xs }) {
          Text(title)
            .fontSize(HosType.body2)
            .fontColor(enabled ? this.colors().text : this.colors().subText)
          Text(subtitle)
            .fontSize(HosType.caption)
            .fontColor(this.colors().subText)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Text(enabled ? '›' : '不可用')
          .fontSize(HosType.caption)
          .fontColor(enabled ? this.colors().accent : this.colors().subText)
      }
      .width('100%')
      if (!enabled && reason.length > 0) {
        Text(reason)
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).error)
          .width('100%')
      }
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
    .border({ width: { bottom: 0.5 }, color: KitTheme.scheme(this.kitRevision).outlineVariant })
    .alignItems(HorizontalAlign.Start)
    .onClick(() => {
      if (enabled) {
        action();
      }
    })
  }

  @Builder
  entriesCard() {
    Column({ space: KitTheme.spacing.xs }) {
      Text('更多设置')
        .fontSize(HosType.body2)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.colors().text)
        .width('100%')
      this.entryGroup('角色与音色')
      this.entryRow('角色列表', '谁用什么音色（多角色朗读的数据）', this.rolesEntryEnabled(),
        this.rolesEntryReason(), () => {
          this.onOpenCastRoles();
        })
      this.entryRow('音色池', '按引擎分组的音色，启用/排除/删除',
        this.voiceDao() !== null,
        this.voiceDao() === null ? '数据层未接线（AppModule 未初始化）' : '', () => {
          this.onOpenCastVoices();
        })
      this.entryRow('正则角色规则', '按正文正则命中角色；切分器未移植，只落库',
        this.regexDao() !== null,
        this.regexDao() === null ? '数据层未接线（AppModule 未初始化）' : '', () => {
          this.onOpenCastRegex();
        })
      this.entryGroup('效果')
      this.entryRow('变声器与背景音乐', '可管理；AudioEffect 与 BGM 播放器未移植，不生效',
        this.effectDao() !== null || this.bgmDao() !== null,
        this.effectDao() === null && this.bgmDao() === null
          ? '数据层未接线（AppModule 未初始化）' : '', () => {
          this.onOpenCastEffects(this.s.chapterIndex);
        })
      this.entryGroup('云端 TTS')
      this.entryRow('云端引擎', '可管理；云端合成器未移植，不参与朗读',
        this.cloudTtsRepo() !== null,
        this.cloudTtsRepo() === null ? '数据层未接线（AppModule 未初始化）' : '', () => {
          this.onOpenCloudTts();
        })
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  downloadCard() {
    Column({ space: KitTheme.spacing.sm }) {
      this.cardHeader('听书音频下载', this.s.download.running ? '进行中' : '空闲');
      if (this.s.download.chapterTotal > 0) {
        Text('章节 ' + this.s.download.chapterDone.toString() + '/' +
          this.s.download.chapterTotal.toString() + '  句子 ' +
          this.s.download.sentenceDone.toString() + '/' +
          this.s.download.sentenceTotal.toString()
          + (this.s.download.failed > 0 ? ('  失败 ' + this.s.download.failed.toString()) : ''))
          .fontSize(HosType.caption)
          .fontColor(this.colors().subText)
          .width('100%')
        Progress({ value: this.s.download.sentenceFraction * 100, total: 100,
          type: ProgressType.Linear })
          .width('100%')
          .height(4)
          .color(this.colors().accent)
      }
      Row({ space: KitTheme.spacing.sm }) {
        Button('下载本章')
          .fontSize(HosType.body3)
          .constraintSize({ minHeight: 34 })
          .backgroundColor(this.colors().accent)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
          .enabled(!this.s.download.running && this.s.engineType === 'http')
          .onClick(() => {
            this.send(ReadAloudIntentKind.StartDownload);
          })
        Button('取消')
          .fontSize(HosType.body3)
          .constraintSize({ minHeight: 34 })
          .backgroundColor(HosColors.transparent)
          .fontColor(this.colors().text)
          .enabled(this.s.download.running)
          .onClick(() => {
            this.send(ReadAloudIntentKind.CancelDownload);
          })
        Blank();
      }
      .width('100%')
      Text('下载区的音频在朗读时优先于联网合成；删除按章精确删除。')
        .fontSize(HosType.caption)
        .fontColor(this.colors().subText)
        .width('100%')
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  sheetContent() {
    if (this.activeSheet === SHEET_VOICE) {
      this.voiceSheet();
    } else if (this.activeSheet === SHEET_TIMER) {
      this.timerSheet();
    }
  }

  @Builder
  voiceSheet() {
    Column({ space: KitTheme.spacing.sm }) {
      Text('选择音色')
        .fontSize(HosType.subtitle1)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.colors().text)
        .width('100%')
        .padding({ left: 16, right: 16 })
      List({ space: KitTheme.spacing.xs }) {
        ForEach(this.s.voices, (item: ReadAloudVoiceItem) => {
          ListItem() {
            Row({ space: KitTheme.spacing.sm }) {
              Column({ space: KitTheme.spacing.xs }) {
                Text(item.displayName)
                  .fontSize(HosType.body2)
                  .fontColor(item.available && !item.excluded
                    ? this.colors().text : this.colors().subText);
                Text(this.voiceSubtitle(item))
                  .fontSize(HosType.caption)
                  .fontColor(this.colors().subText)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              if (item.id === this.s.selectedVoiceId) {
                Text('已选')
                  .fontSize(HosType.caption)
                  .fontColor(this.colors().accent)
              }
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            .onClick(() => {
              this.send(ReadAloudIntentKind.SelectVoice, 0, item.id);
              this.activeSheet = SHEET_NONE;
            })
          }
        }, (item: ReadAloudVoiceItem) => item.id);
      }
      .layoutWeight(1)
      .width('100%')
      if (this.hasSystemVoice()) {
        Text('系统音色在本 SDK 不可用（没有系统语音合成 API），只能作为记录存在。')
          .fontSize(HosType.caption)
          .fontColor(this.colors().subText)
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 12 })
      }
    }
    .width('100%')
    .height('100%')
    .padding({ top: 8 })
    .backgroundColor(this.colors().background)
  }

  @Builder
  timerSheet() {
    Column({ space: KitTheme.spacing.md }) {
      Text('定时停止')
        .fontSize(HosType.subtitle1)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.colors().text)
        .width('100%')
        .padding({ left: 16, right: 16 })
      Row() {
        Text('分钟')
          .fontSize(HosType.body3)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        Text(this.s.timerMinutes.toString() + ' 分钟')
          .fontSize(HosType.body3)
          .fontColor(this.colors().accent)
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      Slider({ value: this.s.timerMinutes, min: 0, max: 180, step: 10, style: SliderStyle.OutSet })
        .width('100%')
        .padding({ left: 16, right: 16 })
        .selectedColor(this.colors().accent)
        .onChange((value: number, mode: SliderChangeMode) => {
          if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
            this.send(ReadAloudIntentKind.SetTimerMinutes, value);
          }
        })
      Row() {
        Text('章节')
          .fontSize(HosType.body3)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        Text(this.s.timerChapters > 0 ? ('再读 ' + this.s.timerChapters.toString() + ' 章') : '未设置')
          .fontSize(HosType.body3)
          .fontColor(this.colors().accent)
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      Slider({ value: this.s.timerChapters, min: 0, max: 50, step: 1, style: SliderStyle.OutSet })
        .width('100%')
        .padding({ left: 16, right: 16 })
        .selectedColor(this.colors().accent)
        .onChange((value: number, mode: SliderChangeMode) => {
          if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
            this.send(ReadAloudIntentKind.SetTimerChapters, value);
          }
        })
      Row({ space: KitTheme.spacing.sm }) {
        Button('关闭定时')
          .fontSize(HosType.body3)
          .constraintSize({ minHeight: 34 })
          .backgroundColor(HosColors.transparent)
          .fontColor(this.colors().text)
          .onClick(() => {
            this.send(ReadAloudIntentKind.SetTimerMinutes, 0);
            this.send(ReadAloudIntentKind.SetTimerChapters, 0);
            this.activeSheet = SHEET_NONE;
          })
        Blank();
        Button('完成')
          .fontSize(HosType.body3)
          .constraintSize({ minHeight: 34 })
          .backgroundColor(this.colors().accent)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
          .onClick(() => {
            this.activeSheet = SHEET_NONE;
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8 })
    }
    .width('100%')
    .height('100%')
    .padding({ top: 8 })
    .backgroundColor(this.colors().background)
  }
}