import { ReadTheme } from '../../../common/Constants';
import { Book } from '../../../data/entities/Book';
import { BookChapter } from '../../../data/entities/BookChapter';
import { AppModule } from '../../../di/AppModule';
import { AppConfigStore } from '../../../help/config/AppConfigStore';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { Logger } from '../../../utils/AppLog';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import { DownloadState, TocDataSource, TocHierarchy, TocItem } from './TocHierarchy';

/** 取色：与设置体系同一口径（themeMode "2" = 深色），复用现有 view/Theme.ets 的色板 */
class TocTheme {
  static colors(): ThemeColors {
    // 设置存储未装配完时读 gateway 会抛错（上游 checkNotNull 同义），这里退回浅色
    const dark: boolean = AppConfigStore.initialized
      && SettingsGateways.appShell.currentSettings.themeMode === '2';
    return AppTheme.colorsOf(dark ? ReadTheme.DARK : ReadTheme.LIGHT);
  }
}

/**
 * 目录页主体。
 * Kotlin 源: ui/book/toc/TocScreen.kt（1259 行）+ TocViewModel.kt（1141 行）+ TocHierarchy.kt（86 行）
 *
 * 本次落地 TocScreen 的「目录」页（上游是 3 页 pager 的第 0 页）与这些行为：
 *   章节列表（卷行 + 章节行，按 tocLevel 缩进）
 *   卷折叠 / 展开（单卷点标题、顶部菜单「展开全部 / 折叠全部」）
 *   当前章定位（进页自动滚到当前章 + 菜单「定位当前章」）
 *   正序 / 倒序（上游 TocIntent.ReverseToc + reverseTocHierarchy：按层级反转子节点顺序）
 *   搜索（上游 filterData：搜索时忽略折叠、卷始终显示、按展示标题包含匹配）
 *   跳转（点可读章节回调 onOpenChapter(chapter.index)；卷只折叠不跳）
 *
 * 不含的上游内容（都在 TocScreen 的另外两页或菜单里，等后续卡，不要在这里补假数据）：
 *   书签页（TocBookmarkItemUi + 导出 md）、笔记页（TocMarkingItemUi）、批量选择（多选 + 缓存下载 +
 *   加书签/删配音），以及「更新目录」拉取（LocalBook/WebBook 侧）、标题替换（ContentProcessor 的
 *   getTitleReplaceRules 未移植，所以 displayTitle 只做去换行 + 简繁）、缓存下载状态徽标（缓存服务未接）。
 *
 * 语义细节按上游逐条对齐：
 *   - 折户口径两种场景（扁平 TXT 分卷 / 多层级 EPUB）见 TocHierarchy.visiblePositions，与 ReaderView 一致；
 *   - 搜索时 volume 行恒显示（`!isSearch || contains || isVolume`）；
 *   - 当前章标记 = 章节 index == book.durChapterIndex（上游 composeUiState 的 isDur）；
 *   - 落点若是卷，收敛到可读章节（TocHierarchy.normalizeReadableIndex），与阅读页同一套口径。
 */
@Component
export struct BookTocScreen {
  @Prop bookUrl: string = '';
  onBack: () => void = () => {};
  /** 跳转：传章节 index（= BookChapter.index），由宿主导航到阅读页对应章 */
  onOpenChapter: (chapterIndex: number) => void = () => {};
  /** 打开上游 TxtTocRulePreviewScreen（TXT 目录规则预览；仅本地 TXT 书有意义） */
  onOpenTocRulePreview: () => void = () => {};

  @State private book: Book | null = null;
  @State private collapsed: number[] = [];
  @State private query: string = '';
  @State private searching: boolean = false;
  @State private isReverse: boolean = false;
  @State private showWordCount: boolean = true;
  @State private loading: boolean = true;
  @State private errorText: string = '';
  @State private loaded: boolean = false;
  @State private currentIndex: number = -1;
  @State private totalChapters: number = 0;

  private chapters: BookChapter[] = [];
  private items: TocItem[] = [];
  private source: TocDataSource = new TocDataSource();
  private scroller: Scroller = new Scroller();
  private chineseConverterType: number = 0;
  private pendingScrollIndex: number = -1;

  aboutToAppear(): void {
    this.load();
  }

  // ---------------------------------------------------------------- 取数

