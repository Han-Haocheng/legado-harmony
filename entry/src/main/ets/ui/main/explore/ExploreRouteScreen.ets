import { ReadTheme } from '../../../common/Constants';
import { AppModule } from '../../../di/AppModule';
import { BookSource } from '../../../data/entities/BookSource';
import { MainNavigator } from '../MainNavigator';
import { BookSourceManageParam, ExploreShowParam, ROUTE_BOOK_SOURCE_MANAGE, ROUTE_EXPLORE_SHOW } from '../MainNavKey';
import { Logger } from '../../../utils/AppLog';
import { ListDataSource } from '../routes/ListDataSource';
import { HosColors, HosType, HosRadius } from '../../theme/HosTokens';
import { WidgetColors } from '../../widget/WidgetTheme';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 发现（Tab 目的地，body）。上游：ui/main/explore/ExploreScreen.kt + ExploreViewModel.kt
 *   ExploreSourceHeader（来源头：展开 / 置顶 / 编辑 / 搜索 / 登录）+ 来源内 explore kinds → ExploreShow 页
 *
 * 组件映射：TopAppBar → 页内 Row 顶栏；LazyColumn → List + ListItem + LazyForEach；
 * SearchView → Search；来源操作 ModalBottomSheet → bindSheet；加载/空态 → LoadingProgress / List 内空态。
 *
 * 数据口径：
 *   - 来源列表：AppModule.bookSources.getAllEnabled()（真实数据：名称/分组/是否有发现规则/是否启用发现）
 *   - 点「有规则且已启用发现」的来源 → ROUTE_EXPLORE_SHOW（ui/main/explore/ExploreShowScreen.ets），
 *     书目由 ExploreBooksUseCase → WebBook → AnalyzeUrl/BookList 真实抓取并落 searchBooks 缓存。
 *   - 没有规则或发现已关闭的来源：只弹规则原文与原因，不进书单（不摆假内容）。
 */

class ExploreSource {
  url: string = '';
  name: string = '';
  group: string = '';
  hasExploreRule: boolean = false;
  exploreEnabled: boolean = false;
  exploreUrl: string = '';

  static of(source: BookSource): ExploreSource {
    const item: ExploreSource = new ExploreSource();
    item.url = source.bookSourceUrl;
    item.name = source.bookSourceName.length > 0 ? source.bookSourceName : source.bookSourceUrl;
    item.group = source.bookSourceGroup === null || source.bookSourceGroup === undefined ? '' : source.bookSourceGroup;
    const exploreUrl: string = source.exploreUrl === null || source.exploreUrl === undefined ? '' : source.exploreUrl;
    item.exploreUrl = exploreUrl;
    item.hasExploreRule = exploreUrl.trim().length > 0;
    item.exploreEnabled = source.enabledExplore === true;
    return item;
  }
}

