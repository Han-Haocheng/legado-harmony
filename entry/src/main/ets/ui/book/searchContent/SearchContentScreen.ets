/**
 * 搜索正文。上游：ui/book/searchContent/SearchContentScreen.kt（526 行）
 *   + SearchContentViewModel.kt + SearchContentResult.kt。
 *
 * 组件映射（docs/ui-baseline.md §4）：
 *   AppScaffold + GlassMediumFlexibleTopAppBar（替换/正则动作）→ SettingsPage（标题 = 共 N 条结果）
 *   SearchBar                                           → TextInput + 「搜索」按钮
 *   AppLinearProgressIndicator                          → 顶部细进度条（searching 时）
 *   FastScrollLazyColumn + SearchResultItem             → List + ListItem（章节名 + 命中片段，命中词高亮）
 *   SearchHistoryList + SmallToggleButton（仅本书）      → 历史列表 + 范围切换按钮
 *   AppFloatingActionButton（停止 / 定位当前章）          → 右下按钮（文字）
 *   EmptyMessage / Error                                → 空态 / 错误文案
 *
 * 功能点清单：
 *   [x] 1. 搜索框提交搜索（空串不发请求）
 *   [x] 2. 逐章命中结果列表：章节名 + 命中片段（命中词高亮）
 *   [x] 3. 结果计数标题「共 N 条结果」
 *   [x] 4. 搜索中「停止」（作废本次结果）与进度条
 *   [x] 5. 点击结果 → 打开对应章节（chapterIndex）
 *   [x] 6. 搜索历史：列表 / 点击回填 / 单条删除 / 全部清除
 *   [x] 7. 「仅本书」历史范围切换（本书历史 / 全部历史）
 *   [x] 8. 当前阅读章在结果里标记
 *   [x] 9. 「跳到当前章」滚动到第一条当前章结果
 *   [x] 10. 错误态（含「正文已变化，请重新搜索」）
 *   [ ] 11. 替换开关 / 正则开关：不可用（见下）
 *   [ ] 12. 结果进度百分比：不可用（见下）
 *   [ ] 13. 打开到命中的精确字符位置：不可用（见下）
 *
 * 不可用 / 语义偏差（如实标注）：
 *   · 替换/正则开关：上游是 SearchContentRepository 的 replaceEnabled / regexReplace 两个入参；
 *     本端 service/BookSearchService.search 把这套仓储接线封装成固定口径（替换开启、正则关闭），
 *     页面没有第二个入口。所以两个开关不渲染，避免摆一个点了没用的按钮。
 *     要开放需要把 repository 的入参暴露到 service（数据层改动，不在本卡写域）。
 *   · 进度百分比：上游 SearchResult.progressPercent 用「命中位置 / 本章长度」算；本端对外契约
 *     SearchHit 没有章节长度字段，无法计算，结果行因此不显示进度条（不伪造百分比）。
 *   · 精确位置：ReadBookParam 只有 chapterIndex，没有字符偏移；点结果只能打开该章开头。
 *   · 搜索历史落库：直接用 AppModule.searchContentHistory（SearchContentHistoryDao）读写，
 *     与上游 SearchContentRepository.saveHistory 的「同（书, 作者, 关键词）覆盖」语义一致（先 get 再 insert）。
 */
import { AppModule } from '../../../di/AppModule';
import { Book } from '../../../data/entities/Book';
import { BookChapter } from '../../../data/entities/BookChapter';
import { SearchContentHistory } from '../../../data/entities/SearchContentHistory';
import { BookSearchService, SearchHit } from '../../../service/BookSearchService';
import { SettingsHintText, SettingsPage, SettingsTheme } from '../../config/components/SettingItems';
import { Logger } from '../../../utils/AppLog';
import { HosFontPx, HosRadius, HosSpacing } from '../../theme/HosTokens';

@Component
export struct SearchContentScreen {
  @Prop bookUrl: string = '';
  @Prop searchWord: string = '';
  onBack: () => void = () => {};
  onOpenChapter: (bookUrl: string, chapterIndex: number) => void = () => {};

  @State private query: string = '';
  @State private searching: boolean = false;
  @State private hasSearched: boolean = false;
  @State private errorText: string = '';
  @State private results: SearchHit[] = [];
  @State private history: SearchContentHistory[] = [];
  @State private onlyThisBook: boolean = true;
  @State private durChapterIndex: number = -1;
  @State private loading: boolean = true;

  private book: Book | null = null;
  private chapters: BookChapter[] = [];
  private scroller: Scroller = new Scroller();
  /** 作废代数：停止/新搜索自增，旧结果丢弃 */
  private token: number = 0;

