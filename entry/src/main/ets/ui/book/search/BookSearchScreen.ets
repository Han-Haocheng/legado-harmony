/**
 * 搜索页 UI：上游 `ui/book/search/SearchScreen.kt`（1213 行）的本批子集。
 *
 * 结构对齐上游（顶部搜索栏 → 范围 chip → 结果区 → 分组 section → 底部加载更多 / 失败面板）：
 *  - 结果按书源分组（SearchSourceSection）：头部「源名 + N 本」，下面是该书源的命中列表；
 *  - 同一本书在多个源命中时合并为一条（书名+作者），行内显示「N 个源」；
 *  - 每条右侧是「加书架 / 已在书架 / 书城有同名书」三段状态；
 *  - 搜索中显示进度（已处理 x / y 个源）并流式插入结果；
 *  - 失败源折叠面板（上游没有这个面板，但错误只能从 per-source outcome 拿到，见模型注释）。
 *
 * 本组件不碰 data/ 与 service/：状态与回调全部由 BookSearchRouteScreen 注入，
 * 因此可在探针/预览里单独渲染。
 */
import { ReadTheme } from '../../../common/Constants';
import { BookSource } from '../../../data/entities/BookSource';
import { SearchKeyword } from '../../../data/entities/SearchKeyword';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import {
  SearchResultItemUi, SearchUiState, ShelfState, SourceFailure, SourceSectionUi
} from './SearchContract';
import { HosColors, HosType, HosRadius } from '../../theme/HosTokens';
import { AppBar } from '../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/** 封面占位色板：没有封面时按书名散列取色，保证同一本书颜色稳定 */
const COVER_COLORS: string[] = ['#C0633F', '#4C7A4C', '#3F6C8C', '#8C5A3F', '#6B4C8C', '#8C4C5A'];
const WARN_COLOR: ResourceColor = HosColors.warning;

