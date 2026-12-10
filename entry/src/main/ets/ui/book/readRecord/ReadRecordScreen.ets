import { common } from '@kit.AbilityKit';
import { ReadRecord } from '../../../data/entities/ReadRecord';
import { ReadRecordDetail } from '../../../data/entities/ReadRecordDetail';
import { ReadRecordSession } from '../../../data/entities/ReadRecordSession';
import { Logger } from '../../../utils/AppLog';
import { ReadRecordBookSource } from './ReadRecordDataSource';
import { ReadRecordFormatter } from './ReadRecordFormatter';
import {
  DisplayMode,
  ReadRecordDate,
  ReadRecordRepairReport,
  ReadRecordUiState,
} from './ReadRecordModels';
import { ReadRecordViewModel } from './ReadRecordViewModel';
import { ReadRecordKeysSource } from './ReadRecordKeysSource';
import { ROUTE_READ_RECORD } from '../../main/MainNavKey';
import { MainNavBackGate } from '../../main/MainNavBackGate';
import { HosColors, HosType, HosRadius } from '../../theme/HosTokens';
import { AppToast } from '../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 阅读记录页。上游：ui/book/readRecord/ReadRecordScreen.kt（1,666 行）
 *
 * 页面职责（与上游顶部栏/工具栏一一对应）：
 *   - 顶部：标题「阅读记录」+ 当前视图副标题；多选态显示「已选 N 项」与「点按项目选择，返回退出」；
 *   - 视图切换：汇总视图 / 时间线视图 / 最后阅读视图（对应 DisplayMode.AGGREGATE/TIMELINE/LATEST）；
 *   - 搜索：按书名 / 作者过滤；
 *   - 汇总卡：累计阅读成就（共阅读 X、已读 N 本书），点开进总览页（上游 onSummaryClick）；
 *   - 列表：按日期分组的明细 / 时段 / 最后阅读三套渲染，长按进入多选；
 *   - 更多操作：开启阅读记录、清空、扫描问题、修复、恢复删除确认。
 *
 * 数据边界：明细与时段来自 ReadRecordBookSource（书籍表兜底，口径见 ReadRecordDataSource 文件头）。
 * 时段表未接入时时间线给空态，写操作在 mutationsAvailable=false 时给出明确提示，不做静默失败。
 */
