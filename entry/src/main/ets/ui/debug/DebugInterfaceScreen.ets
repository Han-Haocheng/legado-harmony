// DEBUG-ONLY: 应用内调试页（issue #309；鸿蒙独有，上游无对应面）
// 能力五节全部复用既有出口，不新建第二份数据/日志/分享实现（docs/facts/reuse-index.json 族 debugInterface）：
//   环境节 bundleManager 读法 = ui/main/routes/AboutRouteScreen.ets:56-70；deviceInfo = ui/main/MainShell.ets:70
//   数据节   既有 DAO 读数 = AppModule.book/books/chapters/bookmarks/markings/rssSources/bookSourceDao
//   偏好节   AppStorage 键 = pages/Index.ets:255-264 / MainShell.ets:88 既有登记；配置键 = AppConfigStore / BookSheet.ets:46
//   日志节   Logger.snapshot = utils/AppLog.ets:44（200 条环形缓冲）；导出 = @kit.ShareKit systemShare（BookInfoScreen.ets:225-246 同款）
//   触发节   MainNavigator.requestShelfRefresh/requestSourcesRefresh = MainNavigator.ets:116-125；dumpLayout 只给指引文案
import { common, bundleManager } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import deviceInfo from '@ohos.deviceInfo';
import { SecondaryPage } from '../common/SecondaryPage';
import { HosColors, HosType, HosSpacing } from '../theme/HosTokens';
import { ShellFeedback } from '../shell/ShellFeedback';
import { Logger } from '../../utils/AppLog';
import { AppModule } from '../../di/AppModule';
import { MainNavigator } from '../main/MainNavigator';
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { ConfigValue } from '../../help/config/ConfigPrefs';
import { SettingsGateways } from '../../help/config/settings/SettingsGateways';
import { Book } from '../../data/entities/Book';

const PAGE_KEY: string = 'debugInterface';
/** 偏好节登记键（与写入侧同源：pages/Index.ets / MainShell.ets 既有 persistProp/setOrCreate 面） */
const STORAGE_STR_KEYS: string[] = ['shellTabTitle'];
const STORAGE_NUM_KEYS: string[] = ['shelfLayout', 'shelfSortCode', 'shelfSortOrder', 'shelfRefreshTick', 'sourcesRefreshTick', 'readTheme', 'appFontScale'];
const STORAGE_BOOL_KEYS: string[] = ['shellImmersiveMaterial'];

/** 环境节读数（bundleManager/deviceInfo 实时读，官方值，不自算尺寸） */
class DebugEnvInfo {
  bundleName: string = '';
  versionName: string = '';
  versionCode: number = 0;
  provisionType: string = '';
  sdkApiVersion: number = 0;
  productModel: string = '';
  loadError: string = '';
}

/** 数据节读数（-1 = 读取失败；进度取 durChapterTime 最新一本，ContinueReadingCards 同口径） */
class DebugDataInfo {
  books: number = -1;
  bookSources: number = -1;
  rssSources: number = -1;
  bookmarks: number = -1;
  markings: number = -1;
  durBookName: string = '';
  durChapterCount: number = -1;
  durChapterIndex: number = -1;
  durChapterPos: number = -1;
  queryError: string = '';
}

/** 偏好节键值行 */
class DebugKVRow {
  readonly key: string;
  readonly value: string;

  constructor(key: string, value: string) {
    this.key = key;
    this.value = value;
  }
}

@Component
export struct DebugInterfaceScreen {
  onBack: () => void = () => {
  };
  /** 预览专用（ui-preview 族判据：预览路径禁 DB/AppStorage 生产依赖）；真机恒默认 false */
  @Prop previewMode: boolean = false;
  @State env: DebugEnvInfo = new DebugEnvInfo();
  @State data: DebugDataInfo = new DebugDataInfo();
  @State prefRows: DebugKVRow[] = [];
  @State logText: string = '';
  @State logFilter: string = '';
  @State dataBusy: boolean = false;

  aboutToAppear(): void {
    if (this.previewMode) {
      this.loadPreviewSample();
      return;
    }
    this.loadEnv();
    this.refreshData();
    this.refreshPrefs();
    this.refreshLog();
  }

  // ---------------------------------------------------------------- 环境节

