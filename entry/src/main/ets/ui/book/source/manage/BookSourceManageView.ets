/**
 * 书源管理页 —— 上游 ui/book/source/manage/BookSourceScreen.kt（1040 行）+ BookSourceContract.kt（127 行）
 * 的 ArkUI 等价物，规格见 harmony/docs/UI-SPEC-BOOKSOURCE.md §4。
 *
 * 已实现（可做且本端基础已就绪）：
 *  - 顶栏：返回/✕（选择态）、标题「书源」/「已选 n/总数」、副标题=当前分组名、搜索、筛选、更多；
 *  - 搜索：名称 / URL / 分组（忽略大小写）；
 *  - 筛选：全部、已启用、未启用、需要登录、未分组、已启用发现、未启用发现、各用户分组；
 *  - 排序：手动（customOrder）、名称、URL、权重、更新时间、启用状态、响应时间 + 升降序 + 按域名分组；
 *  - 行：选择框（多选态）、源名、分组、类型徽标、发现圆点、启用开关、「编辑」、「更多」菜单；
 *  - 多选：点行切换、全选/反选/区间选择、批量启用/禁用、启用/禁用发现、加入/移出分组、置顶/置底、
 *    全部使用、删除；
 *  - 分组弹层：分组筛选（含关键字过滤）；分组管理：重命名（全局改写）、删除分组（只清分组不删源）；
 *  - 导入：本地 JSON 文件（DocumentViewPicker）与粘贴 JSON；导出：DocumentViewPicker 保存为
 *    bookSource.json（选中项非空导出选中，否则全部）；
 *  - 新建/编辑入口：行内「编辑」与右下 FAB。
 *
 * 占位（依赖规格 §9 的 G1/G3/G4/G7；按上游位置渲染，禁用或给出原因，不隐藏）：
 *  - 二维码导入（相机/扫码）、网络导入（URL 拉取）、校验书源/校验进度（后台校验服务）、
 *    上传到 Web 服务、行菜单「登录/搜索/调试」。
 *
 * 未实现（明确登记）：
 *  - 拖拽排序：ArkUI 列表拖拽需要 List 级 onItemDragStart/onItemDrop 交互，本端暂未接；
 *    顺序调整用「置顶/置底」（多选同款入口）与下拉排序菜单完成，customOrder 落库口径与上游一致。
 *
 * 平台映射：Compose RuleListScaffold/DynamicTopAppBar/SelectionBottomBar → 本文件 topBar + 选择底栏；
 * 分组筛选/分组管理/导入弹层 → 自定义底部面板（ArkUI 无 Material3 ModalBottomSheet）。
 * 上游「点击行 = 进入多选」照抄；行内「编辑」「更多」「开关」各自独立，不触发选择。
 */
import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { ReadTheme } from '../../../../common/Constants';
import { BookSource } from '../../../../data/entities/BookSource';
import { BookSourceGroup } from '../../../../data/repository/BookSourceRepository';
import { AppModule } from '../../../../di/AppModule';
import { BookSourceImportResult } from '../../../../service/BookSourceImport';
import { Logger } from '../../../../utils/AppLog';
import { AppTheme, ThemeColors } from '../../../../view/Theme';
import {
  BookSourceManageModel,
  BookSourceManageState,
  BookSourceRow,
  BookSourceSort,
  FILTER_DISABLED,
  FILTER_DISABLED_EXPLORE,
  FILTER_ENABLED,
  FILTER_ENABLED_EXPLORE,
  FILTER_LOGIN,
  FILTER_NO_GROUP,
  PREFIX_GROUP
} from './BookSourceManageModel';
import { HosColors, HosType, HosRadius, HosSpacing } from '../../../theme/HosTokens';

const TOP_BAR_HEIGHT: number = 52;
const WARN_COLOR: ResourceColor = HosColors.warning;
const MAX_IMPORT_BYTES: number = 16 * 1024 * 1024;

/** 分组名输入弹层的三种模式（对应上游 TextListInputDialog 的两个入口 + 分组管理重命名） */
const GROUP_DIALOG_ADD: number = 1;
const GROUP_DIALOG_REMOVE: number = 2;
const GROUP_DIALOG_RENAME: number = 3;

@Component
export struct BookSourceManageView {
  @Prop theme: number = ReadTheme.LIGHT;
  onBack: () => void = () => {};
  /** 打开编辑页；空串 = 新建（上游 FAB） */
  onEdit: (sourceUrl: string) => void = () => {};
  /** 打开书源调试页（上游行菜单「调试」） */
  onOpenDebug: (sourceUrl: string) => void = () => {};

  @State items: BookSource[] = [];
  @State rows: BookSourceRow[] = [];
  @State groups: BookSourceGroup[] = [];
  @State selected: string[] = [];
  @State searchKey: string = '';
  @State isSearch: boolean = false;
  @State filter: string = '';
  @State filterName: string = '全部';
  @State sort: string = BookSourceSort.Default;
  @State ascending: boolean = true;
  @State groupByDomain: boolean = false;
  @State loading: boolean = true;
  @State errorMessage: string = '';
  @State reloadTick: number = 0;

  /** 弹层可见性 */
  @State filterSheetVisible: boolean = false;
  @State filterSheetSearch: string = '';
  @State groupSheetVisible: boolean = false;
  @State importSheetVisible: boolean = false;
  @State importText: string = '';
  @State groupDialogVisible: boolean = false;
  @State groupDialogMode: number = GROUP_DIALOG_ADD;
  @State groupDialogText: string = '';
  @State groupDialogOld: string = '';

