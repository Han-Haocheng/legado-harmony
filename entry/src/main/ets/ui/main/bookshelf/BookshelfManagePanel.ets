import { AppModule } from '../../../di/AppModule';
import { Book } from '../../../data/entities/Book';
import { BookGroup } from '../../../data/entities/BookGroup';
import { Logger } from '../../../utils/AppLog';
import { ListDataSource } from '../routes/ListDataSource';
import {
  SHELF_ORDER_ASC,
  SHELF_ORDER_DESC,
  SHELF_SORT_ADDED,
  SHELF_SORT_AUTHOR,
  SHELF_SORT_DOUBLE,
  SHELF_SORT_LATEST,
  SHELF_SORT_MANUAL,
  SHELF_SORT_NAME,
  SHELF_SORT_TIME,
  shelfSortDefaultOrder,
  shelfSortLabel,
  sortBooksByCode
} from './BookshelfViewModel';

/**
 * 书架管理面板（前端面，用鸿蒙标准组件重设计）。
 *
 * 功能对应上游 BookshelfViewModel / BookshelfScreen 的管理动作：
 *   1) 多选与批量：删除、加入分组、手动排序上移/下移（导出见下方「不可用」说明）
 *   2) 排序：与主书架同一套 7 档排序码 + 方向（shelfSortCode / shelfSortOrder，PersistentStorage 持久化），
 *      比较器只走 BookshelfViewModel.sortBooksByCode → BookshelfRepository.sortBooks
 *   3) 分组管理：新建 / 重命名 / 删除（删除前把该组书籍归回未分组）
 *
 * 组件：List + ListItem + LazyForEach、bindSheet（排序 / 分组 / 目标分组）、Refresh、
 * promptAction.showDialog（删除确认）。数据只走既有接口：BookRepository、BookChapterDao、BookGroupDao。
 */

const SHEET_NONE: number = 0;
const SHEET_SORT: number = 1;
const SHEET_GROUP: number = 2;
const SHEET_TARGET_GROUP: number = 3;

@Component
export struct BookshelfManagePanel {
  /** 排序码（上游 bookSort，0 进度时间 … 6 加入时间）；键与主书架共用，注册在 pages/Index.ets */
  @StorageLink('shelfSortCode') sortCode: number = SHELF_SORT_TIME;
  /** 排序方向（上游 bookshelfSortOrder：0 升序 / 1 降序） */
  @StorageLink('shelfSortOrder') sortOrder: number = SHELF_ORDER_DESC;
  @State books: Book[] = [];
  @State groups: BookGroup[] = [];
  @State selected: string[] = [];
  @State loading: boolean = true;
  @State refreshing: boolean = false;
  @State loadError: string = '';
  @State sheet: number = SHEET_NONE;
  @State groupDraft: string = '';
  @State renamingId: number = -1;
  @State renameDraft: string = '';
  @State sortLabelText: string = '';

  onExit: () => void = () => {};
  onDataChanged: () => void = () => {};

  private source: ListDataSource = new ListDataSource([]);

  aboutToAppear(): void {
    this.sortLabelText = this.sortLabel();
    this.loadAll();
  }

  private sortLabel(): string {
    return shelfSortLabel(this.sortCode) + ' · ' + (this.sortOrder === SHELF_ORDER_ASC ? '升序' : '降序');
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
  }

  private async loadAll(): Promise<void> {
    try {
      const all: Book[] = await AppModule.books.getAll();
      this.groups = await AppModule.bookGroups.queryAll();
      this.books = this.sorted(all);
      this.loadError = '';
    } catch (err) {
      Logger.error('BookshelfManagePanel.load failed: ' + (err as Error).message);
      this.loadError = '读取书架失败：' + (err as Error).message;
    } finally {
      this.loading = false;
      this.refreshing = false;
      this.syncSource();
    }
  }

