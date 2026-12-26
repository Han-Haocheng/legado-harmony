import { BookGroup } from '../../../data/entities/BookGroup';
import { BookSource } from '../../../data/entities/BookSource';
import { SearchBook } from '../../../service/source/schedule/SourceScheduler';
import { ConflictBookSummary } from '../../../domain/usecase/AddToBookshelfUseCase';
import {
  BookInfoBookUi,
  BookInfoIntent,
  BookInfoIntentKind,
  BookInfoSheetKind,
  BookInfoUiState,
} from './BookInfoContract';
import { ChangeSourceMigrationOptions } from '../../../domain/model/ChangeSourceMigrationOptions';
import { BookInfoViewModel } from './BookInfoViewModel';
import {
  DetailConflictSheet,
  DetailCoverSheet,
  DetailGroupSheet,
  DetailReadRecordSheet,
  DetailShelfDeleteSheet,
  DetailSourceSheet,
  DetailVariableSheet
} from './detail/DetailSheets';
import { DetailRemarkOverlay } from './detail/DetailOverlays';

/**
 * 详情操作面板层（分组/封面/换源/删除/阅读记录/变量/冲突 + 备注浮层）。
 *
 * 单源：详情整页（BookInfoScreen）、阅读页宿主（view/ReaderView.ets）、书架宿主
 * （ui/main/MainShell.ets）三处共用本组件——禁第二套面板与第二套 bindSheet 内容体。
 * 面板数据全部读 vm 快照；动作经 onIntent 回宿主，副作用由 BookInfoActionHost 分派落地。
 *
 * 面板量与详情屏同口径：单层 bindSheet（规格 §3.3 层级两层制；冲突面板是内容体，不加第二层），
 * 备注是弹窗语义，走页内浮层（ItemRecordInsertDialog 模式）。
 */
@Component
export struct BookInfoPanels {
  vm: BookInfoViewModel | null = null;
  /** 每次 vm 状态变化由宿主 +1，驱动本组件重建（同详情屏：@Prop 深拷贝丢原型，传 vm + version） */
  @Prop version: number = 0;
  onIntent: (intent: BookInfoIntent) => void = (_intent: BookInfoIntent) => {};
  onSearchInSource: (sourceUrl: string, keyword: string) => Promise<SearchBook[]> =
    (_sourceUrl: string, _keyword: string) => Promise.resolve(new Array<SearchBook>());

  private state(): BookInfoUiState {
    BookInfoPanels.markVersion(this.version);
    if (this.vm === null) {
      return new BookInfoUiState();
    }
    return this.vm.snapshot();
  }

  /**
   * 只为在渲染帧里读一次 @Prop version、把调用方登记到 version 的依赖表上（函数体故意为空）。
   * 与详情屏同一口径：不在帧内读 version，宿主 +1 后本组件不会重渲染。
   */
  private static markVersion(version: number): void {
  }

  private book(): BookInfoBookUi | null {
    return this.state().book;
  }

  private groups(): BookGroup[] {
    return this.vm === null ? [] : this.vm.groupsSnapshot();
  }

  private sources(): BookSource[] {
    return this.vm === null ? [] : this.vm.sourcesSnapshot();
  }

  private currentName(): string {
    const book = this.book();
    return book === null ? '' : book.name;
  }

  private currentCoverPath(): string {
    const book = this.book();
    if (book === null || book.coverPath === null) {
      return '';
    }
    return book.coverPath;
  }

  private currentGroup(): number {
    const book = this.book();
    return book === null ? 0 : book.group;
  }

  /** 备注编辑初值（编辑浮层需要 null 透传时给空串） */
  private remarkDraftText(): string {
    const book = this.book();
    if (book === null || book.remark === null) {
      return '';
    }
    return book.remark;
  }

  /** VARIABLE 面板三参（title/value/comment）从 VM 的 pendingSheet 载荷取 */
  private variableTitle(): string {
    if (this.vm === null) {
      return '设置变量';
    }
    const pending = this.vm.pendingSheetSnapshot();
    if (pending === null || pending.editor === null) {
      return '设置变量';
    }
    return pending.editor.title;
  }

  private variableValue(): string {
    if (this.vm === null) {
      return '';
    }
    const pending = this.vm.pendingSheetSnapshot();
    if (pending === null || pending.editor === null) {
      return '';
    }
    return pending.editor.value;
  }

  private variableComment(): string {
    if (this.vm === null) {
      return '';
    }
    const pending = this.vm.pendingSheetSnapshot();
    if (pending === null || pending.editor === null) {
      return '';
    }
    return pending.editor.comment;
  }

  /** 面板开合态 = vm 状态派生（分组/封面/换源/删除/阅读记录/变量 或 书架冲突），不另设宿主布尔 */
  private sheetOpen(): boolean {
    const state: BookInfoUiState = this.state();
    return state.sheet !== BookInfoSheetKind.NONE || state.shelfConflict !== null;
  }

