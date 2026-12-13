/**
 * 搜索范围选择弹层：上游 `ui/book/search/ScopeSelectSheet.kt`（240 行）的本批子集。
 *
 * 上游有三种互斥形态：全部 / 按分组 / 按书源（外加匹配模式、源类型过滤、空范围动作）。
 * 本批实现前三种 + 「清空选择」：
 *  - 分组多选：勾中的分组并进范围串（BookSearchScope.encodeGroups）；
 *  - 书源多选：勾中的源并进范围串（encodeSources，名字里的 : , 会被清掉）；
 *  - 全选：范围置空 = 全部启用书源；
 *  - 未实现：匹配模式（DEFAULT/EXACT 切换，模型已留 MatchMode 但 UI 未接）、源类型过滤。
 *
 * 弹层只收发纯数据：可见性由宿主的 bindSheet 控制，本组件不管生命周期。
 */
import { ReadTheme } from '../../../common/Constants';
import { BookSource } from '../../../data/entities/BookSource';
import { AppTheme, ThemeColors } from '../../../view/Theme';

@Component
export struct ScopeSelectSheet {
  @Prop groups: string[] = [];
  @Prop sources: BookSource[] = [];
  @Prop isAllScope: boolean = true;
  @Prop selectedGroupNames: string[] = [];
  @Prop selectedSourceUrls: string[] = [];
  @Prop theme: number = ReadTheme.LIGHT;

  onToggleGroup: (groupName: string) => void = () => {};
  onToggleSource: (source: BookSource) => void = () => {};
  onSelectAll: () => void = () => {};
  onClose: () => void = () => {};

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  private isGroupSelected(name: string): boolean {
    return this.selectedGroupNames.indexOf(name) >= 0;
  }

  private isSourceSelected(url: string): boolean {
    return this.selectedSourceUrls.indexOf(url) >= 0;
  }

  private sourceLabel(source: BookSource): string {
    const name: string = source.bookSourceName.trim();
    return name.length > 0 ? name : source.bookSourceUrl;
  }

  private checkMark(selected: boolean): string {
    return selected ? '✓' : '';
  }

  @Builder
  checkRow(title: string, selected: boolean, onTap: () => void) {
    Row({ space: 10 }) {
      Text(this.checkMark(selected))
        .fontSize(15)
        .fontColor(this.colors().accent)
        .width(20)
        .textAlign(TextAlign.Center)
      Text(title)
        .fontSize(14)
        .fontColor(this.colors().text)
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(44)
    .padding({ left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
    .accessibilityText((selected ? '已选 ' : '未选 ') + title)
    .onClick(onTap)
  }

  build() {
    Column({ space: 0 }) {
      Row() {
        Text('搜索范围')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        Text('完成')
          .fontSize(14)
          .fontColor(this.colors().accent)
          .onClick(() => {
            this.onClose();
          })
      }
      .width('100%')
      .height(52)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      this.checkRow('全部书源', this.isAllScope, () => {
        this.onSelectAll();
      })

      Scroll() {
        Column({ space: 0 }) {
          if (this.groups.length > 0) {
            Text('按分组')
              .fontSize(12)
              .fontColor(this.colors().subText)
              .width('100%')
              .padding({ left: 16, top: 12, bottom: 4 })
            ForEach(this.groups, (groupName: string) => {
              this.checkRow(groupName, this.isGroupSelected(groupName), () => {
                this.onToggleGroup(groupName);
              })
            }, (groupName: string) => 'g:' + groupName)
          }

          if (this.sources.length > 0) {
            Text('按书源')
              .fontSize(12)
              .fontColor(this.colors().subText)
              .width('100%')
              .padding({ left: 16, top: 12, bottom: 4 })
            ForEach(this.sources, (source: BookSource) => {
              this.checkRow(this.sourceLabel(source), this.isSourceSelected(source.bookSourceUrl),
                () => {
                  this.onToggleSource(source);
                })
            }, (source: BookSource) => 's:' + source.bookSourceUrl)
          }

          if (this.groups.length === 0 && this.sources.length === 0) {
            Text('还没有书源分组或启用中的书源')
              .fontSize(13)
              .fontColor(this.colors().subText)
              .width('100%')
              .padding({ left: 16, top: 24 })
          }
        }
        .width('100%')
        .padding({ bottom: 32 })
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
  }
}

// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------

function previewScopeSource(name: string, url: string): BookSource {
  const source: BookSource = new BookSource();
  source.bookSourceName = name;
  source.bookSourceUrl = url;
  return source;
}

@Preview({ title: 'ScopeSelectSheet', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct PreviewScopeSelectSheet {
  private sources: BookSource[] = [
    previewScopeSource('示例书源甲', 'https://example-a.com'),
    previewScopeSource('示例书源乙', 'https://example-b.com')
  ];

  build() {
    Column() {
      ScopeSelectSheet({
        groups: ['出版', '网文'],
        sources: this.sources,
        isAllScope: false,
        selectedGroupNames: ['网文'],
        selectedSourceUrls: ['https://example-a.com'],
        theme: ReadTheme.LIGHT,
        onToggleGroup: (groupName: string): void => {
        },
        onToggleSource: (source: BookSource): void => {
        },
        onSelectAll: (): void => {
        },
        onClose: (): void => {
        }
      })
    }
  }
}
