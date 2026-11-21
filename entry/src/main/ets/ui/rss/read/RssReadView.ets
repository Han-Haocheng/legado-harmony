/**
 * RSS 阅读页 —— 上游 ui/rss/read/RssReadRouteScreen.kt（700 行）+ ReadRssViewModel.kt（392 行）的 ArkUI 等价物。
 *
 * 渲染方式：上游是 WebView（可执行页面 JS、@js: 规则、shouldOverrideUrlLoading 拦截、预注入 js）。
 * 本端用 ArkUI RichText 渲染 HTML —— 因此：
 *  - 正文/描述/抓取到的网页 HTML 直接渲染；
 *  - preloadJs / injectJs / startJs 不执行，@js: 规则与页面脚本都不运行（RssReadModel 文件头已标注）；
 *  - 页面里的链接不会在应用内跳转（RichText 不拦截导航）；
 *  - 图片直链由 RichText 自己加载（无 cookie/UA 注入）。
 *
 * 交互：返回、标题、收藏/取消收藏、刷新正文、复制原文链接（上游「打开原网页/浏览器」的能力）。
 * 阅读记录：打开文章时写一条 rssReadRecords（与上游 RssSortViewModel.read 同口径）。
 */
import { pasteboard } from '@kit.BasicServicesKit';
import { ReadTheme } from '../../../common/Constants';
import { RssArticle } from '../../../data/entities/RssArticle';
import { RssReadRecord } from '../../../data/entities/RssReadRecord';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import { RssModule } from '../RssModule';
import { RssReadArgs, RssReadModel } from './RssReadModel';

const TOP_BAR_HEIGHT: number = 52;

@Component
export struct RssReadView {
  @Prop theme: number = ReadTheme.LIGHT;
  @Prop title: string = '';
  @Prop origin: string = '';
  @Prop link: string = '';
  @Prop openUrl: string = '';
  onBack: () => void = () => {};

  @State content: string = '';
  @State loading: boolean = true;
  @State errorMessage: string = '';
  @State favorited: boolean = false;
  @State fullTitle: string = '';
  @State starsReady: boolean = false;

  private model: RssReadModel | null = null;

  aboutToAppear(): void {
    this.init();
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private async init(): Promise<void> {
    this.fullTitle = this.title;
    try {
      RssModule.ensure();
      this.starsReady = RssModule.stars !== null;
      this.model = new RssReadModel(RssModule.sources, RssModule.articles, RssModule.rss,
        RssModule.stars,
        (html: string): void => {
          this.content = html;
          this.loading = false;
        },
        (star): void => {
          this.favorited = star !== null;
        });
      const args = new RssReadArgs();
      args.title = this.title.length === 0 ? null : this.title;
      args.origin = this.origin;
      args.link = this.link.length === 0 ? null : this.link;
      args.openUrl = this.openUrl.length === 0 ? null : this.openUrl;
      await this.model.init(args);
      this.loading = false;
      const article: RssArticle | null = this.model.rssArticle;
      if (article !== null) {
        if (this.fullTitle.length === 0) {
          this.fullTitle = article.title;
        }
        await this.writeReadRecord(article);
      }
    } catch (err) {
      this.loading = false;
      this.errorMessage = '加载失败：' + (err as Error).message;
    }
  }

  /** 上游 RssSortViewModel.read(article)：record=link、title、readTime=now */
  private async writeReadRecord(article: RssArticle): Promise<void> {
    try {
      const record = new RssReadRecord();
      record.record = article.link;
      record.title = article.title;
      record.readTime = Date.now();
      await RssModule.records.insertRecord(record);
    } catch (err) {
      // 阅读记录失败不影响正文；不弹 toast（与上游 execute 吞错一致）
    }
  }

  private async toggleFavorite(): Promise<void> {
    const model: RssReadModel | null = this.model;
    if (model === null) {
      return;
    }
    if (this.favorited) {
      await model.delFavorite();
      this.toast('已取消收藏');
    } else {
      await model.addFavorite();
      this.toast(this.favorited ? '已收藏' : '收藏失败（数据层未装配）');
    }
  }

  private async refresh(): Promise<void> {
    const model: RssReadModel | null = this.model;
    if (model === null) {
      return;
    }
    this.loading = true;
    await model.refresh();
    this.loading = false;
  }

  private copyLink(): void {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.link);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      this.toast('已复制链接');
    }).catch(() => {
      this.toast('复制失败');
    });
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
      Text(this.fullTitle.length > 0 ? this.fullTitle : '阅读')
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.colors().text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .accessibilityText(this.fullTitle)
      Row({ space: 2 }) {
        Text(this.favorited ? '已收藏' : '收藏')
          .fontSize(13)
          .fontColor(this.starsReady ? this.colors().accent : this.colors().subText)
          .padding(6)
          .accessibilityText(this.favorited ? '取消收藏' : '收藏该文章')
          .onClick(() => {
            if (this.starsReady) {
              this.toggleFavorite();
            } else {
              this.toast('收藏数据层未装配');
            }
          })
        Text('刷新')
          .fontSize(13)
          .fontColor(this.colors().accent)
          .padding(6)
          .accessibilityText('刷新正文')
          .onClick(() => {
            this.refresh();
          })
        Text('复制')
          .fontSize(13)
          .fontColor(this.colors().accent)
          .padding(6)
          .accessibilityText('复制原文链接')
          .onClick(() => {
            this.copyLink();
          })
      }
      .width(150)
      .justifyContent(FlexAlign.End)
    }
    .width('100%')
    .height(TOP_BAR_HEIGHT)
    .padding({ left: 10, right: 10 })
    .backgroundColor(this.colors().surface)
  }

  build() {
    Column() {
      this.topBar()
      if (this.loading) {
        Column() {
          LoadingProgress().width(36).height(36).color(this.colors().accent)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.errorMessage.length > 0) {
        Column() {
          Text(this.errorMessage)
            .fontSize(14)
            .fontColor(this.colors().subText)
            .textAlign(TextAlign.Center)
            .padding(24)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          RichText(this.content)
            .width('100%')
            .padding({ left: 16, right: 16, top: 12, bottom: 24 })
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().surface)
  }
}
