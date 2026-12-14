import { common } from '@kit.AbilityKit';
import { HdsListItemCard } from '@kit.UIDesignKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { ReadTheme } from '../../../common/Constants';
import { RssModule } from '../../rss/RssModule';
import { RssArticle } from '../../../data/entities/RssArticle';
import { RssSource } from '../../../data/entities/RssSource';
import { RssSourceDao } from '../../../data/dao/RssSourceDao';
import { RssArticlesView } from '../../rss/article/RssArticlesView';
import { RssSortView } from '../../rss/article/RssSortView';
import { RssFavoritesView } from '../../rss/favorites/RssFavoritesView';
import { RssReadView } from '../../rss/read/RssReadView';
import { RssSourceEditView } from '../../rss/source/edit/RssSourceEditView';
import { RssWebView } from '../../rss/webview/RssWebView';
import { RssImportResult, RssSourceModel, RssSourceUiState } from '../../rss/source/RssSourceModel';
import { ShellScroller } from '../FloatingTabBar';
import { HosColors, HosType, HosSpacing, HosSizes } from '../../theme/HosTokens';
import { ShellFeedback } from '../../shell/ShellFeedback';
import { ShellMenuController } from '../../shell/ShellMenuController';
import { MainNavigator } from '../MainNavigator';
import { ROUTE_SEARCH, SearchParam } from '../MainNavKey';

/**
 * 订阅页签屏（issue #172 UI 重设计 W2 批 B，规格 v1 §4.6；2026-12-13 用户复测反馈二次重写）。
 *
 * 2026-12-13 用户令（issue #183 复测反馈）：
 *   ① 搜索入口上收顶栏——主体不再放搜索框。本屏注册菜单键 'open_rss_search'
 *     （图标/文案/点击接线由 pages/Index.ets 顶栏渲染：sys.symbol.magnifyingglass，
 *     与书架/发现页签同一官方符号；HDS 口径 ux-design search-0000001956852741 §如何使用_7
 *     「搜索栏通常放置在窗口顶部，与标题栏合一，可折叠为搜索图标」），点击经
 *     ShellMenuController.invokeSubscribe → 路由 push 全局搜索二级页 ROUTE_SEARCH
 *     （GlobalSearchScreen 聚焦订阅域；目标页 NavDestination 官方默认转场）。
 *   ② 订阅页默认首屏 = 订阅源列表（2026-12-14 issue #283 用户令①：不预展开任何订阅内容，
 *     取代 2026-12-13 #183 的「首屏 = 第一个直链源网页」口径）。点击订阅源直接用
 *     RssWebView（ui/rss/webview/，Web + webviewController 官方默认配置）打开该源的
 *     web 页（用户令②：复用既有组件，不设第二套 Web 宿主，不做原生中间文章列表页）；
 *     @js: 等动态源没有可直开的网页，回退 源 → 分类 → 文章 原生链路并提示
 *     （降级判据见 onSourceTap 注释）。源 → 分类 → 文章 → 阅读页栈语义不变。
 *
 * 与旧链（RssRouteScreen 壳 + RssHomeView Stack 手工页栈，均已删）的结构差异：
 *   - 顶栏不页内自绘：标题与语境化动作上收 HdsNavigation.titleBar
 *     （MainShell.publishShellState 广播，见 ShellMenuController.SUBSCRIBE_MENU_KEYS）。
 *   - 页栈 = 本组件自身状态机（等价旧 RssHomeView 的 Stack 切换，控制面零改动）。
 *   - toast 走 ShellFeedback（W1 入口）。
 * 数据面零改动：RssSourceModel / RssModule 原样复用；本重写不新增查询。
 */

