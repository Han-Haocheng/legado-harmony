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
  @State uiState: ReadRecordUiState = new ReadRecordUiState();
  @State searchText: string = '';
  @State selectionMode: boolean = false;
  @State selectedKeys: string[] = [];
  @State sheetVisible: boolean = false;
  @State repairText: string = '';
  @State busy: boolean = false;

  onBack: () => void = () => {};
  onOpenOverview: () => void = () => {};
  onOpenBook: (bookName: string, bookAuthor: string) => void = () => {};

  private vm: ReadRecordViewModel = new ReadRecordViewModel(new ReadRecordBookSource());

  aboutToAppear(): void {
    this.vm.bind(() => {
      this.uiState = this.vm.snapshotState();
    }, (message: string) => {
      this.toast(message);
    });
    this.reload();
  }

  private async reload(): Promise<void> {
    this.busy = true;
    try {
      await this.vm.reload();
      this.uiState = this.vm.snapshotState();
    } catch (err) {
      Logger.error('ReadRecordScreen.reload failed: ' + (err as Error).message);
    } finally {
      this.busy = false;
    }
  }

  private toast(message: ResourceStr): void {
    const context: common.Context | undefined = this.getUIContext().getHostContext();
    let text: string = '';
    if (typeof message === 'string') {
      text = message as string;
    } else if (context !== undefined) {
      text = context.resourceManager.getStringSync((message as Resource).id);
    }
    this.getUIContext().getPromptAction().showToast({ message: text, duration: 2000 });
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
    this.uiState = this.vm.snapshotState();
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
      this.toast('阅读记录数据层尚未接入，暂不能删除');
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
    this.uiState = this.vm.snapshotState();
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
        fontColor: '#D33A3A',
        action: () => {
          onConfirm();
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  private confirmClear(): void {
    if (!this.vm.dataSource.mutationsAvailable) {
      this.toast('阅读记录数据层尚未接入，暂不能清空');
      return;
    }
    this.showConfirm('确定要清空全部阅读记录吗？此操作无法撤销。', () => {
      this.clearAll();
    });
  }

  private async clearAll(): Promise<void> {
    await this.vm.clearReadRecords();
    this.uiState = this.vm.snapshotState();
  }

  private async scanIssues(): Promise<void> {
    await this.vm.scanRepair();
    this.uiState = this.vm.snapshotState();
    this.updateRepairText();
  }

  private async repairDatabase(): Promise<void> {
    await this.vm.repairDatabase();
    this.uiState = this.vm.snapshotState();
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

  @Builder
  header() {
    Column() {
      Row() {
        Button(this.selectionMode ? '取消' : $r('app.string.back'))
          .fontSize(14)
          .height(36)
          .backgroundColor('#F0EDE8')
          .fontColor('#333333')
          .onClick(() => {
            if (this.selectionMode) {
              this.exitSelection();
            } else {
              this.onBack();
            }
          })
        Column() {
          Text(this.selectionMode
            ? '已选 ' + this.selectedKeys.length.toString() + ' 项'
            : '阅读记录')
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor('#333333')
          Text(this.selectionMode ? '点按项目选择，返回退出' : this.modeTitle())
            .fontSize(11)
            .fontColor('#888888')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        if (this.selectionMode) {
          Button($r('app.string.delete_selected'))
            .fontSize(13)
            .height(36)
            .backgroundColor('#D33A3A')
            .fontColor('#FFFFFF')
            .onClick(() => {
              this.confirmDeleteSelected();
            })
        } else {
          Button($r('app.string.more'))
            .fontSize(14)
            .height(36)
            .backgroundColor('#F0EDE8')
            .fontColor('#333333')
            .onClick(() => {
              this.sheetVisible = true;
            })
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    }
    .width('100%')
  }

  @Builder
  modeBar() {
    Row({ space: 8 }) {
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
      .fontSize(12)
      .height(32)
      .layoutWeight(1)
      .backgroundColor(this.uiState.displayMode === mode ? '#C0633F' : '#F0EDE8')
      .fontColor(this.uiState.displayMode === mode ? '#FFFFFF' : '#555555')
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
            .fontSize(13)
            .fontColor('#FFFFFF')
          Text(ReadRecordFormatter.formatTotalReadingTime(this.uiState.totalReadTime))
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .margin({ top: 4 })
          Text(ReadRecordFormatter.formatReadDurationDone(this.uiState.totalReadTime)
            + ' · 已读 ' + this.uiState.latestRecords.length.toString() + ' 本书')
            .fontSize(11)
            .fontColor('#F3E2D8')
            .margin({ top: 4 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Button('总览')
          .fontSize(12)
          .height(32)
          .backgroundColor('#40FFFFFF')
          .fontColor('#FFFFFF')
          .onClick(() => {
            this.onOpenOverview();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#C0633F')
    .borderRadius(12)
    .margin({ left: 12, right: 12, top: 8 })
  }

  @Builder
  detailRow(detail: ReadRecordDetail) {
    Row() {
      Column() {
        Text(detail.bookName)
          .fontSize(15)
          .fontColor('#333333')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(detail.bookAuthor.length > 0 ? detail.bookAuthor : '未知作者')
          .fontSize(11)
          .fontColor('#888888')
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(ReadRecordFormatter.formatDuration(detail.readTime))
        .fontSize(12)
        .fontColor('#C0633F')
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .backgroundColor(this.isSelected(this.detailKey(detail)) ? '#FBEDE5' : '#FFFFFF')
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
          .fontSize(15)
          .fontColor('#333333')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(ReadRecordFormatter.formatClock(session.startTime) + ' - '
          + ReadRecordFormatter.formatClock(session.endTime)
          + '  ·  ' + (session.bookAuthor.length > 0 ? session.bookAuthor : '未知作者'))
          .fontSize(11)
          .fontColor('#888888')
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(ReadRecordFormatter.formatDuration(session.endTime - session.startTime))
        .fontSize(12)
        .fontColor('#C0633F')
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .backgroundColor(this.isSelected(this.sessionKey(session)) ? '#FBEDE5' : '#FFFFFF')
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
          .fontSize(15)
          .fontColor('#333333')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text((record.bookAuthor.length > 0 ? record.bookAuthor : '未知作者')
          + '  ·  最后阅读 ' + ReadRecordDate.format(record.lastRead))
          .fontSize(11)
          .fontColor('#888888')
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(ReadRecordFormatter.formatDuration(record.readTime))
        .fontSize(12)
        .fontColor('#C0633F')
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .backgroundColor(this.isSelected(this.recordKey(record)) ? '#FBEDE5' : '#FFFFFF')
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
        .fontSize(28)
      Text(message)
        .fontSize(13)
        .fontColor('#888888')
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
      .fontSize(12)
      .fontColor('#888888')
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 4 })
  }

  @Builder
  content() {
    List() {
      ListItem() {
        this.summaryCard()
      }
      if (this.uiState.displayMode === DisplayMode.AGGREGATE) {
        ForEach(this.sortedDates(this.uiState.groupedRecords), (date: string) => {
          ListItem() {
            Column() {
              this.dateHeader(date)
              ForEach(this.uiState.groupedRecords.get(date) ?? [], (detail: ReadRecordDetail) => {
                this.detailRow(detail)
              }, (detail: ReadRecordDetail) => this.detailKey(detail))
            }
            .width('100%')
          }
        }, (date: string) => 'agg_' + date)
      } else if (this.uiState.displayMode === DisplayMode.TIMELINE) {
        if (this.sortedTimelineDates().length === 0) {
          ListItem() {
            this.emptyState('阅读时段记录需要阅读记录数据层（readRecordSession）接入，当前书籍表没有时段数据')
          }
        }
        ForEach(this.sortedTimelineDates(), (date: string) => {
          ListItem() {
            Column() {
              this.dateHeader(date)
              ForEach(this.uiState.timelineRecords.get(date) ?? [], (session: ReadRecordSession) => {
                this.sessionRow(session)
              }, (session: ReadRecordSession) => this.sessionKey(session))
            }
            .width('100%')
          }
        }, (date: string) => 'tl_' + date)
      } else {
        if (this.uiState.latestRecords.length === 0) {
          ListItem() {
            this.emptyState('没有阅读记录')
          }
        }
        ForEach(this.uiState.latestRecords, (record: ReadRecord) => {
          ListItem() {
            this.latestRow(record)
          }
        }, (record: ReadRecord) => this.recordKey(record))
      }
      ListItem() {
        // ArkUI 限制：Blank 只能嵌在 Row/Column/Flex 内，不能直接放 ListItem
        Column().height(24)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor('#F7F5F2')
  }

  @Builder
  actionRow(title: string, description: string, color: string, action: () => void) {
    Column() {
      Row() {
        Column() {
          Text(title)
            .fontSize(15)
            .fontColor(color)
          if (description.length > 0) {
            Text(description)
              .fontSize(11)
              .fontColor('#888888')
              .margin({ top: 2 })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Text('›')
          .fontSize(16)
          .fontColor('#BBBBBB')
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
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#333333')
        .width('100%')
        .margin({ bottom: 8 })

      Row() {
        Column() {
          Text($r('app.string.enable_read_record'))
            .fontSize(15)
            .fontColor('#333333')
          Text($r('app.string.enable_read_record_summary'))
            .fontSize(11)
            .fontColor('#888888')
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Toggle({ type: ToggleType.Switch, isOn: this.uiState.readRecordEnabled })
          .onChange((isOn: boolean) => {
            this.vm.setReadRecordEnabled(isOn);
            this.uiState = this.vm.snapshotState();
          })
      }
      .width('100%')
      .padding({ top: 8, bottom: 8 })

      this.actionRow('清空阅读记录', '删除全部阅读记录、每日明细和时间线阅读时段记录', '#D33A3A', () => {
        this.sheetVisible = false;
        this.confirmClear();
      })
      if (this.uiState.skipDeleteConfirm) {
        this.actionRow('恢复删除确认', '删除阅读记录前再次进行确认', '#333333', () => {
          this.vm.restoreDeleteConfirmation();
          this.uiState = this.vm.snapshotState();
          this.sheetVisible = false;
        })
      }
      this.actionRow('扫描阅读记录问题', '检查重复汇总记录、每日详情和字段完全相同的阅读时段记录', '#333333', () => {
        this.sheetVisible = false;
        this.scanIssues();
      })
      this.actionRow('修复阅读记录', '合并可确定归属的记录，并清理字段完全相同的阅读时段记录', '#333333', () => {
        this.sheetVisible = false;
        this.repairDatabase();
      })
      if (this.repairText.length > 0) {
        Text(this.repairText)
          .fontSize(12)
          .fontColor('#C0633F')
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
              this.uiState = this.vm.snapshotState();
            })
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 4, bottom: 4 })

        if (this.repairText.length > 0) {
          Text(this.repairText)
            .fontSize(12)
            .fontColor('#C0633F')
            .width('100%')
            .padding({ left: 16, right: 16, top: 4, bottom: 4 })
        }

        this.content()
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F5F2')

      if (this.busy) {
        Column() {
          LoadingProgress()
            .width(40)
            .height(40)
            .color('#C0633F')
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#33000000')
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
