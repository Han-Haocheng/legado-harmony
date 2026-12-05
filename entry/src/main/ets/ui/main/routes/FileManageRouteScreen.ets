import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { ReadTheme } from '../../../common/Constants';
import { ROUTE_FILE_MANAGE } from '../MainNavKey';
import { MainNavBackGate } from '../MainNavBackGate';
import { Logger } from '../../../utils/AppLog';
import { ListDataSource } from './ListDataSource';
import { HosType } from '../../theme/HosTokens';
import { WidgetColors } from '../../widget/WidgetTheme';
import { AppToast } from '../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 文件管理（body）。上游：ui/file/FileManageActivity.kt + FileManageViewModel.kt（独立 Activity）。
 * 上游根目录 rootDoc = getExternalFilesDir(null).parentFile；本端取应用沙箱 filesDir
 * （鸿蒙没有「外部私有目录」这一层，读法见 help/storage/Backup.ets:291）。
 *
 * 只出 body：标题与返回由宿主单一 Navigation 的 NavDestination 承担。
 * 页内唯一的层级是「进目录 / 回上级」，回上级通过 MainNavBackGate 接管一次系统返回，
 * 栈本身不参与 —— 出根目录时闸门返回 false，交给系统弹栈。
 *
 * 组件映射：RecyclerView → List + ListItem + LazyForEach；SearchView → Search；
 * 加载 / 空目录 → LoadingProgress / List 内空态。
 * 只做浏览：删除会破坏用户数据，上游由确认框 + ViewModel 承担，本页不提供半个删除入口。
 */

class FileEntry {
  name: string = '';
  fullPath: string = '';
  isDir: boolean = false;
  size: number = 0;
}

