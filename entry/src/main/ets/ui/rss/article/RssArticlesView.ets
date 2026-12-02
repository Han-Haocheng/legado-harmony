/**
 * RSS 文章列表 —— 上游 ui/rss/article/RssArticlesCompose.kt（534 行）的 ArkUI 等价物。
 *
 * 布局：articleStyle 0 列表 / 1 大卡片 / 2 网格 / 3 瀑布流（上游枚举 RssArticleLayout 同序）。
 * 数据：文章来自 rssArticles 表（上游 Compose 观察 flowByOriginSort；本端每次刷新/翻页后重查一次），
 * 取数与翻页由 RssArticlesModel（上游 RssArticlesViewModel）负责。
 * 交互：下拉刷新、触底加载更多、失败提示、已读标题变灰（read 列由 flowByOriginSort 的 left join 给出）、
 * 点条目进阅读页。图片直链失败时显示同尺寸占位块（上游用 R.drawable.image_rss_article 占位图）。
 */
import { ReadTheme } from '../../../common/Constants';
import { RssArticle } from '../../../data/entities/RssArticle';
import { RssSource } from '../../../data/entities/RssSource';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import { RssModule } from '../RssModule';
import { RssArticlesLoadState, RssArticlesModel } from './RssArticlesModel';

const TOP_BAR_HEIGHT: number = 52;
const PAGE_SIZE_HINT: number = 50;

@Component
export struct RssArticlesView {
  @Prop theme: number = ReadTheme.LIGHT;
  @Prop source: RssSource = new RssSource();
  @Prop sortName: string = '';
  @Prop sortUrl: string = '';
  @Prop searchKey: string = '';
  @Prop articleStyle: number = 0;
  @Prop title: string = '';
  onBack: () => void = () => {};
  onOpenRead: (article: RssArticle) => void = () => {};
  onSwitchLayout: () => void = () => {};

  @State articles: RssArticle[] = [];
  @State refreshing: boolean = false;
  @State loadingMore: boolean = false;
  @State hasMore: boolean = true;
  @State errorMessage: string = '';
  @State layout: number = 0;
  @State reloadTick: number = 0;

  private model: RssArticlesModel | null = null;

