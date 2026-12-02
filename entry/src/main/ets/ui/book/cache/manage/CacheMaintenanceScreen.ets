/**
 * 缓存维护。上游：ui/book/cache/manage/CacheMaintenanceScreen.kt（296 行）+ CacheMaintenanceViewModel.kt。
 *
 * 组件映射（docs/ui-baseline.md §4）：
 *   AppScaffold + GlassMediumFlexibleTopAppBar + AppTabRow → SettingsPage + Tabs/TabContent（页签）
 *   LazyColumn + SettingItem（勾选行）                     → Column + ForEach + Row（勾号 Text 代 Checkbox 展示）
 *   AppAlertDialog（删除确认）                            → showAlertDialog
 *   Snackbar / toastOnUi                                  → promptAction.showToast
 *   动作行（扫描/全选/删除/重算/取消）                     → actionRow 按钮行
 *
 * 功能点清单：
 *   [x] 1. 页签「孤儿章节 / 字数重算」（切换即作废旧任务并清空扫描态，同上游 SelectTab）
 *   [x] 2. 扫描孤儿章节（进度 n/total 实时刷新）
 *   [x] 3. 孤儿行：书名 / 条目数 / 占用空间 / 是否含图片 / 勾选
 *   [x] 4. 全选 / 取消全选
 *   [x] 5. 删除选中孤儿章节（二次确认，逐本调仓储并汇总删除条数、释放空间、跳过书数）
 *   [x] 6. 扫描字数重算目标（可重算章数 / 不可解章数）
 *   [x] 7. 勾选 + 全选
 *   [x] 8. 重算字数（逐本仓储调用，汇总更新章数/书数/跳过章数）
 *   [x] 9. 执行期禁用列表交互，并给「取消」入口
 *   [x] 10. 结果行留在页面（不靠 toast 承载完成信息）
 *   [x] 11. 空态文案（扫描过且为空）
 *   [ ] 12. 取消：部分不可用（仓储无取消令牌，见下）
 *   [ ] 13. 字数重算叶子依赖：部分不可用（仓储内有 GAP 抛错，见下）
 *
 * 不可用 / 语义偏差（如实标注）：
 *   · 取消：上游 cancel 掉协程后扫描真正停下；本端 BookCacheMaintenanceRepository.scan* 没有取消令牌，
 *     点「取消」只把本次结果作废（token 自增），底层循环仍跑完。语义是「不采纳本次结果」而非「中止 IO」。
 *   · 字数重算：仓储 recountWordCounts 的叶子 countReadableTextLength / upChapterWordCount 在依赖缺失时
 *     抛 CacheMaintenanceGap（仓储文件内已登记 GAP）；本页捕获并把 message 原样 toast，不吞错、不伪造结果。
 *   · formatBytes 与上游同口径：bytes / 1024^2，>=1024MB 显示 GB（两位小数）。
 *
 * 数据：AppModule.bookCacheMaintenanceRepository（真实仓储：扫 book_cache 目录与 chapters 表），不新造数据层。
 */
import { AppModule } from '../../../../di/AppModule';
import { BookCacheMaintenanceRepository } from '../../../../data/repository/BookCacheMaintenanceRepository';
import {
  DeletedChapterCache,
  OrphanedChapterGroup,
  RecountOutcome,
  WordCountRecountTarget
} from '../../../../domain/model/CacheMaintenanceIssue';
import { SettingsHintText, SettingsPage, SettingsTheme } from '../../../config/components/SettingItems';
import { Logger } from '../../../../utils/AppLog';
import { HosFontPx, HosSpacing } from '../../../theme/HosTokens';

const TAB_ORPHAN: number = 0;
const TAB_WORD_COUNT: number = 1;
const BUSY_NONE: number = 0;
const BUSY_SCAN: number = 1;
const BUSY_DELETE: number = 2;
const BUSY_RECOUNT: number = 3;