/** 页栈状态（等价旧 RssHomeView 的 PAGE_* 常量） */
const PAGE_SOURCES: number = 0;
const PAGE_SORT: number = 1;
const PAGE_ARTICLES: number = 2;
const PAGE_READ: number = 3;
const PAGE_FAVORITES: number = 4;
const PAGE_EDIT: number = 5;
/** 订阅源管理（2026-12-13 新增：主体改网页形态后，源列表从首屏让位为菜单入口页） */
const PAGE_MANAGE: number = 6;
/** 订阅源 web 页（2026-12-14 issue #283：点直链源直接开该源网页） */
const PAGE_WEB: number = 7;

/** 导入体积上限（与旧实现一致） */
const MAX_IMPORT_BYTES: number = 16 * 1024 * 1024;

@Component
export struct SubscribeScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  /** 备份恢复写入订阅源后要求本屏重读库的信号（MainNavigator.requestSourcesRefresh 递增，issue #190） */
  @StorageProp('sourcesRefreshTick') @Watch('onSourcesRefreshTick') refreshTick: number = 0;
  @State page: number = PAGE_SOURCES;
  @State currentSource: RssSource = new RssSource();
  @State sortName: string = '';
  @State sortUrl: string = '';
  @State searchKey: string = '';
  @State articleStyle: number = 0;
  @State editUrl: string = '';
  @State readTitle: string = '';
  @State readOrigin: string = '';
  @State readLink: string = '';
  @State readOpenUrl: string = '';
  /** #283：web 页地址/标题（onSourceTap 判定为直链源后置入；webUrl 为空 = 不在 web 页） */
  @State webUrl: string = '';
  @State webTitle: string = '';
  @State items: RssSource[] = [];
  @State allCount: number = 0;
  @State loading: boolean = false;
  @State importing: boolean = false;

  private model: RssSourceModel | null = null;

  aboutToAppear(): void {
    try {
      const dao: RssSourceDao = RssModule.sources;
      this.model = new RssSourceModel(dao, (state: RssSourceUiState): void => {
        this.items = state.items;
        this.allCount = state.allItems.length;
        this.loading = state.loading;
      });
      this.refreshSources();
    } catch (err) {
      ShellFeedback.show(this.getUIContext(), '数据库未就绪：' + (err as Error).message);
    }
    ShellMenuController.setSubscribeHandler((menuKey: string): void => {
      this.runMenuKey(menuKey);
    });
  }

  aboutToDisappear(): void {
    ShellMenuController.clearSubscribeHandler();
  }

  /** 备份恢复/订阅源导入后重读库（等价上游 FlowEventBus 订阅源刷新事件，issue #190） */
  onSourcesRefreshTick(propName: string): void {
    this.refreshSources();
  }

  private async refreshSources(): Promise<void> {
    const model: RssSourceModel | null = this.model;
    if (model !== null) {
      await model.refresh();
    }
  }

  private nameText(source: RssSource): string {
    return source.sourceName.length > 0 ? source.sourceName : source.sourceUrl;
  }

  private groupText(source: RssSource): string {
    const group: string | null = source.sourceGroup;
    return group === null || group.trim().length === 0 ? '未分组' : group;
  }

  /** 标题栏菜单键 → 页内动作（菜单内容见 ShellMenuController.SUBSCRIBE_MENU_KEYS） */
  runMenuKey(menuKey: string): void {
    if (menuKey === 'open_rss_search') {
      this.openSearchPage();
      return;
    }
    if (menuKey === 'open_rss_edit') {
      this.editUrl = '';
      this.page = PAGE_EDIT;
      return;
    }
    if (menuKey === 'open_rss_import') {
      this.importFromJson();
      return;
    }
    if (menuKey === 'open_rss_favorites') {
      this.page = PAGE_FAVORITES;
      return;
    }
    if (menuKey === 'open_rss_sources') {
      this.page = PAGE_MANAGE;
    }
  }

  /** 选 .json → 读文本 → 逐条 upsert（数据面写法照旧） */
  private async importFromJson(): Promise<void> {
    if (this.importing) {
      return;
    }
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      ShellFeedback.show(this.getUIContext(), '未获取到应用上下文');
      return;
    }
    const context = host as common.UIAbilityContext;
    this.importing = true;
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['RSS 源文件 (.json)|.json'];
      const uris: string[] = await new picker.DocumentViewPicker(context).select(options);
      if (uris.length === 0) {
        this.importing = false;
        return;
      }
      const file = fileIo.openSync(uris[0], fileIo.OpenMode.READ_ONLY);
      const stat = fileIo.statSync(file.fd);
      if (stat.size > MAX_IMPORT_BYTES) {
        fileIo.closeSync(file);
        ShellFeedback.show(this.getUIContext(), '文件超过 16MB，已取消导入');
        this.importing = false;
        return;
      }
      const buf = new ArrayBuffer(stat.size);
      fileIo.readSync(file.fd, buf);
      fileIo.closeSync(file);
      const text: string = util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(buf));
      const model: RssSourceModel | null = this.model;
      if (model === null) {
        this.importing = false;
        return;
      }
      const result: RssImportResult = await model.importFromText(text);
      ShellFeedback.show(this.getUIContext(),
        '导入完成：新增 ' + result.inserted.toString() + ' · 更新 ' + result.updated.toString()
        + ' · 失败 ' + result.failed.toString());
      await this.refreshSources();
    } catch (err) {
      ShellFeedback.show(this.getUIContext(), '导入失败：' + (err as Error).message);
    } finally {
      this.importing = false;
    }
  }

  /** @js: 等动态源的降级链路（issue #283）：无可直开网页，走 源 → 分类 → 文章 原生页栈。 */
  private async openSort(sourceUrl: string, sourceName: string): Promise<void> {
    try {
      const source: RssSource | null = await RssModule.sources.getByKey(sourceUrl);
      if (source !== null) {
        this.currentSource = source;
        this.articleStyle = source.articleStyle;
      }
    } catch (err) {
      // 源读不到也让分类页自己兜底（RssSortView.initDataSource 会造一个空源）
    }
    this.sortName = sourceName;
    this.page = PAGE_SORT;
  }

  private openArticles(sortName: string, sortUrl: string, searchKey: string): void {
    this.sortName = sortName;
    this.sortUrl = sortUrl;
    this.searchKey = searchKey;
    this.page = PAGE_ARTICLES;
  }

  private openRead(article: RssArticle): void {
    this.readTitle = article.title;
    this.readOrigin = article.origin;
    this.readLink = article.link;
    this.readOpenUrl = '';
    this.page = PAGE_READ;
  }

  private openFavoriteRead(title: string, origin: string, link: string): void {
    this.readTitle = title;
    this.readOrigin = origin;
    this.readLink = link;
    this.readOpenUrl = '';
    this.page = PAGE_READ;
  }

  private async refreshSource(): Promise<void> {
    try {
      const source: RssSource | null = await RssModule.sources.getByKey(this.currentSource.sourceUrl);
      if (source !== null) {
        this.currentSource = source;
        this.articleStyle = source.articleStyle;
      }
    } catch (err) {
      // 保持旧值
    }
  }

  private confirmDelete(source: RssSource): void {
    const params: AlertDialogParamWithButtons = {
      title: '删除订阅源',
      message: '确定删除「' + this.nameText(source) + '」吗？删除后无法恢复。',
      autoCancel: true,
      primaryButton: { value: '取消', action: () => {
      } },
      secondaryButton: {
        value: '删除',
        fontColor: HosColors.alert,
        action: () => {
          this.deleteSource(source);
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  private async deleteSource(source: RssSource): Promise<void> {
    const model: RssSourceModel | null = this.model;
    if (model !== null) {
      await model.delete(source);
      ShellFeedback.show(this.getUIContext(), '已删除');
    }
  }

  @Builder
  sourceCard(source: RssSource) {
    ListItem() {
      HdsListItemCard({
        textItem: {
          primaryText: { text: this.nameText(source) },
          secondaryText: { text: this.groupText(source) }
        },
        onClick: () => {
          this.onSourceTap(source);
        },
        accessibilityOptions: {
          accessibilityText: this.nameText(source) + '，点按打开订阅源'
        }
      })
    }
    .margin({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.xs })
  }

  /** 源列表页（issue #283 起为订阅页默认首屏；顶栏菜单「订阅源管理」同入本页） */
  @Builder
  sourcesPage() {
    Column() {
      if (this.loading && this.items.length === 0) {
        Column() {
          LoadingProgress()
            .width(HosSizes.icon + HosSpacing.lg)
            .height(HosSizes.icon + HosSpacing.lg)
          Text('正在读取订阅源…')
            .fontSize(HosType.body2)
            .fontColor(HosColors.textSecondary)
            .margin({ top: HosSpacing.sm })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.allCount === 0) {
        Column() {
          Text('还没有订阅源')
            .fontSize(HosType.subtitle1)
            .fontColor(HosColors.textPrimary)
          Text('从顶栏菜单「新建订阅源」或「导入订阅源」开始')
            .fontSize(HosType.body3)
            .fontColor(HosColors.textSecondary)
            .margin({ top: HosSpacing.sm })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ scroller: ShellScroller.scroller }) {
          ForEach(this.items, (source: RssSource) => {
            this.sourceCard(source)
          }, (source: RssSource) => source.sourceUrl)
          ListItem() {
            Column().height(HosSizes.pageContentBottom / 2)
          }
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
  }

  /**
   * 点击订阅源（2026-12-14 issue #283 用户令②）：http/https 直链源直接用 RssWebView
   * 打开该源的 web 页；@js: 等动态源回退 源 → 分类 → 文章 原生链路并提示。
   *
   * 降级判据（与 #269 homeUrl() 直链语义同口径）：sourceUrl 去首尾空白后以 http:// 或
   * https:// 开头 = 可直开网页；其余（@js: 动态脚本等非 http(s) 地址）一律降级——
   * 动态地址不是可直开的网页（2026-12-14 issue #263 实测：首个源为 "http@js:eval(...)"，
   * 直接交给 Web({src}) 后整页空白、布局树只剩一个空 Web 节点）。
   */
  private onSourceTap(source: RssSource): void {
    const url: string = source.sourceUrl.trim();
    if (url.startsWith('http://') || url.startsWith('https://')) {
      this.webUrl = url;
      this.webTitle = this.nameText(source);
      this.page = PAGE_WEB;
      return;
    }
    ShellFeedback.show(this.getUIContext(), '「' + this.nameText(source) + '」是动态订阅源，已回退源内分类');
    this.openSort(source.sourceUrl, this.nameText(source));
  }

  /** 订阅源 web 页（issue #283）：细返回条 + RssWebView（返回条沿用 RssSortView 顶栏的页内返回约定） */
  @Builder
  webPage() {
    Column() {
      Row() {
        Text('返回')
          .width(52)
          .textAlign(TextAlign.Center)
          .fontSize(15)
          .fontColor(HosColors.emphasize)
          .padding({ top: 10, bottom: 10 })
          .accessibilityText('返回订阅源列表')
          .onClick(() => {
            this.page = PAGE_SOURCES;
          })
        Text(this.webTitle)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(HosColors.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .accessibilityText('订阅源网页 ' + this.webTitle)
      }
      .width('100%')
      .height(52)
      .padding({ left: 10, right: 8 })
      .backgroundColor(HosColors.surface)

      RssWebView({
        url: this.webUrl
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.background)
  }

  /**
   * 打开全局搜索二级页（ROUTE_SEARCH L2）：入口聚焦订阅域（一次性键，目标页读后即复位）。
   */
  private openSearchPage(): void {
    AppStorage.setOrCreate<number>('searchEntryDomain', 2);
    MainNavigator.navigateToRoute(ROUTE_SEARCH, new SearchParam());
  }

  build() {
    Stack() {
      if (this.page === PAGE_SOURCES) {
        this.sourcesPage()
      } else if (this.page === PAGE_MANAGE) {
        this.sourcesPage()
      } else if (this.page === PAGE_WEB) {
        this.webPage()
      } else if (this.page === PAGE_SORT) {
        RssSortView({
          theme: this.theme,
          sourceUrl: this.currentSource.sourceUrl,
          onBack: (): void => {
            this.page = PAGE_SOURCES;
          },
          onOpenArticles: (sortName: string, sortUrl: string, searchKey: string): void => {
            this.openArticles(sortName, sortUrl, searchKey);
          }
        })
      } else if (this.page === PAGE_ARTICLES) {
        RssArticlesView({
          theme: this.theme,
          source: this.currentSource,
          sortName: this.sortName,
          sortUrl: this.sortUrl,
          searchKey: this.searchKey,
          articleStyle: this.articleStyle,
          title: this.currentSource.sourceName,
          onBack: (): void => {
            this.refreshSource();
            this.page = PAGE_SORT;
          },
          onOpenRead: (article: RssArticle): void => {
            this.openRead(article);
          },
          onSwitchLayout: (): void => {
            this.refreshSource();
          }
        })
      } else if (this.page === PAGE_READ) {
        RssReadView({
          theme: this.theme,
          title: this.readTitle,
          origin: this.readOrigin,
          link: this.readLink,
          openUrl: this.readOpenUrl,
          onBack: (): void => {
            this.page = PAGE_ARTICLES;
          }
        })
      } else if (this.page === PAGE_FAVORITES) {
        RssFavoritesView({
          theme: this.theme,
          onBack: (): void => {
            this.page = PAGE_SOURCES;
          },
          onOpenRead: (title: string, origin: string, link: string): void => {
            this.openFavoriteRead(title, origin, link);
          }
        })
      } else {
        RssSourceEditView({
          theme: this.theme,
          sourceUrl: this.editUrl,
          onBack: (): void => {
            this.page = PAGE_SOURCES;
          },
          onSaved: (sourceUrl: string): void => {
            this.page = PAGE_SOURCES;
            this.refreshSources();
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}

/**
 * ===== 预览段（issue #172 用户令：每屏附 @Preview 静态预览入口）=====
 * 以下预览不依赖 AppModule / RssModule 运行时（mock RssSource 直填）。
 * 预览展示订阅页默认首屏的源列表（issue #283；主体无搜索框）。
 */
class SubscribeScreenPreview {
  static rows(): RssSource[] {
    const rows: RssSource[] = [];
    const names: string[] = ['少数派', '阮一峰的网络日志', '爱范儿'];
    const groups: string[] = ['科技', '博客', '科技'];
    for (let i = 0; i < names.length; i++) {
      const row: RssSource = new RssSource();
      row.sourceUrl = 'preview://' + names[i];
      row.sourceName = names[i];
      row.sourceGroup = groups[i];
      rows.push(row);
    }
    return rows;
  }
}

@Preview({ title: 'SubscribeScreenSources', width: 720, height: 1280, deviceType: 'Phone' })
@Component
struct PreviewSubscribeScreen {
  private rows: RssSource[] = SubscribeScreenPreview.rows();

  build() {
    Column() {
      Text('订阅')
        .fontSize(HosType.title2)
        .fontColor(HosColors.textPrimary)
        .width('100%')
        .padding(HosSpacing.lg)
      List() {
        ForEach(this.rows, (source: RssSource) => {
          ListItem() {
            Row() {
              Column() {
                Text(source.sourceName)
                  .fontSize(HosType.subtitle1)
                  .fontColor(HosColors.textPrimary)
                Text(source.sourceGroup)
                  .fontSize(HosType.body3)
                  .fontColor(HosColors.textSecondary)
                  .margin({ top: HosSpacing.xs })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Text('>')
                .fontSize(HosType.subtitle2)
                .fontColor(HosColors.textTertiary)
            }
            .width('100%')
            .padding(HosSpacing.lg)
          }
        }, (source: RssSource) => source.sourceUrl)
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.background)
  }
}
