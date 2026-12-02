/**
 * 主题管理。上游：ui/config/themeManage/ThemeManageScreen.kt（331 行）
 *   + ThemeManageViewModel.kt（303 行）+ ThemeManageRouteScreen.kt（101 行，Activity Result / effects 并入本文件）
 *   + help/config/ThemePackageManager.kt（zip 主题包存取，纯逻辑）+ ThemeImportExport.kt（清单/资源编解码）。
 *
 * 组件映射（docs/ui-baseline.md §4）：
 *   AppScaffold + GlassMediumFlexibleTopAppBar → SettingsPage
 *   SplicedColumnGroup（包操作）              → SettingsGroup + ClickableSettingItem
 *   SearchBar（已保存主题搜索）               → Search
 *   GlassCard + SavedThemeItem                → savedRow()（名称 + 摘要 + 应用/导出/编辑/删除）
 *   AppAlertDialog（删除确认）                → 行内二次确认（pendingDeleteDir）
 *   EditThemeSheet（改名 + 12 色槽）          → editPanel()（13 个 InputSettingItem）
 *   ActivityResult CreateDocument/OpenDocument → picker.DocumentViewPicker.save/select
 *   toastOnUi                                 → promptAction.showToast
 *
 * 功能点清单（13 项，逐项给出「操作 → 方法 → 落盘/设置键」的可断言口径）：
 *   [x] 1. 导出当前设置快照（.json）
 *          导出 → ThemePackageSettingsRepository.exportCurrent() → 用户选定 uri（116 字段的 JSON，null 省略；本次态 104 键，不含图片）
 *   [x] 2. 导入设置快照（.json）
 *          导入 → ThemePackageSettingsRepository.applyAndAwait(data) → 设置键（PreferKey.* 共 114 条设置项）
 *   [x] 3. 保存当前主题为命名主题
 *          保存 → repository.exportCurrent() → ThemePackageStore.saveCurrent()
 *          → files/saved_themes/theme_<URLEncoder(name)>/manifest.json + assets 子目录（config 走 toSavedConfig）
 *   [x] 4. 已保存主题列表
 *          进页面/每次动作后 → ThemePackageStore.list() → 读遍 saved_themes 下每个主题的 manifest.json（坏包也列出，可删）
 *   [x] 5. 已保存主题搜索
 *          输入 → filteredEntries()（名称 + 摘要本地过滤，不落盘）
 *   [x] 6. 应用已保存主题
 *          应用 → ThemePackageManager.savedThemeFromFolder()（manifest.assets → 绝对路径）
 *          → ThemePackageSettingsRepository.applyAndAwait() → 设置键变化（appTheme/themeMode 等 PreferKey 设置项）
 *   [x] 7. 编辑：改名
 *          改名 → ThemePackageStore.rename() → 目录改名为 theme_<新名>、manifest.name 同步
 *   [x] 8. 编辑：12 色槽
 *          改槽 → ThemePackageStore.updateSlots() → manifest.config 的 12 个字段（亮 6 + 暗 6），不碰全局设置
 *   [x] 9. 删除已保存主题
 *          删除 → ThemePackageStore.remove() → 目录（含 assets/）被移除
 *   [x] 10. 导出单个已保存主题（zip）
 *          导出 → ThemePackageStore.exportZip()（ZipUtils 打包目录全部文件，manifest.json 在根）→ 用户选定 uri
 *   [x] 11. 导入上游 zip 主题包
 *          导入 → picker 选 zip → ThemePackageStore.importZip()
 *          → 解到 saved_themes/.import-<ts>/ → 必须有 manifest.json → 改名落位 theme_<name>/
 *   [x] 12. 导入旧版 JSON 配置
 *          导入 → picker 选 json → ThemeImportExport.prepareLegacyJson()（内嵌 base64 → assets 子目录，sink 由 ThemeDirAssetSink 落盘）
 *          → ThemePackageStore.importLegacy() → theme_<name>/manifest.json
 *   [x] 13. 旧版主题迁移（LegacyThemes）
 *          迁移 → ThemePackageStore.migrateLegacy() → 逐份 importLegacy()，成功的删掉旧 .json，失败的留名回报
 *
 * 落盘形态（与上游一致）：目录即主题 files/saved_themes/theme_<URLEncoder(name)>/；旧版兼容为根级 *.json。
 * 口径差异（重要）：应用主题只写设置键；*界面颜色仍取系统色板*（C 类偏差，见 docs/known-deviations.md），
 *   所以 appTheme/themeMode/色槽值会变，但页面外观不变——逐条操作都在 toast 里写明这一点，不假装换肤成功。
 */
