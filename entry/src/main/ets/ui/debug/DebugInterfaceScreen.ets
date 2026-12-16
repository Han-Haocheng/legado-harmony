// DEBUG-ONLY: 应用内调试页（issue #309；鸿蒙独有，上游无对应面）
// 能力五节全部复用既有出口，不新建第二份数据/日志/分享实现（docs/facts/reuse-index.json 族 debugInterface）：
//   环境节 bundleManager 读法 = ui/main/routes/AboutRouteScreen.ets:56-70；deviceInfo = ui/main/MainShell.ets:70
//   数据节   既有 DAO 读数 = AppModule.book/books/chapters/bookmarks/markings/rssSources/bookSourceDao
//   偏好节   AppStorage 键 = pages/Index.ets:255-264 / MainShell.ets:88 既有登记；配置键 = AppConfigStore / BookSheet.ets:46
//   日志节   Logger.snapshot = utils/AppLog.ets:44（200 条环形缓冲）；导出 = @kit.ShareKit systemShare（BookInfoScreen.ets:225-246 同款）
//   触发节   MainNavigator.requestShelfRefresh/requestSourcesRefresh = MainNavigator.ets:116-125；dumpLayout 只给指引文案
//   触发节增强（issue #313）：从沙箱文件导入书源 = BookSourceImport.importText 唯一链（BookSourceImportSheet.ets:86-87 同款调用形态）
// 时序闸（issue #313 缺陷 2）：AppModule.init 由 pages/Index.ets:266 initServices() 异步驱动（aboutToAppear 无 await，
//   :282 完成于首帧之后），本页数据节以 @StorageProp('shellBooted')（Index.ets:286 就绪广播）为闸：
//   未就绪挂起不查询，就绪/翻转时自动加载；查询失败逐项渲染错误文本并 Logger.error 入环形缓冲（缺陷 1）
// issue #316 ①②：错误串 errMsg 保底非空（e.message 直拼可能 undefined/空，String(e) 兜底）+ 数据节恒渲染状态行
//   「数据节状态：…」（id=debugInterface.dataStatus，dumpLayout 任意时刻可捕获，不受条件抑制）；
// issue #320：数据节行渲染与 dataStatus 同源化——行数据由 refreshData 同一份 info 派生（dataRows，
//   ForEach 键含值，值变即重建行，规避 @Builder 按值传参首帧钉死）；失败态行值保底显示真实 errMsg；
//   DebugDataInfo(-1) 仅作未加载态；dataStatus 行口径不动
// issue #316 ③：触发节新增「写入示例书源到沙箱」按钮——内置双源样本 JSON 常量 fs 写入 files/debug/booksource.json
//   （应用自写沙箱合法，绕过 hdc file send 可能被 SELinux 拒绝），随后既有「从沙箱文件导入书源」消费
import { common, bundleManager } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import deviceInfo from '@ohos.deviceInfo';
import fs from '@ohos.file.fs';
import { BookSourceImport, BookSourceImportResult } from '../../service/BookSourceImport';
import { SecondaryPage } from '../common/SecondaryPage';
import { HosColors, HosType, HosSpacing } from '../theme/HosTokens';
import { ShellFeedback } from '../shell/ShellFeedback';
import { Logger } from '../../utils/AppLog';
import { AppModule } from '../../di/AppModule';
import { MainNavigator } from '../../ui/main/MainNavigator';
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { ConfigValue } from '../../help/config/ConfigPrefs';
import { SettingsGateways } from '../../help/config/settings/SettingsGateways';
import { Book } from '../../data/entities/Book';

const PAGE_KEY: string = 'debugInterface';
/** 偏好节登记键（与写入侧同源：pages/Index.ets / MainShell.ets 既有 persistProp/setOrCreate 面） */
const STORAGE_STR_KEYS: string[] = ['shellTabTitle'];
const STORAGE_NUM_KEYS: string[] = ['shelfLayout', 'shelfSortCode', 'shelfSortOrder', 'shelfRefreshTick', 'sourcesRefreshTick', 'readTheme', 'appFontScale'];
const STORAGE_BOOL_KEYS: string[] = ['shellImmersiveMaterial'];