@Component
export struct ExploreRouteScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State loading: boolean = true;
  @State loadError: string = '';
  @State keyword: string = '';
  @State total: number = 0;
  @State withRule: number = 0;
  @State shown: number = 0;
  @State sheetVisible: boolean = false;
  @State sheetSource: ExploreSource | null = null;

  private all: ExploreSource[] = [];
  private source: ListDataSource = new ListDataSource([]);

  aboutToAppear(): void {
    this.loadAll();
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  private textColor(): ResourceColor {
    return this.colors().text;
  }

  private subColor(): ResourceColor {
    return this.colors().subText;
  }

  private bg(): ResourceColor {
    return this.colors().background;
  }

  private surface(): ResourceColor {
    return this.colors().surface;
  }


  private async loadAll(): Promise<void> {
    try {
      const sources: BookSource[] = await AppModule.bookSources.getAllEnabled();
      const items: ExploreSource[] = [];
      let withRule: number = 0;
      for (const raw of sources) {
        const item: ExploreSource = ExploreSource.of(raw);
        if (item.hasExploreRule) {
          withRule = withRule + 1;
        }
        items.push(item);
      }
      items.sort((a: ExploreSource, b: ExploreSource): number => a.name.localeCompare(b.name));
      this.all = items;
      this.total = items.length;
      this.withRule = withRule;
      this.loadError = '';
      this.applyFilter();
    } catch (err) {
      const message: string = (err as Error).message;
      Logger.error('ExploreRouteScreen.load failed: ' + message);
      this.loadError = '读取书源失败：' + message;
    } finally {
      this.loading = false;
    }
  }

  private applyFilter(): void {
    const keyword: string = this.keyword.trim().toLowerCase();
    const rows: ExploreSource[] = [];
    for (const item of this.all) {
      if (keyword.length === 0 || item.name.toLowerCase().indexOf(keyword) >= 0
        || item.group.toLowerCase().indexOf(keyword) >= 0) {
        rows.push(item);
      }
    }
    this.shown = rows.length;
    this.source.reset(rows as Object[]);
  }

  private openSourceManage(): void {
    const param: BookSourceManageParam = new BookSourceManageParam();
    MainNavigator.navigateToRoute(ROUTE_BOOK_SOURCE_MANAGE, param);
  }

  /** 没有可用发现规则时的说明弹层（规则原文仍来自库里的真实字段） */
  private openSource(item: ExploreSource): void {
    this.sheetSource = item;
    this.sheetVisible = true;
  }

  /**
   * 点来源（上游 ExploreScreen 的行为：点来源 → ExploreShow）。
   * 只有「配了 exploreUrl 且 enabledExplore」的来源才进书单；其余走说明弹层，
   * 避免进一个必然空白的页面。
   */
  private openShow(item: ExploreSource): void {
    if (!item.hasExploreRule || !item.exploreEnabled) {
      this.openSource(item);
      return;
    }
    const param: ExploreShowParam = new ExploreShowParam();
    param.bookSourceUrl = item.url;
    MainNavigator.navigateToRoute(ROUTE_EXPLORE_SHOW, param);
  }

  private explainUnavailable(): void {
    this.getUIContext().getPromptAction().showDialog({
      title: '这个来源进不了书单',
      message: '这个来源进不了发现书单：要么没配发现规则（exploreUrl 为空），要么「发现」开关已关闭。'
        + '带规则且已开启的来源点一下就直接进书单（真实抓取）；这里只显示它当前的规则原文。',
      // showDialog 的 ButtonOptions.color 在 SDK 声明里是 string|Resource，不接受 ResourceColor，
      // 故直接取 Resource（与 KitTheme.scheme(this.kitRevision).primary 同一个 app.color.accent，深色跟随不变）
      buttons: [{ text: '知道了', color: $r('app.color.accent') }]
    });
  }

  @Builder
  sourceRow(item: Object) {
    ListItem() {
      Column() {
        Row() {
          Text((item as ExploreSource).name)
            .fontSize(HosType.subtitle1)
            .fontColor(this.textColor())
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text((item as ExploreSource).hasExploreRule ? ((item as ExploreSource).exploreEnabled ? '有发现规则' : '发现已关闭')
            : '无发现规则')
            .fontSize(HosType.caption)
            .fontColor((item as ExploreSource).hasExploreRule && (item as ExploreSource).exploreEnabled ? HosColors.success : KitTheme.scheme(this.kitRevision).outline)
        }
        .width('100%')
        if ((item as ExploreSource).group.length > 0) {
          Text((item as ExploreSource).group)
            .fontSize(HosType.caption)
            .fontColor(this.subColor())
            .width('100%')
            .margin({ top: 2 })
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .alignItems(HorizontalAlign.Start)
      .accessibilityText((item as ExploreSource).name + '，点按进入发现书单或查看发现规则')
      .onClick(() => {
        this.openShow(item as ExploreSource);
      })
    }
  }

  @Builder
  sheetContent() {
    Column() {
      if (this.sheetSource !== null) {
        Text(this.sheetSource.name)
          .fontSize(HosType.subtitle1)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .width('100%')
        Text(this.sheetSource.exploreUrl.trim().length > 0
          ? ('发现规则：' + this.sheetSource.exploreUrl)
          : '这个书源没有配置发现规则（exploreUrl 为空）')
          .fontSize(HosType.body3)
          .fontColor(this.subColor())
          .width('100%')
          .margin({ top: 8 })
          .lineHeight(18)
        Text('这个来源暂时进不了书单：没有配置发现规则（exploreUrl 为空），或「发现」开关已关闭。')
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .width('100%')
          .margin({ top: 8 })
          .lineHeight(16)
        Row() {
          Button('去书源管理')
            .fontSize(HosType.body2)
            .constraintSize({ minHeight: 34 })
            .backgroundColor(HosColors.componentNormal)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
            .accessibilityText('打开书源管理')
            .onClick(() => {
              this.sheetVisible = false;
              this.openSourceManage();
            })
          Button('原因')
            .fontSize(HosType.body2)
            .constraintSize({ minHeight: 34 })
            .margin({ left: 10 })
            .backgroundColor(KitTheme.scheme(this.kitRevision).primary)
            .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
            .accessibilityText('查看不可用原因')
            .onClick(() => {
              this.explainUnavailable();
            })
        }
        .margin({ top: 12 })
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      Row() {
        Text('发现')
          .fontSize(HosType.title2)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .layoutWeight(1)
        Text('书源管理')
          .fontSize(HosType.body2)
          .fontColor(this.subColor())
          .padding({ left: 10, right: 6, top: 6, bottom: 6 })
          .accessibilityText('打开书源管理')
          .onClick(() => {
            this.openSourceManage();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 12, top: 12, bottom: 6 })
      .bindSheet(this.sheetVisible, this.sheetContent(), {
        height: SheetSize.MEDIUM,
        dragBar: true,
        onDisappear: () => {
          this.sheetVisible = false;
        }
      })

      Search({ value: $$this.keyword, placeholder: '按书源名称或分组过滤' })
        .height(38)
        .margin({ left: 12, right: 12, bottom: 6 })
        .onChange((value: string) => {
          this.keyword = value;
          this.applyFilter();
        })

      List() {
        ListItem() {
          Column() {
            Text('在线发现：点来源进书单')
              .fontSize(HosType.body2)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.textColor())
              .width('100%')
            Text('点「有发现规则且已启用发现」的来源会直接进书目列表（真实抓取，命中落搜书缓存）；'
              + '没有规则或发现已关闭的来源只显示规则原文与原因。下面是本机已启用书源的发现规则配置。')
              .fontSize(HosType.body3)
              .fontColor(this.subColor())
              .width('100%')
              .margin({ top: 6 })
              .lineHeight(18)
            Text('已启用书源 ' + this.total.toString() + ' 个，其中带发现规则 ' + this.withRule.toString() + ' 个')
              .fontSize(HosType.caption)
              .fontColor(KitTheme.scheme(this.kitRevision).primary)
              .width('100%')
              .margin({ top: 6 })
          }
          .width('100%')
          .padding(14)
          .margin({ left: 12, right: 12, top: 6, bottom: 10 })
          .backgroundColor(this.surface())
          .borderRadius(HosRadius.card)
          .alignItems(HorizontalAlign.Start)
        }

        if (this.loading) {
          ListItem() {
            Column() {
              LoadingProgress().width(36).height(36)
              Text('正在读取书源…')
                .fontSize(HosType.body2)
                .fontColor(this.subColor())
                .margin({ top: 8 })
            }
            .width('100%')
            .height(200)
            .justifyContent(FlexAlign.Center)
          }
        } else if (this.loadError.length > 0) {
          ListItem() {
            Column() {
              Text('书源读不出来')
                .fontSize(HosType.subtitle1)
                .fontColor(this.textColor())
              Text(this.loadError)
                .fontSize(HosType.body3)
                .fontColor(KitTheme.scheme(this.kitRevision).primary)
                .margin({ top: 8 })
                .textAlign(TextAlign.Center)
            }
            .width('100%')
            .height(200)
            .justifyContent(FlexAlign.Center)
            .padding({ left: 24, right: 24 })
          }
        } else if (this.shown === 0) {
          ListItem() {
            Column() {
              Text(this.total === 0 ? '还没有启用任何书源' : '没有匹配的书源')
                .fontSize(HosType.subtitle1)
                .fontColor(this.textColor())
              Text(this.total === 0 ? '导入书源后，这里会列出每个书源的发现规则配置'
                : '换个关键词试试')
                .fontSize(HosType.body3)
                .fontColor(this.subColor())
                .margin({ top: 8 })
                .textAlign(TextAlign.Center)
              if (this.total === 0) {
                Button('去书源管理')
                  .fontSize(HosType.body2)
                  .constraintSize({ minHeight: 32 })
                  .margin({ top: 12 })
                  .backgroundColor(KitTheme.scheme(this.kitRevision).primary)
                  .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
                  .accessibilityText('打开书源管理')
                  .onClick(() => {
                    this.openSourceManage();
                  })
              }
            }
            .width('100%')
            .height(240)
            .justifyContent(FlexAlign.Center)
            .padding({ left: 24, right: 24 })
          }
        } else {
          LazyForEach(this.source, (item: Object) => {
            this.sourceRow(item)
          }, (item: Object) => 's_' + (item as ExploreSource).url)
        }
        ListItem() {
          Column().height(24)
        }
      }
      .layoutWeight(1)
      .width('100%')
      .backgroundColor(this.surface())
      .scrollBar(BarState.Off)
      .divider({ strokeWidth: 1, color: KitTheme.scheme(this.kitRevision).outlineVariant })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.bg())
  }
}