  private model: BookSourceManageModel | null = null;

  aboutToAppear(): void {
    try {
      this.model = new BookSourceManageModel(AppModule.bookSources,
        (state: BookSourceManageState): void => {
          this.items = state.items;
          this.groups = state.groups;
          this.selected = state.selected;
          this.searchKey = state.searchKey;
          this.isSearch = state.isSearch;
          this.filter = state.filter;
          this.filterName = state.filterName;
          this.sort = state.sort;
          this.ascending = state.ascending;
          this.groupByDomain = state.groupByDomain;
          this.loading = state.loading;
          this.errorMessage = state.error;
          this.rebuildRows();
        });
      this.refresh();
    } catch (err) {
      this.loading = false;
      this.errorMessage = '数据层未就绪：' + (err as Error).message;
    }
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2600 });
  }

  private async refresh(): Promise<void> {
    const model: BookSourceManageModel | null = this.model;
    if (model === null) {
      return;
    }
    await model.refresh();
  }

  /** 按域名分组时插入标题行；顺序沿用模型给出的排序结果 */
  private rebuildRows(): void {
    const rows: BookSourceRow[] = [];
    let last: string = '';
    if (!this.groupByDomain) {
      for (let i = 0; i < this.items.length; i++) {
        const row = new BookSourceRow();
        row.source = this.items[i];
        rows.push(row);
      }
      this.rows = rows;
      return;
    }
    for (let i = 0; i < this.items.length; i++) {
      const source: BookSource = this.items[i];
      const domain: string = this.domainOf(source);
      if (domain !== last) {
        const header = new BookSourceRow();
        header.isHeader = true;
        header.title = domain;
        rows.push(header);
        last = domain;
      }
      const row = new BookSourceRow();
      row.source = source;
      row.domain = domain;
      rows.push(row);
    }
    this.rows = rows;
    this.reloadTick = this.reloadTick + 1;
  }

  private domainOf(source: BookSource): string {
    return BookSourceManageModel.domainOf(source);
  }

  private selectionMode(): boolean {
    return this.selected.length > 0;
  }

  private isSelected(source: BookSource): boolean {
    return this.selected.indexOf(source.bookSourceUrl) >= 0;
  }

  private totalCount(): number {
    return this.items.length;
  }

  private nameText(source: BookSource): string {
    return source.bookSourceName.length > 0 ? source.bookSourceName : source.bookSourceUrl;
  }

  private groupText(source: BookSource): string {
    const group: string | null = source.bookSourceGroup;
    return group === null || group.trim().length === 0 ? '未分组' : group;
  }

  private typeText(type: number): string {
    if (type === 1) {
      return '音频';
    }
    if (type === 2) {
      return '图片';
    }
    if (type === 3) {
      return '文件';
    }
    if (type === 4) {
      return '视频';
    }
    return '文本';
  }

  private rowA11y(source: BookSource): string {
    return this.nameText(source) + '，' + this.groupText(source) + '，' + this.typeText(source.bookSourceType)
      + '，' + (source.enabled ? '已启用' : '未启用')
      + (source.exploreUrl !== null && source.exploreUrl.length > 0
        ? (source.enabledExplore ? '，发现已启用' : '，发现未启用') : '')
      + '，点击切换选择，行内可编辑/更多';
  }

  // ------------------------------------------------------------ 菜单

  @Builder
  sortMenu() {
    Menu() {
      MenuItem({ content: (this.sort === BookSourceSort.Default ? '✓ ' : '') + '手动排序' })
        .onClick(() => {
          this.applySort(BookSourceSort.Default);
        })
      MenuItem({ content: (this.sort === BookSourceSort.Name ? '✓ ' : '') + '按名称' })
        .onClick(() => {
          this.applySort(BookSourceSort.Name);
        })
      MenuItem({ content: (this.sort === BookSourceSort.Url ? '✓ ' : '') + '按 URL' })
        .onClick(() => {
          this.applySort(BookSourceSort.Url);
        })
      MenuItem({ content: (this.sort === BookSourceSort.Weight ? '✓ ' : '') + '智能排序（权重）' })
        .onClick(() => {
          this.applySort(BookSourceSort.Weight);
        })
      MenuItem({ content: (this.sort === BookSourceSort.Update ? '✓ ' : '') + '按最后更新时间' })
        .onClick(() => {
          this.applySort(BookSourceSort.Update);
        })
      MenuItem({ content: (this.sort === BookSourceSort.Enable ? '✓ ' : '') + '按启用状态' })
        .onClick(() => {
          this.applySort(BookSourceSort.Enable);
        })
      MenuItem({ content: (this.sort === BookSourceSort.Respond ? '✓ ' : '') + '按响应时间' })
        .onClick(() => {
          this.applySort(BookSourceSort.Respond);
        })
      MenuItem({ content: (this.ascending ? '✓ ' : '') + '升序' })
        .onClick(() => {
          this.toggleDirection();
        })
      MenuItem({ content: (!this.ascending ? '✓ ' : '') + '降序' })
        .onClick(() => {
          this.toggleDirection();
        })
      MenuItem({ content: (this.groupByDomain ? '✓ ' : '') + '按域名分组' })
        .onClick(() => {
          const model: BookSourceManageModel | null = this.model;
          if (model !== null) {
            model.setGroupByDomain(!this.groupByDomain);
          }
        })
    }
  }

  @Builder
  moreMenu() {
    Menu() {
      MenuItem({ content: '分组管理' })
        .onClick(() => {
          this.groupSheetVisible = true;
        })
      MenuItem({ content: '本地导入' })
        .onClick(() => {
          this.importFromFile();
        })
      MenuItem({ content: '粘贴导入' })
        .onClick(() => {
          this.importSheetVisible = true;
        })
      MenuItem({ content: '二维码导入（暂不支持：需相机/扫码能力）' })
        .enabled(false)
      MenuItem({ content: '网络导入（暂不支持：需 URL 拉取）' })
        .enabled(false)
      MenuItem({ content: '校验书源（暂不支持：需后台校验服务）' })
        .enabled(false)
      MenuItem({ content: '上传到 Web 服务（暂不支持：需内置 Web 服务地址）' })
        .enabled(false)
      MenuItem({ content: '按域名分组' })
        .onClick(() => {
          const model: BookSourceManageModel | null = this.model;
          if (model !== null) {
            model.setGroupByDomain(!this.groupByDomain);
          }
        })
      MenuItem({ content: (this.sort === BookSourceSort.Default ? '✓ ' : '') + '排序：手动' })
        .onClick(() => {
          this.applySort(BookSourceSort.Default);
        })
      MenuItem({ content: (this.sort === BookSourceSort.Name ? '✓ ' : '') + '排序：名称' })
        .onClick(() => {
          this.applySort(BookSourceSort.Name);
        })
      MenuItem({ content: (this.sort === BookSourceSort.Url ? '✓ ' : '') + '排序：URL' })
        .onClick(() => {
          this.applySort(BookSourceSort.Url);
        })
      MenuItem({ content: (this.sort === BookSourceSort.Weight ? '✓ ' : '') + '排序：权重' })
        .onClick(() => {
          this.applySort(BookSourceSort.Weight);
        })
      MenuItem({ content: (this.sort === BookSourceSort.Update ? '✓ ' : '') + '排序：最后更新时间' })
        .onClick(() => {
          this.applySort(BookSourceSort.Update);
        })
      MenuItem({ content: (this.sort === BookSourceSort.Enable ? '✓ ' : '') + '排序：启用状态' })
        .onClick(() => {
          this.applySort(BookSourceSort.Enable);
        })
      MenuItem({ content: (this.sort === BookSourceSort.Respond ? '✓ ' : '') + '排序：响应时间' })
        .onClick(() => {
          this.applySort(BookSourceSort.Respond);
        })
      MenuItem({ content: (this.ascending ? '✓ ' : '') + '升序' })
        .onClick(() => {
          this.toggleDirection();
        })
      MenuItem({ content: (!this.ascending ? '✓ ' : '') + '降序' })
        .onClick(() => {
          this.toggleDirection();
        })
      MenuItem({ content: '全选' })
        .onClick(() => {
          const model: BookSourceManageModel | null = this.model;
          if (model !== null) {
            model.selectAll();
          }
        })
      MenuItem({ content: '导出' })
        .onClick(() => {
          this.exportToFile();
        })
    }
  }

  @Builder
  selectionMoreMenu() {
    Menu() {
      MenuItem({ content: '启用所选' })
        .onClick(() => {
          this.batchEnabled(true);
        })
      MenuItem({ content: '禁用所选' })
        .onClick(() => {
          this.batchEnabled(false);
        })
      MenuItem({ content: '启用发现' })
        .onClick(() => {
          this.batchExplore(true);
        })
      MenuItem({ content: '禁用发现' })
        .onClick(() => {
          this.batchExplore(false);
        })
      MenuItem({ content: '加入分组' })
        .onClick(() => {
          this.openGroupDialog(GROUP_DIALOG_ADD, '');
        })
      MenuItem({ content: '移出分组' })
        .onClick(() => {
          this.openGroupDialog(GROUP_DIALOG_REMOVE, '');
        })
      MenuItem({ content: '置顶' })
        .onClick(() => {
          this.moveToEdge(true);
        })
      MenuItem({ content: '置底' })
        .onClick(() => {
          this.moveToEdge(false);
        })
      MenuItem({ content: '区间选择' })
        .onClick(() => {
          const model: BookSourceManageModel | null = this.model;
          if (model !== null) {
            model.checkInterval();
          }
        })
      MenuItem({ content: '导出所选' })
        .onClick(() => {
          this.exportToFile();
        })
    }
  }

  @Builder
  rowMenu(source: BookSource) {
    Menu() {
      MenuItem({ content: '置顶' })
        .onClick(() => {
          this.rowMoveToEdge(source, true);
        })
      MenuItem({ content: '置底' })
        .onClick(() => {
          this.rowMoveToEdge(source, false);
        })
      if (source.loginUrl !== null && source.loginUrl.length > 0) {
        MenuItem({ content: '登录（暂不支持：需登录页/Cookie）' })
          .enabled(false)
      }
      MenuItem({ content: '搜索（暂不支持：需在线检索）' })
        .enabled(false)
      MenuItem({ content: '调试' })
        .onClick(() => {
          this.onOpenDebug(source.bookSourceUrl);
        })
      MenuItem({ content: '加入分组' })
        .onClick(() => {
          this.singleSelect(source);
          this.openGroupDialog(GROUP_DIALOG_ADD, '');
        })
      MenuItem({ content: '移出分组' })
        .onClick(() => {
          this.singleSelect(source);
          this.openGroupDialog(GROUP_DIALOG_REMOVE, '');
        })
      MenuItem({ content: '删除' })
        .onClick(() => {
          this.singleSelect(source);
          this.confirmDeleteSelection();
        })
      if (source.exploreUrl !== null && source.exploreUrl.length > 0) {
        MenuItem({ content: source.enabledExplore ? '禁用发现' : '启用发现' })
          .onClick(() => {
            this.toggleExplore(source);
          })
      }
    }
  }

  // ------------------------------------------------------------ 动作

  private applySort(sort: string): void {
    const model: BookSourceManageModel | null = this.model;
    if (model !== null) {
      model.setSort(sort);
    }
  }

  private toggleDirection(): void {
    const model: BookSourceManageModel | null = this.model;
    if (model !== null) {
      model.toggleSortDirection();
    }
  }

  private toggleSelection(source: BookSource): void {
    const model: BookSourceManageModel | null = this.model;
    if (model !== null) {
      model.toggleSelection(source.bookSourceUrl);
    }
  }

  private singleSelect(source: BookSource): void {
    const model: BookSourceManageModel | null = this.model;
    if (model !== null) {
      model.clearSelection();
      model.toggleSelection(source.bookSourceUrl);
    }
  }

  private async toggleEnabled(source: BookSource, enabled: boolean): Promise<void> {
    const model: BookSourceManageModel | null = this.model;
    if (model !== null) {
      await model.setEnabled(source.bookSourceUrl, enabled);
    }
  }

  private async toggleExplore(source: BookSource): Promise<void> {
    const model: BookSourceManageModel | null = this.model;
    if (model !== null) {
      this.singleSelect(source);
      await model.setExploreEnabledBatch(!source.enabledExplore);
    }
  }

  private async batchEnabled(enabled: boolean): Promise<void> {
    const model: BookSourceManageModel | null = this.model;
    if (model !== null) {
      await model.setEnabledBatch(enabled);
    }
  }

  private async batchExplore(enabled: boolean): Promise<void> {
    const model: BookSourceManageModel | null = this.model;
    if (model !== null) {
      await model.setExploreEnabledBatch(enabled);
    }
  }

  private async rowMoveToEdge(source: BookSource, toTop: boolean): Promise<void> {
    this.singleSelect(source);
    const model: BookSourceManageModel | null = this.model;
    if (model !== null) {
      await model.moveToEdge(toTop);
      model.clearSelection();
    }
  }

  private async moveToEdge(toTop: boolean): Promise<void> {
    const model: BookSourceManageModel | null = this.model;
    if (model !== null) {
      await model.moveToEdge(toTop);
    }
  }

  private openGroupDialog(mode: number, oldGroup: string): void {
    this.groupDialogMode = mode;
    this.groupDialogOld = oldGroup;
    this.groupDialogText = oldGroup;
    this.groupDialogVisible = true;
  }

  private async confirmGroupDialog(): Promise<void> {
    const model: BookSourceManageModel | null = this.model;
    if (model === null) {
      this.groupDialogVisible = false;
      return;
    }
    const text: string = this.groupDialogText.trim();
    this.groupDialogVisible = false;
    if (text.length === 0 && this.groupDialogMode !== GROUP_DIALOG_RENAME) {
      return;
    }
    if (this.groupDialogMode === GROUP_DIALOG_ADD) {
      await model.addGroup(text);
    } else if (this.groupDialogMode === GROUP_DIALOG_REMOVE) {
      await model.removeGroup(text);
    } else {
      await model.renameGroup(this.groupDialogOld, text);
    }
  }

  private confirmDeleteSelection(): void {
    const count: number = this.selected.length;
    const params: AlertDialogParamWithButtons = {
      title: '删除',
      message: '确定删除选中的 ' + count.toString() + ' 个书源？',
      autoCancel: true,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除',
        fontColor: WARN_COLOR,
        action: () => {
          this.deleteSelection();
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  private async deleteSelection(): Promise<void> {
    const model: BookSourceManageModel | null = this.model;
    if (model !== null) {
      await model.deleteSelection();
      this.toast('已删除');
    }
  }

  private confirmDeleteGroup(group: string): void {
    const params: AlertDialogParamWithButtons = {
      title: '删除分组',
      message: '确定删除分组「' + group + '」吗？只清除分组，不删除书源。',
      autoCancel: true,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除',
        fontColor: WARN_COLOR,
        action: () => {
          const model: BookSourceManageModel | null = this.model;
          if (model !== null) {
            model.deleteGroup(group).then(() => {
              this.toast('已删除分组');
            });
          }
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  // ------------------------------------------------------------ 导入导出

  private async importFromFile(): Promise<void> {
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      this.toast('未获取到应用上下文');
      return;
    }
    const context = host as common.UIAbilityContext;
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['书源文件 (.json, .txt)|.json,.txt'];
      const uris: string[] = await new picker.DocumentViewPicker(context).select(options);
      if (uris.length === 0) {
        return;
      }
      const text: string = await this.readText(uris[0]);
      if (text.trim().length === 0) {
        this.toast('文件内容为空');
        return;
      }
      await this.doImport(text);
    } catch (err) {
      Logger.error('book source import failed: ' + (err as Error).message);
      this.toast('导入失败：' + (err as Error).message);
    }
  }

  private async doImport(text: string): Promise<void> {
    const model: BookSourceManageModel | null = this.model;
    if (model === null) {
      return;
    }
    try {
      const result: BookSourceImportResult = await model.importText(text);
      this.toast(result.summary());
      this.importSheetVisible = false;
      this.importText = '';
    } catch (err) {
      this.toast('导入失败：' + (err as Error).message);
    }
  }

  private async pasteAndImport(): Promise<void> {
    try {
      const data = await pasteboard.getSystemPasteboard().getData();
      this.importText = data.getPrimaryText();
      if (this.importText.trim().length === 0) {
        this.toast('剪贴板为空');
      }
    } catch (err) {
      this.toast('读取剪贴板失败');
    }
  }

  private async readText(uri: string): Promise<string> {
    const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
    try {
      const size: number = await fileIo.stat(file.fd).then((stat) => stat.size);
      if (size <= 0 || size > MAX_IMPORT_BYTES) {
        throw new Error('文件大小异常：' + size.toString());
      }
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      const read: number = await fileIo.read(file.fd, buffer, { offset: 0, length: size });
      const bytes: Uint8Array = new Uint8Array(buffer.slice(0, read));
      return util.TextDecoder.create('utf-8').decodeToString(bytes);
    } finally {
      await fileIo.close(file);
    }
  }

  private async exportToFile(): Promise<void> {
    const model: BookSourceManageModel | null = this.model;
    if (model === null) {
      return;
    }
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      this.toast('未获取到应用上下文');
      return;
    }
    const context = host as common.UIAbilityContext;
    try {
      const text: string = model.exportJson();
      const options = new picker.DocumentSaveOptions();
      options.newFileNames = ['bookSource.json'];
      options.fileSuffixChoices = ['.json'];
      const uris: string[] = await new picker.DocumentViewPicker(context).save(options);
      if (uris.length === 0) {
        return;
      }
      const file = fileIo.openSync(uris[0],
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(file.fd, text);
      } finally {
        fileIo.closeSync(file);
      }
      this.toast('导出成功');
    } catch (err) {
      Logger.error('book source export failed: ' + (err as Error).message);
      this.toast('导出失败：' + (err as Error).message);
    }
  }

  // ------------------------------------------------------------ UI

  @Builder
  topBar() {
    Row() {
      Text(this.selectionMode() ? '✕' : '返回')
        .width(52)
        .textAlign(TextAlign.Center)
        .fontSize(HosType.subtitle1)
        .fontColor(this.colors().accent)
        .padding({ top: 10, bottom: 10 })
        .accessibilityText(this.selectionMode() ? '取消选择' : '返回')
        .onClick(() => {
          if (this.selectionMode()) {
            const model: BookSourceManageModel | null = this.model;
            if (model !== null) {
              model.clearSelection();
            }
          } else {
            this.onBack();
          }
        })

      Column() {
        Text(this.selectionMode()
          ? '已选 ' + this.selected.length.toString() + '/' + this.totalCount().toString()
          : '书源')
          .width('100%')
          .textAlign(TextAlign.Center)
          .fontSize(HosType.title4)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.colors().text)
          .maxLines(1)
          .accessibilityText(this.selectionMode() ? '已选 ' + this.selected.length.toString() + ' 个书源' : '书源')
        if (!this.selectionMode()) {
          Text(this.filterName)
            .width('100%')
            .textAlign(TextAlign.Center)
            .fontSize(HosType.caption)
            .fontColor(this.colors().subText)
            .maxLines(1)
            .accessibilityText('当前分组 ' + this.filterName)
        }
      }
      .layoutWeight(1)

      if (!this.selectionMode()) {
        Row({ space: HosSpacing.xs }) {
          Text('⌕')
            .width(34)
            .constraintSize({ minHeight: 34 })
            .textAlign(TextAlign.Center)
            .fontSize(HosType.title4)
            .fontColor(this.isSearch ? this.colors().accent : this.colors().text)
            .accessibilityText(this.isSearch ? '关闭搜索' : '搜索书源')
            .onClick(() => {
              const model: BookSourceManageModel | null = this.model;
              if (model !== null) {
                model.setSearchMode(!this.isSearch);
              }
            })
          Text('≡')
            .width(34)
            .constraintSize({ minHeight: 34 })
            .textAlign(TextAlign.Center)
            .fontSize(HosType.title4)
            .fontColor(this.filter.length > 0 ? this.colors().accent : this.colors().text)
            .accessibilityText('分组筛选')
            .onClick(() => {
              this.filterSheetVisible = true;
            })
          Text('⋯')
            .width(34)
            .constraintSize({ minHeight: 34 })
            .textAlign(TextAlign.Center)
            .fontSize(HosType.title4)
            .fontColor(this.colors().text)
            .accessibilityText('更多操作')
            .bindMenu(this.moreMenu())
        }
        .width(108)
        .justifyContent(FlexAlign.End)
      } else {
        Text('删除')
          .width(56)
          .textAlign(TextAlign.Center)
          .fontSize(HosType.body2)
          .fontColor(WARN_COLOR)
          .padding({ top: 10, bottom: 10 })
          .accessibilityText('删除选中的书源')
          .onClick(() => {
            this.confirmDeleteSelection();
          })
      }
    }
    .width('100%')
    .height(TOP_BAR_HEIGHT)
    .padding({ left: 8, right: 10 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  searchBar() {
    Row({ space: HosSpacing.sm }) {
      TextInput({ placeholder: '搜索书源', text: this.searchKey })
        .layoutWeight(1)
        .constraintSize({ minHeight: 36 })
        .fontSize(HosType.body2)
        .backgroundColor(this.colors().background)
        .onChange((value: string) => {
          const model: BookSourceManageModel | null = this.model;
          if (model !== null) {
            model.setSearch(value);
          }
        })
      Text('清除')
        .fontSize(HosType.body2)
        .fontColor(this.colors().accent)
        .onClick(() => {
          const model: BookSourceManageModel | null = this.model;
          if (model !== null) {
            model.setSearch('');
          }
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 6 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  selectionBar() {
    Row({ space: HosSpacing.md }) {
      Text('已选 ' + this.selected.length.toString() + ' 项')
        .fontSize(HosType.body3)
        .fontColor(this.colors().subText)
        .layoutWeight(1)
      Text('全选')
        .fontSize(HosType.body3)
        .fontColor(this.colors().accent)
        .onClick(() => {
          const model: BookSourceManageModel | null = this.model;
          if (model !== null) {
            model.selectAll();
          }
        })
      Text('反选')
        .fontSize(HosType.body3)
        .fontColor(this.colors().accent)
        .onClick(() => {
          const model: BookSourceManageModel | null = this.model;
          if (model !== null) {
            model.invertSelection();
          }
        })
      Text('更多')
        .fontSize(HosType.body3)
        .fontColor(this.colors().accent)
        .bindMenu(this.selectionMoreMenu())
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  headerRow(row: BookSourceRow) {
    Text(row.title)
      .width('100%')
      .fontSize(HosType.body3)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.colors().subText)
      .padding({ left: 4, top: 10, bottom: 4 })
      .accessibilityText('分组 ' + row.title)
  }

  @Builder
  sourceRow(row: BookSourceRow) {
    if (row.source !== null) {
      Row() {
        if (this.selectionMode()) {
          Text(this.isSelected(row.source) ? '☑' : '☐')
            .fontSize(HosType.title4)
            .fontColor(this.colors().accent)
            .padding({ right: 8 })
        }
        Column() {
          Text(this.nameText(row.source))
            .width('100%')
            .fontSize(HosType.subtitle1)
            .fontWeight(FontWeight.Medium)
            .fontColor(row.source.enabled ? this.colors().text : this.colors().subText)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Row({ space: HosSpacing.sm }) {
            Text(this.groupText(row.source))
              .fontSize(HosType.caption)
              .fontColor(this.colors().subText)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.typeText(row.source.bookSourceType))
              .fontSize(HosType.caption)
              .fontColor(this.colors().accent)
              .backgroundColor(HosColors.selectionContainer)
              .borderRadius(HosRadius.grid)
              .padding({ left: 4, right: 4, top: 1, bottom: 1 })
            if (row.source.exploreUrl !== null && row.source.exploreUrl.length > 0) {
              Text('●')
                .fontSize(HosType.caption)
                .fontColor(row.source.enabledExplore ? HosColors.success : HosColors.warning)
            }
            if (row.domain.length > 0) {
              Text(row.domain)
                .fontSize(HosType.caption)
                .fontColor(this.colors().subText)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }
          .width('100%')
          .margin({ top: 4 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .accessibilityText(this.rowA11y(row.source))
        .onClick(() => {
          this.toggleSelection(row.source);
        })

        Text('编辑')
          .fontSize(HosType.body3)
          .fontColor(this.colors().accent)
          .padding({ left: 8, right: 8, top: 8, bottom: 8 })
          .accessibilityText('编辑书源 ' + this.nameText(row.source))
          .onClick(() => {
            this.onEdit(row.source.bookSourceUrl);
          })
        Toggle({ type: ToggleType.Switch, isOn: row.source.enabled })
          .selectedColor(this.colors().accent)
          .accessibilityText((row.source.enabled ? '停用书源 ' : '启用书源 ') + this.nameText(row.source))
          .onChange((isOn: boolean) => {
            this.toggleEnabled(row.source, isOn);
          })
        Text('⋯')
          .width(28)
          .constraintSize({ minHeight: 34 })
          .textAlign(TextAlign.Center)
          .fontSize(HosType.subtitle1)
          .fontColor(this.colors().subText)
          .accessibilityText('书源更多操作 ' + this.nameText(row.source))
          .bindMenu(this.rowMenu(row.source))
      }
      .width('100%')
      .padding({ left: 14, right: 6, top: 10, bottom: 10 })
      .backgroundColor(this.colors().surface)
      .borderRadius(HosRadius.grid)
      .margin({ bottom: 8 })
    }
  }

  @Builder
  emptyState() {
    Column() {
      Text(this.errorMessage.length > 0 ? this.errorMessage
        : (this.items.length === 0 ? '还没有书源，点右下角「+」新建或从「更多」导入' : '没有匹配的书源'))
        .fontSize(HosType.body2)
        .fontColor(this.colors().subText)
        .textAlign(TextAlign.Center)
        .padding(24)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  filterSheet() {
    Column() {
      Text('分组')
        .width('100%')
        .fontSize(HosType.subtitle1)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
        .padding({ bottom: 8 })
      TextInput({ placeholder: '搜索分组', text: this.filterSheetSearch })
        .width('100%')
        .constraintSize({ minHeight: 36 })
        .fontSize(HosType.body2)
        .backgroundColor(this.colors().background)
        .onChange((value: string) => {
          this.filterSheetSearch = value;
        })
      Scroll() {
        Column() {
          Text('默认分组')
            .width('100%')
            .fontSize(HosType.body3)
            .fontColor(this.colors().subText)
            .margin({ top: 10, bottom: 6 })
          Flex({ wrap: FlexWrap.Wrap }) {
            this.filterChip('', '全部')
            this.filterChip(FILTER_ENABLED, '已启用')
            this.filterChip(FILTER_DISABLED, '未启用')
            this.filterChip(FILTER_LOGIN, '需要登录')
            this.filterChip(FILTER_NO_GROUP, '未分组')
            this.filterChip(FILTER_ENABLED_EXPLORE, '已启用发现')
            this.filterChip(FILTER_DISABLED_EXPLORE, '未启用发现')
          }
          .width('100%')

          Text('其他分组')
            .width('100%')
            .fontSize(HosType.body3)
            .fontColor(this.colors().subText)
            .margin({ top: 12, bottom: 6 })
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.visibleGroups(), (group: BookSourceGroup) => {
              Text(group.groupName + ' (' + group.count.toString() + ')')
                .fontSize(HosType.body3)
                .fontColor(this.filter === PREFIX_GROUP + group.groupName
                  ? HosColors.onEmphasize : this.colors().text)
                .backgroundColor(this.filter === PREFIX_GROUP + group.groupName
                  ? this.colors().accent : this.colors().background)
                .borderRadius(13)
                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .margin({ right: 8, bottom: 8 })
                .accessibilityText('分组 ' + group.groupName + '，' + group.count.toString() + ' 个书源')
                .onClick(() => {
                  this.pickFilter(PREFIX_GROUP + group.groupName);
                })
            }, (group: BookSourceGroup) => group.groupName + '|' + group.count.toString())
          }
          .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .margin({ top: 4 })

      Text('关闭')
        .width('100%')
        .textAlign(TextAlign.Center)
        .fontSize(HosType.body2)
        .fontColor(this.colors().accent)
        .padding({ top: 10, bottom: 6 })
        .accessibilityText('关闭分组筛选')
        .onClick(() => {
          this.filterSheetVisible = false;
        })
    }
    .width('100%')
    .height('62%')
    .padding({ left: 16, right: 16, top: 14 })
    .backgroundColor(this.colors().surface)
    .borderRadius({ topLeft: 16, topRight: 16 })
  }

  private visibleGroups(): BookSourceGroup[] {
    const key: string = this.filterSheetSearch.trim().toLowerCase();
    if (key.length === 0) {
      return this.groups;
    }
    const out: BookSourceGroup[] = [];
    for (let i = 0; i < this.groups.length; i++) {
      if (this.groups[i].groupName.toLowerCase().indexOf(key) >= 0) {
        out.push(this.groups[i]);
      }
    }
    return out;
  }

  @Builder
  filterChip(value: string, label: string) {
    Text(label)
      .fontSize(HosType.body3)
      .fontColor(this.filter === value ? HosColors.onEmphasize : this.colors().text)
      .backgroundColor(this.filter === value ? this.colors().accent : this.colors().background)
      .borderRadius(13)
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .margin({ right: 8, bottom: 8 })
      .accessibilityText(label + (this.filter === value ? '，已选中' : '，未选中'))
      .onClick(() => {
        this.pickFilter(value);
      })
  }

  private pickFilter(value: string): void {
    const model: BookSourceManageModel | null = this.model;
    if (model !== null) {
      model.setFilter(value);
      model.clearSelection();
    }
    this.filterSheetVisible = false;
  }

  @Builder
  groupSheet() {
    Column() {
      Row() {
        Text('分组管理')
          .layoutWeight(1)
          .fontSize(HosType.subtitle1)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.colors().text)
        Text('关闭')
          .fontSize(HosType.body2)
          .fontColor(this.colors().accent)
          .accessibilityText('关闭分组管理')
          .onClick(() => {
            this.groupSheetVisible = false;
          })
      }
      .width('100%')
      .padding({ bottom: 8 })

      if (this.groups.length === 0) {
        Text('还没有分组')
          .fontSize(HosType.body2)
          .fontColor(this.colors().subText)
          .padding(16)
      } else {
        List() {
          ForEach(this.groups, (group: BookSourceGroup) => {
            ListItem() {
              Row() {
                Column() {
                  Text(group.groupName)
                    .fontSize(HosType.body2)
                    .fontColor(this.colors().text)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(group.count.toString() + ' 个书源')
                    .fontSize(HosType.caption)
                    .fontColor(this.colors().subText)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                Text('重命名')
                  .fontSize(HosType.body3)
                  .fontColor(this.colors().accent)
                  .padding(6)
                  .accessibilityText('重命名分组 ' + group.groupName)
                  .onClick(() => {
                    this.openGroupDialog(GROUP_DIALOG_RENAME, group.groupName);
                  })
                Text('删除')
                  .fontSize(HosType.body3)
                  .fontColor(WARN_COLOR)
                  .padding(6)
                  .accessibilityText('删除分组 ' + group.groupName)
                  .onClick(() => {
                    this.confirmDeleteGroup(group.groupName);
                  })
              }
              .width('100%')
              .padding({ top: 8, bottom: 8 })
            }
          }, (group: BookSourceGroup) => group.groupName)
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('60%')
    .padding({ left: 16, right: 16, top: 14 })
    .backgroundColor(this.colors().surface)
    .borderRadius({ topLeft: 16, topRight: 16 })
  }

  @Builder
  groupDialog() {
    Column() {
      Text(this.groupDialogMode === GROUP_DIALOG_ADD ? '加入分组'
        : (this.groupDialogMode === GROUP_DIALOG_REMOVE ? '移出分组' : '重命名分组'))
        .fontSize(HosType.subtitle1)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
      TextInput({ placeholder: '分组名', text: this.groupDialogText })
        .width('100%')
        .constraintSize({ minHeight: 38 })
        .fontSize(HosType.body2)
        .margin({ top: 10 })
        .onChange((value: string) => {
          this.groupDialogText = value;
        })
      if (this.groups.length > 0) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.groups, (group: BookSourceGroup) => {
            Text(group.groupName)
              .fontSize(HosType.caption)
              .fontColor(this.colors().accent)
              .borderRadius(HosRadius.grid)
              .backgroundColor(this.colors().background)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .margin({ right: 6, top: 6 })
              .onClick(() => {
                this.groupDialogText = group.groupName;
              })
          }, (group: BookSourceGroup) => 'dg:' + group.groupName)
        }
        .width('100%')
        .margin({ top: 4 })
      }
      Row({ space: 18 }) {
        Text('取消')
          .fontSize(HosType.body2)
          .fontColor(this.colors().subText)
          .onClick(() => {
            this.groupDialogVisible = false;
          })
        Text('确定')
          .fontSize(HosType.body2)
          .fontColor(this.colors().accent)
          .onClick(() => {
            this.confirmGroupDialog();
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .margin({ top: 14 })
    }
    .width('82%')
    .padding(16)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
  }

  @Builder
  importSheet() {
    Column() {
      Text('导入书源')
        .width('100%')
        .fontSize(HosType.subtitle1)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
      Text('粘贴书源 JSON，或从文件导入（网络 URL 导入依赖在线抓取，暂不支持）')
        .width('100%')
        .fontSize(HosType.caption)
        .fontColor(this.colors().subText)
        .margin({ top: 4, bottom: 8 })
      TextArea({ placeholder: '粘贴书源 JSON / JSON 数组', text: $$this.importText })
        .width('100%')
        .height(160)
        .fontSize(HosType.body2)
        .backgroundColor(this.colors().background)
        .onChange((value: string) => {
          this.importText = value;
        })
      Row({ space: 16 }) {
        Text('文件导入')
          .fontSize(HosType.body2)
          .fontColor(this.colors().accent)
          .onClick(() => {
            this.importFromFile();
          })
        Text('粘贴')
          .fontSize(HosType.body2)
          .fontColor(this.colors().accent)
          .onClick(() => {
            this.pasteAndImport();
          })
        Blank()
        Text('取消')
          .fontSize(HosType.body2)
          .fontColor(this.colors().subText)
          .onClick(() => {
            this.importSheetVisible = false;
          })
        Text('确定')
          .fontSize(HosType.body2)
          .fontColor(this.importText.trim().length > 0 ? this.colors().accent : this.colors().subText)
          .onClick(() => {
            if (this.importText.trim().length > 0) {
              this.doImport(this.importText);
            }
          })
      }
      .width('100%')
      .margin({ top: 10 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .backgroundColor(this.colors().surface)
    .borderRadius({ topLeft: 16, topRight: 16 })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.topBar()
        if (this.isSearch && !this.selectionMode()) {
          this.searchBar()
        }
        if (this.loading && this.items.length === 0) {
          Column() {
            LoadingProgress().width(36).height(36).color(this.colors().accent)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.items.length === 0) {
          this.emptyState()
        } else {
          List() {
            ForEach(this.rows, (row: BookSourceRow) => {
              ListItem() {
                if (row.isHeader) {
                  this.headerRow(row)
                } else {
                  this.sourceRow(row)
                }
              }
            }, (row: BookSourceRow) => row.isHeader
              ? 'h:' + row.title
              : row.source.bookSourceUrl + '|'
                + (row.source.enabled ? '1' : '0') + '|'
                + (this.isSelected(row.source) ? '1' : '0') + '|'
                + this.reloadTick.toString() + '|' + row.domain)
          }
          .width('100%')
          .layoutWeight(1)
          .padding({ left: 16, right: 16, top: 4 })
          .scrollBar(BarState.Auto)
        }

        if (this.selectionMode()) {
          this.selectionBar()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.colors().background)

      if (!this.selectionMode()) {
        Row() {
          Button('+')
            .width(52)
            .constraintSize({ minHeight: 52 })
            .fontSize(26)
            .fontColor(HosColors.onEmphasize)
            .backgroundColor(this.colors().accent)
            .borderRadius(26)
            .accessibilityText('新建书源')
            .onClick(() => {
              this.onEdit('');
            })
        }
        .width('100%')
        .padding({ right: 20, bottom: 24 })
        .justifyContent(FlexAlign.End)
      }

      if (this.filterSheetVisible) {
        Column() {
          this.filterSheet()
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.End)
        .backgroundColor(HosColors.maskLight)
      }
      if (this.groupSheetVisible) {
        Column() {
          this.groupSheet()
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.End)
        .backgroundColor(HosColors.maskLight)
      }
      if (this.importSheetVisible) {
        Column() {
          this.importSheet()
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.End)
        .backgroundColor(HosColors.maskLight)
      }
      if (this.groupDialogVisible) {
        Column() {
          this.groupDialog()
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(HosColors.maskLight)
      }
    }
    .width('100%')
    .height('100%')
  }
}