  private async load(): Promise<void> {
    this.loading = true;
    this.errorText = '';
    try {
      this.book = await AppModule.books.getBook(this.bookUrl);
      this.chineseConverterType = AppConfigStore.initialized
        ? SettingsGateways.read.currentSettings.chineseConverterType : 0;
      const list: BookChapter[] = await AppModule.chapters.getChapterList(this.bookUrl);
      this.chapters = list;
      this.totalChapters = TocHierarchy.readableCount(list);
      const rawIndex: number = this.book === null ? -1 : this.book.durChapterIndex;
      this.currentIndex = TocHierarchy.normalizeReadableIndex(list, rawIndex);
      this.collapsed = TocHierarchy.expandAll();
      if (list.length === 0) {
        this.errorText = '本书还没有目录，请先在书架更新目录';
      }
      this.rebuild(true);
    } catch (err) {
      Logger.error('BookTocScreen.load failed: ' + (err as Error).message);
      this.errorText = '读取目录失败：' + (err as Error).message;
    } finally {
      this.loading = false;
    }
  }

  // ---------------------------------------------------------------- 列表构建

  /** 上游 filterData + composeUiState：搜索时忽略折叠、卷恒显示；否则按折叠过滤 */
  private rebuild(scrollToCurrent: boolean): void {
    const base: BookChapter[] = this.isReverse ? TocHierarchy.reverse(this.chapters) : this.chapters;
    const keyword: string = this.query.trim().toLowerCase();
    const durIndex: number = this.book === null ? -1 : this.book.durChapterIndex;
    const next: TocItem[] = [];
    if (keyword.length > 0) {
      for (let i: number = 0; i < base.length; i++) {
        const chapter: BookChapter = base[i];
        const title: string = this.displayTitleOf(chapter);
        if (chapter.isVolume || title.toLowerCase().indexOf(keyword) >= 0) {
          next.push(this.itemOf(chapter, title, false, durIndex));
        }
      }
    } else {
      const positions: number[] = TocHierarchy.visiblePositions(base, this.collapsed);
      for (const position of positions) {
        const chapter: BookChapter = base[position];
        const folded: boolean = chapter.isVolume && this.collapsed.indexOf(chapter.index) >= 0;
        next.push(this.itemOf(chapter, this.displayTitleOf(chapter), folded, durIndex));
      }
    }
    this.items = next;
    this.source.setData(next);
    this.loaded = true;
    if (scrollToCurrent) {
      this.pendingScrollIndex = this.visibleIndexOfCurrent();
      // 列表刚换过数据，等这一帧渲染完再滚（直接滚会按旧下标）
      setTimeout(() => {
        this.applyPendingScroll();
      }, 0);
    }
  }

  private itemOf(chapter: BookChapter, title: string, folded: boolean, durIndex: number): TocItem {
    const isLocal: boolean = this.book === null ? false : AppModule.isLocalBook(this.book);
    // 上游会区分 DOWNLOADING / ERROR / SUCCESS；缓存下载服务未移植前只有「本地书 / 无缓存」两种真实值
    const downloadState: number = isLocal ? DownloadState.LOCAL : DownloadState.NONE;
    return new TocItem(chapter, chapter.index, TocHierarchy.levelOf(chapter), folded, title,
      downloadState, chapter.index === durIndex);
  }

  /**
   * 展示标题：上游 `chapter.getDisplayTitle(useReplace, chineseConverterType)`。
   * 标题替换规则（ContentProcessor.getTitleReplaceRules）未移植，useReplace 恒 false（TODO）。
   */
  private displayTitleOf(chapter: BookChapter): string {
    return chapter.getDisplayTitle(null, false, true, this.chineseConverterType);
  }

  /** 当前章在可见行里的下标；不在可见区（被折叠/被搜索过滤）返回 -1 */
  private visibleIndexOfCurrent(): number {
    for (let i: number = 0; i < this.items.length; i++) {
      if (this.items[i].chapter.index === this.currentIndex) {
        return i;
      }
    }
    return -1;
  }

  private applyPendingScroll(): void {
    const target: number = this.pendingScrollIndex;
    this.pendingScrollIndex = -1;
    if (target >= 0 && target < this.items.length) {
      this.scroller.scrollToIndex(target);
    }
  }

