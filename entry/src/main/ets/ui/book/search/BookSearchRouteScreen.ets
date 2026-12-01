/**
 * 搜书页路由宿主：上游 `ui/book/search/SearchActivity.kt` + `SearchRouteScreen` 的装配层。
 *
 * 只做三件事：
 *  1. 造模型（模型需要 SearchKeywordDao；数据库没就绪时退回内存历史，不影响搜书）；
 *  2. 把模型状态快照成 @State（ArkUI 只有换引用才刷新，且 @Prop 深拷贝会丢类原型）；
 *  3. 挂弹层（范围选择 bindSheet、清空历史 alert）与副作用（toast / 打开详情 / 去书源管理）。
 *
 * 宿主契约与 1.0 时代的 SearchRouteScreen 保持一致（onBack / onBookAdded），
 * 另外补 onOpenBook / onOpenSourceManage 两个导航回调；导航本身由 MainNavGraph 决定（不在本文件域）。
 */
import { ReadTheme } from '../../../common/Constants';
import { AppDatabase } from '../../../data/AppDatabase';
import { SearchKeywordDaoImpl } from '../../../data/SearchKeywordDaoImpl';
import { SearchKeywordDao } from '../../../data/dao/SearchKeywordDao';
import { Logger } from '../../../utils/AppLog';
import { SearchBook } from '../../../service/source/schedule/SourceScheduler';
import { BookSearchScreen } from './BookSearchScreen';
import { BookSearchModel } from './BookSearchModel';
import { ScopeSelectSheet } from './ScopeSelectSheet';
import { SearchHistoryStore } from './SearchHistoryStore';
import {
  AddToShelfIntent, ClearSearchResultsIntent, ConfirmClearHistoryIntent, DeleteHistoryIntent,
  InitializeIntent, LoadMoreIntent, OpenBookInfoEffect, OpenSearchBookIntent, OpenSourceManageEffect,
  OpenSourceManageIntent, RemoveScopeItemIntent, SearchEffect, SearchIntent, SearchResultItemUi,
  SearchUiState, SelectAllScopeIntent, SetClearHistoryDialogVisibleIntent, SetScopeSheetVisibleIntent,
  ShowMessageEffect, snapshotState, StopSearchIntent, SubmitSearchIntent, ToggleScopeGroupIntent,
  ToggleScopeSourceIntent, UpdateQueryIntent, UseHistoryKeywordIntent
} from './SearchContract';
import { SearchKeyword } from '../../../data/entities/SearchKeyword';
import { BookSource } from '../../../data/entities/BookSource';
import { HosColors } from '../../theme/HosTokens';

