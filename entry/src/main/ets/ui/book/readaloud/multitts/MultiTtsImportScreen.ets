/**
 * MultiTTS 语音包导入（本端新增入口，issue #392；上游无此页 —— MultiTTS 是「数据格式兼容豁免」对象，
 * 见 docs/known-deviations.md 与 help/tts/PORTING.md）。
 *
 * 四段流程（视图面判据 = 新 UI 功能点 + 点检，AGENTS §2）：
 *   ① 选包：目录形态（DocumentSelectMode.FOLDER）或 zip 形态（DocumentViewPicker + .zip 过滤）；
 *   ② 预检：MultiTtsVoicePackImporter.inspectFrom → 列出「将导入的源 / 未支持引擎（含被引用阻断项）/ 已存在重复数」；
 *   ③ 确认导入：MultiTtsVoicePackImporter.importFrom → 落库走 HttpTtsRepository.importWithCatalogs 唯一出口；
 *   ④ 结果反馈：新增源数 / 跳过数（同 name+url 已存在）/ 音色数 / 未支持引擎数 / 模板未映射变量。
 *
 * 组件来源：HdsListItemCard（@kit.UIDesignKit，形态见 ui/common/settings/NavRow.ets），反馈走 ShellFeedback
 * （HdsSnackBar）；颜色/字号/间距一律走 HosTokens 与 AppTheme，不写字面量。
 *
 * 明确边界（不假装成功）：
 *   - 导入 ≠ 出声：本页只把源与音色目录写进库；合成与播放链路（#380 在飞）不在本页判据内，页面横幅写明；
 *   - 解包本体复用 utils/ZipUtils.ets 的 unZipToPath，本页不碰平台 IO（读链在 help/tts/MultiTtsZlibSourceReader.ets）。
 */
import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import { HdsListItemCard } from '@kit.UIDesignKit';
import { ReadTheme } from '../../../../common/Constants';
import { AppTheme, ThemeColors } from '../../../../view/Theme';
import { AppModule } from '../../../../di/AppModule';
import { MultiTtsImportInspection, MultiTtsVoicePackImporter } from '../../../../help/tts/MultiTtsVoicePackImporter';
import {
  MultiTtsEngineReason,
  MultiTtsHttpSourceDraft,
  MultiTtsImportReport,
  MultiTtsPackError,
  MultiTtsUnsupportedEngine,
} from '../../../../model/tts/MultiTtsModels';
import { HosColors, HosRadius, HosSpacing, HosType } from '../../../theme/HosTokens';
import { ShellFeedback } from '../../../shell/ShellFeedback';
import { Logger } from '../../../../utils/AppLog';

/** 0 = 未选包；1 = 已预检待确认；2 = 已导入 */
const PHASE_IDLE: number = 0;
const PHASE_INSPECTED: number = 1;
const PHASE_IMPORTED: number = 2;