  aboutToAppear(): void {
    this.layout = this.articleStyle;
    try {
      this.model = new RssArticlesModel(RssModule.articles, RssModule.rss,
        (state: RssArticlesLoadState): void => {
          this.refreshing = state.isRefreshing;
          this.loadingMore = state.isLoadingMore;
          this.hasMore = state.hasMore;
          this.errorMessage = state.errorMessage === null ? '' : state.errorMessage;
        });
      this.model.init(this.sortName, this.sortUrl, this.searchKey.length === 0 ? null : this.searchKey);
    } catch (err) {
      this.errorMessage = '数据库未就绪：' + (err as Error).message;
      return;
    }
    this.reload();
    this.refreshArticles();
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private async reload(): Promise<void> {
    try {
      const list: RssArticle[] = await RssModule.articles.flowByOriginSort(this.source.sourceUrl, this.sortName);
      this.articles = list;
      this.reloadTick = this.reloadTick + 1;
    } catch (err) {
      this.errorMessage = (err as Error).message;
    }
  }

  private async refreshArticles(): Promise<void> {
    const model: RssArticlesModel | null = this.model;
    if (model === null) {
      return;
    }
    await model.loadArticles(this.source);
    await this.reload();
    if (this.errorMessage.length > 0) {
      this.toast(this.errorMessage);
    }
  }

  private async loadMore(): Promise<void> {
    const model: RssArticlesModel | null = this.model;
    if (model === null || this.loadingMore || !this.hasMore) {
      return;
    }
    await model.loadMore(this.source);
    await this.reload();
  }

  private articleKey(article: RssArticle): string {
    return article.origin + '|' + article.link + '|' + this.reloadTick.toString()
      + '|' + article.read.toString() + '|' + this.layout.toString();
  }

  private titleColor(article: RssArticle): ResourceColor {
    return article.read ? this.colors().subText : this.colors().text;
  }

  private openArticle(article: RssArticle): void {
    this.onOpenRead(article);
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
      Text(this.title.length > 0 ? this.title : this.sortName)
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .accessibilityText('文章列表 ' + this.sortName)
      Row({ space: 4 }) {
        Text(this.layout === 0 ? '列表' : (this.layout === 1 ? '大卡' : (this.layout === 2 ? '网格' : '瀑布')))
          .fontSize(12)
          .fontColor(this.colors().accent)
          .padding(6)
          .accessibilityText('切换列表样式，当前 '
            + (this.layout === 0 ? '列表' : (this.layout === 1 ? '大卡片' : (this.layout === 2 ? '网格' : '瀑布流'))))
          .onClick(() => {
            this.layout = this.layout >= 3 ? 0 : this.layout + 1;
            this.onSwitchLayout();
            this.reload();
          })
      }
      .width(70)
      .justifyContent(FlexAlign.End)
    }
    .width('100%')
    .height(TOP_BAR_HEIGHT)
    .padding({ left: 10, right: 12 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  listItem(article: RssArticle) {
    Row() {
      Column() {
        Text(article.title)
          .width('100%')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.titleColor(article))
          .maxLines(this.layout === 3 ? 3 : 2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(article.pubDate ?? '')
          .width('100%')
          .fontSize(11)
          .fontColor(this.colors().subText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 6 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (article.image !== null && article.image.length > 0 && this.layout === 0) {
        Image(article.image)
          .width(100)
          .height(64)
          .borderRadius(8)
          .objectFit(ImageFit.Cover)
          .margin({ left: 10 })
      }
    }
    .width('100%')
    .padding(10)
    .backgroundColor(this.colors().surface)
    .borderRadius(10)
    .accessibilityText(article.title + (article.pubDate === null ? '' : '，' + article.pubDate)
      + (article.read ? '，已读' : '，未读'))
    .onClick(() => {
      this.openArticle(article);
    })
  }

  @Builder
  largeCard(article: RssArticle) {
    Column() {
      if (article.image !== null && article.image.length > 0) {
        Image(article.image)
          .width('100%')
          .height(160)
          .borderRadius(8)
          .objectFit(ImageFit.Cover)
          .margin({ bottom: 8 })
      }
      Text(article.title)
        .width('100%')
        .fontSize(15)
        .fontColor(this.titleColor(article))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(article.pubDate ?? '')
        .width('100%')
        .fontSize(11)
        .fontColor(this.colors().subText)
        .maxLines(1)
        .margin({ top: 4 })
    }
    .width('100%')
    .padding(10)
    .backgroundColor(this.colors().surface)
    .borderRadius(10)
    .accessibilityText(article.title)
    .onClick(() => {
      this.openArticle(article);
    })
  }

  @Builder
  gridCard(article: RssArticle) {
    Column() {
      if (article.image !== null && article.image.length > 0) {
        Image(article.image)
          .width('100%')
          .aspectRatio(0.75)
          .borderRadius(10)
          .objectFit(ImageFit.Cover)
          .backgroundColor(this.colors().background)
      } else {
        Column()
          .width('100%')
          .aspectRatio(0.75)
          .borderRadius(10)
          .backgroundColor(this.colors().background)
      }
      Text(article.title)
        .width('100%')
        .fontSize(13)
        .fontColor(this.titleColor(article))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 6 })
      Text(article.pubDate ?? '')
        .width('100%')
        .fontSize(10)
        .fontColor(this.colors().subText)
        .maxLines(1)
        .margin({ top: 2 })
    }
    .width('100%')
    .padding(8)
    .backgroundColor(this.colors().surface)
    .borderRadius(10)
    .accessibilityText(article.title)
    .onClick(() => {
      this.openArticle(article);
    })
  }

  @Builder
  footer() {
    Row() {
      if (this.loadingMore) {
        LoadingProgress().width(20).height(20).color(this.colors().accent)
        Text('加载中…').fontSize(12).fontColor(this.colors().subText).margin({ left: 8 })
      } else if (this.errorMessage.length > 0) {
        Text('加载失败：' + this.errorMessage)
          .fontSize(12)
          .fontColor(this.colors().subText)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text('重试')
          .fontSize(12)
          .fontColor(this.colors().accent)
          .onClick(() => {
            this.loadMore();
          })
      } else if (!this.hasMore) {
        Text('没有更多了').fontSize(12).fontColor(this.colors().subText)
      } else {
        Text('上拉加载更多').fontSize(12).fontColor(this.colors().subText)
      }
    }
    .width('100%')
    .height(44)
    .justifyContent(FlexAlign.Center)
    .accessibilityText('列表底部状态')
  }

  @Builder
  emptyState() {
    Column() {
      Text(this.errorMessage.length > 0 ? this.errorMessage
        : (this.refreshing ? '正在加载…' : '还没有文章，下拉刷新试试'))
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
      Refresh({ refreshing: this.refreshing }) {
        if (this.articles.length === 0) {
          this.emptyState()
        } else if (this.layout === 0) {
          List() {
            ForEach(this.articles, (article: RssArticle) => {
              ListItem() {
                this.listItem(article)
              }
              .margin({ bottom: 8 })
            }, (article: RssArticle) => this.articleKey(article))
            ListItem() {
              this.footer()
            }
          }
          .width('100%')
          .layoutWeight(1)
          .padding({ left: 16, right: 16, top: 6 })
          .scrollBar(BarState.Off)
          .onReachEnd(() => {
            this.loadMore();
          })
        } else if (this.layout === 1) {
          List() {
            ForEach(this.articles, (article: RssArticle) => {
              ListItem() {
                this.largeCard(article)
              }
              .margin({ bottom: 8 })
            }, (article: RssArticle) => this.articleKey(article))
            ListItem() {
              this.footer()
            }
          }
          .width('100%')
          .layoutWeight(1)
          .padding({ left: 16, right: 16, top: 6 })
          .scrollBar(BarState.Off)
          .onReachEnd(() => {
            this.loadMore();
          })
        } else if (this.layout === 2) {
          Grid() {
            ForEach(this.articles, (article: RssArticle) => {
              GridItem() {
                this.gridCard(article)
              }
              .margin({ bottom: 8 })
            }, (article: RssArticle) => this.articleKey(article))
          }
          .columnsTemplate('1fr 1fr')
          .columnsGap(8)
          .rowsGap(0)
          .width('100%')
          .layoutWeight(1)
          .padding({ left: 16, right: 16, top: 6 })
          .onReachEnd(() => {
            this.loadMore();
          })
        } else {
          WaterFlow() {
            ForEach(this.articles, (article: RssArticle) => {
              FlowItem() {
                this.gridCard(article)
              }
              .margin({ bottom: 8 })
            }, (article: RssArticle) => this.articleKey(article))
          }
          .columnsTemplate('1fr 1fr')
          .columnsGap(8)
          .rowsGap(8)
          .width('100%')
          .layoutWeight(1)
          .padding({ left: 16, right: 16, top: 6 })
          .onReachEnd(() => {
            this.loadMore();
          })
        }
      }
      .onRefreshing(() => {
        this.refreshArticles();
      })
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
  }
}
