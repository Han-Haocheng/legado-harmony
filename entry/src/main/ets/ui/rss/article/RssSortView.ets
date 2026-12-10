/**
 * RSS 分类页 —— 上游 ui/rss/article/RssSortScreen.kt（440 行）+ RssSortRouteScreen.kt（192 行）的 ArkUI 等价物。
 *
 * 作用：一个订阅源可能有多个分类（sortUrl 的普通串/JSON/JS 三种写法），本页列出分类；
 * 点分类进入文章列表（RssArticlesView）。源配了 searchUrl 时顶部提供搜索，搜索也是「一个分类」。
 *
 * 与上游一致：标题显示源名；右上角切换文章列表样式（写回 articleStyle）；点击分类同时把该分类
 * 记进 sortName/sortUrl 交给文章页。上游的「清空文章/清空缓存/阅读记录入口/重定向策略」在文章页
 * 与设置里，本页不重复。
 */
import { ReadTheme } from '../../../common/Constants';
import { RssSource } from '../../../data/entities/RssSource';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import { RssModule } from '../RssModule';
import { RssSortModel } from './RssSortModel';
import { RssSortUrl } from '../../../model/rss/RssSourceExtensions';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

const TOP_BAR_HEIGHT: number = 52;

@Component
export struct RssSortView {
  @Prop theme: number = ReadTheme.LIGHT;
  @Prop sourceUrl: string = '';
  onBack: () => void = () => {};
  /** 打开文章列表；searchKey 非空表示搜索模式 */
  onOpenArticles: (sortName: string, sortUrl: string, searchKey: string) => void = () => {};

  @State sorts: RssSortUrl[] = [];
  @State title: string = '订阅';
  @State loading: boolean = true;
  @State errorMessage: string = '';
  @State searchKey: string = '';
  @State isSearch: boolean = false;
  @State articleStyle: number = 0;
  @State reloadTick: number = 0;

  private model: RssSortModel | null = null;

  aboutToAppear(): void {
    this.init();
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  private async init(): Promise<void> {
    try {
      this.model = new RssSortModel(RssModule.sources, RssModule.records);
      await this.model.initDataSource(this.sourceUrl);
      this.title = this.model.title;
      this.articleStyle = this.model.currentArticleStyle();
      this.sorts = this.model.loadSorts(null, null);
      this.reloadTick = this.reloadTick + 1;
    } catch (err) {
      this.errorMessage = '加载失败：' + (err as Error).message;
    } finally {
      this.loading = false;
    }
  }

  private source(): RssSource | null {
    const model: RssSortModel | null = this.model;
    return model === null ? null : model.rssSource;
  }

  private hasSearch(): boolean {
    const source: RssSource | null = this.source();
    if (source === null) {
      return false;
    }
    const searchUrl: string | null = source.searchUrl;
    return searchUrl !== null && searchUrl.trim().length > 0;
  }

  private switchLayout(): void {
    const model: RssSortModel | null = this.model;
    if (model === null) {
      return;
    }
    model.switchLayout().then(() => {
      this.articleStyle = model.currentArticleStyle();
    });
  }

  private openSort(sortName: string, sortUrl: string, searchKey: string): void {
    this.onOpenArticles(sortName, sortUrl, searchKey);
  }

  private doSearch(): void {
    const model: RssSortModel | null = this.model;
    if (model === null || this.searchKey.trim().length === 0) {
      return;
    }
    const list: RssSortUrl[] = model.loadSorts(null, this.searchKey.trim());
    if (list.length === 0) {
      this.errorMessage = '该订阅源没有配置搜索地址';
      return;
    }
    this.openSort('搜索', list[0].url, this.searchKey.trim());
  }

  @Builder
  topBar() {
    Row() {
      Text('返回')
        .width(52)
        .textAlign(TextAlign.Center)
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ top: 10, bottom: 10 })
        .accessibilityText('返回')
        .onClick(() => {
          this.onBack();
        })
      Text(this.title)
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .accessibilityText('订阅源分类 ' + this.title)
      Text(this.articleStyle === 0 ? '列表' : (this.articleStyle === 1 ? '大卡' : (this.articleStyle === 2 ? '网格' : '瀑布')))
        .width(64)
        .textAlign(TextAlign.Center)
        .fontSize(12)
        .fontColor(this.colors().accent)
        .padding({ top: 10, bottom: 10 })
        .accessibilityText('切换文章列表样式')
        .onClick(() => {
          this.switchLayout();
        })
    }
    .width('100%')
    .height(TOP_BAR_HEIGHT)
    .padding({ left: 10, right: 8 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  searchBar() {
    Row({ space: 8 }) {
      TextInput({ placeholder: '输入关键字搜索该源', text: this.searchKey })
        .layoutWeight(1)
        .height(36)
        .fontSize(14)
        .backgroundColor(this.colors().background)
        .onChange((value: string) => {
          this.searchKey = value;
        })
        .onSubmit(() => {
          this.doSearch();
        })
      Text('搜索')
        .fontSize(13)
        .fontColor(this.colors().accent)
        .onClick(() => {
          this.doSearch();
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 6 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  sortRow(sort: RssSortUrl, index: number) {
    Row() {
      Text(sort.name.length > 0 ? sort.name : ('分类 ' + (index + 1).toString()))
        .layoutWeight(1)
        .fontSize(15)
        .fontColor(this.colors().text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text('打开')
        .fontSize(12)
        .fontColor(this.colors().accent)
    }
    .width('100%')
    .padding(14)
    .backgroundColor(this.colors().surface)
    .borderRadius(10)
    .accessibilityText((sort.name.length > 0 ? sort.name : '分类') + '，打开文章列表')
    .onClick(() => {
      this.openSort(sort.name, sort.url, '');
    })
  }

  @Builder
  emptyState() {
    Column() {
      Text(this.errorMessage.length > 0 ? this.errorMessage
        : (this.hasSearch() ? '该源没有分类，请用搜索' : '该订阅源没有配置分类地址'))
        .fontSize(14)
        .fontColor(this.colors().subText)
        .textAlign(TextAlign.Center)
        .padding(24)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Column() {
      this.topBar()
      if (this.hasSearch()) {
        this.searchBar()
      }
      if (this.loading) {
        Column() {
          LoadingProgress().width(36).height(36).color(this.colors().accent)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.sorts.length === 0) {
        this.emptyState()
      } else {
        List() {
          ForEach(this.sorts, (sort: RssSortUrl, index: number) => {
            ListItem() {
              this.sortRow(sort, index)
            }
            .margin({ bottom: 8 })
          }, (sort: RssSortUrl, index: number) => sort.name + '|' + sort.url + '|'
            + this.reloadTick.toString() + '|' + index.toString())
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16, top: 6 })
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
  }
}