  /** 本面板看的是全量书架（没有分组过滤），所以不传分组：不会被 group.bookSort 覆盖 */
  private sorted(list: Book[]): Book[] {
    return sortBooksByCode(list, null, this.sortCode, this.sortOrder);
  }

  /** 渲染只读 syncSource 的结果：状态变化必须显式同步数据源，否则 LazyForEach 不会重渲染 */
  private syncSource(): void {
    this.source.reset(this.books as Object[]);
  }

  private isSelected(bookUrl: string): boolean {
    return this.selected.indexOf(bookUrl) >= 0;
  }

  private toggleSelect(book: Book): void {
    const at: number = this.selected.indexOf(book.bookUrl);
    if (at >= 0) {
      this.selected.splice(at, 1);
    } else {
      this.selected.push(book.bookUrl);
    }
    this.selected = this.selected.slice();
  }

  private selectAll(): void {
    if (this.selected.length === this.books.length) {
      this.selected = [];
      return;
    }
    const all: string[] = [];
    for (const book of this.books) {
      all.push(book.bookUrl);
    }
    this.selected = all;
  }

  private selectedBooks(): Book[] {
    const result: Book[] = [];
    for (const book of this.books) {
      if (this.isSelected(book.bookUrl)) {
        result.push(book);
      }
    }
    return result;
  }

  private async applySort(code: number): Promise<void> {
    this.sortCode = code;
    // 旧 5 档每个档位方向固定；迁移后按档位给默认方向，方向可在下面的「排序方向」单独改
    this.sortOrder = shelfSortDefaultOrder(code);
    this.sortLabelText = this.sortLabel();
    this.sheet = SHEET_NONE;
    this.books = this.sorted(this.books);
    this.syncSource();
  }

  private applySortOrder(order: number): void {
    this.sortOrder = order;
    this.sortLabelText = this.sortLabel();
    this.books = this.sorted(this.books);
    this.syncSource();
  }

  /** 批量删除：走 BookRepository.delete + BookChapterDao.delByBook（与详情页删除同一条路径） */
  private confirmDeleteSelected(): void {
    const targets: Book[] = this.selectedBooks();
    if (targets.length === 0) {
      this.toast('先选择要删除的书');
      return;
    }
    this.getUIContext().getPromptAction().showDialog({
      title: '删除 ' + targets.length.toString() + ' 本书？',
      message: '书籍与其章节缓存都会删除，不可恢复。',
      buttons: [{ text: '取消', color: '#888888' }, { text: '删除', color: '#D33A3A' }]
    }).then((result) => {
      if (result.index === 1) {
        this.deleteSelected(targets);
      }
    });
  }

  private async deleteSelected(targets: Book[]): Promise<void> {
    this.loading = true;
    let done: number = 0;
    try {
      for (const book of targets) {
        await AppModule.books.delete(book.bookUrl);
        await AppModule.chapters.delByBook(book.bookUrl);
        done = done + 1;
      }
      this.selected = [];
      await this.loadAll();
      this.onDataChanged();
      this.toast('已删除 ' + done.toString() + ' 本书');
    } catch (err) {
      Logger.error('BookshelfManagePanel.delete failed: ' + (err as Error).message);
      this.toast('删除失败：' + (err as Error).message);
      this.loading = false;
    }
  }

  /** 批量加入分组：BookGroupDao.moveBook */
  private async moveSelectedTo(groupId: number): Promise<void> {
    const targets: Book[] = this.selectedBooks();
    if (targets.length === 0) {
      this.sheet = SHEET_NONE;
      this.toast('先选择要移动的书');
      return;
    }
    this.loading = true;
    try {
      for (const book of targets) {
        await AppModule.bookGroups.moveBook(book.bookUrl, groupId);
      }
      this.sheet = SHEET_NONE;
      this.selected = [];
      await this.loadAll();
      this.onDataChanged();
      this.toast('已移动到分组');
    } catch (err) {
      Logger.error('BookshelfManagePanel.move failed: ' + (err as Error).message);
      this.toast('移动失败：' + (err as Error).message);
    } finally {
      this.loading = false;
    }
  }