import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { ThemePackageSettingsRepository } from '../../../data/repository/ThemePackageSettingsRepository';
import { ThemeExportData } from '../../../domain/model/settings/ThemeExportData';
import { SavedTheme } from '../../../help/config/ThemeImportExport';
import { ThemeExportDataJson } from '../../../help/config/ThemeExportDataJson';
import { FileUtils } from '../../../utils/FileUtils';
import { HosRadius, HosSpacing, HosType } from '../../theme/HosTokens';
import { ClickableSettingItem, InputSettingItem, SettingsGroup, SettingsHintText, SettingsPage, SettingsTheme } from '../components/SettingItems';
import { Logger } from '../../../utils/AppLog';
import { SettingSpec } from '../search/SettingSpec';
import { LegacyMigrationOutcome, SavedThemeEntry, ThemePackageStore, ThemeSlotKeys } from './ThemePackageStore';

/** 设置快照（纯 JSON）上限 4MB；zip 主题包上限 32MB（含封面图集与字体） */
const MAX_JSON_BYTES: number = 4 * 1024 * 1024;
const MAX_ZIP_BYTES: number = 32 * 1024 * 1024;

@Component
export struct ThemeManageScreen {
  onBack: () => void = () => {};
  @State private busy: boolean = false;
  @State private entries: SavedThemeEntry[] = [];
  @State private searchText: string = '';
  @State private saveOpen: boolean = false;
  /** A1 防重入：连点「保存」不应产生两份并发写（同一目录被两路 tmp+rename 互踩） */
  @State private saving: boolean = false;
  @State private saveName: string = '';
  @State private editDir: string = '';
  @State private editName: string = '';
  @State private editSlots: number[] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
  @State private pendingDeleteDir: string = '';
  @State private legacyCount: number = 0;
  private repository: ThemePackageSettingsRepository = new ThemePackageSettingsRepository();

  aboutToAppear(): void {
    this.refresh();
  }

  private hostContext(): common.UIAbilityContext | null {
    const host = this.getUIContext().getHostContext();
    return host === undefined ? null : host as common.UIAbilityContext;
  }