@Component
export struct MultiTtsImportScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State phase: number = PHASE_IDLE;
  @State busy: boolean = false;
  /** 当前 root（zip 路径/uri 或目录路径）；空串 = 没有待处理包 */
  @State root: string = '';
  @State sources: MultiTtsHttpSourceDraft[] = [];
  @State unsupported: MultiTtsUnsupportedEngine[] = [];
  @State fatalCodes: string[] = [];
  @State skippedExisting: number = 0;
  @State speakerCount: number = 0;
  @State unmappedVars: string[] = [];
  @State resultLine: string = '';
  onBack: () => void = () => {
  };

  aboutToDisappear(): void {
    this.releaseQuietly();
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  /** 导入器一律走 AppModule（UI 不 new 实现，与上游 ViewModel 只认端口同层） */
  private importer(): MultiTtsVoicePackImporter | null {
    try {
      return AppModule.multiTtsVoicePackImporter;
    } catch (err) {
      return null;
    }
  }

  private feed(message: string): void {
    ShellFeedback.show(this.getUIContext(), message);
  }

  private abilityContext(): common.UIAbilityContext | null {
    const host = this.getUIContext().getHostContext();
    return host === undefined ? null : host as common.UIAbilityContext;
  }

  /** ① zip 形态：DocumentViewPicker 单选 .zip；root = picker uri */
  private async pickZip(): Promise<void> {
    if (this.busy) {
      return;
    }
    const context: common.UIAbilityContext | null = this.abilityContext();
    if (context === null) {
      this.feed('未获取到应用上下文，无法选包');
      return;
    }
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.fileSuffixFilters = ['MultiTTS 语音包 (.zip)|.zip'];
    const uris: string[] = await new picker.DocumentViewPicker(context).select(options);
    if (uris.length === 0) {
      return;
    }
    await this.inspect(uris[0]);
  }

  /** ① 目录形态：DocumentSelectMode.FOLDER（@ohos.file.picker.d.ts:307/480）；root = 目录 uri */
  private async pickFolder(): Promise<void> {
    if (this.busy) {
      return;
    }
    const context: common.UIAbilityContext | null = this.abilityContext();
    if (context === null) {
      this.feed('未获取到应用上下文，无法选目录');
      return;
    }
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.selectMode = picker.DocumentSelectMode.FOLDER;
    const uris: string[] = await new picker.DocumentViewPicker(context).select(options);
    if (uris.length === 0) {
      return;
    }
    await this.inspect(uris[0]);
  }

  /** ② 预检：只读包 + 转换 + 与库里已有源比对，不写库 */
  private async inspect(root: string): Promise<void> {
    const importer: MultiTtsVoicePackImporter | null = this.importer();
    if (importer === null) {
      this.feed('数据层未接线：AppModule 未初始化');
      return;
    }
    if (this.busy) {
      return;
    }
    this.busy = true;
    const previous: string = this.root;
    this.root = root;
    if (previous.length > 0 && previous !== root) {
      await this.releaseRoot(importer, previous);
    }
    try {
      const inspection: MultiTtsImportInspection = await importer.inspectFrom(root);
      this.sources = inspection.sources;
      this.unsupported = inspection.unsupported;
      this.fatalCodes = inspection.fatalCodes;
      this.skippedExisting = inspection.skippedExisting;
      this.speakerCount = inspection.speakerCount;
      this.unmappedVars = inspection.unmappedVars;
      this.resultLine = '';
      this.phase = PHASE_INSPECTED;
      this.feed('预检完成：可导入 ' + inspection.sources.length.toString() + ' 个源');
    } catch (err) {
      Logger.error('MultiTtsImportScreen 预检失败: ' + (err as Error).message);
      this.reset();
      this.feed('预检失败：' + MultiTtsImportScreen.messageOf(err));
    } finally {
      this.busy = false;
    }
  }

  /** ③ 确认导入：走唯一写库出口（源 + 音色目录同一事务） */
  private async confirmImport(): Promise<void> {
    const importer: MultiTtsVoicePackImporter | null = this.importer();
    if (importer === null) {
      this.feed('数据层未接线：AppModule 未初始化');
      return;
    }
    if (this.busy || this.root.length === 0) {
      return;
    }
    if (this.sources.length === 0 || this.fatalCodes.length > 0) {
      this.feed('当前包不可导入');
      return;
    }
    this.busy = true;
    try {
      const report: MultiTtsImportReport = await importer.importFrom(this.root);
      this.resultLine = '导入完成：新增 ' + report.inserted.toString() + ' 个源 · 跳过 '
        + report.skippedExisting.toString() + ' 个（同名称+url 已存在）· 音色 ' + report.speakerCount.toString()
        + ' 个 · 未支持引擎 ' + report.unsupported.length.toString() + ' 个'
        + (report.unmappedVars.length > 0 ? ' · 模板未映射：' + report.unmappedVars.join('、') : '');
      this.phase = PHASE_IMPORTED;
      this.feed('导入完成：新增 ' + report.inserted.toString() + ' 个 HTTP TTS 源');
    } catch (err) {
      Logger.error('MultiTtsImportScreen 导入失败: ' + (err as Error).message);
      this.feed('导入失败：' + MultiTtsImportScreen.messageOf(err));
    } finally {
      this.busy = false;
    }
  }

  /** 导入/离开页面后释放解包临时目录（目录形态无操作） */
  private releaseQuietly(): void {
    const importer: MultiTtsVoicePackImporter | null = this.importer();
    const root: string = this.root;
    this.root = '';
    if (importer === null || root.length === 0) {
      return;
    }
    this.releaseRoot(importer, root);
  }

  private async releaseRoot(importer: MultiTtsVoicePackImporter, root: string): Promise<void> {
    try {
      await importer.release(root);
    } catch (err) {
      Logger.warn('MultiTtsImportScreen 临时目录释放失败: ' + (err as Error).message);
    }
  }

  private reset(): void {
    this.phase = PHASE_IDLE;
    this.sources = [];
    this.unsupported = [];
    this.fatalCodes = [];
    this.skippedExisting = 0;
    this.speakerCount = 0;
    this.unmappedVars = [];

  }

  /** MultiTtsPackError 带显式错误码（缺文件 / 未知标签 / 被引用的未实现引擎），透出「码 + 消息」 */
  private static messageOf(err: Object): string {
    if (err instanceof MultiTtsPackError) {
      return err.code + ' ' + err.message;
    }
    return (err as Error).message;
  }

  private reasonLabel(item: MultiTtsUnsupportedEngine): string {
    const reason: string = item.reason === MultiTtsEngineReason.UrlEmpty ? 'http 引擎但 url 为空'
      : (item.reason === MultiTtsEngineReason.TypeNotHttp ? '引擎类型不是 http' : item.reason);
    const type: string = item.type === null ? '' : (' · type=' + item.type);
    const fatal: boolean = this.fatalCodes.indexOf(item.engineCode) >= 0;
    return reason + type + (fatal ? ' · 被包内引用，阻断导入' : '');
  }

  build() {
    Column() {
      Row() {
        Button('返回')
          .fontSize(HosType.body2)
          .constraintSize({ minHeight: 36 })
          .backgroundColor(this.colors().surface)
          .fontColor(this.colors().text)
          .onClick(() => {
            this.onBack();
          })
        Text('语音包导入')
          .fontSize(HosType.title4)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Blank().width(56)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })

      Scroll() {
        Column({ space: HosSpacing.md }) {
          this.banner()
          this.pickerCard()
          if (this.phase >= PHASE_INSPECTED) {
            this.precheckCard()
            this.unsupportedCard()
          }
          if (this.phase === PHASE_IMPORTED) {
            this.resultCard()
          }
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
  }

  @Builder
  banner() {
    Column({ space: HosSpacing.xs }) {
      Text('MultiTTS 语音包 → HTTP TTS 源 + 音色目录')
        .fontSize(HosType.body3)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.colors().text)
        .width('100%')
      Text('导入 ≠ 出声：本页只把源与音色目录写进库，合成与播放链路不在本页判据内。')
        .fontSize(HosType.caption)
        .fontColor(this.colors().subText)
        .width('100%')
      Text('只接「引擎类型 http 且 url 非空」的引擎；其余引擎逐条列出，不静默丢。')
        .fontSize(HosType.caption)
        .fontColor(this.colors().subText)
        .width('100%')
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.grid)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  pickerCard() {
    Column({ space: HosSpacing.sm }) {
      Text('① 选包')
        .fontSize(HosType.body2)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.colors().text)
        .width('100%')
      Text('zip 形态选 .zip；目录形态选语音包目录（内含 engines.yaml / config.yaml / voice_pool.yaml / roles.yaml）')
        .fontSize(HosType.caption)
        .fontColor(this.colors().subText)
        .width('100%')
      Row({ space: HosSpacing.sm }) {
        Button('选择 .zip 语音包')
          .fontSize(HosType.body2)
          .constraintSize({ minHeight: 36 })
          .backgroundColor(HosColors.componentNormal)
          .fontColor(this.colors().text)
          .enabled(!this.busy)
          .layoutWeight(1)
          .onClick(() => {
            this.pickZip();
          })
        Button('选择语音包目录')
          .fontSize(HosType.body2)
          .constraintSize({ minHeight: 36 })
          .backgroundColor(HosColors.componentNormal)
          .fontColor(this.colors().text)
          .enabled(!this.busy)
          .layoutWeight(1)
          .onClick(() => {
            this.pickFolder();
          })
      }
      .width('100%')
      if (this.busy) {
        Text('处理中…')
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
  precheckCard() {
    Column({ space: HosSpacing.xs }) {
      Text('② 预检：可导入 ' + this.sources.length.toString() + ' 个源 · 音色 ' + this.speakerCount.toString()
        + ' 个 · 已存在同名同 url ' + this.skippedExisting.toString() + ' 个')
        .fontSize(HosType.body2)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.colors().text)
        .width('100%')
      if (this.fatalCodes.length > 0) {
        Text('阻断：包内引用的引擎本端无实现 —— ' + this.fatalCodes.join('、') + '（导入会被拒绝）')
          .fontSize(HosType.caption)
          .fontColor(HosColors.warning)
          .width('100%')
      }
      if (this.sources.length === 0) {
        Text('没有可转换的 http 引擎，无可导入源。')
          .fontSize(HosType.caption)
          .fontColor(this.colors().subText)
          .width('100%')
      } else {
        ForEach(this.sources, (item: MultiTtsHttpSourceDraft) => {
          HdsListItemCard({
            textItem: {
              primaryText: { text: item.name },
              secondaryText: { text: item.url + ' · 音色 ' + item.speakers.length.toString() + ' 个' }
            },
            onClick: () => {
            }
          })
        }, (item: MultiTtsHttpSourceDraft) => item.engineCode + '|' + item.url)
      }
      Button('③ 确认导入')
        .fontSize(HosType.body2)
        .constraintSize({ minHeight: 36 })
        .backgroundColor(HosColors.componentNormal)
        .fontColor(this.colors().text)
        .enabled(!this.busy && this.sources.length > 0 && this.fatalCodes.length === 0)
        .width('100%')
        .onClick(() => {
          this.confirmImport();
        })
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  unsupportedCard() {
    Column({ space: HosSpacing.xs }) {
      Text('未支持引擎（' + this.unsupported.length.toString() + '）')
        .fontSize(HosType.body2)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.colors().text)
        .width('100%')
      if (this.unsupported.length === 0) {
        Text('包内没有不可转换的引擎。')
          .fontSize(HosType.caption)
          .fontColor(this.colors().subText)
          .width('100%')
      } else {
        ForEach(this.unsupported, (item: MultiTtsUnsupportedEngine) => {
          HdsListItemCard({
            textItem: {
              primaryText: { text: item.engineCode + (item.name.length > 0 ? ('（' + item.name + '）') : '') },
              secondaryText: { text: this.reasonLabel(item) }
            },
            onClick: () => {
            }
          })
        }, (item: MultiTtsUnsupportedEngine) => item.engineCode + '|' + item.reason)
      }
      if (this.unmappedVars.length > 0) {
        Text('模板未映射变量（原样保留，请求侧不生效）：' + this.unmappedVars.join('、'))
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
  resultCard() {
    Column({ space: HosSpacing.xs }) {
      Text('④ 结果')
        .fontSize(HosType.body2)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.colors().text)
        .width('100%')
      Text(this.resultLine)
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
}