  /** 手动排序：与相邻项交换 order 并落库（BookRepository.update） */
  private async moveManual(book: Book, delta: number): Promise<void> {
    if (this.sortCode !== SHELF_SORT_MANUAL) {
      this.toast('先切到「手动排序」再调整顺序');
      return;
    }
    const index: number = this.books.indexOf(book);
    const target: number = index + delta;
    if (index < 0 || target < 0 || target >= this.books.length) {
      return;
    }
    const other: Book = this.books[target];
    const mine: Book = Book.copyOf(book);
    const theirs: Book = Book.copyOf(other);
    const tmp: number = mine.order;
    mine.order = theirs.order;
    theirs.order = tmp;
    try {
      await AppModule.books.update(mine);
      await AppModule.books.update(theirs);
      await this.loadAll();
      this.onDataChanged();
    } catch (err) {
      Logger.error('BookshelfManagePanel.reorder failed: ' + (err as Error).message);
      this.toast('排序保存失败：' + (err as Error).message);
    }
  }

  private async createGroup(): Promise<void> {
    const name: string = this.groupDraft.trim();
    if (name.length === 0) {
      this.toast('分组名称不能为空');
      return;
    }
    try {
      const group: BookGroup = new BookGroup();
      group.groupName = name;
      group.order = this.groups.length;
      await AppModule.bookGroups.insert(group);
      this.groupDraft = '';
      this.groups = await AppModule.bookGroups.queryAll();
      this.toast('已创建分组');
    } catch (err) {
      Logger.error('BookshelfManagePanel.createGroup failed: ' + (err as Error).message);
      this.toast('创建失败：' + (err as Error).message);
    }
  }

  private async renameGroup(group: BookGroup): Promise<void> {
    const name: string = this.renameDraft.trim();
    if (name.length === 0) {
      this.toast('分组名称不能为空');
      return;
    }
    try {
      const next: BookGroup = BookGroup.copyOf(group);
      next.groupName = name;
      await AppModule.bookGroups.update(next);
      this.renamingId = -1;
      this.renameDraft = '';
      this.groups = await AppModule.bookGroups.queryAll();
      this.toast('已重命名');
    } catch (err) {
      Logger.error('BookshelfManagePanel.rename failed: ' + (err as Error).message);
      this.toast('重命名失败：' + (err as Error).message);
    }
  }

  /** 删除分组：先把该书组下的书归回未分组（upGroup），再删组 */
  private confirmDeleteGroup(group: BookGroup): void {
    this.getUIContext().getPromptAction().showDialog({
      title: '删除分组「' + group.groupName + '」？',
      message: '组内书籍会归回「未分组」，书本身不会删除。',
      buttons: [{ text: '取消', color: '#888888' }, { text: '删除', color: '#D33A3A' }]
    }).then((result) => {
      if (result.index === 1) {
        this.deleteGroup(group);
      }
    });
  }

  private async deleteGroup(group: BookGroup): Promise<void> {
    try {
      // BookRepository 没有 upGroup（那是 BookDao 的口），这里用 BookGroupDao.moveBook 逐本归回未分组
      for (const book of this.books) {
        if (book.groupId === group.groupId) {
          await AppModule.bookGroups.moveBook(book.bookUrl, 0);
        }
      }
      await AppModule.bookGroups.delete(group.groupId);
      this.groups = await AppModule.bookGroups.queryAll();
      await this.loadAll();
      this.onDataChanged();
      this.toast('已删除分组');
    } catch (err) {
      Logger.error('BookshelfManagePanel.deleteGroup failed: ' + (err as Error).message);
      this.toast('删除分组失败：' + (err as Error).message);
    }
  }