  private store(): ThemePackageStore | null {
    const context = this.hostContext();
    return context === null ? null : new ThemePackageStore(context.filesDir);
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  /** 列表 / 旧版计数刷新。每次动作后都调，界面只信盘上状态，不信内存缓存 */
  private refresh(): void {
    const store: ThemePackageStore | null = this.store();
    if (store === null) {
      return;
    }
    try {
      ThemePackageStore.trace('list.begin', '');
      this.entries = store.list();
      this.legacyCount = store.legacyFiles().length;
      ThemePackageStore.trace('list.done', 'n=' + this.entries.length.toString()
        + ' legacy=' + this.legacyCount.toString());
    } catch (error) {
      Logger.error('ThemeManageScreen.refresh failed: ' + (error as Error).message);
      this.toast('读取已保存主题失败：' + (error as Error).message);
    }
  }

  private filteredEntries(): SavedThemeEntry[] {
    const keyword: string = this.searchText.trim().toLowerCase();
    if (keyword.length === 0) {
      return this.entries;
    }
    const out: SavedThemeEntry[] = [];
    for (let i: number = 0; i < this.entries.length; i++) {
      const entry: SavedThemeEntry = this.entries[i];
      const haystack: string = (entry.name + ' ' + entry.summary()).toLowerCase();
      if (haystack.indexOf(keyword) >= 0) {
        out.push(entry);
      }
    }
    return out;
  }

  // ------------------------------------------------------------ 1/2 设置快照（既有能力，保留）

  private async exportSnapshot(): Promise<void> {
    const context = this.hostContext();
    if (context === null) {
      this.toast('未获取到应用上下文');
      return;
    }
    this.busy = true;
    try {
      const data: ThemeExportData = await this.repository.exportCurrent();
      // Gson 语义对齐：上游 toJson 未开 serializeNulls（utils/GsonExtensions.kt:28-41），null 字段整条省略；
      // JSON.stringify(data) 会把 null 也写进去，与 manifest.config（同样走 toJsonObject）就不是同一口径了。
      const text: string = JSON.stringify(ThemeExportDataJson.toJsonObject(data));
      const fileName: string = 'theme_' + Date.now().toString() + '.json';
      const options = new picker.DocumentSaveOptions();
      options.newFileNames = [fileName];
      options.fileSuffixChoices = ['.json'];
      const uris: string[] = await new picker.DocumentViewPicker(context).save(options);
      if (uris.length === 0) {
        return;
      }
      this.writeTextToUri(uris[0], text);
      this.toast('已导出设置快照（' + fileName + '，' + text.length.toString() + ' 字符）');
    } catch (error) {
      Logger.error('ThemeManageScreen.exportSnapshot failed: ' + (error as Error).message);
      this.toast('导出失败：' + (error as Error).message);
    } finally {
      this.busy = false;
    }
  }

  private async importSnapshot(): Promise<void> {
    const context = this.hostContext();
    if (context === null) {
      this.toast('未获取到应用上下文');
      return;
    }
    this.busy = true;
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['设置快照 (.json)|.json'];
      const uris: string[] = await new picker.DocumentViewPicker(context).select(options);
      if (uris.length === 0) {
        return;
      }
      const bytes: Uint8Array = await this.readBytes(uris[0], MAX_JSON_BYTES);
      const text: string = util.TextDecoder.create('utf-8').decodeToString(bytes);
      const data: ThemeExportData = JSON.parse(text) as ThemeExportData;
      if (data === null || data === undefined) {
        throw new Error('不是有效的设置快照');
      }
      await this.repository.applyAndAwait(data);
      this.toast('已应用设置快照（界面颜色仍取系统色板，外观不会变化）');
    } catch (error) {
      Logger.error('ThemeManageScreen.importSnapshot failed: ' + (error as Error).message);
      this.toast('导入失败：' + (error as Error).message);
    } finally {
      this.busy = false;
    }
  }

  // ------------------------------------------------------------ 3 保存当前主题

  private async saveCurrentTheme(): Promise<void> {
    const store: ThemePackageStore | null = this.store();
    if (store === null) {
      this.toast('未获取到应用上下文');
      return;
    }
    // A1：防重入。第二次点击直接返回，不排队、不并发（否则两路同时 tmp+rename 会互踩）
    if (this.saving) {
      ThemePackageStore.trace('reentrant.blocked', 'save 已在执行中');
      this.toast('正在保存上一份主题，请稍候');
      return;
    }
    const name: string = this.saveName.trim().length === 0 ? ('主题 ' + Date.now().toString()) : this.saveName.trim();
    this.saving = true;
    this.busy = true;
    const started: number = Date.now();
    // step 是失败定位字段：任何一步抛（含 fs 超时）都打成 phase=failed step=<step>
    let step: string = 'export';
    try {
      ThemePackageStore.trace('export.begin', 'name=' + name);
      // 导出读设置，实测 ms=0；仍给上界，免得它成为下一个「永不 settle」的静默挂起点
      const data: ThemeExportData = await ThemePackageStore.withTimeout(
        this.repository.exportCurrent(), ThemePackageStore.SAVE_STEP_TIMEOUT_MS, 'export');
      ThemePackageStore.trace('export.done', 'ms=' + (Date.now() - started).toString());
      step = 'store.saveCurrent';
      // 外层兜底：内层每步已各自有界（见 ThemePackageStore.saveCurrent 里的 step 打点），
      // 再套一层是为了「以后有人在链路里加了无界 await」也不会把 UI 挂死
      const entry: SavedThemeEntry = await ThemePackageStore.withTimeout(
        store.saveCurrent(name, data), ThemePackageStore.SAVE_TOTAL_TIMEOUT_MS, 'save');
      step = 'refresh';
      this.saveOpen = false;
      this.saveName = '';
      this.refresh();
      this.toast('已保存「' + entry.name + '」→ ' + entry.dirPath);
      ThemePackageStore.trace('done', 'totalMs=' + (Date.now() - started).toString());
    } catch (error) {
      Logger.error('ThemeManageScreen.saveCurrentTheme failed: ' + (error as Error).message);
      ThemePackageStore.trace('failed', 'step=' + step + ' e=' + (error as Error).message);
      this.toast('保存失败：' + (error as Error).message);
    } finally {
      this.saving = false;
      this.busy = false;
    }
  }