@Component
export struct ReadRecordScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @State uiState: ReadRecordUiState = new ReadRecordUiState();
  @State searchText: string = '';
  @State selectionMode: boolean = false;
  @State selectedKeys: string[] = [];
  @State sheetVisible: boolean = false;
  @State repairText: string = '';
  @State busy: boolean = false;
  @State refreshing: boolean = false;

  /** LazyForEach 数据源（渲染只读它们，状态变了由 refreshState 同步） */
  private aggSource: ReadRecordKeysSource = new ReadRecordKeysSource([]);
  private timelineSource: ReadRecordKeysSource = new ReadRecordKeysSource([]);
  private latestSource: ReadRecordKeysSource = new ReadRecordKeysSource([]);

  onBack: () => void = () => {};
  onOpenOverview: () => void = () => {};
  onOpenBook: (bookName: string, bookAuthor: string) => void = () => {};

  private vm: ReadRecordViewModel = new ReadRecordViewModel(new ReadRecordBookSource());

  aboutToAppear(): void {
    // 多选态下系统返回先退出多选，再交给 Navigation 弹栈
    MainNavBackGate.register(ROUTE_READ_RECORD, () => {
      if (this.selectionMode) {
        this.exitSelection();
        return true;
      }
      return false;
    });
    this.vm.bind(() => {
      this.refreshState();
    }, (message: string) => {
      AppToast.show(message);
    });
    this.reload();
  }

  /** 唯一的「快照 → @State + 数据源」入口：保证渲染读到本次状态，避免 ArkTS 不读不重渲染 */
  private refreshState(): void {
    this.uiState = this.vm.snapshotState();
    this.aggSource.reset(this.sortedDates(this.uiState.groupedRecords) as Object[]);
    this.timelineSource.reset(this.sortedTimelineDates() as Object[]);
    this.latestSource.reset(this.uiState.latestRecords as Object[]);
  }

  aboutToDisappear(): void {
    MainNavBackGate.clear(ROUTE_READ_RECORD);
  }

  private async reload(): Promise<void> {
    this.busy = true;
    try {
      await this.vm.reload();
      this.refreshState();
    } catch (err) {
      Logger.error('ReadRecordScreen.reload failed: ' + (err as Error).message);
    } finally {
      this.busy = false;
    }
  }


  private modeTitle(): string {
    if (this.uiState.displayMode === DisplayMode.TIMELINE) {
      return '时间线视图';
    }
    if (this.uiState.displayMode === DisplayMode.LATEST) {
      return '最后阅读视图';
    }
    return '汇总视图';
  }

  private switchMode(mode: string): void {
    this.vm.setDisplayMode(mode);
    this.refreshState();
  }

  /** 按日期倒序返回分组键 */
  private sortedDates(source: Map<string, ReadRecordDetail[]>): string[] {
    const dates: string[] = [];
    source.forEach((_value: ReadRecordDetail[], key: string) => {
      dates.push(key);
    });
    dates.sort((a: string, b: string) => a < b ? 1 : (a > b ? -1 : 0));
    return dates;
  }

  private sortedTimelineDates(): string[] {
    const dates: string[] = [];
    this.uiState.timelineRecords.forEach((_value: ReadRecordSession[], key: string) => {
      dates.push(key);
    });
    dates.sort((a: string, b: string) => a < b ? 1 : (a > b ? -1 : 0));
    return dates;
  }

  private detailKey(detail: ReadRecordDetail): string {
    return detail.date + '|' + detail.bookName + '|' + detail.bookAuthor;
  }

  private sessionKey(session: ReadRecordSession): string {
    return session.bookName + '|' + session.bookAuthor + '|' + session.startTime.toString();
  }

  private recordKey(record: ReadRecord): string {
    return record.bookName + '|' + record.bookAuthor;
  }

  private isSelected(key: string): boolean {
    return this.selectedKeys.indexOf(key) >= 0;
  }

  private toggleSelect(key: string): void {
    const index: number = this.selectedKeys.indexOf(key);
    if (index >= 0) {
      this.selectedKeys.splice(index, 1);
      this.selectedKeys = this.selectedKeys.slice();
    } else {
      this.selectedKeys.push(key);
      this.selectedKeys = this.selectedKeys.slice();
    }
    this.selectionMode = this.selectedKeys.length > 0;
  }

  private exitSelection(): void {
    this.selectionMode = false;
    this.selectedKeys = [];
  }

  private confirmDeleteSelected(): void {
    if (!this.vm.dataSource.mutationsAvailable) {
      AppToast.show('阅读记录数据层尚未接入，暂不能删除');
      return;
    }
    const count: number = this.selectedKeys.length;
    if (count === 0) {
      return;
    }
    const message: string = '确定要删除选中的 ' + count.toString() + ' 条阅读记录吗？';
    this.showConfirm(message, () => {
      this.deleteSelected();
    });
  }

  private async deleteSelected(): Promise<void> {
    const keys: string[] = this.selectedKeys.slice();
    const details: ReadRecordDetail[] = [];
    this.uiState.groupedRecords.forEach((value: ReadRecordDetail[]) => {
      for (const detail of value) {
        if (keys.indexOf(this.detailKey(detail)) >= 0) {
          details.push(detail);
        }
      }
    });
    const sessions: ReadRecordSession[] = [];
    this.uiState.timelineRecords.forEach((value: ReadRecordSession[]) => {
      for (const session of value) {
        if (keys.indexOf(this.sessionKey(session)) >= 0) {
          sessions.push(session);
        }
      }
    });
    this.exitSelection();
    for (const detail of details) {
      await this.vm.deleteDetail(detail);
    }
    for (const session of sessions) {
      await this.vm.deleteSession(session);
    }
    this.refreshState();
  }

  private showConfirm(message: string, onConfirm: () => void): void {
    const params: AlertDialogParamWithButtons = {
      title: $r('app.string.confirm_delete_read_record'),
      message: message,
      autoCancel: true,
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: $r('app.string.delete'),
        fontColor: HosColors.warning,
        action: () => {
          onConfirm();
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  private confirmClear(): void {
    if (!this.vm.dataSource.mutationsAvailable) {
      AppToast.show('阅读记录数据层尚未接入，暂不能清空');
      return;
    }
    this.showConfirm('确定要清空全部阅读记录吗？此操作无法撤销。', () => {
      this.clearAll();
    });
  }

  private async clearAll(): Promise<void> {
    await this.vm.clearReadRecords();
    this.refreshState();
  }

  private async scanIssues(): Promise<void> {
    await this.vm.scanRepair();
    this.refreshState();
    this.updateRepairText();
  }

  private async repairDatabase(): Promise<void> {
    await this.vm.repairDatabase();
    this.refreshState();
    this.updateRepairText();
  }

  private updateRepairText(): void {
    const report: ReadRecordRepairReport | null = this.uiState.repairReport;
    if (report === null) {
      this.repairText = '';
      return;
    }
    this.repairText = '合并：' + report.mergedCount.toString()
      + '，异常：' + report.exceptionCount.toString()
      + '，字段完全相同的阅读时段记录：' + report.duplicateSessionCount.toString();
  }

  /**
   * 页内动作条（不含标题与返回）：标题由宿主 NavDestination.title() 出，返回由系统 / 栈出。
   * 这里只留视图模式副标题、多选计数与动作按钮。
   */
  @Builder
  header() {
    Row() {
      Text(this.selectionMode
        ? '已选 ' + this.selectedKeys.length.toString() + ' 项，点按项目选择'
        : this.modeTitle())
        .fontSize(HosType.body2)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.selectionMode) {
        Button('取消')
          .fontSize(HosType.body2)
          .constraintSize({ minHeight: 32 })
          .backgroundColor(HosColors.componentNormal)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .accessibilityText('退出多选')
          .onClick(() => {
            this.exitSelection();
          })
        Button($r('app.string.delete_selected'))
          .fontSize(HosType.body2)
          .constraintSize({ minHeight: 32 })
          .margin({ left: 8 })
          .backgroundColor(HosColors.warning)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
          .accessibilityText('删除选中的阅读记录')
          .onClick(() => {
            this.confirmDeleteSelected();
          })
      } else {
        Button($r('app.string.more'))
          .fontSize(HosType.body2)
          .constraintSize({ minHeight: 32 })
          .backgroundColor(HosColors.componentNormal)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .accessibilityText('阅读记录更多操作')
          .onClick(() => {
            this.sheetVisible = true;
          })
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 6, bottom: 6 })
  }

  @Builder
  modeBar() {
    Row({ space: KitTheme.spacing.sm }) {
      this.modeButton('汇总视图', DisplayMode.AGGREGATE)
      this.modeButton('时间线视图', DisplayMode.TIMELINE)
      this.modeButton('最后阅读视图', DisplayMode.LATEST)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 4, bottom: 4 })
  }

  @Builder
  modeButton(label: string, mode: string) {
    Button(label)
      .fontSize(HosType.body3)
      .constraintSize({ minHeight: 32 })
      .layoutWeight(1)
      .backgroundColor(this.uiState.displayMode === mode ? KitTheme.scheme(this.kitRevision).primary : HosColors.componentNormal)
      .fontColor(this.uiState.displayMode === mode ? KitTheme.scheme(this.kitRevision).onPrimary : KitTheme.scheme(this.kitRevision).outline)
      .onClick(() => {
        this.switchMode(mode);
      })
  }

  @Builder
  summaryCard() {
    Column() {
      Row() {
        Column() {
          Text($r('app.string.read_record_total_achievement'))
            .fontSize(HosType.body2)
            .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
          Text(ReadRecordFormatter.formatTotalReadingTime(this.uiState.totalReadTime))
            .fontSize(HosType.title2)
            .fontWeight(FontWeight.Bold)
            .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
            .margin({ top: 4 })
          Text(ReadRecordFormatter.formatReadDurationDone(this.uiState.totalReadTime)
            + ' · 已读 ' + this.uiState.latestRecords.length.toString() + ' 本书')
            .fontSize(HosType.caption)
            .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
            .margin({ top: 4 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Button('总览')
          .fontSize(HosType.body3)
          .constraintSize({ minHeight: 32 })
          .backgroundColor('#40FFFFFF')
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
          .onClick(() => {
            this.onOpenOverview();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor(KitTheme.scheme(this.kitRevision).primary)
    .borderRadius(HosRadius.card)
    .margin({ left: 12, right: 12, top: 8 })
  }

  @Builder
  detailRow(detail: ReadRecordDetail) {
    Row() {
      Column() {
        Text(detail.bookName)
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(detail.bookAuthor.length > 0 ? detail.bookAuthor : '未知作者')
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(ReadRecordFormatter.formatDuration(detail.readTime))
        .fontSize(HosType.body3)
        .fontColor(KitTheme.scheme(this.kitRevision).primary)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .backgroundColor(this.isSelected(this.detailKey(detail)) ? KitTheme.scheme(this.kitRevision).secondaryContainer : KitTheme.scheme(this.kitRevision).surface)
    .onClick(() => {
      if (this.selectionMode) {
        this.toggleSelect(this.detailKey(detail));
      } else {
        this.onOpenBook(detail.bookName, detail.bookAuthor);
      }
    })
    .gesture(LongPressGesture().onAction(() => {
      this.toggleSelect(this.detailKey(detail));
    }))
  }

  @Builder
  sessionRow(session: ReadRecordSession) {
    Row() {
      Column() {
        Text(session.bookName)
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(ReadRecordFormatter.formatClock(session.startTime) + ' - '
          + ReadRecordFormatter.formatClock(session.endTime)
          + '  ·  ' + (session.bookAuthor.length > 0 ? session.bookAuthor : '未知作者'))
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(ReadRecordFormatter.formatDuration(session.endTime - session.startTime))
        .fontSize(HosType.body3)
        .fontColor(KitTheme.scheme(this.kitRevision).primary)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .backgroundColor(this.isSelected(this.sessionKey(session)) ? KitTheme.scheme(this.kitRevision).secondaryContainer : KitTheme.scheme(this.kitRevision).surface)
    .onClick(() => {
      if (this.selectionMode) {
        this.toggleSelect(this.sessionKey(session));
      }
    })
    .gesture(LongPressGesture().onAction(() => {
      this.toggleSelect(this.sessionKey(session));
    }))
  }

  @Builder
  latestRow(record: ReadRecord) {
    Row() {
      Column() {
        Text(record.bookName)
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text((record.bookAuthor.length > 0 ? record.bookAuthor : '未知作者')
          + '  ·  最后阅读 ' + ReadRecordDate.format(record.lastRead))
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(ReadRecordFormatter.formatDuration(record.readTime))
        .fontSize(HosType.body3)
        .fontColor(KitTheme.scheme(this.kitRevision).primary)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .backgroundColor(this.isSelected(this.recordKey(record)) ? KitTheme.scheme(this.kitRevision).secondaryContainer : KitTheme.scheme(this.kitRevision).surface)
    .onClick(() => {
      if (this.selectionMode) {
        this.toggleSelect(this.recordKey(record));
      } else {
        this.onOpenBook(record.bookName, record.bookAuthor);
      }
    })
    .gesture(LongPressGesture().onAction(() => {
      this.toggleSelect(this.recordKey(record));
    }))
  }

  @Builder
  emptyState(message: string) {
    Column() {
      Text('📖')
        .fontSize(HosType.title1)
      Text(message)
        .fontSize(HosType.body2)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
        .margin({ top: 8 })
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ top: 60, bottom: 60 })
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  dateHeader(title: string) {
    Text(title)
      .fontSize(HosType.body3)
      .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 4 })
  }

  @Builder
  content() {
    Refresh({ refreshing: $$this.refreshing }) {
      List() {
        ListItem() {
          this.summaryCard()
        }
        if (this.uiState.displayMode === DisplayMode.AGGREGATE) {
          LazyForEach(this.aggSource, (key: Object) => {
            ListItem() {
              Column() {
                this.dateHeader(key as string)
                ForEach(this.uiState.groupedRecords.get(key as string) ?? [], (detail: ReadRecordDetail) => {
                  this.detailRow(detail)
                }, (detail: ReadRecordDetail) => this.detailKey(detail))
              }
              .width('100%')
            }
          }, (key: Object) => 'agg_' + (key as string))
        } else if (this.uiState.displayMode === DisplayMode.TIMELINE) {
          if (this.timelineSource.totalCount() === 0) {
            ListItem() {
              this.emptyState('阅读时段记录需要阅读记录数据层（readRecordSession）接入，当前书籍表没有时段数据')
            }
          }
          LazyForEach(this.timelineSource, (key: Object) => {
            ListItem() {
              Column() {
                this.dateHeader(key as string)
                ForEach(this.uiState.timelineRecords.get(key as string) ?? [], (session: ReadRecordSession) => {
                  this.sessionRow(session)
                }, (session: ReadRecordSession) => this.sessionKey(session))
              }
              .width('100%')
            }
          }, (key: Object) => 'tl_' + (key as string))
        } else {
          if (this.latestSource.totalCount() === 0) {
            ListItem() {
              this.emptyState('没有阅读记录')
            }
          }
          LazyForEach(this.latestSource, (item: Object) => {
            ListItem() {
              this.latestRow(item as ReadRecord)
            }
          }, (item: Object) => this.recordKey(item as ReadRecord))
        }
        ListItem() {
          // ArkUI 限制：Blank 只能嵌在 Row/Column/Flex 内，不能直接放 ListItem
          Column().height(24)
        }
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .backgroundColor(KitTheme.scheme(this.kitRevision).background)
    }
    .layoutWeight(1)
    .width('100%')
    .onRefreshing(() => {
      this.refreshing = true;
      this.reload().then(() => {
        this.refreshing = false;
      });
    })
  }

  @Builder
  actionRow(title: string, description: string, color: ResourceColor, action: () => void) {
    Column() {
      Row() {
        Column() {
          Text(title)
            .fontSize(HosType.subtitle1)
            .fontColor(color)
          if (description.length > 0) {
            Text(description)
              .fontSize(HosType.caption)
              .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
              .margin({ top: 2 })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Text('›')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).outline)
      }
      .width('100%')
      .padding({ top: 12, bottom: 12 })
    }
    .width('100%')
    .onClick(() => {
      action();
    })
  }

  @Builder
  sheetContent() {
    Column() {
      Text($r('app.string.read_record_options'))
        .fontSize(HosType.subtitle1)
        .fontWeight(FontWeight.Medium)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .width('100%')
        .margin({ bottom: 8 })

      Row() {
        Column() {
          Text($r('app.string.enable_read_record'))
            .fontSize(HosType.subtitle1)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          Text($r('app.string.enable_read_record_summary'))
            .fontSize(HosType.caption)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Toggle({ type: ToggleType.Switch, isOn: this.uiState.readRecordEnabled })
          .onChange((isOn: boolean) => {
            this.vm.setReadRecordEnabled(isOn);
            this.refreshState();
          })
      }
      .width('100%')
      .padding({ top: 8, bottom: 8 })

      this.actionRow('清空阅读记录', '删除全部阅读记录、每日明细和时间线阅读时段记录', HosColors.warning, () => {
        this.sheetVisible = false;
        this.confirmClear();
      })
      if (this.uiState.skipDeleteConfirm) {
        this.actionRow('恢复删除确认', '删除阅读记录前再次进行确认', KitTheme.scheme(this.kitRevision).onSurface, () => {
          this.vm.restoreDeleteConfirmation();
          this.refreshState();
          this.sheetVisible = false;
        })
      }
      this.actionRow('扫描阅读记录问题', '检查重复汇总记录、每日详情和字段完全相同的阅读时段记录', KitTheme.scheme(this.kitRevision).onSurface, () => {
        this.sheetVisible = false;
        this.scanIssues();
      })
      this.actionRow('修复阅读记录', '合并可确定归属的记录，并清理字段完全相同的阅读时段记录', KitTheme.scheme(this.kitRevision).onSurface, () => {
        this.sheetVisible = false;
        this.repairDatabase();
      })
      if (this.repairText.length > 0) {
        Text(this.repairText)
          .fontSize(HosType.body3)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .width('100%')
          .margin({ top: 8 })
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
  }

  build() {
    Stack() {
      Column() {
        this.header()
        this.modeBar()
        Row() {
          TextInput({ placeholder: $r('app.string.search_placeholder'), text: this.searchText })
            .height(36)
            .layoutWeight(1)
            .onChange((value: string) => {
              this.searchText = value;
              this.vm.setSearchKey(value);
              this.refreshState();
            })
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 4, bottom: 4 })

        if (this.repairText.length > 0) {
          Text(this.repairText)
            .fontSize(HosType.body3)
            .fontColor(KitTheme.scheme(this.kitRevision).primary)
            .width('100%')
            .padding({ left: 16, right: 16, top: 4, bottom: 4 })
        }

        this.content()
      }
      .width('100%')
      .height('100%')
      .backgroundColor(KitTheme.scheme(this.kitRevision).background)

      if (this.busy) {
        Column() {
          LoadingProgress()
            .width(40)
            .height(40)
            .color(KitTheme.scheme(this.kitRevision).primary)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(HosColors.maskLight)
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.sheetVisible, this.sheetContent(), {
      height: 420,
      dragBar: true,
      showClose: false,
      onDisappear: () => {
        this.sheetVisible = false;
      }
    })
  }
}