  @Builder
  bookRow(item: Object) {
    ListItem() {
      Row() {
        Text(this.isSelected((item as Book).bookUrl) ? '☑' : '☐')
          .fontSize(18)
          .fontColor(this.isSelected((item as Book).bookUrl) ? '#C0633F' : '#BBBBBB')
          .width(28)
        Column() {
          Text((item as Book).name)
            .fontSize(15)
            .fontColor('#333333')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text((item as Book).author + (this.sortCode === SHELF_SORT_MANUAL ? ' · 序 ' + (item as Book).order.toString() : ''))
            .fontSize(11)
            .fontColor('#888888')
            .width('100%')
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        if (this.sortCode === SHELF_SORT_MANUAL) {
          Text('↑')
            .fontSize(16)
            .fontColor('#666666')
            .padding({ left: 8, right: 8, top: 6, bottom: 6 })
            .accessibilityText('上移《' + (item as Book).name + '》')
            .onClick(() => {
              this.moveManual(item as Book, -1);
            })
          Text('↓')
            .fontSize(16)
            .fontColor('#666666')
            .padding({ left: 8, right: 8, top: 6, bottom: 6 })
            .accessibilityText('下移《' + (item as Book).name + '》')
            .onClick(() => {
              this.moveManual(item as Book, 1);
            })
        }
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 12, bottom: 12 })
      .accessibilityText((item as Book).name + (this.isSelected((item as Book).bookUrl) ? '，已选中' : '，未选中'))
      .onClick(() => {
        this.toggleSelect(item as Book);
      })
    }
  }