  // ------------------------------------------------------------ 6 应用

  private async applyEntry(entry: SavedThemeEntry): Promise<void> {
    const store: ThemePackageStore | null = this.store();
    if (store === null) {
      this.toast('未获取到应用上下文');
      return;
    }
    this.busy = true;
    try {
      const saved: SavedTheme | null = store.savedTheme(entry.dirName);
      if (saved === null) {
        throw new Error('清单损坏，无法应用');
      }
      await this.repository.applyAndAwait(saved.data);
      this.toast('已应用「' + entry.name + '」：设置键已写入（appTheme=' + saved.data.appTheme
        + ' / themeMode=' + saved.data.themeMode + '）；界面颜色仍取系统色板');
    } catch (error) {
      Logger.error('ThemeManageScreen.applyEntry failed: ' + (error as Error).message);
      this.toast('应用失败：' + (error as Error).message);
    } finally {
      this.busy = false;
    }
  }

  // ------------------------------------------------------------ 7/8 编辑（改名 + 12 色槽）

  private openEdit(entry: SavedThemeEntry): void {
    this.editDir = entry.dirName;
    this.editName = entry.name;
    const slots: number[] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
    if (entry.manifest !== null) {
      const config: ThemeExportData = entry.manifest.config;
      slots[0] = config.themeColor;
      slots[1] = config.secondaryThemeColor;
      slots[2] = config.primaryTextColor;
      slots[3] = config.secondaryTextColor;
      slots[4] = config.themeBackgroundColor;
      slots[5] = config.labelContainerColor;
      slots[6] = config.themeColorNight;
      slots[7] = config.secondaryThemeColorNight;
      slots[8] = config.primaryTextColorNight;
      slots[9] = config.secondaryTextColorNight;
      slots[10] = config.themeBackgroundColorNight;
      slots[11] = config.labelContainerColorNight;
    }
    this.editSlots = slots;
  }

  private commitEdit(): void {
    const store: ThemePackageStore | null = this.store();
    if (store === null || this.editDir.length === 0) {
      return;
    }
    try {
      store.updateSlots(this.editDir, this.editSlots);
      this.refresh();
      this.toast('已更新 12 色槽 → manifest.json');
    } catch (error) {
      Logger.error('ThemeManageScreen.commitEdit failed: ' + (error as Error).message);
      this.toast('保存色槽失败：' + (error as Error).message);
    }
  }

  private async renameEntry(newName: string): Promise<void> {
    const store: ThemePackageStore | null = this.store();
    if (store === null || this.editDir.length === 0) {
      return;
    }
    try {
      const dirName: string = await store.rename(this.editDir, newName);
      this.editDir = dirName;
      this.refresh();
      this.toast('已改名 → ' + dirName);
    } catch (error) {
      Logger.error('ThemeManageScreen.renameEntry failed: ' + (error as Error).message);
      this.toast('改名失败：' + (error as Error).message);
    }
  }

  // ------------------------------------------------------------ 9 删除

