/**
 * 导入书籍（本地文件）。上游：ui/book/import/local/ImportBookScreen.kt（583 行）+ ImportBookViewModel.kt。
 *
 * 组件映射（docs/ui-baseline.md §4）：
 *   Scaffold + GlassMediumFlexibleTopAppBar（返回 / 搜索 / 更多）→ 页内顶栏 Row
 *   SearchBar / OutlinedTextField                            → TextInput（条件显示）
 *   LazyColumn 文件列表（勾选 / 名称 / 大小 / 后缀）           → List + ListItem
 *   BottomBar（加入书架 / 删除）× 多选                         → 底部操作条
 *   DropdownMenu（排序 / 全选 / 反选 / 清空 / 扫描文件夹）      → bindMenu（MenuElement[]）
 *   AppModalBottomSheet（重命名规则）                          → 不可用（见清单 14）
 *
 * 功能点清单：
 *   [x] 1. 选择文件（系统文件选择器，多选 ≤20，书籍后缀过滤）
 *   [x] 2. 待导入列表（文件名 / 大小 / 后缀）
 *   [x] 3. 名称搜索过滤
 *   [x] 4. 排序：名称 / 大小 / 时间，并写回导入设置（localBookImportSort）
 *   [x] 5. 多选：点行勾选 / 全选 / 反选 / 清空
 *   [x] 6. 加入书架：真实导入（AppModule.importer.importGivenFiles → ImportService 流水线）
 *   [x] 7. 删除选中（从待导入列表移除，不动文件）
 *   [x] 8. 返回宿主
 *   [x] 9. 导入完成回调（宿主据此刷新书架）
 *   [ ] 10. 目录层级浏览（FolderPicked / NavigateToLevel）：不可用 —— DocumentViewPicker 本端只接文件多选，
 *          未接文件夹选择；ImportPlatform 只按给定 uri 列表规划，无目录遍历层
 *   [ ] 11. 扫描文件夹（ScanFolder）：不可用 —— 同 10
 *   [ ] 12. 当前文件夹按漫画导入（ImportCurrentFolderAsManga）：不可用 —— 依赖目录遍历 + 漫画书架类型写入，未移植
 *   [ ] 13. 压缩包条目挑选（ArchiveEntrySelected / ImportArchiveConfirmed）：不可用 —— 压缩包由
 *          ImportPlatform.prepare 整包解压导入，逐条目挑选对话框未移植
 *   [ ] 14. 导入文件名 JS 规则（SetFileNameRule）：不可用 —— 端上无 JS 规则引擎（rhino 未移植）
 *   [ ] 15. 单本「是否加入书架」确认弹窗：不可用 —— 本端为批量导入流程，单本确认未移植
 *
 * 数据：AppModule.importer（ImportService 单例）的 importGivenFiles(uris) —— 与书架「导入本地书籍」
 *   共用同一条导入流水线（含 scheduleChapterParse 补目录、enrichEpubInfo 补 EPUB 元信息、部分失败容错）。
 *   本页只做「选文件 + 编排 + 展示」，不新造数据层；排序落 ImportBookSettingsRepository。
 */
import { picker } from '@kit.CoreFileKit';
import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { AppModule } from '../../../di/AppModule';
import { Book } from '../../../data/entities/Book';
import { HosColors, HosRadius, HosSizes, HosType } from '../../theme/HosTokens';
import { Logger } from '../../../utils/AppLog';
import { AppToast } from '../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

const SORT_NAME: number = 0;
const SORT_SIZE: number = 1;
const SORT_TIME: number = 2;

class PickedFile {
  uri: string = '';
  name: string = '';
  size: number = 0;
  modified: number = 0;
  selected: boolean = true;

  constructor(uri: string, name: string, size: number, modified: number, selected: boolean) {
    this.uri = uri;
    this.name = name;
    this.size = size;
    this.modified = modified;
    this.selected = selected;
  }
}

