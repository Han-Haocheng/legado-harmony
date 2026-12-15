import { pasteboard } from '@kit.BasicServicesKit';
import {
  BookInfoEffect,
  BookInfoEffectKind,
  BookInfoIntent,
  BookInfoUiState
} from './BookInfoContract';
import { BookInfoViewModel } from './BookInfoViewModel';
import { detailMenuIntentOf } from './detail/DetailOverlays';
import { SearchBook } from '../../../service/source/schedule/SourceScheduler';

/**
 * 详情动作宿主（单源）。上游 BookInfoRouteScreen.kt 的 effects 分派表。
 *
 * 单源：详情整页（BookInfoRouteScreen）、阅读页宿主（view/ReaderView.ets）、书架宿主
 * （ui/main/MainShell.ets）三处共用同一个「意图 -> 副作用」分派实现（禁第二套 runEffects）。
 * 副作用落地（导航/跳转）按宿主能力走 sinks 回调：同一意图在不同宿主的落地目的地可以不同，
 * 但「有哪些副作用」只有这一个真源。
 */

/** 副作用落地回调（各宿主按自己的能力填；未填即忽略该副作用） */
export class BookInfoActionSinks {
  showMessage: (message: string) => void = (_message: string) => {};
  openReader: (bookUrl: string, inBookshelf: boolean, chapterChanged: boolean) => void =
    (_bookUrl: string, _inBookshelf: boolean, _chapterChanged: boolean) => {};
  openToc: () => void = () => {};
  openBookInfoEdit: (bookUrl: string) => void = (_bookUrl: string) => {};
  openSourceLogin: (sourceUrl: string) => void = (_sourceUrl: string) => {};
  openSearch: (keyword: string) => void = (_keyword: string) => {};
  openKnowledge: (bookUrl: string) => void = (_bookUrl: string) => {};
  openBookInfo: (name: string, author: string, origin: string, coverPath: string) => void =
    (_name: string, _author: string, _origin: string, _coverPath: string) => {};
  openExploreShow: (sourceUrl: string) => void = (_sourceUrl: string) => {};
  shelfChanged: () => void = () => {};
  finish: () => void = () => {};
}

/** 详情动作宿主：持 vm + 一处 effects 分派 + 版本号（宿主用 @State 镜像 version 触发重建） */
export class BookInfoActionHost {
  vm: BookInfoViewModel;
  version: number = 0;
  private loadedKey: string = '';

  constructor(vm: BookInfoViewModel | null = null) {
    this.vm = vm === null ? new BookInfoViewModel() : vm;
  }

  /** 装载书目（幂等：同一书目重复调用不重复 initData）；成功即 version +1 */
  async load(bookUrl: string, name: string = '', author: string = '', origin: string = '',
    coverPath: string = ''): Promise<void> {
    const key: string = bookUrl + '|' + name + '|' + author + '|' + origin;
    if (this.loadedKey === key) {
      return;
    }
    this.loadedKey = key;
    await this.vm.initData(bookUrl, name, author, origin, coverPath);
    this.version = this.version + 1;
  }

  snapshot(): BookInfoUiState {
    return this.vm.snapshot();
  }

  searchInSource(sourceUrl: string, keyword: string): Promise<SearchBook[]> {
    return this.vm.searchInSource(sourceUrl, keyword);
  }

  /** 一次意图分派：vm.onIntent -> 收副作用 -> 落地 -> version +1 */
  dispatch(intent: BookInfoIntent, sinks: BookInfoActionSinks): void {
    this.vm.onIntent(intent);
    this.version = this.version + 1;
    this.runEffects(sinks);
  }

  /** 「更多」菜单键 -> 意图（键面/动作 = detail/DetailOverlays 单源映射，禁第二套动作表） */
  dispatchMenuKey(key: string, sinks: BookInfoActionSinks): void {
    this.dispatch(detailMenuIntentOf(key), sinks);
  }

  /** 上游 BookInfoRouteScreen.runEffects 的分派表（顺序 1:1） */
  runEffects(sinks: BookInfoActionSinks): void {
    const effects: BookInfoEffect[] = this.vm.drainEffects();
    for (const effect of effects) {
      if (effect.kind === BookInfoEffectKind.SHOW_MESSAGE) {
        sinks.showMessage(effect.message);
      } else if (effect.kind === BookInfoEffectKind.FINISH) {
        sinks.finish();
      } else if (effect.kind === BookInfoEffectKind.OPEN_READER) {
        sinks.openReader(effect.bookUrl, effect.inBookshelf, effect.chapterChanged);
      } else if (effect.kind === BookInfoEffectKind.OPEN_TOC) {
        sinks.openToc();
      } else if (effect.kind === BookInfoEffectKind.OPEN_BOOK_INFO_EDIT) {
        sinks.openBookInfoEdit(effect.bookUrl);
      } else if (effect.kind === BookInfoEffectKind.OPEN_BOOK_SOURCE_EDIT) {
        // 书源编辑入口在菜单里未开放，保留分派位置（与详情页同口径）
      } else if (effect.kind === BookInfoEffectKind.OPEN_SOURCE_LOGIN) {
        sinks.openSourceLogin(effect.sourceUrl);
      } else if (effect.kind === BookInfoEffectKind.COPY_TEXT) {
        this.copyText(effect.text, sinks);
      } else if (effect.kind === BookInfoEffectKind.OPEN_SEARCH) {
        sinks.openSearch(effect.text);
      } else if (effect.kind === BookInfoEffectKind.OPEN_KNOWLEDGE) {
        sinks.openKnowledge(effect.bookUrl);
      } else if (effect.kind === BookInfoEffectKind.NAVIGATE_TO_BOOK_INFO) {
        sinks.openBookInfo(effect.navName, effect.navAuthor, effect.navOrigin, effect.navCoverPath);
      } else if (effect.kind === BookInfoEffectKind.NAVIGATE_TO_EXPLORE_SHOW) {
        sinks.openExploreShow(effect.sourceUrl);
      }
    }
  }

  private copyText(text: string, sinks: BookInfoActionSinks): void {
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setData(data).then((): void => {
        sinks.showMessage('已复制');
      }).catch((err: Error): void => {
        sinks.showMessage('复制失败：' + err.message);
      });
    } catch (err) {
      sinks.showMessage('复制失败：' + (err as Error).message);
    }
  }
}