  private deleteEntry(entry: SavedThemeEntry): void {
    const store: ThemePackageStore | null = this.store();
    if (store === null) {
      return;
    }
    try {
      if (!store.remove(entry.dirName)) {
        throw new Error('目录删除被拒绝');
      }
      if (this.editDir === entry.dirName) {
        this.editDir = '';
      }
      this.pendingDeleteDir = '';
      this.refresh();
      this.toast('已删除「' + entry.name + '」（目录已移除）');
    } catch (error) {
      Logger.error('ThemeManageScreen.deleteEntry failed: ' + (error as Error).message);
      this.toast('删除失败：' + (error as Error).message);
    }
  }

  // ------------------------------------------------------------ 10 导出单个 zip

  private async exportEntry(entry: SavedThemeEntry): Promise<void> {
    const context = this.hostContext();
    const store: ThemePackageStore | null = this.store();
    if (context === null || store === null) {
      this.toast('未获取到应用上下文');
      return;
    }
    this.busy = true;
    try {
      const bytes: Uint8Array = await store.exportZip(entry.dirName);
      const fileName: string = 'theme_' + entry.name + '.zip';
      const options = new picker.DocumentSaveOptions();
      options.newFileNames = [fileName];
      options.fileSuffixChoices = ['.zip'];
      const uris: string[] = await new picker.DocumentViewPicker(context).save(options);
      if (uris.length === 0) {
        return;
      }
      this.writeBytesToUri(uris[0], bytes);
      this.toast('已导出「' + entry.name + '」（' + bytes.length.toString() + ' 字节，manifest.json 在根）');
    } catch (error) {
      Logger.error('ThemeManageScreen.exportEntry failed: ' + (error as Error).message);
      this.toast('导出失败：' + (error as Error).message);
    } finally {
      this.busy = false;
    }
  }

  // ------------------------------------------------------------ 11 导入 zip