@Component
export struct CacheMaintenanceScreen {
  onBack: () => void = () => {};
  @State private tab: number = TAB_ORPHAN;
  @State private busyKind: number = BUSY_NONE;
  @State private scannedBooks: number = 0;
  @State private totalBooks: number = 0;
  @State private hasScanned: boolean = false;
  @State private orphanGroups: OrphanedChapterGroup[] = [];
  @State private selectedOrphanUrls: string[] = [];
  @State private recountTargets: WordCountRecountTarget[] = [];
  @State private selectedRecountUrls: string[] = [];
  @State private lastDeletion: DeletedChapterCache | null = null;
  @State private lastRecount: RecountOutcome | null = null;

  /** 作废代数：取消/切页签后自增，回调据此丢弃旧结果 */
  private token: number = 0;

  private repository(): BookCacheMaintenanceRepository {
    return AppModule.bookCacheMaintenanceRepository;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private isBusy(): boolean {
    return this.busyKind !== BUSY_NONE;
  }

  private toggleIn(list: string[], url: string): string[] {
    const next: string[] = [];
    for (const item of list) {
      if (item !== url) {
        next.push(item);
      }
    }
    if (next.length === list.length) {
      next.push(url);
    }
    return next;
  }

  private formatBytes(bytes: number): string {
    const mb: number = bytes / (1024 * 1024);
    if (mb >= 1024) {
      return (mb / 1024).toFixed(2) + ' GB';
    }
    return mb.toFixed(1) + ' MB';
  }

  private switchTab(tab: number): void {
    if (tab === this.tab) {
      return;
    }
    this.token = this.token + 1;
    this.busyKind = BUSY_NONE;
    this.tab = tab;
    this.hasScanned = false;
    this.scannedBooks = 0;
    this.totalBooks = 0;
    this.lastDeletion = null;
    this.lastRecount = null;
    this.orphanGroups = [];
    this.recountTargets = [];
    this.selectedOrphanUrls = [];
    this.selectedRecountUrls = [];
  }

  private cancel(): void {
    this.token = this.token + 1;
    this.busyKind = BUSY_NONE;
    this.toast('已取消（底层扫描不会中断，本次结果作废）');
  }

  // ------------------------------------------------------------ 扫描

  private async scanOrphans(): Promise<void> {
    const generation: number = this.token + 1;
    this.token = generation;
    this.busyKind = BUSY_SCAN;
    this.scannedBooks = 0;
    this.totalBooks = 0;
    try {
      const groups: OrphanedChapterGroup[] =
        await this.repository().scanOrphanedChapters((scanned: number, total: number) => {
          if (generation === this.token) {
            this.scannedBooks = scanned;
            this.totalBooks = total;
          }
        });
      if (generation !== this.token) {
        return;
      }
      this.orphanGroups = groups;
      this.selectedOrphanUrls = [];
      this.hasScanned = true;
    } catch (error) {
      if (generation === this.token) {
        Logger.error('CacheMaintenanceScreen.scanOrphans failed: ' + (error as Error).message);
        this.toast('扫描失败：' + (error as Error).message);
      }
    } finally {
      if (generation === this.token && this.busyKind === BUSY_SCAN) {
        this.busyKind = BUSY_NONE;
      }
    }
  }

  private async scanRecount(): Promise<void> {
    const generation: number = this.token + 1;
    this.token = generation;
    this.busyKind = BUSY_SCAN;
    this.scannedBooks = 0;
    this.totalBooks = 0;
    try {
      const targets: WordCountRecountTarget[] =
        await this.repository().scanRecountTargets((scanned: number, total: number) => {
          if (generation === this.token) {
            this.scannedBooks = scanned;
            this.totalBooks = total;
          }
        });
      if (generation !== this.token) {
        return;
      }
      this.recountTargets = targets;
      this.selectedRecountUrls = [];
      this.hasScanned = true;
    } catch (error) {
      if (generation === this.token) {
        Logger.error('CacheMaintenanceScreen.scanRecount failed: ' + (error as Error).message);
        this.toast('扫描失败：' + (error as Error).message);
      }
    } finally {
      if (generation === this.token && this.busyKind === BUSY_SCAN) {
        this.busyKind = BUSY_NONE;
      }
    }
  }

  // ------------------------------------------------------------ 删除 / 重算

  private async doDelete(): Promise<void> {
    if (this.selectedOrphanUrls.length === 0) {
      return;
    }
    const generation: number = this.token + 1;
    this.token = generation;
    this.busyKind = BUSY_DELETE;
    let deletedEntries: number = 0;
    let freedBytes: number = 0;
    let skippedBooks: number = 0;
    try {
      for (const group of this.orphanGroups) {
        if (this.selectedOrphanUrls.indexOf(group.bookUrl) < 0) {
          continue;
        }
        const names: Set<string> = new Set<string>();
        for (const name of group.entryNames) {
          names.add(name);
        }
        const result: DeletedChapterCache =
          await this.repository().deleteOrphanedChapters(group.bookUrl, names);
        deletedEntries += result.deletedEntries;
        freedBytes += result.freedBytes;
        skippedBooks += result.skippedBooks;
      }
      if (generation === this.token) {
        this.lastDeletion = new DeletedChapterCache(deletedEntries, freedBytes, skippedBooks);
        this.orphanGroups = this.orphanGroups.filter((group: OrphanedChapterGroup): boolean =>
          this.selectedOrphanUrls.indexOf(group.bookUrl) < 0);
        this.selectedOrphanUrls = [];
      }
    } catch (error) {
      Logger.error('CacheMaintenanceScreen.doDelete failed: ' + (error as Error).message);
      this.toast('删除失败：' + (error as Error).message);
    } finally {
      if (generation === this.token) {
        this.busyKind = BUSY_NONE;
      }
    }
  }

  private async recountSelected(): Promise<void> {
    if (this.selectedRecountUrls.length === 0) {
      return;
    }
    const generation: number = this.token + 1;
    this.token = generation;
    this.busyKind = BUSY_RECOUNT;
    this.scannedBooks = 0;
    this.totalBooks = this.selectedRecountUrls.length;
    const urls: Set<string> = new Set<string>();
    for (const url of this.selectedRecountUrls) {
      urls.add(url);
    }
    try {
      const outcome: RecountOutcome =
        await this.repository().recountWordCounts(urls, (scanned: number, total: number) => {
          if (generation === this.token) {
            this.scannedBooks = scanned;
            this.totalBooks = total;
          }
        });
      if (generation === this.token) {
        this.lastRecount = outcome;
        this.selectedRecountUrls = [];
      }
    } catch (error) {
      Logger.error('CacheMaintenanceScreen.recountSelected failed: ' + (error as Error).message);
      this.toast('重算失败：' + (error as Error).message);
    } finally {
      if (generation === this.token) {
        this.busyKind = BUSY_NONE;
      }
    }
  }

  // ------------------------------------------------------------ 视图

  @Builder
  actionRow() {
    Row() {
      if (this.isBusy()) {
        Text(this.busyKind === BUSY_SCAN
          ? '正在扫描 ' + this.scannedBooks.toString() + '/' + this.totalBooks.toString()
          : (this.busyKind === BUSY_DELETE ? '正在删除…' : '正在重算…'))
          .fontSize(HosFontPx.subtitle2)
          .fontColor(SettingsTheme.text())
          .layoutWeight(1)
        Text('取消')
          .fontSize(HosFontPx.subtitle2)
          .fontColor(SettingsTheme.danger())
          .padding(HosSpacing.sm)
          .onClick(() => {
            this.cancel();
          })
      } else {
        Text('立即扫描')
          .fontSize(HosFontPx.subtitle2)
          .fontColor(SettingsTheme.accent())
          .layoutWeight(1)
          .padding({ top: 8, bottom: 8 })
          .onClick(() => {
            if (this.tab === TAB_ORPHAN) {
              this.scanOrphans();
            } else {
              this.scanRecount();
            }
          })
        if (this.tab === TAB_ORPHAN && this.orphanGroups.length > 0) {
          Text(this.selectedOrphanUrls.length === this.orphanGroups.length ? '取消全选' : '全选')
            .fontSize(HosFontPx.subtitle2)
            .fontColor(SettingsTheme.accent())
            .padding(HosSpacing.sm)
            .onClick(() => {
              if (this.selectedOrphanUrls.length === this.orphanGroups.length) {
                this.selectedOrphanUrls = [];
              } else {
                const all: string[] = [];
                for (const group of this.orphanGroups) {
                  all.push(group.bookUrl);
                }
                this.selectedOrphanUrls = all;
              }
            })
        }
        if (this.tab === TAB_WORD_COUNT && this.recountTargets.length > 0) {
          Text(this.selectedRecountUrls.length === this.recountTargets.length ? '取消全选' : '全选')
            .fontSize(HosFontPx.subtitle2)
            .fontColor(SettingsTheme.accent())
            .padding(HosSpacing.sm)
            .onClick(() => {
              if (this.selectedRecountUrls.length === this.recountTargets.length) {
                this.selectedRecountUrls = [];
              } else {
                const all: string[] = [];
                for (const target of this.recountTargets) {
                  all.push(target.bookUrl);
                }
                this.selectedRecountUrls = all;
              }
            })
        }
        if (this.tab === TAB_ORPHAN && this.selectedOrphanUrls.length > 0) {
          Text('删除')
            .fontSize(HosFontPx.subtitle2)
            .fontColor(SettingsTheme.danger())
            .padding(HosSpacing.sm)
            .onClick(() => {
              this.getUIContext().showAlertDialog({
                title: '删除孤儿章节缓存',
                message: '确定删除选中的 ' + this.selectedOrphanUrls.length.toString()
                  + ' 本书的孤儿缓存吗？只删缓存目录，不动书与正文。',
                autoCancel: true,
                primaryButton: {
                  value: '取消',
                  action: () => {
                  }
                },
                secondaryButton: {
                  value: '删除',
                  fontColor: SettingsTheme.danger(),
                  action: () => {
                    this.doDelete();
                  }
                }
              });
            })
        }
        if (this.tab === TAB_WORD_COUNT && this.selectedRecountUrls.length > 0) {
          Text('重算')
            .fontSize(HosFontPx.subtitle2)
            .fontColor(SettingsTheme.accent())
            .padding(HosSpacing.sm)
            .onClick(() => {
              this.recountSelected();
            })
        }
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 6, bottom: 6 })
  }

  @Builder
  resultRows() {
    if (this.lastDeletion !== null) {
      SettingsHintText({
        text: '已删除 ' + this.lastDeletion.deletedEntries.toString() + ' 个缓存条目，释放 '
          + this.formatBytes(this.lastDeletion.freedBytes)
          + (this.lastDeletion.skippedBooks > 0
            ? ('；跳过 ' + this.lastDeletion.skippedBooks.toString() + ' 本书（正在读/缓存中）') : '')
      })
    }
    if (this.lastRecount !== null) {
      SettingsHintText({
        text: '已重算 ' + this.lastRecount.updatedChapters.toString() + ' 章，更新 '
          + this.lastRecount.updatedBooks.toString() + ' 本书字数'
          + (this.lastRecount.skippedChapters > 0
            ? ('；跳过 ' + this.lastRecount.skippedChapters.toString() + ' 章') : '')
      })
    }
  }

  @Builder
  orphanList() {
    if (this.orphanGroups.length === 0) {
      if (this.hasScanned && !this.isBusy()) {
        SettingsHintText({ text: '没有孤儿章节缓存。' })
      }
    } else {
      Column() {
      ForEach(this.orphanGroups, (group: OrphanedChapterGroup) => {
        Row() {
          Text(this.selectedOrphanUrls.indexOf(group.bookUrl) >= 0 ? '☑' : '☐')
            .fontSize(HosFontPx.title4)
            .fontColor(SettingsTheme.accent())
            .width(36)
            .textAlign(TextAlign.Center)
          Column() {
            Text(group.bookName)
              .fontSize(HosFontPx.subtitle2)
              .fontColor(SettingsTheme.text())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(group.entryNames.length.toString() + ' 条 · ' + this.formatBytes(group.bytes)
              + (group.containsImages ? ' · 含图片' : ''))
              .fontSize(HosFontPx.body3)
              .fontColor(SettingsTheme.subText())
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: 12, right: 16, top: 10, bottom: 10 })
        .opacity(this.isBusy() ? 0.5 : 1)
        .onClick(() => {
          if (!this.isBusy()) {
            this.selectedOrphanUrls = this.toggleIn(this.selectedOrphanUrls, group.bookUrl);
          }
        })
      }, (group: OrphanedChapterGroup) => group.bookUrl)
      }
      .width('100%')
    }
  }

  @Builder
  recountList() {
    if (this.recountTargets.length === 0) {
      if (this.hasScanned && !this.isBusy()) {
        SettingsHintText({ text: '没有需要重算字数的书。' })
      }
    } else {
      Column() {
      ForEach(this.recountTargets, (target: WordCountRecountTarget) => {
        Row() {
          Text(this.selectedRecountUrls.indexOf(target.bookUrl) >= 0 ? '☑' : '☐')
            .fontSize(HosFontPx.title4)
            .fontColor(SettingsTheme.accent())
            .width(36)
            .textAlign(TextAlign.Center)
          Column() {
            Text(target.bookName)
              .fontSize(HosFontPx.subtitle2)
              .fontColor(SettingsTheme.text())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(target.unsolvedChapters === 0
              ? ('可重算 ' + target.recountableChapters.toString() + ' 章')
              : ('需重算 ' + target.recountableChapters.toString() + ' 章，其中 '
                + target.unsolvedChapters.toString() + ' 章字数不可解（整书字数不更新）'))
              .fontSize(HosFontPx.body3)
              .fontColor(target.unsolvedChapters === 0
                ? SettingsTheme.subText() : SettingsTheme.danger())
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: 12, right: 16, top: 10, bottom: 10 })
        .opacity(this.isBusy() ? 0.5 : 1)
        .onClick(() => {
          if (!this.isBusy()) {
            this.selectedRecountUrls = this.toggleIn(this.selectedRecountUrls, target.bookUrl);
          }
        })
      }, (target: WordCountRecountTarget) => target.bookUrl)
      }
      .width('100%')
    }
  }

  build() {
    Column() {
      SettingsPage({ title: '缓存维护', onBack: () => { this.onBack(); } }) {
        Column() {
          Tabs({ barPosition: BarPosition.Start, index: this.tab }) {
            TabContent() {
              Column() {
                this.actionRow()
                this.resultRows()
                this.orphanList()
              }
              .width('100%')
            }.tabBar('孤儿章节')

            TabContent() {
              Column() {
                this.actionRow()
                this.resultRows()
                this.recountList()
              }
              .width('100%')
            }.tabBar('字数重算')
          }
          .barMode(BarMode.Fixed)
          .onChange((index: number) => {
            this.switchTab(index);
          })
          .height(560)
          .width('100%')

          SettingsHintText({
            text: '孤儿章节 = 书已删、但 book_cache 下仍保留章节正文的缓存目录；删除只动这些目录，'
              + '不动正在读的书。字数重算依赖正文解析，缺依赖的章节计入「不可解」并阻止整书字数更新。'
          })
        }
        .width('100%')
      }
    }
    .width('100%')
    .height('100%')
  }
}