@Component
export struct BookSearchScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @Prop @Watch('onUiChanged') ui: SearchUiState = new SearchUiState();
  @Prop theme: number = ReadTheme.LIGHT;
  @State failExpanded: boolean = false;

  onBack: () => void = () => {};
  onQueryChange: (value: string) => void = () => {};
  onSubmit: () => void = () => {};
  onStop: () => void = () => {};
  onLoadMore: () => void = () => {};
  onClearResults: () => void = () => {};
  onOpenScopeSheet: () => void = () => {};
  onUseHistory: (keyword: string) => void = () => {};
  onDeleteHistory: (item: SearchKeyword) => void = () => {};
  onClearHistory: () => void = () => {};
  onRemoveScopeItem: (name: string) => void = () => {};
  onAddToShelf: (item: SearchResultItemUi) => void = () => {};
  onOpenBook: (item: SearchResultItemUi) => void = () => {};
  onOpenSourceManage: () => void = () => {};

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  private onUiChanged(propName: string): void {
    // 结果整体换了一批时把失败面板收起来，避免旧展开状态串到新搜索
    if (this.ui.failures.length === 0) {
      this.failExpanded = false;
    }
  }

  private coverColor(name: string): string {
    let hash: number = 0;
    for (let i = 0; i < name.length; i++) {
      hash = hash * 31 + name.charCodeAt(i);
    }
    return COVER_COLORS[Math.abs(hash) % COVER_COLORS.length];
  }

  private sourceCountLabel(item: SearchResultItemUi): string {
    if (item.origins.length <= 1) {
      return '';
    }
    return item.origins.length.toString() + ' 个源';
  }

  private shelfLabel(item: SearchResultItemUi): string {
    if (item.shelfState === ShelfState.IN_SHELF) {
      return '已在书架';
    }
    if (item.shelfState === ShelfState.SAME_NAME_AUTHOR) {
      return '书城有同名书';
    }
    return '加书架';
  }

  private shelfEnabled(item: SearchResultItemUi): boolean {
    return item.shelfState === ShelfState.NOT_IN_SHELF;
  }

  // ------------------------------------------------------------ 顶栏 / 搜索栏

  @Builder
  topBar() {
    AppBar({
      title: '搜书',
      hasTrailing: true,
      backLabel: '返回',
      onBack: () => {
        this.onBack();
      },
      trailing: () => {
        this.trailingActions();
      }
    })
  }

  @Builder
  trailingActions() {
    Text('书源')
      .fontSize(HosType.body2)
      .fontColor(this.colors().accent)
      .width(52)
      .constraintSize({ minHeight: 52 })
      .textAlign(TextAlign.Center)
      .accessibilityText('书源管理')
      .onClick(() => {
        this.onOpenSourceManage();
      })
  }


  @Builder
  searchBar() {
    Row({ space: KitTheme.spacing.sm }) {
      TextInput({ text: this.ui.query, placeholder: '输入书名或作者，回车搜索' })
        .layoutWeight(1)
        .constraintSize({ minHeight: 44 })
        .fontSize(HosType.subtitle1)
        .fontColor(this.colors().text)
        .backgroundColor(this.colors().surface)
        .borderRadius(HosRadius.button)
        .padding({ left: 16, right: 16 })
        .onChange((value: string) => {
          this.onQueryChange(value);
        })
        .onSubmit(() => {
          this.onSubmit();
        })
      Button(this.ui.isSearching ? '停止' : '搜索')
        .constraintSize({ minHeight: 44 })
        .fontSize(HosType.subtitle1)
        .backgroundColor(this.ui.isSearching ? this.colors().surface : this.colors().accent)
        .fontColor(this.ui.isSearching ? this.colors().text : KitTheme.scheme(this.kitRevision).onPrimary)
        .borderRadius(HosRadius.button)
        .padding({ left: 18, right: 18 })
        .onClick(() => {
          if (this.ui.isSearching) {
            this.onStop();
          } else {
            this.onSubmit();
          }
        })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 4, bottom: 6 })
  }

  @Builder
  scopeBar() {
    Row({ space: KitTheme.spacing.sm }) {
      Text('范围')
        .fontSize(HosType.body3)
        .fontColor(this.colors().subText)
      Text(this.ui.scopeDisplay)
        .fontSize(HosType.body2)
        .fontColor(this.colors().text)
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text('更改')
        .fontSize(HosType.body2)
        .fontColor(this.colors().accent)
        .padding({ left: 8, right: 4 })
        .accessibilityText('更改搜索范围')
        .onClick(() => {
          this.onOpenScopeSheet();
        })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 16, right: 12, top: 2, bottom: 8 })

    if (this.ui.scopeDisplayNames.length > 0) {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.ui.scopeDisplayNames, (name: string) => {
          Row({ space: KitTheme.spacing.xs }) {
            Text(name)
              .fontSize(HosType.body3)
              .fontColor(this.colors().subText)
              .maxLines(1)
            Text('×')
              .fontSize(HosType.body2)
              .fontColor(this.colors().subText)
          }
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .margin({ right: 8, bottom: 6 })
          .backgroundColor(this.colors().surface)
          .borderRadius(HosRadius.card)
          .accessibilityText('移除范围 ' + name)
          .onClick(() => {
            this.onRemoveScopeItem(name);
          })
        }, (name: string) => name)
      }
      .width('100%')
      .padding({ left: 12, right: 12, bottom: 4 })
    }
  }

  // ------------------------------------------------------------ 结果行

  @Builder
  bookRow(item: SearchResultItemUi) {
    Row({ space: KitTheme.spacing.md }) {
      Column() {
        Text(item.book.name.length > 0 ? item.book.name.charAt(0) : '书')
          .fontSize(HosType.title3)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
      }
      .width(56)
      .height(74)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.coverColor(item.book.name))
      .borderRadius(KitTheme.radius.md)

      Column({ space: KitTheme.spacing.xs }) {
        Row({ space: KitTheme.spacing.sm }) {
          Text(item.book.name)
            .fontSize(HosType.subtitle1)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.colors().text)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          if (this.sourceCountLabel(item).length > 0) {
            Text(this.sourceCountLabel(item))
              .fontSize(HosType.caption)
              .fontColor(this.colors().accent)
          }
        }
        .width('100%')

        Text(this.authorLabel(item))
          .fontSize(HosType.body3)
          .fontColor(this.colors().subText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        if (item.book.kind.length > 0) {
          Text(item.book.kind)
            .fontSize(HosType.caption)
            .fontColor(this.colors().subText)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        if (item.book.lastChapter.length > 0) {
          Text('最新：' + item.book.lastChapter)
            .fontSize(HosType.caption)
            .fontColor(this.colors().subText)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Button(this.shelfLabel(item))
        .fontSize(HosType.body3)
        .constraintSize({ minHeight: 32 })
        .padding({ left: 10, right: 10 })
        .backgroundColor(this.shelfEnabled(item) ? this.colors().accent : this.colors().surface)
        .fontColor(this.shelfEnabled(item) ? KitTheme.scheme(this.kitRevision).onPrimary : this.colors().subText)
        .borderRadius(HosRadius.smallButton)
        .enabled(this.shelfEnabled(item))
        .accessibilityText(this.shelfLabel(item) + ' ' + item.book.name)
        .onClick(() => {
          if (this.shelfEnabled(item)) {
            this.onAddToShelf(item);
          }
        })
    }
    .width('100%')
    .padding({ left: 16, right: 12, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Top)
    .accessibilityText(item.book.name + ' ' + item.book.author + ' ' + this.shelfLabel(item))
    .onClick(() => {
      this.onOpenBook(item);
    })
  }

  private authorLabel(item: SearchResultItemUi): string {
    const author: string = item.book.author.trim();
    const sourceName: string = item.book.originName.trim();
    const parts: string[] = [];
    if (author.length > 0) {
      parts.push(author);
    }
    if (sourceName.length > 0) {
      parts.push(sourceName);
    }
    if (item.book.wordCount.length > 0) {
      parts.push(item.book.wordCount);
    }
    return parts.join(' · ');
  }

  // ------------------------------------------------------------ 结果区

  @Builder
  progressRow() {
    Column({ space: KitTheme.spacing.sm }) {
      Row({ space: KitTheme.spacing.sm }) {
        LoadingProgress()
          .width(18)
          .height(18)
          .color(this.colors().accent)
        Text('正在搜索「' + this.ui.committedQuery + '」')
          .fontSize(HosType.body2)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        Text(this.ui.processedSources.toString() + ' / ' + this.ui.totalSources.toString())
          .fontSize(HosType.body3)
          .fontColor(this.colors().subText)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Progress({
        value: this.ui.processedSources,
        total: this.ui.totalSources > 0 ? this.ui.totalSources : 1,
        type: ProgressType.Linear
      })
        .width('100%')
        .height(4)
        .color(this.colors().accent)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 4, bottom: 10 })
  }

  @Builder
  sourceSection(section: SourceSectionUi) {
    Column({ space: KitTheme.spacing.xs }) {
      Row({ space: KitTheme.spacing.sm }) {
        Text(section.sourceName)
          .fontSize(HosType.body2)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(section.items.length.toString() + ' 本')
          .fontSize(HosType.caption)
          .fontColor(this.colors().subText)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 16, right: 16, top: 10, bottom: 4 })

      ForEach(section.items, (item: SearchResultItemUi) => {
        this.bookRow(item)
      }, (item: SearchResultItemUi) => item.book.bookUrl + '|' + item.origins.length.toString())
    }
    .width('100%')
  }

  @Builder
  failurePanel() {
    Column({ space: KitTheme.spacing.xs }) {
      Row({ space: KitTheme.spacing.sm }) {
        Text(this.ui.failures.length.toString() + ' 个源失败')
          .fontSize(HosType.body3)
          .fontColor(WARN_COLOR)
          .layoutWeight(1)
        Text(this.failExpanded ? '收起' : '展开原因')
          .fontSize(HosType.body3)
          .fontColor(this.colors().accent)
          .onClick(() => {
            this.failExpanded = !this.failExpanded;
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.failExpanded) {
        ForEach(this.ui.failures, (failure: SourceFailure) => {
          Column({ space: KitTheme.spacing.xs }) {
            Text(failure.sourceName)
              .fontSize(HosType.body3)
              .fontColor(this.colors().text)
              .width('100%')
            Text(failure.message)
              .fontSize(HosType.caption)
              .fontColor(this.colors().subText)
              .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ top: 2, bottom: 2 })
        }, (failure: SourceFailure) => failure.sourceUrl + failure.message)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
  }

  @Builder
  emptyState() {
    Column({ space: KitTheme.spacing.md }) {
      Text('没有启用的书源')
        .fontSize(HosType.subtitle1)
        .fontColor(this.colors().text)
      Text('先在「书源管理」启用至少一个书源，再回来搜书')
        .fontSize(HosType.body2)
        .fontColor(this.colors().subText)
        .textAlign(TextAlign.Center)
      Button('去书源管理')
        .fontSize(HosType.body2)
        .constraintSize({ minHeight: 38 })
        .backgroundColor(this.colors().accent)
        .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
        .borderRadius(19)
        .onClick(() => {
          this.onOpenSourceManage();
        })
    }
    .width('100%')
    .padding({ top: 80 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  historyState() {
    Column({ space: KitTheme.spacing.md }) {
      Row({ space: KitTheme.spacing.sm }) {
        Text('搜索历史')
          .fontSize(HosType.body2)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        if (this.ui.history.length > 0) {
          Text('清空')
            .fontSize(HosType.body3)
            .fontColor(this.colors().accent)
            .onClick(() => {
              this.onClearHistory();
            })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 16, right: 16 })

      if (this.ui.history.length === 0) {
        Text('输入关键字后回车或点「搜索」，搜索历史会出现在这里')
          .fontSize(HosType.body3)
          .fontColor(this.colors().subText)
          .width('100%')
          .padding({ left: 16, right: 16, top: 4 })
      } else {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.ui.history, (item: SearchKeyword) => {
            Row({ space: KitTheme.spacing.xs }) {
              Text(item.word)
                .fontSize(HosType.body3)
                .fontColor(this.colors().text)
                .maxLines(1)
              Text('×')
                .fontSize(HosType.body2)
                .fontColor(this.colors().subText)
                .accessibilityText('删除历史 ' + item.word)
                .onClick(() => {
                  this.onDeleteHistory(item);
                })
            }
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .margin({ right: 8, bottom: 8 })
            .backgroundColor(this.colors().surface)
            .borderRadius(HosRadius.card)
            .accessibilityText('搜索历史 ' + item.word)
            .onClick(() => {
              this.onUseHistory(item.word);
            })
          }, (item: SearchKeyword) => item.word)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }

      Text('将在 ' + this.ui.enabledSources.length.toString() + ' 个已启用书源中搜索')
        .fontSize(HosType.body3)
        .fontColor(this.colors().subText)
        .width('100%')
        .padding({ left: 16, right: 16, top: 8 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: 12 })
  }

  @Builder
  resultFooter() {
    Column({ space: KitTheme.spacing.sm }) {
      if (this.ui.isSearching) {
        Text('搜索中…')
          .fontSize(HosType.body3)
          .fontColor(this.colors().subText)
      } else if (this.ui.hasMore && this.ui.results.length > 0) {
        Button('加载更多')
          .fontSize(HosType.body2)
          .constraintSize({ minHeight: 38 })
          .backgroundColor(this.colors().surface)
          .fontColor(this.colors().text)
          .borderRadius(19)
          .onClick(() => {
            this.onLoadMore();
          })
      } else if (this.ui.results.length > 0) {
        Text('没有更多了')
          .fontSize(HosType.body3)
          .fontColor(this.colors().subText)
      }
    }
    .width('100%')
    .padding({ top: 12, bottom: 24 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  noResultState() {
    Column({ space: KitTheme.spacing.sm }) {
      Text(this.ui.isManualStop ? '已停止搜索' : '没有找到「' + this.ui.committedQuery + '」')
        .fontSize(HosType.subtitle1)
        .fontColor(this.colors().text)
        .textAlign(TextAlign.Center)
      Text('已处理 ' + this.ui.processedSources.toString() + ' 个源，成功 ' + this.ui.succeededSources.toString() + ' 个')
        .fontSize(HosType.body3)
        .fontColor(this.colors().subText)
      if (this.ui.emptyScopeAction !== null) {
        Text('当前范围：' + this.ui.scopeDisplay + '，可以切回「全部书源」再试一次')
          .fontSize(HosType.body3)
          .fontColor(this.colors().accent)
          .textAlign(TextAlign.Center)
          .padding({ left: 24, right: 24 })
      }
      Button('重新搜索')
        .fontSize(HosType.body2)
        .constraintSize({ minHeight: 38 })
        .backgroundColor(this.colors().surface)
        .fontColor(this.colors().text)
        .borderRadius(19)
        .onClick(() => {
          this.onSubmit();
        })
    }
    .width('100%')
    .padding({ top: 60, left: 24, right: 24 })
    .alignItems(HorizontalAlign.Center)
  }

  build() {
    Column() {
      this.topBar()
      this.searchBar()
      this.scopeBar()
      if (this.ui.isSearching) {
        this.progressRow()
      }

      List({ space: 0 }) {
        if (this.ui.enabledSources.length === 0) {
          ListItem() {
            this.emptyState()
          }
        } else if (this.ui.committedQuery.length === 0 && this.ui.results.length === 0) {
          ListItem() {
            this.historyState()
          }
        } else if (this.ui.results.length === 0 && !this.ui.isSearching) {
          ListItem() {
            this.noResultState()
          }
        } else {
          ForEach(this.ui.sections, (section: SourceSectionUi) => {
            ListItem() {
              this.sourceSection(section)
            }
          }, (section: SourceSectionUi) => section.origin)
        }
        if (this.ui.failures.length > 0) {
          ListItem() {
            this.failurePanel()
          }
        }
        ListItem() {
          this.resultFooter()
        }
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
  }
}