/** issue #316 ③：内置示例书源（双源；Gson 字段名与上游 booksource.json 同源，bookSourceUrl/bookSourceName 非空即 isValid） */
const SAMPLE_BOOKSOURCE_JSON: string = '[\n' +
  '  {"bookSourceUrl": "https://adjtest.example.com/source-a", "bookSourceName": "回归测试源A", "bookSourceGroup": "回归测试", "bookSourceType": 0, "enabled": true, "searchUrl": "https://adjtest.example.com/search?q={{key}}"},\n' +
  '  {"bookSourceUrl": "https://adjtest.example.com/source-b", "bookSourceName": "回归测试源B", "bookSourceGroup": "回归测试", "bookSourceType": 0, "enabled": true, "searchUrl": "https://adjtest.example.com/b/search?q={{key}}"}\n' +
  ']';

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

/** 数据节读数（-1 = 未读取，仅作未加载态；加载后 -1 无错误只剩「无当前书」语义。进度取 durChapterTime 最新一本，ContinueReadingCards 同口径；渲染行由 deriveRows 同源派生，issue #320） */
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
  /** issue #313 缺陷 1：每项错误单列（UI 逐项渲染 + Logger.error 入环形缓冲），不再攒成看不见的 queryError */
  booksError: string = '';
  bookSourcesError: string = '';
  rssSourcesError: string = '';
  bookmarksError: string = '';
  markingsError: string = '';
  durBookError: string = '';
  chaptersError: string = '';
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

/** issue #320：数据节行值派生——count≥0 显数值；失败态保底显示真实 errMsg；-1 无错误时按语义给占位 */
function dataRowValue(count: number, err: string, noneLabel: string, unloaded: boolean): string {
  if (count >= 0) {
    return count.toString();
  }
  if (err.length > 0) {
    return err;
  }
  if (unloaded) {
    return '未加载';
  }
  return noneLabel;
}

/** issue #320：数据节行与 dataStatus（refreshData statusParts）同一份 info 同源派生，禁另起第二份数据流 */
function deriveRows(info: DebugDataInfo, unloaded: boolean): DebugKVRow[] {
  const rows: DebugKVRow[] = [];
  rows.push(new DebugKVRow('books（书架口径）', dataRowValue(info.books, info.booksError, '', unloaded)));
  rows.push(new DebugKVRow('chapters（当前书章节数）', dataRowValue(info.durChapterCount, info.chaptersError, '无当前书', unloaded)));
  rows.push(new DebugKVRow('bookmarks', dataRowValue(info.bookmarks, info.bookmarksError, '', unloaded)));
  rows.push(new DebugKVRow('markings', dataRowValue(info.markings, info.markingsError, '', unloaded)));
  rows.push(new DebugKVRow('rssSources', dataRowValue(info.rssSources, info.rssSourcesError, '', unloaded)));
  rows.push(new DebugKVRow('bookSources', dataRowValue(info.bookSources, info.bookSourcesError, '', unloaded)));
  rows.push(new DebugKVRow('当前书', info.durBookName.length > 0 ? info.durBookName
    : (info.durBookError.length > 0 ? info.durBookError : (unloaded ? '未加载' : '（无阅读记录）'))));
  rows.push(new DebugKVRow('durChapterIndex', dataRowValue(info.durChapterIndex, '', '（无）', unloaded)));
  rows.push(new DebugKVRow('durChapterPos', dataRowValue(info.durChapterPos, '', '（无）', unloaded)));
  return rows;
}

/** 未加载初始行：DebugDataInfo(-1) 只在此映射为「未加载」 */
function unloadedDataRows(): DebugKVRow[] {
  return deriveRows(new DebugDataInfo(), true);
}

@Component
export struct DebugInterfaceScreen {
  onBack: () => void = () => {
  };
  /** 预览专用（ui-preview 族判据：预览路径禁 DB/AppStorage 生产依赖）；真机恒默认 false */
  @Prop previewMode: boolean = false;
  /** issue #313 时序闸：AppModule.init 完成后 Index 广播 shellBooted=true（Index.ets:286） */
  @StorageProp('shellBooted') @Watch('onBootedChanged') booted: boolean = false;
  @State env: DebugEnvInfo = new DebugEnvInfo();
  /** issue #320：数据节行渲染唯一来源，与 dataStatus 同一份 info 派生（ForEach 键含值，值变即重建行） */
  @State dataRows: DebugKVRow[] = unloadedDataRows();
  @State prefRows: DebugKVRow[] = [];
  @State logText: string = '';
  @State logFilter: string = '';
  @State dataBusy: boolean = false;
  /** issue #316 ①：数据节恒渲染状态行（dumpLayout 任意时刻可捕获；不受条件抑制） */
  @State dataStatusLine: string = '未开始';
  /** 触发节增强（issue #313）：沙箱文件导入书源 */
  @State importPath: string = '';
  @State importBusy: boolean = false;
  @State importResult: string = '';
  private dataLoadPending: boolean = false;