  private async importZipTheme(): Promise<void> {
    const context = this.hostContext();
    const store: ThemePackageStore | null = this.store();
    if (context === null || store === null) {
      this.toast('未获取到应用上下文');
      return;
    }
    this.busy = true;
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['主题包 (.zip)|.zip'];
      const uris: string[] = await new picker.DocumentViewPicker(context).select(options);
      if (uris.length === 0) {
        return;
      }
      const bytes: Uint8Array = await this.readBytes(uris[0], MAX_ZIP_BYTES);
      const entry: SavedThemeEntry = await store.importZip(bytes);
      this.refresh();
      this.toast('已导入「' + entry.name + '」→ ' + entry.dirPath);
    } catch (error) {
      Logger.error('ThemeManageScreen.importZipTheme failed: ' + (error as Error).message);
      this.toast('导入失败：' + (error as Error).message);
    } finally {
      this.busy = false;
    }
  }

  // ------------------------------------------------------------ 12 导入旧版 JSON / 13 迁移

  private async importLegacyJson(): Promise<void> {
    const context = this.hostContext();
    const store: ThemePackageStore | null = this.store();
    if (context === null || store === null) {
      this.toast('未获取到应用上下文');
      return;
    }
    this.busy = true;
    let temp: string = '';
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['旧版主题 (.json)|.json'];
      const uris: string[] = await new picker.DocumentViewPicker(context).select(options);
      if (uris.length === 0) {
        return;
      }
      const bytes: Uint8Array = await this.readBytes(uris[0], MAX_JSON_BYTES);
      const text: string = util.TextDecoder.create('utf-8').decodeToString(bytes);
      store.ensureRoot();
      temp = store.rootDir() + '/.legacy-import-' + Date.now().toString() + '.json';
      FileUtils.writeTextAtomic(temp, text);
      const entry: SavedThemeEntry = await store.importLegacy(temp);
      this.refresh();
      this.toast('已导入旧版主题「' + entry.name + '」→ ' + entry.dirPath);
    } catch (error) {
      Logger.error('ThemeManageScreen.importLegacyJson failed: ' + (error as Error).message);
      this.toast('导入失败：' + (error as Error).message);
    } finally {
      if (temp.length > 0) {
        FileUtils.delete(temp, false);
      }
      this.busy = false;
    }
  }

  private async migrateLegacyThemes(): Promise<void> {
    const store: ThemePackageStore | null = this.store();
    if (store === null) {
      this.toast('未获取到应用上下文');
      return;
    }
    try {
      const outcome: LegacyMigrationOutcome = await store.migrateLegacy();
      this.refresh();
      const failed: string = outcome.failedNames.length === 0 ? '' : ('，失败：' + outcome.failedNames.join(' / '));
      this.toast('迁移完成：成功 ' + outcome.migrated.toString() + ' 份，失败 '
        + outcome.failed.toString() + ' 份' + failed);
    } catch (error) {
      Logger.error('ThemeManageScreen.migrateLegacyThemes failed: ' + (error as Error).message);
      this.toast('迁移失败：' + (error as Error).message);
    }
  }

  // ------------------------------------------------------------ IO 小工具

  private async readBytes(uri: string, limit: number): Promise<Uint8Array> {
    const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
    try {
      const stat = await fileIo.stat(file.fd);
      const size: number = stat.size;
      if (size <= 0 || size > limit) {
        throw new Error('文件大小异常：' + size.toString() + '（上限 ' + limit.toString() + '）');
      }
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      const read: number = await fileIo.read(file.fd, buffer, { offset: 0, length: size });
      return new Uint8Array(buffer.slice(0, read));
    } finally {
      await fileIo.close(file);
    }
  }

  private writeTextToUri(uri: string, text: string): void {
    const file = fileIo.openSync(uri,
      fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    try {
      fileIo.writeSync(file.fd, text);
    } finally {
      fileIo.closeSync(file);
    }
  }

  private writeBytesToUri(uri: string, bytes: Uint8Array): void {
    const file = fileIo.openSync(uri,
      fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    try {
      const buffer: ArrayBuffer = bytes.buffer as ArrayBuffer;
      fileIo.writeSync(file.fd, buffer);
    } finally {
      fileIo.closeSync(file);
    }
  }

  // ------------------------------------------------------------ 视图

  @Builder
  saveForm() {
    Column() {
      TextInput({ text: $$this.saveName, placeholder: '主题名（留空则用时间戳）' })
        .constraintSize({ minHeight: 40 })
        .fontSize(HosType.body1)
        .margin({ left: HosSpacing.md, right: HosSpacing.md })
        .onChange((value: string) => {
          this.saveName = value;
        })
      Row() {
        Button('取消')
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .fontSize(HosType.subtitle2)
          .constraintSize({ minHeight: 40 })
          .onClick(() => {
            this.saveOpen = false;
            this.saveName = '';
          })
        Button(this.saving ? '保存中…' : '保存')
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .fontSize(HosType.subtitle2)
          .constraintSize({ minHeight: 40 })
          .enabled(!this.saving)
          .onClick(() => {
            this.saveCurrentTheme();
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .padding({ right: HosSpacing.sm })
    }
    .width('100%')
    .padding({ top: HosSpacing.sm, bottom: HosSpacing.sm })
  }

  @Builder
  entryRow(entry: SavedThemeEntry) {
    Column() {
      Row() {
        Column() {
          Text(entry.name)
            .fontSize(HosType.subtitle1)
            .fontColor(SettingsTheme.text())
            .width('100%')
            .textAlign(TextAlign.Start)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(entry.summary())
            .fontSize(HosType.body3)
            .fontColor(SettingsTheme.subText())
            .width('100%')
            .textAlign(TextAlign.Start)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.sm })

      Row() {
        if (this.pendingDeleteDir === entry.dirName) {
          Text('确认删除？目录与 assets 一起移除')
            .fontSize(HosType.body3)
            .fontColor(SettingsTheme.danger())
            .layoutWeight(1)
          Button('删除')
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .fontSize(HosType.subtitle2)
            .fontColor(SettingsTheme.danger())
            .onClick(() => {
              this.deleteEntry(entry);
            })
          Button('取消')
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .fontSize(HosType.subtitle2)
            .onClick(() => {
              this.pendingDeleteDir = '';
            })
        } else {
          Button('应用')
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .fontSize(HosType.subtitle2)
            .onClick(() => {
              if (!this.busy) {
                this.applyEntry(entry);
              }
            })
          Button('导出')
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .fontSize(HosType.subtitle2)
            .onClick(() => {
              if (!this.busy) {
                this.exportEntry(entry);
              }
            })
          Button('编辑')
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .fontSize(HosType.subtitle2)
            .onClick(() => {
              this.openEdit(entry);
            })
          Button('删除')
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .fontSize(HosType.subtitle2)
            .fontColor(SettingsTheme.danger())
            .onClick(() => {
              this.pendingDeleteDir = entry.dirName;
            })
        }
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .padding({ right: HosSpacing.sm, bottom: HosSpacing.sm })
    }
    .width('100%')
    .borderRadius(HosRadius.smallButton)
    .margin({ left: HosSpacing.md, right: HosSpacing.md, bottom: HosSpacing.sm })
    .backgroundColor(SettingsTheme.surfaceLow())
  }

  @Builder
  editPanel() {
    SettingsGroup({ title: '编辑已保存主题' }) {
      InputSettingItem({
        title: '主题名（改名会重算目录名）',
        description: '上游 EditThemeSheet 的 name 字段',
        value: this.editName,
        onConfirm: (value: string) => {
          this.editName = value;
          this.renameEntry(value);
        }
      })
      ForEach(ThemeSlotKeys.NAMES, (slotName: string, index: number) => {
        InputSettingItem({
          title: slotName,
          description: 'ARGB 整数（可负）；对应 manifest.config.' + slotName,
          value: this.editSlots[index].toString(),
          numeric: true,
          onConfirm: (value: string) => {
            this.writeSlot(index, value);
          }
        })
      }, (slotName: string) => slotName)
      Row() {
        Button('完成')
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .fontSize(HosType.subtitle2)
          .onClick(() => {
            this.editDir = '';
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .padding({ right: HosSpacing.sm })
    }
  }

  private writeSlot(index: number, text: string): void {
    const parsed: number = parseInt(text.trim(), 10);
    if (Number.isNaN(parsed)) {
      this.toast('色槽要填 ARGB 整数（如 -16777216 = 不透明黑）');
      return;
    }
    const next: number[] = [];
    for (let i: number = 0; i < this.editSlots.length; i++) {
      next.push(i === index ? parsed : this.editSlots[i]);
    }
    this.editSlots = next;
    this.commitEdit();
  }

  build() {
    Column() {
      SettingsPage({ title: '主题管理', onBack: () => { this.onBack(); } }) {
        SettingsHintText({
          text: '已保存主题落在 files/saved_themes/theme_<名称>/（manifest.json + assets/**）。'
            + '应用主题写的是设置键（PreferKey 共 114 条设置项）；界面颜色仍取系统色板，外观不会变——这是已知 C 类偏差，'
            + '不是应用失败。'
        })

        SettingsGroup({ title: '主题包' }) {
          ClickableSettingItem({
            title: '保存当前主题',
            description: '把当前设置快照存成命名主题（116 字段，null 省略；本次态 104 键，含背景图/图标/字体资源）',
            onClickAction: () => {
              this.saveOpen = !this.saveOpen;
            }
          })
          if (this.saveOpen) {
            this.saveForm()
          }
          ClickableSettingItem({
            title: '导入主题包（zip）',
            description: '上游包格式：根有 manifest.json，assets/** 带图片/图标/字体',
            onClickAction: () => {
              if (!this.busy) {
                this.importZipTheme();
              }
            }
          })
          ClickableSettingItem({
            title: '导入旧版 JSON 配置',
            description: '旧版 themes.json 单份（内嵌 base64 资源 → assets/**）',
            onClickAction: () => {
              if (!this.busy) {
                this.importLegacyJson();
              }
            }
          })
          if (this.legacyCount > 0) {
            ClickableSettingItem({
              title: '迁移旧版主题',
              description: 'saved_themes 根下发现 ' + this.legacyCount.toString() + ' 份旧版 .json，迁移后删除旧文件',
              onClickAction: () => {
                this.migrateLegacyThemes();
              }
            })
          }
          ClickableSettingItem({
            title: '导出设置快照（.json）',
            description: '设置快照：116 字段，null 省略（本次态 104 键）；不含图片/图标，不是上游主题包格式',
            onClickAction: () => {
              if (!this.busy) {
                this.exportSnapshot();
              }
            }
          })
          ClickableSettingItem({
            title: '导入设置快照（.json）',
            description: '仅接受本页导出的快照；应用后写设置键',
            onClickAction: () => {
              if (!this.busy) {
                this.importSnapshot();
              }
            }
          })
        }

        SettingsGroup({ title: '已保存主题（' + this.entries.length.toString() + '）' }) {
          Search({ value: $$this.searchText, placeholder: '搜索已保存主题' })
            .constraintSize({ minHeight: 40 })
            .margin({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.sm, bottom: HosSpacing.sm })
            .onChange((value: string) => {
              this.searchText = value;
            })
          if (this.filteredEntries().length === 0) {
            SettingsHintText({
              text: this.entries.length === 0
                ? '还没有已保存主题。点「保存当前主题」把现在的设置存成一份，或导入 zip / 旧版 JSON。'
                : '没有匹配「' + this.searchText + '」的主题。'
            })
          } else {
            ForEach(this.filteredEntries(), (entry: SavedThemeEntry) => {
              this.entryRow(entry)
            }, (entry: SavedThemeEntry) => entry.dirName)
          }
        }

        if (this.editDir.length > 0) {
          this.editPanel()
        }
      }
    }
    .width('100%')
    .height('100%')
  }
}

/** 本页设置项清单（搜索索引的唯一来源：页面增删项必须同步这里，否则搜不到） */
export const THEME_MANAGE_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('themeManage.save_current', '保存当前主题', '主题包', '把当前设置快照存成命名主题（116 字段，null 省略；本次态 104 键，含背景图/图标/字体资源）'),
  new SettingSpec('themeManage.import_zip', '导入主题包（zip）', '主题包', '上游包格式：根有 manifest.json，assets/** 带图片/图标/字体'),
  new SettingSpec('themeManage.import_legacy', '导入旧版 JSON 配置', '主题包', '旧版 themes.json 单份，内嵌 base64 资源落到 assets/**'),
  new SettingSpec('themeManage.migrate_legacy', '迁移旧版主题', '主题包', 'saved_themes 根下的旧版 .json 逐份迁移，成功后删除旧文件'),
  new SettingSpec('themeManage.saved_list', '已保存主题列表', '已保存主题', '读 files/saved_themes/*/manifest.json，坏包也列出可删'),
  new SettingSpec('themeManage.search', '搜索已保存主题', '已保存主题', '按名称与摘要本地过滤'),
  new SettingSpec('themeManage.apply', '应用已保存主题', '已保存主题', '写 PreferKey 共 114 条设置项；界面颜色仍取系统色板'),
  new SettingSpec('themeManage.rename', '主题改名', '已保存主题', '目录改名为 theme_<新名>，manifest.name 同步'),
  new SettingSpec('themeManage.slot_colors', '12 色槽编辑', '已保存主题', '改 manifest.config 的 12 个色槽（亮 6 + 暗 6），不碰全局设置'),
  new SettingSpec('themeManage.delete', '删除已保存主题', '已保存主题', '整目录（含 assets/）移除，删除前二次确认'),
  new SettingSpec('themeManage.export_zip', '导出主题包（zip）', '已保存主题', '目录内文件打包，manifest.json 在包根'),
  new SettingSpec('themeManage.export_snapshot', '导出设置快照（.json）', '主题包', '设置快照：116 字段，null 省略（本次态 104 键）；不含图片/图标'),
  new SettingSpec('themeManage.import_snapshot', '导入设置快照（.json）', '主题包', '仅接受本页导出的快照，应用后写设置键'),
];