  /** bindSheet 的单层内容体（分组/封面/换源/删除/阅读记录/变量/冲突；NONE = 占位空列） */
  @Builder
  sheetContent() {
    if (this.state().sheet === BookInfoSheetKind.GROUP_PICKER) {
      DetailGroupSheet({
        groups: this.groups(),
        currentGroup: this.currentGroup(),
        onConfirm: (groupId: number) => {
          this.onIntent(BookInfoIntent.selectGroup(groupId));
        }
      })
    } else if (this.state().sheet === BookInfoSheetKind.COVER_PICKER) {
      DetailCoverSheet({
        currentCover: this.currentCoverPath(),
        onSelect: (coverUrl: string) => {
          this.onIntent(BookInfoIntent.selectCover(coverUrl));
        }
      })
    } else if (this.state().sheet === BookInfoSheetKind.SOURCE_PICKER) {
      DetailSourceSheet({
        sources: this.sources(),
        initialKeyword: this.currentName(),
        onSearch: (sourceUrl: string, keyword: string): Promise<SearchBook[]> => {
          return this.onSearchInSource(sourceUrl, keyword);
        },
        onReplace: (intent: BookInfoIntent) => {
          this.onIntent(intent);
        },
        onAddAsNewBook: (intent: BookInfoIntent) => {
          this.onIntent(intent);
        }
      })
    } else if (this.state().sheet === BookInfoSheetKind.SHELF_DELETE) {
      DetailShelfDeleteSheet({
        bookName: this.currentName(),
        deleteOriginal: this.state().deleteOriginal,
        onConfirm: (deleteOriginal: boolean) => {
          const intent: BookInfoIntent = BookInfoIntent.of(BookInfoIntentKind.SHELF_DELETE_CONFIRM);
          intent.deleteOriginal = deleteOriginal;
          this.onIntent(intent);
        },
        onDismiss: () => {
          this.onIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_SHEET));
        }
      })
    } else if (this.state().sheet === BookInfoSheetKind.READ_RECORD) {
      DetailReadRecordSheet({
        totalReadTime: this.state().readRecordTotalTime,
        timelineDays: this.state().readRecordTimelineDays,
        onDismiss: () => {
          this.onIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_SHEET));
        }
      })
    } else if (this.state().sheet === BookInfoSheetKind.VARIABLE) {
      DetailVariableSheet({
        title: this.variableTitle(),
        comment: this.variableComment(),
        initialValue: this.variableValue(),
        onSave: (value: string) => {
          this.onIntent(BookInfoIntent.updateVariable(value));
          this.onIntent(BookInfoIntent.saveVariable());
        },
        onDismiss: () => {
          this.onIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_SHEET));
        }
      })
    } else if (this.state().shelfConflict !== null) {
      DetailConflictSheet({
        conflict: this.state().shelfConflict,
        isResolving: this.state().isResolvingShelfConflict,
        onOpenExistingBook: (summary: ConflictBookSummary) => {
          const intent: BookInfoIntent = BookInfoIntent.of(BookInfoIntentKind.OPEN_SHELF_CONFLICT_BOOK);
          intent.summary = summary;
          this.onIntent(intent);
        },
        onCoexist: (existingBookUrl: string, options: ChangeSourceMigrationOptions) => {
          const intent: BookInfoIntent = BookInfoIntent.of(BookInfoIntentKind.COEXIST_WITH_SHELF_CONFLICT);
          intent.existingBookUrl = existingBookUrl;
          intent.options = options;
          this.onIntent(intent);
        },
        onMigrate: (existingBookUrl: string, options: ChangeSourceMigrationOptions) => {
          const intent: BookInfoIntent = BookInfoIntent.of(BookInfoIntentKind.MIGRATE_SHELF_CONFLICT);
          intent.existingBookUrl = existingBookUrl;
          intent.options = options;
          this.onIntent(intent);
        },
        onDismiss: () => {
          this.onIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_SHELF_CONFLICT));
        }
      })
    } else {
      Column()
        .width('100%')
        .height(1)
    }
  }

  build() {
    Stack() {
      if (this.state().dialog === 1) {
        DetailRemarkOverlay({
          initialRemark: this.remarkDraftText(),
          onConfirm: (remark: string) => {
            this.onIntent(BookInfoIntent.updateRemark(remark));
          },
          onDismiss: () => {
            this.onIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_DIALOG));
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    // 面板未开时放行底下内容点按（Transparent = 自身与子节点响应、不阻塞兄弟）；弹窗态收成模态（Default）
    .hitTestBehavior(this.state().dialog === 1 ? HitTestMode.Default : HitTestMode.Transparent)
    .bindSheet(this.sheetOpen(), this.sheetContent(), {
      height: 520,
      dragBar: true,
      showClose: false,
      onDisappear: (): void => {
        this.onIntent(BookInfoIntent.of(BookInfoIntentKind.DISMISS_SHEET));
      }
    })
  }
}