@Component
export struct ImportBookScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  onBack: () => void = () => {};
  onImported: (count: number) => void = () => {};

  @State private items: PickedFile[] = [];
  @State private query: string = '';
  @State private showSearch: boolean = false;
  @State private sortMode: number = SORT_NAME;
  @State private importing: boolean = false;


  aboutToAppear(): void {
    this.loadSortMode();
  }

  private async loadSortMode(): Promise<void> {
    try {
      const settings = AppModule.importBookSettingsRepository.currentSettings;
      this.sortMode = settings.localBookImportSort;
    } catch (error) {
      Logger.warn('ImportBookScreen.loadSortMode failed: ' + (error as Error).message);
    }
  }

  private async saveSortMode(mode: number): Promise<void> {
    try {
      await AppModule.importBookSettingsRepository.update((settings) => {
        settings.localBookImportSort = mode;
        return settings;
      });
    } catch (error) {
      Logger.warn('ImportBookScreen.saveSortMode failed: ' + (error as Error).message);
    }
  }

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private suffixOf(name: string): string {
    const dot: number = name.lastIndexOf('.');
    return dot < 0 ? '' : name.substring(dot + 1).toUpperCase();
  }

  private async pickFiles(): Promise<void> {
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 20;
      options.fileSuffixFilters = ['本地书籍 (.txt, .epub, .umd, .pdf, .mobi, .azw3, .azw, .zip, .cbz)'
        + '|.txt,.epub,.umd,.pdf,.mobi,.azw3,.azw,.zip,.cbz'];
      const uris: string[] = await new picker.DocumentViewPicker(this.context()).select(options);
      const added: PickedFile[] = [];
      for (const uri of uris) {
        let exists: boolean = false;
        for (const old of this.items) {
          if (old.uri === uri) {
            exists = true;
            break;
          }
        }
        if (exists) {
          continue;
        }
        added.push(await this.probe(uri));
      }
      this.items = this.items.concat(added);
      if (added.length === 0) {
        AppToast.show('没有新增文件');
      }
    } catch (error) {
      const message: string = (error as Error).message;
      Logger.warn('ImportBookScreen.pickFiles failed: ' + message);
      AppToast.show('选择文件取消或失败：' + message);
    }
  }

  private async probe(uri: string): Promise<PickedFile> {
    let name: string = uri;
    const slash: number = uri.lastIndexOf('/');
    if (slash >= 0) {
      name = uri.substring(slash + 1);
    }
    try {
      name = decodeURIComponent(name);
    } catch (error) {
      Logger.warn('ImportBookScreen.probe decode failed: ' + (error as Error).message);
    }
    let size: number = 0;
    let modified: number = 0;
    try {
      const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      try {
        const stat = await fileIo.stat(file.fd);
        size = stat.size;
        modified = stat.mtime;
      } finally {
        await fileIo.close(file);
      }
    } catch (error) {
      Logger.warn('ImportBookScreen.probe stat failed: ' + (error as Error).message);
    }
    return new PickedFile(uri, name, size, modified, true);
  }

  private visible(): PickedFile[] {
    const keyword: string = this.query.trim().toLowerCase();
    const filtered: PickedFile[] = keyword.length === 0 ? this.items.slice() : this.items.filter((item: PickedFile) => {
      return item.name.toLowerCase().indexOf(keyword) >= 0;
    });
    filtered.sort((a: PickedFile, b: PickedFile) => {
      if (this.sortMode === SORT_SIZE) {
        return b.size - a.size;
      }
      if (this.sortMode === SORT_TIME) {
        return b.modified - a.modified;
      }
      return a.name.localeCompare(b.name);
    });
    return filtered;
  }

  private selectedUris(): string[] {
    const uris: string[] = [];
    for (const item of this.items) {
      if (item.selected) {
        uris.push(item.uri);
      }
    }
    return uris;
  }

  private toggle(item: PickedFile): void {
    const next: PickedFile[] = this.items.slice();
    for (let i = 0; i < next.length; i++) {
      if (next[i].uri === item.uri) {
        next[i] = new PickedFile(item.uri, item.name, item.size, item.modified, !item.selected);
      }
    }
    this.items = next;
  }

  private selectAll(selected: boolean): void {
    this.items = this.items.map((item: PickedFile) => {
      return new PickedFile(item.uri, item.name, item.size, item.modified, selected);
    });
  }

  private invertSelection(): void {
    this.items = this.items.map((item: PickedFile) => {
      return new PickedFile(item.uri, item.name, item.size, item.modified, !item.selected);
    });
  }

  private removeSelected(): void {
    const kept: PickedFile[] = this.items.filter((item: PickedFile) => !item.selected);
    const removed: number = this.items.length - kept.length;
    this.items = kept;
    AppToast.show('已从列表移除 ' + removed.toString() + ' 项（未删文件）');
  }

  private async importSelected(): Promise<void> {
    const uris: string[] = this.selectedUris();
    if (uris.length === 0) {
      AppToast.show('先勾选要导入的文件');
      return;
    }
    if (this.importing) {
      return;
    }
    this.importing = true;
    try {
      // 走 ImportService.importGivenFiles：与书架「导入本地书籍」同一套导入 + 后处理
      // （scheduleChapterParse 补目录、enrichEpubInfo 补 EPUB 元信息、部分失败容错）
      const books: Book[] = await AppModule.importer.importGivenFiles(uris);
      AppToast.show('导入完成：' + books.length.toString() + ' 本');
      const importedUris: string[] = uris;
      this.items = this.items.filter((item: PickedFile) => importedUris.indexOf(item.uri) < 0);
      this.onImported(books.length);
    } catch (error) {
      const message: string = (error as Error).message;
      Logger.error('ImportBookScreen.importSelected failed: ' + message);
      AppToast.show('导入失败：' + message);
    } finally {
      this.importing = false;
    }
  }

  private sortLabel(): string {
    if (this.sortMode === SORT_SIZE) {
      return '按大小';
    }
    if (this.sortMode === SORT_TIME) {
      return '按时间';
    }
    return '按名称';
  }

  @Builder
  menu() {
    Menu() {
      MenuItem({ content: '按名称排序' })
        .onChange(() => {
          this.sortMode = SORT_NAME;
          this.saveSortMode(SORT_NAME);
        })
      MenuItem({ content: '按大小排序' })
        .onChange(() => {
          this.sortMode = SORT_SIZE;
          this.saveSortMode(SORT_SIZE);
        })
      MenuItem({ content: '按时间排序' })
        .onChange(() => {
          this.sortMode = SORT_TIME;
          this.saveSortMode(SORT_TIME);
        })
      MenuItem({ content: '全选' })
        .onChange(() => {
          this.selectAll(true);
        })
      MenuItem({ content: '反选' })
        .onChange(() => {
          this.invertSelection();
        })
      MenuItem({ content: '清空勾选' })
        .onChange(() => {
          this.selectAll(false);
        })
    }
  }

  @Builder
  fileMeta(item: PickedFile) {
    Column() {
      Text(item.name)
        .fontSize(HosType.body2)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      Text(this.suffixOf(item.name) + ' · ' + (item.size > 0
        ? (Math.round(item.size / 1024)).toString() + ' KB' : '大小未知'))
        .fontSize(HosType.caption)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
        .width('100%')
        .margin({ top: KitTheme.spacing.xs })
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .margin({ left: KitTheme.spacing.sm })
  }

  build() {
    Column() {
      Row() {
        Text('返回')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.sm })
          .onClick(() => {
            this.onBack();
          })
        Text('导入书籍')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text(this.showSearch ? '收起' : '搜索')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.sm, right: KitTheme.spacing.sm })
          .onClick(() => {
            this.showSearch = !this.showSearch;
            if (!this.showSearch) {
              this.query = '';
            }
          })
        Text(this.sortLabel())
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.sm, right: KitTheme.spacing.lg })
          .bindMenu(this.menu())
      }
      .width('100%')
      .height(HosSizes.topBarHeight)
      .backgroundColor(KitTheme.scheme(this.kitRevision).background)

      if (this.showSearch) {
        TextInput({ text: $$this.query, placeholder: '搜索文件名' })
          .height(HosSizes.mediumButton)
          .fontSize(HosType.body2)
          .margin({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg, bottom: KitTheme.spacing.sm })
          .backgroundColor(HosColors.textFieldBackground)
          .borderRadius(HosRadius.textField)
          .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
          .onChange((value: string) => {
            this.query = value;
          })
      }

      if (this.items.length === 0) {
        Column() {
          Text('还没有选择文件')
            .fontSize(HosType.body1)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          Text('点下方「选择文件」从系统文件管理器挑选；支持 txt / epub / umd / pdf / mobi / zip / cbz。')
            .fontSize(HosType.body3)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
            .textAlign(TextAlign.Center)
            .margin({ top: KitTheme.spacing.sm })
          Text('选择文件')
            .fontSize(HosType.body2)
            .fontColor(KitTheme.scheme(this.kitRevision).primary)
            .constraintSize({ minHeight: HosSizes.touchTarget })
            .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg })
            .backgroundColor(HosColors.componentNormal)
            .borderRadius(HosRadius.button)
            .margin({ top: KitTheme.spacing.lg })
            .onClick(() => {
              this.pickFiles();
            })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: KitTheme.spacing.xs }) {
          ForEach(this.visible(), (item: PickedFile) => {
            ListItem() {
              Row() {
                Checkbox({ name: item.uri })
                  .select(item.selected)
                  .onChange(() => {
                    this.toggle(item);
                  })
                this.fileMeta(item)
              }
              .width('100%')
              .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg, top: KitTheme.spacing.sm, bottom: KitTheme.spacing.sm })
              .onClick(() => {
                this.toggle(item);
              })
            }
          }, (item: PickedFile) => item.uri)
        }
        .width('100%')
        .layoutWeight(1)
        .divider({ strokeWidth: 1, color: KitTheme.scheme(this.kitRevision).outlineVariant })
      }

      Row() {
        Text('选择文件')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.mediumButton)
          .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg })
          .onClick(() => {
            this.pickFiles();
          })
        Text('删除选中')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .height(HosSizes.mediumButton)
          .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
          .onClick(() => {
            this.removeSelected();
          })
        Blank()
        Text(this.importing ? '导入中…' : '加入书架（' + this.selectedUris().length.toString() + '）')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
          .height(HosSizes.mediumButton)
          .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg })
          .backgroundColor(KitTheme.scheme(this.kitRevision).primary)
          .borderRadius(HosRadius.button)
          .onClick(() => {
            this.importSelected();
          })
      }
      .width('100%')
      .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md, top: KitTheme.spacing.sm, bottom: KitTheme.spacing.sm })
      .backgroundColor(KitTheme.scheme(this.kitRevision).background)
      .border({ width: { top: 1 }, color: KitTheme.scheme(this.kitRevision).outlineVariant })

      Text('目录层级浏览 / 扫描文件夹 / 按漫画导入 / 压缩包条目挑选 / 文件名 JS 规则：端上未移植对应能力，暂不可用。')
        .fontSize(HosType.caption)
        .fontColor(KitTheme.scheme(this.kitRevision).outline)
        .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg, bottom: KitTheme.spacing.sm })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(KitTheme.scheme(this.kitRevision).background)
  }
}