@Component
export struct BookSearchRouteScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State ui: SearchUiState = new SearchUiState();

  /** 进入时带的关键字（上游 MainRouteSearch(key)） */
  initialKeyword: string = '';
  /** 进入时带的范围串（上游 MainRouteSearch(scopeRaw)） */
  initialScopeRaw: string = '';

  onBack: () => void = () => {};
  /** 加书架成功：宿主负责提示 + 刷新书架（与 1.0 的 onSourceBookAdded 同义） */
  onBookAdded: (bookName: string) => void = () => {};
  /** 打开书籍详情：宿主决定导航（本文件域不含导航） */
  onOpenBook: (name: string, author: string, bookUrl: string, origin: string,
    coverUrl: string) => void = () => {};
  onOpenSourceManage: () => void = () => {};

  private model: BookSearchModel | null = null;
  private dialogShowing: boolean = false;

  aboutToAppear(): void {
    const model = new BookSearchModel(new SearchHistoryStore(BookSearchRouteScreen.createHistoryDao()));
    this.model = model;
    model.bind(() => {
      this.sync();
    }, (effect: SearchEffect) => {
      this.handleEffect(effect);
    }, (bookName: string) => {
      this.onBookAdded(bookName);
    });
    this.sync();
    model.initialize(this.initialKeyword, this.initialScopeRaw).catch((err: Error) => {
      Logger.error('search initialize failed: ' + err.message);
    });
  }

  aboutToDisappear(): void {
    if (this.model !== null) {
      this.model.onIntent(new StopSearchIntent());
    }
  }

  /** 数据库没就绪（探针/首次启动失败）时返回 null：历史退化为进程内存储 */
  private static createHistoryDao(): SearchKeywordDao | null {
    try {
      return new SearchKeywordDaoImpl(AppDatabase.getStore());
    } catch (err) {
      Logger.warn('SearchKeywordDao 不可用，搜索历史只存在内存：' + String(err));
      return null;
    }
  }

  private sync(): void {
    if (this.model === null) {
      return;
    }
    this.ui = snapshotState(this.model.state);
    if (this.ui.showClearHistoryDialog && !this.dialogShowing) {
      this.dialogShowing = true;
      this.showClearHistoryDialog();
    }
  }

  private handleEffect(effect: SearchEffect): void {
    if (effect instanceof ShowMessageEffect) {
      const message: string = (effect as ShowMessageEffect).message;
      this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
      return;
    }
    if (effect instanceof OpenBookInfoEffect) {
      const book: SearchBook = (effect as OpenBookInfoEffect).book;
      this.onOpenBook(book.name, book.author, book.bookUrl, book.origin, book.coverUrl);
      return;
    }
    if (effect instanceof OpenSourceManageEffect) {
      this.onOpenSourceManage();
      return;
    }
  }

  private dispatch(intent: SearchIntent): void {
    if (this.model !== null) {
      this.model.onIntent(intent);
    }
  }

  private showClearHistoryDialog(): void {
    this.getUIContext().showAlertDialog({
      title: '清空搜索历史',
      message: '搜索历史会全部删除，无法恢复',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
          this.dialogShowing = false;
          this.dispatch(new SetClearHistoryDialogVisibleIntent(false));
        }
      },
      secondaryButton: {
        value: '清空',
        fontColor: HosColors.warning,
        action: () => {
          this.dialogShowing = false;
          this.dispatch(new ConfirmClearHistoryIntent());
        }
      },
      cancel: () => {
        this.dialogShowing = false;
        this.dispatch(new SetClearHistoryDialogVisibleIntent(false));
      }
    });
  }

  private selectedGroupNames(): string[] {
    const names: string[] = [];
    const raw: string = this.ui.scopeRaw;
    if (raw.length === 0 || raw.indexOf('"group"') < 0) {
      return names;
    }
    for (const name of this.ui.scopeDisplayNames) {
      names.push(name);
    }
    return names;
  }

  @Builder
  scopeSheetBuilder() {
    ScopeSelectSheet({
      groups: this.ui.enabledGroups,
      sources: this.ui.enabledSources,
      isAllScope: this.ui.isAllScope,
      selectedGroupNames: this.selectedGroupNames(),
      selectedSourceUrls: this.ui.selectedScopeSourceUrls,
      theme: this.theme,
      onToggleGroup: (groupName: string) => {
        this.dispatch(new ToggleScopeGroupIntent(groupName));
      },
      onToggleSource: (source: BookSource) => {
        this.dispatch(new ToggleScopeSourceIntent(source));
      },
      onSelectAll: () => {
        this.dispatch(new SelectAllScopeIntent());
      },
      onClose: () => {
        this.dispatch(new SetScopeSheetVisibleIntent(false));
      }
    })
  }

  build() {
    BookSearchScreen({
      ui: this.ui,
      theme: this.theme,
      onBack: () => {
        this.onBack();
      },
      onQueryChange: (value: string) => {
        this.dispatch(new UpdateQueryIntent(value));
      },
      onSubmit: () => {
        this.dispatch(new SubmitSearchIntent());
      },
      onStop: () => {
        this.dispatch(new StopSearchIntent());
      },
      onLoadMore: () => {
        this.dispatch(new LoadMoreIntent());
      },
      onClearResults: () => {
        this.dispatch(new ClearSearchResultsIntent());
      },
      onOpenScopeSheet: () => {
        this.dispatch(new SetScopeSheetVisibleIntent(true));
      },
      onUseHistory: (keyword: string) => {
        this.dispatch(new UseHistoryKeywordIntent(keyword));
      },
      onDeleteHistory: (item: SearchKeyword) => {
        this.dispatch(new DeleteHistoryIntent(item));
      },
      onClearHistory: () => {
        this.dispatch(new SetClearHistoryDialogVisibleIntent(true));
      },
      onRemoveScopeItem: (name: string) => {
        this.dispatch(new RemoveScopeItemIntent(name));
      },
      onAddToShelf: (item: SearchResultItemUi) => {
        this.dispatch(new AddToShelfIntent(item.book, item.origins, item.originNames));
      },
      onOpenBook: (item: SearchResultItemUi) => {
        this.dispatch(new OpenSearchBookIntent(item.book));
      },
      onOpenSourceManage: () => {
        this.dispatch(new OpenSourceManageIntent());
      }
    })
      .bindSheet(this.ui.showScopeSheet, this.scopeSheetBuilder(), {
        height: SheetSize.MEDIUM,
        dragBar: true,
        onDisappear: () => {
          this.dispatch(new SetScopeSheetVisibleIntent(false));
        }
      })
  }
}