  /** AboutRouteScreen.loadInfo 同款 bundleManager 实时读 + MainShell 同款 deviceInfo */
  private loadEnv(): void {
    const info: DebugEnvInfo = new DebugEnvInfo();
    try {
      const bundleInfo: bundleManager.BundleInfo =
        bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      info.bundleName = bundleInfo.name;
      info.versionName = bundleInfo.versionName;
      info.versionCode = bundleInfo.versionCode;
      const provision: string | undefined = bundleInfo.appInfo.appProvisionType;
      info.provisionType = provision === undefined ? '（未读到）' : provision;
    } catch (err) {
      info.loadError = '读取应用信息失败：' + (err as Error).message;
    }
    info.sdkApiVersion = deviceInfo.sdkApiVersion;
    info.productModel = deviceInfo.productModel;
    this.env = info;
  }

  // ---------------------------------------------------------------- 数据节

  /** 每表独立 try：单表失败不影响其余读数；全部走既有 DAO 方法（禁第二份 count SQL） */
  private async refreshData(): Promise<void> {
    if (this.dataBusy) {
      return;
    }
    this.dataBusy = true;
    const info: DebugDataInfo = new DebugDataInfo();
    let durBookUrl: string = '';
    try {
      info.books = await AppModule.book.flowAllBookShelfCount();
    } catch (err) {
      info.queryError += 'books=' + (err as Error).message + '；';
    }
    try {
      info.bookSources = await AppModule.bookSourceDao.allCount();
    } catch (err) {
      info.queryError += 'bookSources=' + (err as Error).message + '；';
    }
    try {
      info.rssSources = (await AppModule.rssSources.flowAll()).length;
    } catch (err) {
      info.queryError += 'rssSources=' + (err as Error).message + '；';
    }
    try {
      info.bookmarks = (await AppModule.bookmarks.flowAll()).length;
    } catch (err) {
      info.queryError += 'bookmarks=' + (err as Error).message + '；';
    }
    try {
      info.markings = (await AppModule.markings.getAll()).length;
    } catch (err) {
      info.queryError += 'markings=' + (err as Error).message + '；';
    }
    try {
      const all: Book[] = await AppModule.book.flowAll();
      if (all.length > 0) {
        const dur: Book = all[0];
        durBookUrl = dur.bookUrl;
        info.durBookName = dur.name;
        info.durChapterIndex = dur.durChapterIndex;
        info.durChapterPos = dur.durChapterPos;
      }
    } catch (err) {
      info.queryError += 'durBook=' + (err as Error).message + '；';
    }
    if (durBookUrl.length > 0) {
      try {
        info.durChapterCount = await AppModule.chapters.getChapterCount(durBookUrl);
      } catch (err) {
        info.queryError += 'chapters=' + (err as Error).message + '；';
      }
    }
    this.data = info;
    this.dataBusy = false;
  }

  private countText(v: number): string {
    return v >= 0 ? v.toString() : '（读取失败）';
  }

  // ---------------------------------------------------------------- 偏好节

  private storageStr(key: string): string {
    const v: string | undefined = AppStorage.get<string>(key);
    return v === undefined ? '（未设置）' : v;
  }

  private storageNum(key: string): string {
    const v: number | undefined = AppStorage.get<number>(key);
    return v === undefined ? '（未设置）' : v.toString();
  }

  private storageBool(key: string): string {
    const v: boolean | undefined = AppStorage.get<boolean>(key);
    return v === undefined ? '（未设置）' : (v ? 'true' : 'false');
  }

  private configText(v: ConfigValue | undefined): string {
    if (v === undefined || v === null) {
      return '（未设置）';
    }
    if (typeof v === 'number') {
      return v.toString();
    }
    if (typeof v === 'boolean') {
      return v ? 'true' : 'false';
    }
    if (typeof v === 'string') {
      return v;
    }
    return JSON.stringify(v);
  }

  private refreshPrefs(): void {
    const rows: DebugKVRow[] = [];
    for (const key of STORAGE_STR_KEYS) {
      rows.push(new DebugKVRow('AppStorage.' + key, this.storageStr(key)));
    }
    for (const key of STORAGE_NUM_KEYS) {
      rows.push(new DebugKVRow('AppStorage.' + key, this.storageNum(key)));
    }
    for (const key of STORAGE_BOOL_KEYS) {
      rows.push(new DebugKVRow('AppStorage.' + key, this.storageBool(key)));
    }
    if (AppConfigStore.initialized) {
      const lastTab: ConfigValue | undefined = AppConfigStore.preferences.get('book_sheet_last_tab');
      rows.push(new DebugKVRow('AppConfig.book_sheet_last_tab', this.configText(lastTab)));
      const mode: string = SettingsGateways.appShell.currentSettings.themeMode;
      const modeText: string = mode === '1' ? '1（浅色）' : mode === '2' ? '2（深色）' : mode + '（跟随系统）';
      rows.push(new DebugKVRow('AppConfig.themeMode', modeText));
    } else {
      rows.push(new DebugKVRow('AppConfig', '设置系统未就绪（AppConfigStore.initialized=false）'));
    }
    this.prefRows = rows;
  }