@Component
export struct FileManageRouteScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State currentPath: string = '';
  @State loading: boolean = true;
  @State loadError: string = '';
  @State keyword: string = '';
  @State dirCount: number = 0;
  @State fileCount: number = 0;
  @State shownCount: number = 0;
  @State pathLabel: string = '';

  private rootPath: string = '';
  private allEntries: FileEntry[] = [];
  private source: ListDataSource = new ListDataSource([]);

  aboutToAppear(): void {
    MainNavBackGate.register(ROUTE_FILE_MANAGE, () => {
      if (this.currentPath.length > 0 && this.currentPath !== this.rootPath) {
        this.goParent();
        return true;
      }
      return false;
    });
    const host: common.Context | undefined = this.getUIContext().getHostContext();
    if (host === undefined) {
      this.loading = false;
      this.loadError = '拿不到应用上下文，无法读取沙箱目录';
      return;
    }
    this.rootPath = host.filesDir;
    this.openDir(this.rootPath);
  }

  aboutToDisappear(): void {
    MainNavBackGate.clear(ROUTE_FILE_MANAGE);
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  private textColor(): ResourceColor {
    return this.colors().text;
  }

  private subColor(): ResourceColor {
    return this.colors().subText;
  }

  private bg(): ResourceColor {
    return this.colors().background;
  }

  private surface(): ResourceColor {
    return this.colors().surface;
  }


  private sizeText(size: number): string {
    if (size < 1024) {
      return size.toString() + ' B';
    }
    if (size < 1024 * 1024) {
      return (size / 1024).toFixed(1) + ' KB';
    }
    if (size < 1024 * 1024 * 1024) {
      return (size / (1024 * 1024)).toFixed(1) + ' MB';
    }
    return (size / (1024 * 1024 * 1024)).toFixed(2) + ' GB';
  }

  /** 面包屑：沙箱绝对路径压成「应用文件目录 / 子目录…」 */
  private pathText(): string {
    if (this.rootPath.length === 0) {
      return '';
    }
    if (this.currentPath === this.rootPath) {
      return '应用文件目录';
    }
    if (this.currentPath.startsWith(this.rootPath)) {
      return '应用文件目录' + this.currentPath.substring(this.rootPath.length);
    }
    return this.currentPath;
  }

  private openDir(path: string): void {
    const dirs: FileEntry[] = [];
    const files: FileEntry[] = [];
    let names: string[] = [];
    this.loading = true;
    try {
      names = fileIo.listFileSync(path);
    } catch (err) {
      const message: string = (err as Error).message;
      Logger.error('FileManageRouteScreen.list failed: ' + message);
      this.loading = false;
      this.loadError = '读取目录失败：' + message;
      return;
    }
    for (const name of names) {
      const entry: FileEntry = new FileEntry();
      entry.name = name;
      entry.fullPath = path + '/' + name;
      try {
        const stat: fileIo.Stat = fileIo.statSync(entry.fullPath);
        entry.isDir = stat.isDirectory();
        entry.size = stat.size;
      } catch (err) {
        // 单条目 stat 失败（权限 / 并发删除）时按普通文件列出，不让整页失败
        Logger.warn('FileManageRouteScreen.stat failed: ' + entry.fullPath);
        entry.isDir = false;
      }
      if (entry.isDir) {
        dirs.push(entry);
      } else {
        files.push(entry);
      }
    }
    dirs.sort((a: FileEntry, b: FileEntry): number => a.name.localeCompare(b.name));
    files.sort((a: FileEntry, b: FileEntry): number => a.name.localeCompare(b.name));
    const merged: FileEntry[] = [];
    for (const dir of dirs) {
      merged.push(dir);
    }
    for (const file of files) {
      merged.push(file);
    }
    this.allEntries = merged;
    this.dirCount = dirs.length;
    this.fileCount = files.length;
    this.currentPath = path;
    this.pathLabel = this.pathText();
    this.loadError = '';
    this.loading = false;
    this.applyFilter();
  }

  private applyFilter(): void {
    const keyword: string = this.keyword.trim().toLowerCase();
    const shown: FileEntry[] = [];
    for (const entry of this.allEntries) {
      if (keyword.length === 0 || entry.name.toLowerCase().indexOf(keyword) >= 0) {
        shown.push(entry);
      }
    }
    this.shownCount = shown.length;
    this.source.reset(shown as Object[]);
  }

  private goParent(): void {
    if (this.currentPath.length === 0 || this.currentPath === this.rootPath) {
      return;
    }
    const index: number = this.currentPath.lastIndexOf('/');
    if (index <= this.rootPath.length) {
      this.openDir(this.rootPath);
      return;
    }
    this.openDir(this.currentPath.substring(0, index));
  }

  private open(entry: FileEntry): void {
    if (entry.isDir) {
      this.keyword = '';
      this.openDir(entry.fullPath);
      return;
    }
    AppToast.show(entry.name + ' · ' + this.sizeText(entry.size) + '\n' + entry.fullPath);
  }

  @Builder
  fileRow(item: Object) {
    ListItem() {
      Row() {
        Text((item as FileEntry).isDir ? '📁' : '📄')
          .fontSize(HosType.subtitle1)
          .width(24)
        Column() {
          Text((item as FileEntry).name)
            .fontSize(HosType.subtitle1)
            .fontColor(this.textColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text((item as FileEntry).isDir ? '目录' : this.sizeText((item as FileEntry).size))
            .fontSize(HosType.caption)
            .fontColor(this.subColor())
            .width('100%')
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Text((item as FileEntry).isDir ? '›' : '')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).outline)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .accessibilityText(((item as FileEntry).isDir ? '目录 ' : '文件 ') + (item as FileEntry).name)
      .onClick(() => {
        this.open(item as FileEntry);
      })
    }
  }

  build() {
    Column() {
      Row() {
        Text(this.pathLabel)
          .fontSize(HosType.caption)
          .fontColor(this.subColor())
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.currentPath.length > 0 && this.currentPath !== this.rootPath) {
          Text('上一级')
            .fontSize(HosType.body2)
            .fontColor(this.textColor())
            .padding({ left: 10, right: 4, top: 4, bottom: 4 })
            .accessibilityText('返回上一级目录')
            .onClick(() => {
              this.goParent();
            })
        }
      }
      .width('100%')
      .padding({ left: 16, right: 12, top: 10, bottom: 6 })

      Search({ value: $$this.keyword, placeholder: '按文件名过滤当前目录' })
        .height(38)
        .margin({ left: 12, right: 12, bottom: 6 })
        .onChange((value: string) => {
          this.keyword = value;
          this.applyFilter();
        })
        .onSubmit((value: string) => {
          this.keyword = value;
          this.applyFilter();
        })

      if (this.loading) {
        Column() {
          LoadingProgress().width(36).height(36)
          Text('正在读取目录…')
            .fontSize(HosType.body2)
            .fontColor(this.subColor())
            .margin({ top: 8 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.loadError.length > 0) {
        Column() {
          Text('目录读不出来')
            .fontSize(HosType.subtitle1)
            .fontColor(this.textColor())
          Text(this.loadError)
            .fontSize(HosType.body3)
            .fontColor(KitTheme.scheme(this.kitRevision).primary)
            .margin({ top: 8 })
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding({ left: 24, right: 24 })
      } else {
        List() {
          if (this.shownCount === 0) {
            ListItem() {
              Column() {
                Text(this.keyword.length > 0 ? '当前目录没有匹配的文件' : '这个目录是空的')
                  .fontSize(HosType.subtitle1)
                  .fontColor(this.textColor())
                Text(this.keyword.length > 0
                  ? '换个关键词试试'
                  : '应用沙箱里还没有写入文件；导入本地书籍后这里会出现内容')
                  .fontSize(HosType.body3)
                  .fontColor(this.subColor())
                  .margin({ top: 8 })
                  .textAlign(TextAlign.Center)
              }
              .width('100%')
              .height(220)
              .justifyContent(FlexAlign.Center)
              .padding({ left: 32, right: 32 })
            }
          } else {
            LazyForEach(this.source, (item: Object) => {
              this.fileRow(item)
            }, (item: Object) => (item as FileEntry).fullPath)
          }
          ListItem() {
            // ArkUI 限制：Blank 不能直接放 ListItem
            Column().height(24)
          }
        }
        .layoutWeight(1)
        .width('100%')
        .backgroundColor(this.surface())
        .scrollBar(BarState.Off)
        .divider({ strokeWidth: 1, color: KitTheme.scheme(this.kitRevision).outlineVariant })
      }

      Text('共 ' + this.dirCount.toString() + ' 个目录、' + this.fileCount.toString() + ' 个文件'
        + (this.keyword.length > 0 ? '（匹配 ' + this.shownCount.toString() + ' 项）' : ''))
        .fontSize(HosType.caption)
        .fontColor(this.subColor())
        .width('100%')
        .padding({ left: 16, right: 16, top: 6, bottom: 10 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.bg())
  }
}