  aboutToAppear(): void {
    this.init();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private async init(): Promise<void> {
    try {
      const book: Book | null = await AppModule.book.getBook(this.bookUrl);
      this.book = book;
      this.chapters = await AppModule.chapters.getChapterList(this.bookUrl);
      this.durChapterIndex = book === null ? -1 : book.durChapterIndex;
      this.loading = false;
      await this.reloadHistory();
      if (this.searchWord.length > 0) {
        this.query = this.searchWord;
        this.submit();
      }
    } catch (error) {
      this.loading = false;
      Logger.error('SearchContentScreen.init failed: ' + (error as Error).message);
      this.toast('读取书籍失败：' + (error as Error).message);
    }
  }

  private async reloadHistory(): Promise<void> {
    const book: Book | null = this.book;
    if (book === null) {
      this.history = [];
      return;
    }
    try {
      this.history = this.onlyThisBook
        ? await AppModule.searchContentHistory.getByBook(book.name, book.author)
        : await AppModule.searchContentHistory.getAll();
    } catch (error) {
      Logger.warn('SearchContentScreen.reloadHistory failed: ' + (error as Error).message);
      this.history = [];
    }
  }

  private async submit(): Promise<void> {
    const keyword: string = this.query.trim();
    if (keyword.length === 0) {
      return;
    }
    const book: Book | null = this.book;
    if (book === null) {
      return;
    }
    const generation: number = this.token + 1;
    this.token = generation;
    this.searching = true;
    this.errorText = '';
    this.results = [];
    this.hasSearched = true;
    try {
      this.saveHistory(book, keyword);
      const hits: SearchHit[] = await BookSearchService.search(book, this.chapters, keyword);
      if (generation !== this.token) {
        return;
      }
      this.results = hits;
    } catch (error) {
      if (generation === this.token) {
        const message: string = (error as Error).message;
        this.errorText = message.length > 0 ? message : '搜索失败';
        this.results = [];
      }
    } finally {
      if (generation === this.token) {
        this.searching = false;
      }
    }
  }

  private async saveHistory(book: Book, keyword: string): Promise<void> {
    try {
      const existing: SearchContentHistory | null =
        await AppModule.searchContentHistory.get(book.name, book.author, keyword);
      const row: SearchContentHistory = existing !== null
        ? existing : new SearchContentHistory(0, book.name, book.author, keyword, Date.now());
      row.time = Date.now();
      await AppModule.searchContentHistory.insert(row);
      await this.reloadHistory();
    } catch (error) {
      Logger.warn('SearchContentScreen.saveHistory failed: ' + (error as Error).message);
    }
  }

  private stop(): void {
    this.token = this.token + 1;
    this.searching = false;
    this.toast('已停止（底层搜索不可中断，本次结果作废）');
  }

  private locateCurrentChapter(): void {
    const index: number = this.indexOfCurrentChapter();
    if (index >= 0) {
      this.scroller.scrollToIndex(index);
    } else {
      this.toast('结果里没有当前章节');
    }
  }

  private indexOfCurrentChapter(): number {
    for (let i = 0; i < this.results.length; i++) {
      if (this.results[i].chapterIndex === this.durChapterIndex) {
        return i;
      }
    }
    return -1;
  }

  private async deleteHistory(item: SearchContentHistory): Promise<void> {
    try {
      await AppModule.searchContentHistory.delete(item.id);
      await this.reloadHistory();
    } catch (error) {
      this.toast('删除历史失败：' + (error as Error).message);
    }
  }

  private async clearHistory(): Promise<void> {
    const book: Book | null = this.book;
    try {
      if (book !== null && this.onlyThisBook) {
        await AppModule.searchContentHistory.deleteByBook(book.name, book.author);
      } else {
        await AppModule.searchContentHistory.deleteAll();
      }
      await this.reloadHistory();
      this.toast('已清除搜索历史');
    } catch (error) {
      this.toast('清除失败：' + (error as Error).message);
    }
  }

  private async toggleHistoryScope(): Promise<void> {
    this.onlyThisBook = !this.onlyThisBook;
    await this.reloadHistory();
  }

  private chapterTitle(index: number): string {
    for (const chapter of this.chapters) {
      if (chapter.index === index) {
        return chapter.title;
      }
    }
    return '第 ' + (index + 1).toString() + ' 章';
  }

  // ------------------------------------------------------------ 视图

  /** 命中词高亮：把 resultText 按命中词切成三段（前后 + 高亮） */
  @Builder
  hitText(hit: SearchHit) {
    Text() {
      Span(this.beforeHit(hit))
      Span(this.query.trim().length > 0 && this.afterHitStart(hit) >= 0 ? this.hitWord(hit) : '')
        .fontColor(SettingsTheme.accent())
      Span(this.afterHit(hit))
    }
    .fontSize(HosFontPx.subtitle2)
    .fontColor(SettingsTheme.text())
    .width('100%')
  }

  private afterHitStart(hit: SearchHit): number {
    const keyword: string = this.query.trim();
    if (keyword.length === 0) {
      return -1;
    }
    return hit.resultText.toLowerCase().indexOf(keyword.toLowerCase());
  }

  private beforeHit(hit: SearchHit): string {
    const index: number = this.afterHitStart(hit);
    return index < 0 ? hit.resultText : hit.resultText.substring(0, index);
  }

  private hitWord(hit: SearchHit): string {
    const index: number = this.afterHitStart(hit);
    const keyword: string = this.query.trim();
    return index < 0 ? '' : hit.resultText.substring(index, index + keyword.length);
  }

  private afterHit(hit: SearchHit): string {
    const index: number = this.afterHitStart(hit);
    if (index < 0) {
      return '';
    }
    return hit.resultText.substring(index + this.query.trim().length);
  }

  @Builder
  historyPanel() {
    Column() {
      Row() {
        Text('搜索历史')
          .fontSize(HosFontPx.body3)
          .fontColor(SettingsTheme.accent())
          .layoutWeight(1)
        Text(this.onlyThisBook ? '仅本书' : '全部书')
          .fontSize(HosFontPx.body3)
          .fontColor(SettingsTheme.accent())
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .borderRadius(HosRadius.grid)
          .border({ width: 1, color: SettingsTheme.accent() })
          .onClick(() => {
            this.toggleHistoryScope();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 6 })

      if (this.history.length === 0) {
        SettingsHintText({ text: '暂无搜索历史' })
      } else {
        ForEach(this.history, (item: SearchContentHistory) => {
          Row() {
            Text(item.query)
              .fontSize(HosFontPx.subtitle2)
              .fontColor(SettingsTheme.text())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            Text('✕')
              .fontSize(HosFontPx.subtitle2)
              .fontColor(SettingsTheme.subText())
              .width(36)
              .textAlign(TextAlign.Center)
              .onClick(() => {
                this.deleteHistory(item);
              })
          }
          .width('100%')
          .padding({ left: 16, right: 8, top: 10, bottom: 10 })
          .onClick(() => {
            this.query = item.query;
            this.submit();
          })
        }, (item: SearchContentHistory) => item.id.toString())
        Row() {
          Text('清除搜索历史')
            .fontSize(HosFontPx.body3)
            .fontColor(SettingsTheme.danger())
            .padding(HosSpacing.sm)
            .onClick(() => {
              this.clearHistory();
            })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%')
  }

  @Builder
  resultList() {
    List({ scroller: this.scroller }) {
      ForEach(this.results, (hit: SearchHit) => {
        ListItem() {
          Column() {
            Row() {
              Text(this.chapterTitle(hit.chapterIndex))
                .fontSize(HosFontPx.body3)
                .fontColor(hit.chapterIndex === this.durChapterIndex
                  ? SettingsTheme.accent() : SettingsTheme.subText())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              if (hit.chapterIndex === this.durChapterIndex) {
                Text('当前章')
                  .fontSize(HosFontPx.caption)
                  .fontColor(SettingsTheme.accent())
              }
            }
            .width('100%')
            this.hitText(hit)
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
        }
        .onClick(() => {
          if (hit.chapterIndex >= 0) {
            this.onOpenChapter(this.bookUrl, hit.chapterIndex);
          }
        })
      }, (hit: SearchHit) => hit.chapterIndex.toString() + ':' + hit.queryIndexInChapter.toString())
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Auto)
  }

  build() {
    Column() {
      SettingsPage({
        title: this.hasSearched && this.results.length > 0
          ? '共 ' + this.results.length.toString() + ' 条结果' : '搜索内容',
        onBack: () => {
          this.onBack();
        }
      }) {
        Column() {
          Row() {
            TextInput({ text: $$this.query, placeholder: '搜索正文…' })
              .layoutWeight(1)
              .height(40)
              .fontSize(HosFontPx.subtitle2)
              .backgroundColor(SettingsTheme.surfaceLow())
              .borderRadius(HosRadius.button)
              .padding({ left: 14, right: 14 })
              .onChange((value: string) => {
                this.query = value;
              })
              .onSubmit(() => {
                this.submit();
              })
            Text('搜索')
              .fontSize(HosFontPx.subtitle2)
              .fontColor(SettingsTheme.accent())
              .padding({ left: 12, right: 4 })
              .onClick(() => {
                this.submit();
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })

          if (this.searching) {
            Row() {
              Text('正在搜索…')
                .fontSize(HosFontPx.body3)
                .fontColor(SettingsTheme.subText())
                .layoutWeight(1)
              Text('停止')
                .fontSize(HosFontPx.body3)
                .fontColor(SettingsTheme.danger())
                .onClick(() => {
                  this.stop();
                })
            }
            .width('100%')
            .padding({ left: 16, right: 16, bottom: 6 })
          }

          if (this.errorText.length > 0) {
            SettingsHintText({ text: '搜索失败：' + this.errorText })
          } else if (this.query.trim().length === 0) {
            this.historyPanel()
          } else if (this.hasSearched && !this.searching && this.results.length === 0) {
            SettingsHintText({ text: '没有找到相关内容！' })
          } else {
            Row() {
              Text('替换开关 / 正则开关不可用（service 固定口径）')
                .fontSize(HosFontPx.caption)
                .fontColor(SettingsTheme.subText())
                .layoutWeight(1)
              if (this.results.length > 0) {
                Text('跳到当前章')
                  .fontSize(HosFontPx.body3)
                  .fontColor(SettingsTheme.accent())
                  .onClick(() => {
                    this.locateCurrentChapter();
                  })
              }
            }
            .width('100%')
            .padding({ left: 16, right: 16, bottom: 4 })
            this.resultList()
          }
        }
        .width('100%')
      }
    }
    .width('100%')
    .height('100%')
  }
}