  // ---------------------------------------------------------------- 日志节

  private refreshLog(): void {
    const lines: string[] = Logger.snapshot();
    const filter: string = this.logFilter.trim();
    const shown: string[] = [];
    for (const line of lines) {
      if (filter.length === 0 || line.includes(filter)) {
        shown.push(line);
      }
    }
    this.logText = shown.length > 0 ? shown.join('\n') : '（缓冲为空或无匹配行）';
  }

  /** BookInfoScreen.shareBook 同款 systemShare 面板；纯文本导出日志快照 */
  private shareLog(): void {
    const lines: string[] = Logger.snapshot();
    if (lines.length === 0) {
      ShellFeedback.show(this.getUIContext(), '日志缓冲为空');
      return;
    }
    try {
      const data: systemShare.SharedData = new systemShare.SharedData({
        utd: 'general.plain-text',
        content: lines.join('\n')
      });
      const controller: systemShare.ShareController = new systemShare.ShareController(data);
      const host = this.getUIContext().getHostContext();
      if (host === undefined) {
        ShellFeedback.show(this.getUIContext(), '拿不到应用上下文，无法拉起分享');
        return;
      }
      controller.show(host as common.UIAbilityContext, { selectionMode: systemShare.SelectionMode.SINGLE })
        .then((): void => {
        })
        .catch((err: Error): void => {
          ShellFeedback.show(this.getUIContext(), '分享失败：' + err.message);
        });
    } catch (err) {
      ShellFeedback.show(this.getUIContext(), '分享失败：' + (err as Error).message);
    }
  }

  // ---------------------------------------------------------------- 触发节

  private fireShelfRefresh(): void {
    MainNavigator.requestShelfRefresh();
    ShellFeedback.show(this.getUIContext(), '已广播 shelfRefreshTick');
  }

  private fireSourcesRefresh(): void {
    MainNavigator.requestSourcesRefresh();
    ShellFeedback.show(this.getUIContext(), '已广播 sourcesRefreshTick');
  }

  // ---------------------------------------------------------------- 预览样例

  private loadPreviewSample(): void {
    const env: DebugEnvInfo = new DebugEnvInfo();
    env.bundleName = 'com.preview.legado';
    env.versionName = '1.0.0-preview';
    env.versionCode = 100;
    env.provisionType = 'debug';
    env.sdkApiVersion = 26;
    env.productModel = 'Preview Phone';
    this.env = env;
    const data: DebugDataInfo = new DebugDataInfo();
    data.books = 12;
    data.bookSources = 34;
    data.rssSources = 5;
    data.bookmarks = 7;
    data.markings = 9;
    data.durBookName = '预览书籍';
    data.durChapterCount = 120;
    data.durChapterIndex = 3;
    data.durChapterPos = 512;
    this.data = data;
    this.prefRows = [new DebugKVRow('AppStorage.shellTabTitle', '书架'), new DebugKVRow('AppStorage.shelfRefreshTick', '2')];
    this.logText = '[12:00:00][I] [ReaderPerf] paginate 预览样例行';
  }

  // ---------------------------------------------------------------- 渲染

  @Builder
  sectionHeader(title: string) {
    Text(title)
      .fontSize(HosType.subtitle1)
      .fontWeight(FontWeight.Medium)
      .fontColor(HosColors.textPrimary)
      .width('100%')
      .margin({ top: HosSpacing.lg, bottom: HosSpacing.xs })
  }

