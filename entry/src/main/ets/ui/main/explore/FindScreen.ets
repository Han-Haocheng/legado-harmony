import { HdsListItemCard, SuffixText } from '@kit.UIDesignKit';
import { ReadTheme } from '../../../common/Constants';
import { AppModule } from '../../../di/AppModule';
import { BookSource } from '../../../data/entities/BookSource';
import { MainNavigator } from '../MainNavigator';
import { BookSourceManageParam, ExploreShowParam, ROUTE_BOOK_SOURCE_MANAGE, ROUTE_EXPLORE_SHOW } from '../MainNavKey';
import { Logger } from '../../../utils/AppLog';
import { ListDataSource } from '../routes/ListDataSource';
import { HosColors, HosType, HosSpacing, HosSizes } from '../../theme/HosTokens';
import { ShellFeedback } from '../../shell/ShellFeedback';
import { ShellMenuController } from '../../shell/ShellMenuController';

/**
 * 发现页签屏（issue #172 UI 重设计 W2 批 B，规格 v1 §4.6「发现 / 订阅 / 搜索」）。
 *
 * 与旧屏（ExploreRouteScreen，本 PR 删除）的结构差异——按「口径强化」从 HDS 规格 IA 重新生长：
 *   - 顶栏不再页内自绘：标题与「书源管理」动作上收 HdsNavigation.titleBar
 *     （MainShell.publishShellState 广播，见 ShellMenuController.FIND_MENU_KEYS），
 *     页内不再出现任何标题行/动作行（去「页面叠页面」）。
 *   - 全局搜索入口：规格 §4.6 指定 ArkUI Search 组件作为语境化搜索入口
 *     （页签内搜索书源；全局搜书走书架既有 ROUTE_SEARCH 入口，不在本屏重复）。
 *   - 列表行卡：HdsListItemCard（primary=书源名，secondary=分组，suffix 文本=发现可用性），
 *     HDS 原生组件；无对应物的过滤搜索框仍按规格用 ArkUI Search。
 *   - 数据面零改动：来源列表 = AppModule.bookSources.getAllEnabled()，
 *     可用来源进 ROUTE_EXPLORE_SHOW，不可用来源弹规则说明（不摆假内容）。
 *
 * 令牌：HosTokens 过渡层（用户裁决 4，W1 口径）；HDS 组件样式用内置默认。
 */

/** 说明弹层（不可进书单的来源）。上游 ExploreScreen 的 ModalBottomSheet 等价物，本屏唯一 sheet。 */
const SHEET_NONE: number = 0;
const SHEET_RULE: number = 1;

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
    const group: string | null | undefined = source.bookSourceGroup;
    item.group = group === null || group === undefined ? '' : group;
    const exploreUrl: string | null | undefined = source.exploreUrl;
    item.exploreUrl = exploreUrl === null || exploreUrl === undefined ? '' : exploreUrl;
    item.hasExploreRule = item.exploreUrl.trim().length > 0;
    item.exploreEnabled = source.enabledExplore === true;
    return item;
  }
}

