import { common } from '@kit.AbilityKit';
import { HdsListItemCard, SuffixArrow } from '@kit.UIDesignKit';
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
import { RssImportResult, RssSourceModel, RssSourceUiState } from '../../rss/source/RssSourceModel';
import { ShellScroller } from '../FloatingTabBar';
import { HosColors, HosRadius, HosType, HosSpacing, HosSizes } from '../../theme/HosTokens';
import { ShellFeedback } from '../../shell/ShellFeedback';
import { ShellMenuController } from '../../shell/ShellMenuController';
import { GlobalSearchScreen, DOMAIN_RSS } from '../search/GlobalSearchScreen';
import { HosIcon } from '../../common/theme/icons/HosIcon';
import { AppIcons } from '../../common/theme/icons/AppIcons';

/**
 * 订阅页签屏（issue #172 UI 重设计 W2 批 B，规格 v1 §4.6）。
 *
 * 与旧链（RssRouteScreen 壳 + RssHomeView Stack 手工页栈，本 PR 删 RssRouteScreen；
 * RssHomeView 由本屏承担页栈职责后删除）的结构差异——按「口径强化」从 HDS 规格 IA 重新生长：
 *   - 顶栏不再页内自绘：标题与语境化动作上收 HdsNavigation.titleBar
 *     （MainShell.publishShellState 广播，见 ShellMenuController.SUBSCRIBE_MENU_KEYS）。
 *     加订阅 = 页签内语境化入口（用户裁决 2：不加全局「+」，各页签自建入口）——
 *     顶栏菜单「新建订阅源 / 导入订阅源 / 我的收藏」。
 *   - 源列表 = HdsListItemCard（primary=源名，secondary=分组，suffix=行内开关经 PrefixSwitch 语义由
 *     菜单/行点击承担；开关保留在行卡 suffix 开关态）——HDS 原生行卡。
 *   - 页栈语义照旧（源 → 分类 → 文章 → 阅读/收藏/编辑），但宿主换成 HdsTabs 内容区的
 *     本组件自身状态机（等价旧 RssHomeView 的 Stack 切换，控制面零改动）。
 *   - toast 走 ShellFeedback（W1 入口；旧 AppToast 调用点在本车道范围内收编）。
 * 数据面零改动：RssSourceModel / RssModule 原样复用。
 */

/** 页栈状态（等价旧 RssHomeView 的 PAGE_* 常量） */
const PAGE_SOURCES: number = 0;
const PAGE_SORT: number = 1;
const PAGE_ARTICLES: number = 2;
const PAGE_READ: number = 3;
const PAGE_FAVORITES: number = 4;
const PAGE_EDIT: number = 5;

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
        suffixItem: new SuffixArrow({}),
        onClick: () => {
          this.openSort(source.sourceUrl, this.nameText(source));
        },
        accessibilityOptions: {
          accessibilityText: this.nameText(source) + '，点按打开订阅分类'
        }
      })
    }
    .margin({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.xs })
  }

  @Builder
  sourcesPage() {
    Column() {
      // 搜索入口行（2026-12-13 布局指令：三页签搜索入口统一改浮层；点击聚焦订阅域打开全局搜索）
      Row() {
        HosIcon({ name: AppIcons.SEARCH, label: '搜索' })
        Text('全局搜索 · 书籍 / 订阅文章')
          .fontSize(HosType.body2)
          .fontColor(HosColors.textSecondary)
          .margin({ left: HosSpacing.sm })
          .layoutWeight(1)
      }
      .width('100%')
      .constraintSize({ minHeight: HosSizes.mediumButton })
      .padding({ left: HosSpacing.md, right: HosSpacing.md })
      .borderRadius(HosRadius.lg)
      .backgroundColor(HosColors.componentNormal)
      .margin({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.sm, bottom: HosSpacing.xs })
      .onClick(() => {
        this.openSearchCover();
      })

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

  /** 全局搜索浮层开关（bindContentCover 全屏浮层，ModalTransition.DEFAULT 自下而上转场） */
  @State searchCoverOpen: boolean = false;

  /** 打开全局搜索浮层（订阅页签入口聚焦订阅域） */
  private openSearchCover(): void {
    this.searchCoverOpen = true;
  }

  /** 全局搜索浮层内容（共享 GlobalSearchScreen 组件） */
  @Builder
  searchCoverContent() {
    GlobalSearchScreen({
      initialDomain: DOMAIN_RSS,
      onBack: (): void => {
        this.searchCoverOpen = false;
      }
    })
  }

  build() {
    Stack() {
      if (this.page === PAGE_SOURCES) {
        this.sourcesPage()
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
    .bindContentCover($$this.searchCoverOpen, this.searchCoverContent(), ModalTransition.DEFAULT)
  }
}

/**
 * ===== 预览段（issue #172 用户令：每屏附 @Preview 静态预览入口）=====
 * 以下预览不依赖 AppModule / RssModule 运行时（mock RssSource 直填）。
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