  @Builder
  kvRow(key: string, value: string) {
    Row() {
      Text(key)
        .fontSize(HosType.body2)
        .fontColor(HosColors.textSecondary)
        .layoutWeight(1)
      Text(value)
        .fontSize(HosType.body2)
        .fontColor(HosColors.textPrimary)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .padding({ top: HosSpacing.xs, bottom: HosSpacing.xs })
  }

  build() {
    SecondaryPage({
      title: '调试',
      pageKey: PAGE_KEY,
      onBack: () => {
        this.onBack();
      }
    }) {
      Column() {
        this.sectionHeader('环境（bundleManager / deviceInfo 实时读）')
        this.kvRow('版本名', this.env.versionName)
        this.kvRow('版本号', this.env.versionCode > 0 ? this.env.versionCode.toString() : '（未读到）')
        this.kvRow('包名', this.env.bundleName)
        this.kvRow('构建类型（appProvisionType）', this.env.provisionType)
        this.kvRow('API 版本（sdkApiVersion）', this.env.sdkApiVersion.toString())
        this.kvRow('设备型号（productModel）', this.env.productModel)
        if (this.env.loadError.length > 0) {
          Text(this.env.loadError)
            .fontSize(HosType.caption)
            .fontColor(HosColors.emphasize)
            .width('100%')
        }
        this.sectionHeader('数据（既有 DAO 读数，只读）')
        Button(this.dataBusy ? '读取中…' : '刷新读数')
          .fontSize(HosType.body2)
          .backgroundColor(HosColors.componentNormal)
          .fontColor(HosColors.textPrimary)
          .onClick(() => {
            this.refreshData();
          })
        this.kvRow('books（书架口径）', this.countText(this.data.books))
        this.kvRow('chapters（当前书章节数）', this.countText(this.data.durChapterCount))
        this.kvRow('bookmarks', this.countText(this.data.bookmarks))
        this.kvRow('markings', this.countText(this.data.markings))
        this.kvRow('rssSources', this.countText(this.data.rssSources))
        this.kvRow('bookSources', this.countText(this.data.bookSources))
        this.kvRow('当前书', this.data.durBookName.length > 0 ? this.data.durBookName : '（无阅读记录）')
        this.kvRow('durChapterIndex', this.data.durChapterIndex >= 0 ? this.data.durChapterIndex.toString() : '（无）')
        this.kvRow('durChapterPos', this.data.durChapterPos >= 0 ? this.data.durChapterPos.toString() : '（无）')
        if (this.data.queryError.length > 0) {
          Text('读数错误：' + this.data.queryError)
            .fontSize(HosType.caption)
            .fontColor(HosColors.emphasize)
            .width('100%')
        }
        this.sectionHeader('偏好（AppStorage / AppConfigStore 登记键）')
        ForEach(this.prefRows, (row: DebugKVRow) => {
          this.kvRow(row.key, row.value)
        }, (row: DebugKVRow) => row.key)
        this.sectionHeader('日志（Logger 200 条环形缓冲）')
        TextInput({ text: this.logFilter, placeholder: '按关键字过滤，如 ReaderPerf' })
          .fontSize(HosType.body2)
          .width('100%')
          .onChange((value: string) => {
            this.logFilter = value;
            this.refreshLog();
          })
        Button('导出分享日志')
          .fontSize(HosType.body2)
          .margin({ top: HosSpacing.sm })
          .backgroundColor(HosColors.componentNormal)
          .fontColor(HosColors.textPrimary)
          .onClick(() => {
            this.shareLog();
          })
        Text(this.logText)
          .fontSize(HosType.caption)
          .fontColor(HosColors.textSecondary)
          .width('100%')
          .margin({ top: HosSpacing.sm })
        this.sectionHeader('触发（既有广播 + dumpLayout 指引）')
        Row({ space: HosSpacing.sm }) {
          Button('广播 shelfRefreshTick')
            .fontSize(HosType.body2)
            .backgroundColor(HosColors.componentNormal)
            .fontColor(HosColors.textPrimary)
            .accessibilityText('广播书架刷新信号')
            .onClick(() => {
              this.fireShelfRefresh();
            })
          Button('广播 sourcesRefreshTick')
            .fontSize(HosType.body2)
            .backgroundColor(HosColors.componentNormal)
            .fontColor(HosColors.textPrimary)
            .accessibilityText('广播书源刷新信号')
            .onClick(() => {
              this.fireSourcesRefresh();
            })
        }
        Text('dumpLayout 组件树取证（需 hdc，应用内不执行）：\nhdc shell uitest dumpLayout -p /data/local/tmp/debug_layout.json\nhdc file recv /data/local/tmp/debug_layout.json ./debug_layout.json')
          .fontSize(HosType.caption)
          .fontColor(HosColors.textTertiary)
          .width('100%')
          .margin({ top: HosSpacing.sm })
      }
      .width('100%')
      .padding({ left: HosSpacing.lg, right: HosSpacing.lg })
    }
  }
}

/** 预览段（issue #172 用户令：每屏附 @Preview；previewMode=true 不触 DB/AppStorage 生产依赖） */
@Preview({ title: 'DebugInterfaceScreen', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct PreviewDebugInterface {
  build() {
    DebugInterfaceScreen({ previewMode: true, onBack: () => {
    } })
  }
}