@Component
export struct FindScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  /** 备份恢复写入书源后要求本屏重读库的信号（MainNavigator.requestSourcesRefresh 递增，issue #190） */
  @StorageProp('sourcesRefreshTick') @Watch('onSourcesRefreshTick') refreshTick: number = 0;
  @State loading: boolean = true;
  @State loadError: string = '';
  @State keyword: string = '';
  @State total: number = 0;
  @State withRule: number = 0;
  @State shown: number = 0;
  @State sheetMode: number = SHEET_NONE;
  @State sheetSource: ExploreSource | null = null;

  private all: ExploreSource[] = [];
  private source: ListDataSource = new ListDataSource([]);

  aboutToAppear(): void {
    this.loadAll();
    ShellMenuController.setFindHandler((menuKey: string): void => {
      this.runMenuKey(menuKey);
    });
  }

  aboutToDisappear(): void {
    ShellMenuController.clearFindHandler();
  }

  /** 备份恢复/书源导入后重读库（等价上游 FlowEventBus 书源刷新事件，issue #190） */
  onSourcesRefreshTick(propName: string): void {
    this.loadAll();
  }

  private textColor(): ResourceColor {
    return HosColors.textPrimary;
  }

  private subColor(): ResourceColor {
    return HosColors.textSecondary;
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
      Logger.error('FindScreen.load failed: ' + message);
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

  /** 点来源：可用来源进书单（上游 ExploreScreen 行为）；不可用来源弹规则说明。 */
  private openShow(item: ExploreSource): void {
    if (!item.hasExploreRule || !item.exploreEnabled) {
      this.sheetSource = item;
      this.sheetMode = SHEET_RULE;
      return;
    }
    const param: ExploreShowParam = new ExploreShowParam();
    param.bookSourceUrl = item.url;
    MainNavigator.navigateToRoute(ROUTE_EXPLORE_SHOW, param);
  }

  private explainUnavailable(): void {
    this.sheetMode = SHEET_NONE;
    ShellFeedback.show(this.getUIContext(),
      '这个来源进不了书单：没配发现规则（exploreUrl 为空），或「发现」开关已关闭');
  }

  /** 标题栏菜单键 → 页内动作（菜单内容见 ShellMenuController.FIND_MENU_KEYS） */
  runMenuKey(menuKey: string): void {
    if (menuKey === 'open_explore_source_manage') {
      this.openSourceManage();
    }
  }

  @Builder
  sourceCard(item: Object) {
    ListItem() {
      HdsListItemCard({
        textItem: {
          primaryText: { text: (item as ExploreSource).name },
          secondaryText: (item as ExploreSource).group.length > 0
            ? { text: (item as ExploreSource).group }
            : { text: ' ' }
        },
        suffixItem: new SuffixText({
          text: (item as ExploreSource).hasExploreRule
            ? ((item as ExploreSource).exploreEnabled ? '有发现规则' : '发现已关闭') : '无发现规则'
        }),
        onClick: () => {
          this.openShow(item as ExploreSource);
        },
        accessibilityOptions: {
          accessibilityText: (item as ExploreSource).name + '，点按进入发现书单或查看发现规则'
        }
      })
    }
    .margin({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.xs })
  }

  @Builder
  emptyState() {
    ListItem() {
      Column() {
        Text(this.total === 0 ? '还没有启用任何书源' : '没有匹配的书源')
          .fontSize(HosType.subtitle1)
          .fontColor(this.textColor())
        Text(this.total === 0 ? '从顶栏菜单打开书源管理，导入书源后这里会列出每个书源的发现规则'
          : '换个关键词试试')
          .fontSize(HosType.body3)
          .fontColor(this.subColor())
          .margin({ top: HosSpacing.sm })
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .padding(HosSpacing.xl)
      .alignItems(HorizontalAlign.Start)
    }
  }

  build() {
    Column() {
      Search({ value: $$this.keyword, placeholder: '按书源名称或分组过滤' })
        .height(HosSizes.mediumButton)
        .margin({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.xs, bottom: HosSpacing.xs })
        .onChange((value: string) => {
          this.keyword = value;
          this.applyFilter();
        })

      if (this.loading) {
        Column() {
          LoadingProgress()
            .width(HosSizes.icon + HosSpacing.lg)
            .height(HosSizes.icon + HosSpacing.lg)
          Text('正在读取书源…')
            .fontSize(HosType.body2)
            .fontColor(this.subColor())
            .margin({ top: HosSpacing.sm })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.loadError.length > 0) {
        Column() {
          Text('书源读不出来')
            .fontSize(HosType.subtitle1)
            .fontColor(this.textColor())
          Text(this.loadError)
            .fontSize(HosType.body3)
            .fontColor(HosColors.warning)
            .margin({ top: HosSpacing.sm })
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding({ left: HosSpacing.xl, right: HosSpacing.xl })
      } else {
        Text('已启用书源 ' + this.total.toString() + ' 个，其中带发现规则 ' + this.withRule.toString()
          + ' 个 · 当前显示 ' + this.shown.toString() + ' 个')
          .fontSize(HosType.caption)
          .fontColor(this.subColor())
          .width('100%')
          .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.xs })

        List() {
          if (this.shown === 0) {
            this.emptyState()
          } else {
            LazyForEach(this.source, (item: Object) => {
              this.sourceCard(item)
            }, (item: Object) => 's_' + (item as ExploreSource).url)
          }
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
    .backgroundColor(HosColors.background)
    .bindSheet(this.sheetMode === SHEET_RULE, this.ruleSheet(), {
      height: SheetSize.MEDIUM,
      dragBar: true,
      onDisappear: () => {
        this.sheetMode = SHEET_NONE;
      }
    })
  }

  @Builder
  ruleSheet() {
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
          .margin({ top: HosSpacing.sm })
        Row() {
          Button('去书源管理')
            .fontSize(HosType.body2)
            .constraintSize({ minHeight: HosSizes.smallButton })
            .backgroundColor(HosColors.componentNormal)
            .fontColor(HosColors.textPrimary)
            .onClick(() => {
              this.sheetMode = SHEET_NONE;
              this.openSourceManage();
            })
          Button('为什么进不了')
            .fontSize(HosType.body2)
            .constraintSize({ minHeight: HosSizes.smallButton })
            .margin({ left: HosSpacing.md })
            .backgroundColor(HosColors.emphasize)
            .fontColor(HosColors.onEmphasize)
            .onClick(() => {
              this.explainUnavailable();
            })
        }
        .margin({ top: HosSpacing.lg })
      }
    }
    .width('100%')
    .padding({ left: HosSpacing.xl, right: HosSpacing.xl, top: HosSpacing.lg, bottom: HosSpacing.xxl })
    .alignItems(HorizontalAlign.Start)
  }
}

/**
 * ===== 预览段（issue #172 用户令：每屏附 @Preview 静态预览入口）=====
 * 产品代码分节线：以下预览不依赖 AppModule 运行时（mock 数据直填），
 * 构建不受影响（@Preview 仅 DevEco 预览器消费）。
 * 口径：@Preview 装饰自定义组件（OpenViking 权威库 ts-universal-component-previewer：
 * title 仅英文数字；width/height px）。
 */
class PreviewFindRowHolder {
  rows: Object[] = FindScreenPreview.rows();
}

class FindScreenPreview {
  static row(name: string, group: string, ok: boolean): ExploreSource {
    const item: ExploreSource = new ExploreSource();
    item.url = 'preview://' + name;
    item.name = name;
    item.group = group;
    item.hasExploreRule = ok;
    item.exploreEnabled = ok;
    item.exploreUrl = ok ? 'https://example.com/explore' : '';
    return item;
  }

  static rows(): Object[] {
    return [
      FindScreenPreview.row('笔趣阁', '网络小说', true),
      FindScreenPreview.row('纵横中文', '网络小说', true),
      FindScreenPreview.row('示例登录源', '需要登录', false)
    ];
  }
}

@Component
struct FindScreenPreviewRow {
  private holder: PreviewFindRowHolder = new PreviewFindRowHolder();

  build() {
    Column() {
      ForEach(this.holder.rows, (item: Object) => {
        Row() {
          Column() {
            Text((item as ExploreSource).name)
              .fontSize(HosType.subtitle1)
              .fontColor(HosColors.textPrimary)
            Text((item as ExploreSource).group)
              .fontSize(HosType.body3)
              .fontColor(HosColors.textSecondary)
              .margin({ top: HosSpacing.xs })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Text((item as ExploreSource).hasExploreRule ? '有发现规则' : '无发现规则')
            .fontSize(HosType.caption)
            .fontColor(HosColors.textSecondary)
        }
        .width('100%')
        .padding(HosSpacing.lg)
      }, (item: Object) => (item as ExploreSource).url)
    }
    .backgroundColor(HosColors.background)
  }
}

@Preview({ title: 'FindScreenRows', width: 720, height: 1280, deviceType: 'Phone' })
@Component
struct PreviewFindScreen {
  private holder: PreviewFindRowHolder = new PreviewFindRowHolder();

  build() {
    Column() {
      Text('发现')
        .fontSize(HosType.title2)
        .fontColor(HosColors.textPrimary)
        .width('100%')
        .padding(HosSpacing.lg)
      Search({ placeholder: '按书源名称或分组过滤' })
        .height(HosSizes.mediumButton)
        .margin({ left: HosSpacing.md, right: HosSpacing.md })
      List() {
        ForEach(this.holder.rows, (item: Object) => {
          ListItem() {
            Row() {
              Column() {
                Text((item as ExploreSource).name)
                  .fontSize(HosType.subtitle1)
                  .fontColor(HosColors.textPrimary)
                Text((item as ExploreSource).group)
                  .fontSize(HosType.body3)
                  .fontColor(HosColors.textSecondary)
                  .margin({ top: HosSpacing.xs })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Text((item as ExploreSource).hasExploreRule ? '有发现规则' : '无发现规则')
                .fontSize(HosType.caption)
                .fontColor(HosColors.textSecondary)
            }
            .width('100%')
            .padding(HosSpacing.lg)
          }
        }, (item: Object) => (item as ExploreSource).url)
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.background)
  }
}