  @Builder
  sortSheet() {
    Column() {
      Text('排序方式')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .width('100%')
        .margin({ bottom: 8 })
      this.sortOption(SHELF_SORT_TIME)
      this.sortOption(SHELF_SORT_LATEST)
      this.sortOption(SHELF_SORT_NAME)
      this.sortOption(SHELF_SORT_MANUAL)
      this.sortOption(SHELF_SORT_DOUBLE)
      this.sortOption(SHELF_SORT_AUTHOR)
      this.sortOption(SHELF_SORT_ADDED)
      Divider()
        .color('#EEEEEE')
        .margin({ top: 10, bottom: 6 })
      Text('排序方向')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .width('100%')
        .margin({ bottom: 8 })
      this.sortOrderOption('升序', SHELF_ORDER_ASC)
      this.sortOrderOption('降序', SHELF_ORDER_DESC)
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
  }

  /**
   * 排序项整行由 Button 承载：本 SDK（emulator 7.0.0.107 / API 26）上 Row + focusable 不产生 tab 停靠点，
   * 可交互行必须用天然可聚焦组件承载（docs/ui-baseline.md §5.5）。
   */
  @Builder
  sortOption(code: number) {
    Button({ type: ButtonType.Normal, stateEffect: false }) {
      Row() {
        Text(shelfSortLabel(code))
          .fontSize(15)
          .fontColor('#333333')
          .layoutWeight(1)
        if (this.sortCode === code) {
          Text('✓')
            .fontSize(15)
            .fontColor('#C0633F')
        }
      }
      .width('100%')
      .padding({ top: 12, bottom: 12 })
    }
    .width('100%')
    .padding(0)
    .backgroundColor(Color.Transparent)
    .accessibilityText('排序 ' + shelfSortLabel(code) + (this.sortCode === code ? '，当前' : ''))
    .onClick(() => {
      this.applySort(code);
    })
  }

  @Builder
  sortOrderOption(label: string, order: number) {
    Button({ type: ButtonType.Normal, stateEffect: false }) {
      Row() {
        Text(label)
          .fontSize(15)
          .fontColor('#333333')
          .layoutWeight(1)
        if (this.sortOrder === order) {
          Text('✓')
            .fontSize(15)
            .fontColor('#C0633F')
        }
      }
      .width('100%')
      .padding({ top: 12, bottom: 12 })
    }
    .width('100%')
    .padding(0)
    .backgroundColor(Color.Transparent)
    .accessibilityText('排序方向 ' + label + (this.sortOrder === order ? '，当前' : ''))
    .onClick(() => {
      this.applySortOrder(order);
    })
  }

  @Builder
  groupSheet() {
    Column() {
      Text('分组管理')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .width('100%')
        .margin({ bottom: 8 })
      Row() {
        TextInput({ placeholder: '新分组名称', text: this.groupDraft })
          .height(38)
          .layoutWeight(1)
          .onChange((value: string) => {
            this.groupDraft = value;
          })
        Button('新建')
          .height(38)
          .margin({ left: 8 })
          .fontSize(13)
          .onClick(() => {
            this.createGroup();
          })
      }
      .width('100%')
      .margin({ bottom: 8 })

      if (this.groups.length === 0) {
        Text('还没有自定义分组；建一个就能把书分进去')
          .fontSize(12)
          .fontColor('#888888')
          .width('100%')
          .padding({ top: 12, bottom: 12 })
      } else {
        List() {
          ForEach(this.groups, (group: BookGroup) => {
            ListItem() {
              Row() {
                if (this.renamingId === group.groupId) {
                  TextInput({ text: this.renameDraft })
                    .height(34)
                    .layoutWeight(1)
                    .onChange((value: string) => {
                      this.renameDraft = value;
                    })
                  Button('保存')
                    .height(34)
                    .fontSize(12)
                    .margin({ left: 6 })
                    .onClick(() => {
                      this.renameGroup(group);
                    })
                } else {
                  Text(group.groupName)
                    .fontSize(15)
                    .fontColor('#333333')
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text('重命名')
                    .fontSize(12)
                    .fontColor('#6C63C7')
                    .padding({ left: 8, right: 8, top: 6, bottom: 6 })
                    .onClick(() => {
                      this.renamingId = group.groupId;
                      this.renameDraft = group.groupName;
                    })
                  Text('删除')
                    .fontSize(12)
                    .fontColor('#D33A3A')
                    .padding({ left: 8, right: 8, top: 6, bottom: 6 })
                    .onClick(() => {
                      this.confirmDeleteGroup(group);
                    })
                }
              }
              .width('100%')
              .padding({ top: 8, bottom: 8 })
            }
          }, (group: BookGroup) => 'g_' + group.groupId.toString())
        }
        .height(220)
        .width('100%')
        .scrollBar(BarState.Off)
        .divider({ strokeWidth: 1, color: '#EFEBE6' })
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  targetGroupSheet() {
    Column() {
      Text('加入分组（已选 ' + this.selected.length.toString() + ' 本）')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .width('100%')
        .margin({ bottom: 8 })
      if (this.groups.length === 0) {
        Text('还没有自定义分组，先在「分组管理」里建一个')
          .fontSize(12)
          .fontColor('#888888')
          .width('100%')
          .padding({ top: 12, bottom: 12 })
      } else {
        List() {
          ForEach(this.groups, (group: BookGroup) => {
            ListItem() {
              Text(group.groupName)
                .fontSize(15)
                .fontColor('#333333')
                .width('100%')
                .padding({ top: 12, bottom: 12 })
                .accessibilityText('移动到分组 ' + group.groupName)
                .onClick(() => {
                  this.moveSelectedTo(group.groupId);
                })
            }
          }, (group: BookGroup) => 'tg_' + group.groupId.toString())
        }
        .height(200)
        .width('100%')
        .scrollBar(BarState.Off)
        .divider({ strokeWidth: 1, color: '#EFEBE6' })
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  sheetContent() {
    if (this.sheet === SHEET_SORT) {
      this.sortSheet()
    } else if (this.sheet === SHEET_GROUP) {
      this.groupSheet()
    } else if (this.sheet === SHEET_TARGET_GROUP) {
      this.targetGroupSheet()
    }
  }

  build() {
    Column() {
      Row() {
        Text('已选 ' + this.selected.length.toString() + ' / ' + this.books.length.toString() + ' 本')
          .fontSize(13)
          .fontColor('#888888')
          .layoutWeight(1)
        Text(this.selected.length === this.books.length && this.books.length > 0 ? '取消全选' : '全选')
          .fontSize(13)
          .fontColor('#6C63C7')
          .padding({ left: 8, right: 8, top: 6, bottom: 6 })
          .accessibilityText(this.selected.length === this.books.length ? '取消全选' : '全选书籍')
          .onClick(() => {
            this.selectAll();
          })
        Text(this.sortLabelText)
          .fontSize(13)
          .fontColor('#6C63C7')
          .padding({ left: 8, right: 8, top: 6, bottom: 6 })
          .accessibilityText('切换排序方式，当前 ' + this.sortLabelText)
          .onClick(() => {
            this.sheet = SHEET_SORT;
          })
        Text('分组')
          .fontSize(13)
          .fontColor('#6C63C7')
          .padding({ left: 8, right: 8, top: 6, bottom: 6 })
          .accessibilityText('分组管理')
          .onClick(() => {
            this.sheet = SHEET_GROUP;
          })
        Text('完成')
          .fontSize(13)
          .fontColor('#333333')
          .padding({ left: 8, top: 6, bottom: 6 })
          .accessibilityText('退出管理')
          .onClick(() => {
            this.onExit();
          })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 8, bottom: 6 })
      .bindSheet(this.sheet !== SHEET_NONE, this.sheetContent(), {
        height: SheetSize.MEDIUM,
        dragBar: true,
        onDisappear: () => {
          this.sheet = SHEET_NONE;
        }
      })

      if (this.loading) {
        Column() {
          LoadingProgress().width(36).height(36)
          Text('正在读取书架…')
            .fontSize(13)
            .fontColor('#888888')
            .margin({ top: 8 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Refresh({ refreshing: $$this.refreshing }) {
          List() {
            if (this.loadError.length > 0) {
              ListItem() {
                Text(this.loadError)
                  .fontSize(12)
                  .fontColor('#C0633F')
                  .padding(16)
              }
            }
            if (this.books.length === 0) {
              ListItem() {
                Column() {
                  Text('书架是空的')
                    .fontSize(15)
                    .fontColor('#333333')
                  Text('先导入本地书或换源搜书，回到这里就能批量管理')
                    .fontSize(12)
                    .fontColor('#888888')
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
                this.bookRow(item)
              }, (item: Object) => 'b_' + (item as Book).bookUrl)
            }
            ListItem() {
              Column().height(80)
            }
          }
          .width('100%')
          .height('100%')
          .scrollBar(BarState.Off)
        }
        .layoutWeight(1)
        .width('100%')
        .onRefreshing(() => {
          this.refreshing = true;
          this.loadAll();
        })
      }

      Row() {
        Button('删除')
          .fontSize(13)
          .height(38)
          .layoutWeight(1)
          .backgroundColor('#F3E2DE')
          .fontColor('#B3462F')
          .accessibilityText('删除已选书籍')
          .onClick(() => {
            this.confirmDeleteSelected();
          })
        Button('加入分组')
          .fontSize(13)
          .height(38)
          .margin({ left: 8 })
          .layoutWeight(1)
          .accessibilityText('把已选书籍加入分组')
          .onClick(() => {
            this.sheet = SHEET_TARGET_GROUP;
          })
        Button('导出')
          .fontSize(13)
          .height(38)
          .margin({ left: 8 })
          .layoutWeight(1)
          .enabled(false)
          .backgroundColor('#EFEBE6')
          .fontColor('#A9A28F')
          .accessibilityText('导出书单，端上暂不可用')
          .onClick(() => {
            this.toast('端上还没有书单导出实现（只有 BookExportSettings 设置项），暂不可用');
          })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 6, bottom: 10 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F7F5F2')
  }
}