  // ---------------------------------------------------------------- 动作

  private toggleVolume(item: TocItem): void {
    const index: number = item.chapter.index;
    const at: number = this.collapsed.indexOf(index);
    if (at >= 0) {
      const next: number[] = this.collapsed.slice();
      next.splice(at, 1);
      this.collapsed = next;
    } else {
      this.collapsed = this.collapsed.concat([index]);
    }
    this.rebuild(false);
  }

  private expandAll(): void {
    this.collapsed = TocHierarchy.expandAll();
    this.rebuild(false);
  }

  private collapseAll(): void {
    this.collapsed = TocHierarchy.collapseAll(this.chapters);
    this.rebuild(false);
  }

  private toggleReverse(): void {
    this.isReverse = !this.isReverse;
    this.rebuild(true);
  }

  private toggleSearch(): void {
    this.searching = !this.searching;
    if (!this.searching) {
      this.query = '';
      this.rebuild(false);
    }
  }

  private onQueryChange(value: string): void {
    this.query = value;
    this.rebuild(false);
  }

  private locateCurrent(): void {
    const target: number = this.visibleIndexOfCurrent();
    if (target >= 0) {
      this.scroller.scrollToIndex(target);
      return;
    }
    // 当前章被折叠或被搜索过滤：清掉过滤条件再定位（上游是展开到当前章）
    this.query = '';
    this.searching = false;
    this.collapsed = TocHierarchy.expandAll();
    this.rebuild(false);
    const retry: number = this.visibleIndexOfCurrent();
    if (retry >= 0) {
      this.scroller.scrollToIndex(retry);
    }
  }

  // ---------------------------------------------------------------- 视图

  private subtitle(): string {
    const total: string = '共 ' + this.totalChapters.toString() + ' 章';
    if (this.currentIndex < 0) {
      return total;
    }
    return total + ' · 当前第 ' + (this.currentIndex + 1).toString() + ' 章';
  }

  private menuItems(): MenuElement[] {
    const items: MenuElement[] = [];
    const expand: MenuElement = {
      value: '展开全部',
      action: () => {
        this.expandAll();
      }
    };
    const collapse: MenuElement = {
      value: '折叠全部',
      action: () => {
        this.collapseAll();
      }
    };
    const reverse: MenuElement = {
      value: this.isReverse ? '切回正序' : '倒序目录',
      action: () => {
        this.toggleReverse();
      }
    };
    const wordCount: MenuElement = {
      value: this.showWordCount ? '隐藏字数' : '显示字数',
      action: () => {
        this.showWordCount = !this.showWordCount;
      }
    };
    const locate: MenuElement = {
      value: '定位当前章',
      action: () => {
        this.locateCurrent();
      }
    };
    items.push(locate);
    const previewRule: MenuElement = {
      value: 'TXT 目录规则预览',
      action: () => {
        this.onOpenTocRulePreview();
      }
    };
    items.push(previewRule);
    items.push(expand);
    items.push(collapse);
    items.push(reverse);
    items.push(wordCount);
    return items;
  }

  /** 上游 TocItemUi.wordCount：章节字数（本端实体里是可空字符串，空/未开启就不显示） */
  private wordCountText(item: TocItem): string {
    if (!this.showWordCount) {
      return '';
    }
    const raw: string | null = item.chapter.wordCount;
    if (raw === null) {
      return '';
    }
    const text: string = raw.trim();
    return text.length === 0 ? '' : text + ' 字';
  }