  aboutToAppear(): void {
    if (this.previewMode) {
      this.loadPreviewSample();
      return;
    }
    this.loadEnv();
    this.refreshPrefs();
    this.refreshLog();
    this.prepareImportPath();
    this.loadDataWhenReady();
  }

  /** issue #313 时序闸：就绪即查；未就绪挂起，等 Index 广播 shellBooted 再自动加载（事件驱动，不轮询） */
  private loadDataWhenReady(): void {
    if (this.booted) {
      this.refreshData();
      return;
    }
    this.dataLoadPending = true;
    this.dataStatusLine = '等待 shellBooted（AppModule.init 未完成，就绪后自动加载）';
  }

  private onBootedChanged(): void {
    if (this.dataLoadPending && this.booted) {
      this.dataLoadPending = false;
      this.refreshData();
    }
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
      info.loadError = '读取应用信息失败：' + this.errMsg(err);
    }
    info.sdkApiVersion = deviceInfo.sdkApiVersion;
    info.productModel = deviceInfo.productModel;
    this.env = info;
  }

  // ---------------------------------------------------------------- 数据节

  /** issue #316 ①：错误串保底非空（e.message 直拼可能 undefined/空；非 Error 抛出物用 JSON 序列化 + String 兜底） */
  private errMsg(err: Object | null | undefined): string {
    const asErr = err as Error;
    if (asErr !== null && asErr !== undefined) {
      const m: string | undefined = asErr.message;
      if (m !== undefined && m !== null && m.length > 0) {
        return m;
      }
    }
    try {
      const dumped: string = JSON.stringify(err);
      if (dumped !== undefined && dumped !== null && dumped.length > 0) {
        return dumped;
      }
    } catch (dumpErr) {
      // 序列化失败继续走 String 兜底
    }
    return String(err);
  }

  /** 每表独立 try：单表失败不影响其余读数；全部走既有 DAO 方法（禁第二份 count SQL） */
  private async refreshData(): Promise<void> {
    if (this.dataBusy) {
      return;
    }
    this.dataBusy = true;
    this.dataStatusLine = '查询中…（booted=' + (this.booted ? '1' : '0') + '）';
    const info: DebugDataInfo = new DebugDataInfo();
    let durBookUrl: string = '';
    try {
      info.books = await AppModule.book.flowAllBookShelfCount();
    } catch (err) {
      info.booksError = this.errMsg(err);
      Logger.error('[DebugInterface] books 读数失败: ' + info.booksError);
    }
    try {
      info.bookSources = await AppModule.bookSourceDao.allCount();
    } catch (err) {
      info.bookSourcesError = this.errMsg(err);
      Logger.error('[DebugInterface] bookSources 读数失败: ' + info.bookSourcesError);
    }
    try {
      info.rssSources = (await AppModule.rssSources.flowAll()).length;
    } catch (err) {
      info.rssSourcesError = this.errMsg(err);
      Logger.error('[DebugInterface] rssSources 读数失败: ' + info.rssSourcesError);
    }
    try {
      info.bookmarks = (await AppModule.bookmarks.flowAll()).length;
    } catch (err) {
      info.bookmarksError = this.errMsg(err);
      Logger.error('[DebugInterface] bookmarks 读数失败: ' + info.bookmarksError);
    }
    try {
      info.markings = (await AppModule.markings.getAll()).length;
    } catch (err) {
      info.markingsError = this.errMsg(err);
      Logger.error('[DebugInterface] markings 读数失败: ' + info.markingsError);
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
      info.durBookError = this.errMsg(err);
      Logger.error('[DebugInterface] 当前书读数失败: ' + info.durBookError);
    }
    if (durBookUrl.length > 0) {
      try {
        info.durChapterCount = await AppModule.chapters.getChapterCount(durBookUrl);
      } catch (err) {
        info.chaptersError = this.errMsg(err);
        Logger.error('[DebugInterface] chapters 读数失败: ' + info.chaptersError);
      }
    }
    const statusParts: string[] = ['booted=' + (this.booted ? '1' : '0')];
    statusParts.push('books=' + (info.books >= 0 ? info.books.toString() : 'err:' + info.booksError));
    statusParts.push('chapters=' + (info.durChapterCount >= 0 ? info.durChapterCount.toString() : (info.chaptersError.length > 0 ? 'err:' + info.chaptersError : '无当前书')));
    statusParts.push('bookmarks=' + (info.bookmarks >= 0 ? info.bookmarks.toString() : 'err:' + info.bookmarksError));
    statusParts.push('markings=' + (info.markings >= 0 ? info.markings.toString() : 'err:' + info.markingsError));
    statusParts.push('rssSources=' + (info.rssSources >= 0 ? info.rssSources.toString() : 'err:' + info.rssSourcesError));
    statusParts.push('bookSources=' + (info.bookSources >= 0 ? info.bookSources.toString() : 'err:' + info.bookSourcesError));
    statusParts.push('durBook=' + (info.durBookName.length > 0 ? 'ok' : (info.durBookError.length > 0 ? 'err:' + info.durBookError : '无')));
    this.dataStatusLine = statusParts.join(' · ');
    this.dataRows = deriveRows(info, false);
    this.dataBusy = false;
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
      ShellFeedback.show(this.getUIContext(), '分享失败：' + this.errMsg(err));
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

  // ------------------------------------ 触发节增强（issue #313）：沙箱文件导入书源

  /** 固定沙箱路径 filesDir/debug/booksource.json；预建目录便于 hdc file send 直推（CoverAlbumRepository.ets:646 mkdirSync 同款口径） */
  private prepareImportPath(): void {
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      return;
    }
    const dir: string = (host as common.UIAbilityContext).filesDir + '/debug';
    try {
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir, true);
      }
    } catch (err) {
      // 目录已存在等非致命错误忽略（与 CoverAlbumRepository 同语义），路径仍照常展示
      Logger.error('[DebugInterface] 建沙箱调试目录失败: ' + this.errMsg(err));
    }
    this.importPath = dir + '/booksource.json';
  }

  /** 读 files/debug/booksource.json → BookSourceImport.importText 唯一链（BookSourceImportSheet.ets:86-87 同款调用形态） */
  private async importFromSandbox(): Promise<void> {
    if (this.importBusy) {
      return;
    }
    if (this.importPath.length === 0) {
      ShellFeedback.show(this.getUIContext(), '拿不到应用上下文，无法定位沙箱路径');
      return;
    }
    if (!this.booted) {
      ShellFeedback.show(this.getUIContext(), '应用初始化未完成（shellBooted=false），稍候再试');
      return;
    }
    this.importBusy = true;
    this.importResult = '';
    try {
      if (!fs.accessSync(this.importPath)) {
        ShellFeedback.show(this.getUIContext(), '文件不存在：' + this.importPath);
        return;
      }
      let text: string = fs.readTextSync(this.importPath, { encoding: 'utf-8' });
      const trimmed: string = text.trim();
      if (trimmed.startsWith('{')) {
        // 单对象包装成数组（BookSourceImportSheet 四路径同款最小口径：parse 只收数组）
        text = '[' + trimmed + ']';
      }
      const result: BookSourceImportResult =
        await BookSourceImport.importText(text, AppModule.bookSources);
      this.importResult = result.summary();
      Logger.info('[DebugInterface] 沙箱导入书源完成: ' + this.importResult);
      ShellFeedback.show(this.getUIContext(), '导入完成：' + this.importResult);
      this.refreshData();
      // issue #319：导入成功后广播 sourcesRefreshTick，让已挂载的发现页立即重读库。
      // dataStatus 的 allCount 只证明行数已入袋，发现页列表仍停在导入前的旧读数；
      // 与 BackupRouteScreen.ets:132（备份恢复）/ FindScreen.ets:1003（页内导入）同口径。
      MainNavigator.requestSourcesRefresh();
    } catch (err) {
      this.importResult = '导入失败：' + this.errMsg(err);
      Logger.error('[DebugInterface] 沙箱导入书源失败: ' + this.errMsg(err));
      ShellFeedback.show(this.getUIContext(), '导入失败：' + this.errMsg(err));
    } finally {
      this.importBusy = false;
    }
  }

  /** issue #316 ③：内置双源样本 JSON 写入 files/debug/booksource.json（应用自写沙箱合法，绕过 hdc file send 被 SELinux 拒绝）；随后既有 importFromSandbox 消费 */
  private writeSampleToSandbox(): void {
    if (this.importPath.length === 0) {
      ShellFeedback.show(this.getUIContext(), '拿不到应用上下文，无法定位沙箱路径');
      return;
    }
    try {
      const file = fs.openSync(this.importPath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, SAMPLE_BOOKSOURCE_JSON);
      } finally {
        fs.closeSync(file.fd);
      }
      this.importResult = '已写入示例书源（2 条）→ ' + this.importPath;
      Logger.info('[DebugInterface] 示例书源已写入沙箱: ' + this.importPath);
      ShellFeedback.show(this.getUIContext(), '示例书源已写入，可点「从沙箱文件导入书源」');
    } catch (err) {
      this.importResult = '写入失败：' + this.errMsg(err);
      Logger.error('[DebugInterface] 写入示例书源失败: ' + this.errMsg(err));
      ShellFeedback.show(this.getUIContext(), '写入失败：' + this.errMsg(err));
    }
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
    this.dataRows = deriveRows(data, false);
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
        Text('数据节状态：' + this.dataStatusLine)
          .fontSize(HosType.caption)
          .fontColor(HosColors.textSecondary)
          .width('100%')
          .id(PAGE_KEY + '.dataStatus')
        if (!this.booted) {
          Text('应用初始化中（AppModule.init 未完成）：读数将在就绪后自动加载；手动刷新会显示每项具体错误')
            .fontSize(HosType.caption)
            .fontColor(HosColors.textTertiary)
            .width('100%')
        }
        Button(this.dataBusy ? '读取中…' : '刷新读数')
          .fontSize(HosType.body2)
          .backgroundColor(HosColors.componentNormal)
          .fontColor(HosColors.textPrimary)
          .onClick(() => {
            this.refreshData();
          })
        ForEach(this.dataRows, (row: DebugKVRow) => {
          this.kvRow(row.key, row.value)
        }, (row: DebugKVRow) => row.key + '|' + row.value)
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
        this.sectionHeader('触发（广播 / 沙箱导入书源 / dumpLayout 指引）')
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
        this.sectionHeader('沙箱文件导入书源（issue #313 / #316）')
        Text(this.importPath.length > 0 ? this.importPath : '（未获取沙箱路径）')
          .fontSize(HosType.caption)
          .fontColor(HosColors.textSecondary)
          .width('100%')
        Button('写入示例书源到沙箱')
          .fontSize(HosType.body2)
          .margin({ top: HosSpacing.xs })
          .backgroundColor(HosColors.componentNormal)
          .fontColor(HosColors.textPrimary)
          .accessibilityText('把内置双源示例书源 JSON 写入沙箱 booksource.json')
          .onClick(() => {
            this.writeSampleToSandbox();
          })
        Button(this.importBusy ? '导入中…' : '从沙箱文件导入书源')
          .fontSize(HosType.body2)
          .margin({ top: HosSpacing.xs })
          .backgroundColor(HosColors.componentNormal)
          .fontColor(HosColors.textPrimary)
          .accessibilityText('从沙箱 debug 目录的 booksource.json 导入书源')
          .onClick(() => {
            this.importFromSandbox();
          })
        if (this.importResult.length > 0) {
          Text(this.importResult)
            .fontSize(HosType.caption)
            .fontColor(this.importResult.startsWith('导入失败') ? HosColors.emphasize : HosColors.textPrimary)
            .width('100%')
        }
        Text('用法：①点「写入示例书源到沙箱」生成文件（issue #316，绕过 hdc 推送可能被 SELinux 拒绝）；②或宿主机 hdc file send <本地 booksource.json> ' + this.importPath + '（SELinux 拒绝时改用①）；③点「从沙箱文件导入书源」')
          .fontSize(HosType.caption)
          .fontColor(HosColors.textTertiary)
          .width('100%')
          .margin({ top: HosSpacing.xs })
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