  @Builder
  tocRow(item: TocItem) {
    Row() {
      if (item.chapter.isVolume) {
        Text(item.collapsed ? '▸' : '▾')
          .fontSize(14)
          .fontColor(TocTheme.colors().subText)
          .width(20)
        Text(item.displayTitle)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(TocTheme.colors().text)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      } else {
        Text((item.chapter.index + 1).toString())
          .fontSize(12)
          .fontColor(item.isDur ? TocTheme.colors().accent : TocTheme.colors().subText)
          .width(item.level > 0 ? 34 : 40)
          .textAlign(TextAlign.End)
        Text(item.displayTitle)
          .fontSize(15)
          .fontColor(item.isDur ? TocTheme.colors().accent : TocTheme.colors().text)
          .fontWeight(item.isDur ? FontWeight.Medium : FontWeight.Normal)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ left: 8 })
        if (this.wordCountText(item).length > 0) {
          Text(this.wordCountText(item))
            .fontSize(11)
            .fontColor(TocTheme.colors().subText)
            .margin({ left: 8 })
        }
        if (item.isDur) {
          Text('当前')
            .fontSize(11)
            .fontColor(TocTheme.colors().accent)
            .margin({ left: 8 })
        }
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({
      left: 12 + item.level * 14,
      right: 16,
      top: item.chapter.isVolume ? 12 : 14,
      bottom: item.chapter.isVolume ? 12 : 14
    })
    .backgroundColor(item.chapter.isVolume ? TocTheme.colors().surface : Color.Transparent)
    .onClick(() => {
      if (item.chapter.isVolume) {
        this.toggleVolume(item);
        return;
      }
      this.onOpenChapter(item.chapter.index);
    })
  }

  build() {
    Column() {
      Row() {
        Text('‹')
          .fontSize(28)
          .fontColor(TocTheme.colors().text)
          .width(48)
          .height(48)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.onBack();
          })
        Column() {
          Text('目录')
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor(TocTheme.colors().text)
            .width('100%')
            .textAlign(TextAlign.Center)
          Text(this.subtitle())
            .fontSize(11)
            .fontColor(TocTheme.colors().subText)
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        Text('⌕')
          .fontSize(20)
          .fontColor(this.searching ? TocTheme.colors().accent : TocTheme.colors().text)
          .width(44)
          .height(48)
          .textAlign(TextAlign.Center)
          .accessibilityText('搜索目录')
          .onClick(() => {
            this.toggleSearch();
          })
        Text('⋮')
          .fontSize(20)
          .fontColor(TocTheme.colors().text)
          .width(44)
          .height(48)
          .textAlign(TextAlign.Center)
          .accessibilityText('目录菜单')
          .bindMenu(this.menuItems())
      }
      .width('100%')
      .height(56)
      .alignItems(VerticalAlign.Center)

      if (this.searching) {
        Row() {
          TextInput({ text: $$this.query, placeholder: '搜索章节标题' })
            .layoutWeight(1)
            .height(40)
            .fontSize(14)
            .backgroundColor(TocTheme.colors().surface)
            .borderRadius(20)
            .padding({ left: 16, right: 16 })
            .onChange((value: string) => {
              this.onQueryChange(value);
            })
          if (this.query.length > 0) {
            Text('✕')
              .fontSize(15)
              .fontColor(TocTheme.colors().subText)
              .width(36)
              .height(40)
              .textAlign(TextAlign.Center)
              .accessibilityText('清空搜索')
              .onClick(() => {
                this.onQueryChange('');
              })
          }
        }
        .width('100%')
        .padding({ left: 12, right: 12, bottom: 6 })
      }

      if (this.loading) {
        Column() {
          Text('正在读取目录…')
            .fontSize(14)
            .fontColor(TocTheme.colors().subText)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.errorText.length > 0) {
        Column() {
          Text(this.errorText)
            .fontSize(14)
            .fontColor(TocTheme.colors().subText)
            .textAlign(TextAlign.Center)
            .padding({ left: 24, right: 24 })
          Text('重试')
            .fontSize(14)
            .fontColor(TocTheme.colors().accent)
            .margin({ top: 12 })
            .onClick(() => {
              this.load();
            })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.items.length === 0) {
        Column() {
          Text(this.query.length > 0 ? '没有匹配的章节' : '目录为空')
            .fontSize(14)
            .fontColor(TocTheme.colors().subText)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ scroller: this.scroller }) {
          LazyForEach(this.source, (item: TocItem) => {
            ListItem() {
              this.tocRow(item)
            }
          }, (item: TocItem) => item.chapter.index.toString()
            + '|' + (item.chapter.isVolume ? (item.collapsed ? 'c' : 'e') : 'n'))
        }
        .layoutWeight(1)
        .width('100%')
        .divider({
          strokeWidth: 0.5,
          color: TocTheme.colors().subText,
          startMargin: 16,
          endMargin: 16
        })
        .scrollBar(BarState.Auto)
        .onAppear(() => {
          this.applyPendingScroll();
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(TocTheme.colors().background)
  }
}
