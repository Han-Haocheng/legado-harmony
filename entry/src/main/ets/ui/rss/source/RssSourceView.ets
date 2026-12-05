/**
 * RSS 源管理页 —— 上游 ui/rss/source/manage/RssSourceScreen.kt（418 行）的 ArkUI 等价物。
 *
 * 交互对齐：返回 / 标题 / 收藏入口 / 导入 JSON；过滤（全部、已启用、未启用、需要登录、未分组、各分组）；
 * 搜索（名称/地址/分组/注释）；行内开关；点击行进入分类页；左滑或长按删除；「新建源」入口。
 * 上游的多选批量（启用/禁用/分组/删除/拖拽排序）与上传到 Web 服务没有搬（依赖 BaseRuleViewModel/
 * UploadRepository 宿主），页面不提供入口，见 RssSourceModel 文件头。
 */
import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { ReadTheme } from '../../../common/Constants';
import { MainNavigator } from '../../main/MainNavigator';
import { RssSourceDebugParam, ROUTE_RSS_SOURCE_DEBUG } from '../../main/MainNavKey';
import { RssSource } from '../../../data/entities/RssSource';
import { RssSourceDao } from '../../../data/dao/RssSourceDao';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import { RssModule } from '../RssModule';
import { RssImportResult, RssSourceModel, RssSourceUiState } from './RssSourceModel';
import { HosColors, HosType } from '../../theme/HosTokens';
import { AppToast } from '../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

const TOP_BAR_HEIGHT: number = 52;
const WARN_COLOR: ResourceColor = HosColors.warning;
const MAX_IMPORT_BYTES: number = 16 * 1024 * 1024;

@Component
export struct RssSourceView {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @Prop theme: number = ReadTheme.LIGHT;
  onBack: () => void = () => {};
  /** 打开分类页（上游点击源 → RssSort） */
  onOpenSource: (sourceUrl: string, sourceName: string) => void = () => {};
  /** 打开编辑页；空串表示新建 */
  onEditSource: (sourceUrl: string) => void = () => {};
  onOpenFavorites: () => void = () => {};

  @State items: RssSource[] = [];
  @State allCount: number = 0;
  @State enabledCount: number = 0;
  @State groups: string[] = [];
  @State filter: string = '';
  @State searchKey: string = '';
  @State isSearch: boolean = false;
  @State loading: boolean = false;
  @State importing: boolean = false;
  @State errorMessage: string = '';
  @State reloadTick: number = 0;

  private model: RssSourceModel | null = null;

  aboutToAppear(): void {
    try {
      const dao: RssSourceDao = RssModule.sources;
      this.model = new RssSourceModel(dao, (state: RssSourceUiState): void => {
        this.items = state.items;
        this.allCount = state.allItems.length;
        let enabled: number = 0;
        for (let i = 0; i < state.allItems.length; i++) {
          if (state.allItems[i].enabled) {
            enabled += 1;
          }
        }
        this.enabledCount = enabled;
        this.groups = state.groups;
        this.searchKey = state.searchKey;
        this.loading = state.loading;
        this.errorMessage = state.errorMessage === null ? '' : state.errorMessage;
        this.reloadTick = this.reloadTick + 1;
      });
      this.refresh();
    } catch (err) {
      this.errorMessage = '数据库未就绪：' + (err as Error).message;
    }
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }


  private async refresh(): Promise<void> {
    const model: RssSourceModel | null = this.model;
    if (model === null) {
      return;
    }
    await model.refresh();
  }

  private nameText(source: RssSource): string {
    return source.sourceName.length > 0 ? source.sourceName : source.sourceUrl;
  }

  private groupText(source: RssSource): string {
    const group: string | null = source.sourceGroup;
    return group === null || group.trim().length === 0 ? '未分组' : group;
  }

  private typeText(type: number): string {
    if (type === 1) return '图片';
    if (type === 2) return '视频';
    return '网页';
  }

  private filtered(): RssSource[] {
    return this.items;
  }

  private setFilter(filter: string): void {
    this.filter = filter;
    const model: RssSourceModel | null = this.model;
    if (model !== null) {
      model.setFilter(filter);
    }
  }

  private async toggle(source: RssSource, isOn: boolean): Promise<void> {
    const model: RssSourceModel | null = this.model;
    if (model !== null) {
      await model.toggleEnabled(source, isOn);
    }
  }

  private confirmDelete(source: RssSource): void {
    const params: AlertDialogParamWithButtons = {
      title: '删除订阅源',
      message: '确定删除「' + this.nameText(source) + '」吗？删除后无法恢复。',
      autoCancel: true,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除',
        fontColor: WARN_COLOR,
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
      AppToast.show('已删除');
    }
  }

  /** 选 .json → 读文本 → 逐条 upsert（与书源导入同一套文件选择/读取写法） */
  private async importFromJson(): Promise<void> {
    if (this.importing) {
      return;
    }
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      AppToast.show('未获取到应用上下文');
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
        return;
      }
      const text: string = await this.readText(uris[0]);
      if (text.trim().length === 0) {
        AppToast.show('文件内容为空');
        return;
      }
      const model: RssSourceModel | null = this.model;
      if (model === null) {
        return;
      }
      const result: RssImportResult = await model.importFromText(text);
      AppToast.show('新增 ' + result.inserted.toString() + ' / 更新 ' + result.updated.toString()
        + ' / 失败 ' + result.failed.toString());
    } catch (err) {
      AppToast.show('导入失败：' + (err as Error).message);
    } finally {
      this.importing = false;
    }
  }

  private async readText(uri: string): Promise<string> {
    const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
    try {
      const size: number = await fileIo.stat(file.fd).then((stat) => stat.size);
      if (size <= 0 || size > MAX_IMPORT_BYTES) {
        throw new Error('文件大小异常：' + size.toString());
      }
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      const read: number = await fileIo.read(file.fd, buffer, { offset: 0, length: size });
      const bytes: Uint8Array = new Uint8Array(buffer.slice(0, read));
      return util.TextDecoder.create('utf-8').decodeToString(bytes);
    } finally {
      await fileIo.close(file);
    }
  }

  @Builder
  topBar() {
    Row() {
      Text('返回')
        .width(52)
        .textAlign(TextAlign.Center)
        .fontSize(HosType.subtitle1)
        .fontColor(this.colors().accent)
        .padding({ top: 10, bottom: 10 })
        .accessibilityText('返回')
        .onClick(() => {
          this.onBack();
        })
      Text('订阅源')
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .fontSize(HosType.title4)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
        .maxLines(1)
        .accessibilityText('订阅源管理')
      Row({ space: KitTheme.spacing.xs }) {
        Text('调试')
          .fontSize(HosType.body2)
          .fontColor(this.colors().accent)
          // 就近取档：6 → KitTheme.spacing.xs(4)（与相邻按钮的 6 只差 2vp，不新增字面量）
          .padding(KitTheme.spacing.xs)
          .accessibilityText('打开 RSS 源调试')
          .onClick(() => {
            const param: RssSourceDebugParam = new RssSourceDebugParam();
            param.sourceUrl = this.items.length > 0 ? this.items[0].sourceUrl : '';
            MainNavigator.navigateToRoute(ROUTE_RSS_SOURCE_DEBUG, param);
          })
        Text('收藏')
          .fontSize(HosType.body2)
          .fontColor(this.colors().accent)
          .padding(6)
          .accessibilityText('打开 RSS 收藏')
          .onClick(() => {
            this.onOpenFavorites();
          })
        Text(this.importing ? '导入中' : '导入')
          .fontSize(HosType.body2)
          .fontColor(this.importing ? this.colors().subText : this.colors().accent)
          .padding(6)
          .accessibilityText(this.importing ? '正在导入' : '导入 RSS 源 JSON')
          .onClick(() => {
            this.importFromJson();
          })
        Text('新建')
          .fontSize(HosType.body2)
          .fontColor(this.colors().accent)
          .padding(6)
          .accessibilityText('新建订阅源')
          .onClick(() => {
            this.onEditSource('');
          })
      }
      .width(196)
      .justifyContent(FlexAlign.End)
    }
    .width('100%')
    .height(TOP_BAR_HEIGHT)
    .padding({ left: 10, right: 8 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  filterChip(value: string, label: string) {
    Text(label)
      .fontSize(HosType.body3)
      .fontColor(this.filter === value ? KitTheme.scheme(this.kitRevision).onPrimary : this.colors().text)
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .borderRadius(13)
      .backgroundColor(this.filter === value ? this.colors().accent : this.colors().background)
      .accessibilityText(label + (this.filter === value ? '，已选中' : '，未选中'))
      .onClick(() => {
        this.setFilter(value);
      })
  }

  @Builder
  filterBar() {
    Scroll() {
      Row({ space: KitTheme.spacing.sm }) {
        this.filterChip('', '全部')
        this.filterChip('@enabled', '已启用')
        this.filterChip('@disabled', '未启用')
        this.filterChip('@login', '需登录')
        this.filterChip('@noGroup', '未分组')
        ForEach(this.groups, (group: string) => {
          this.filterChip('group:' + group, group)
        }, (group: string) => 'g:' + group)
      }
      .padding({ left: 16, right: 16, top: 6, bottom: 6 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .backgroundColor(this.colors().surface)
  }

  @Builder
  sourceRow(source: RssSource) {
    Row() {
      Column() {
        Text(this.nameText(source))
          .width('100%')
          .fontSize(HosType.subtitle1)
          .fontWeight(FontWeight.Medium)
          .fontColor(source.enabled ? this.colors().text : this.colors().subText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: KitTheme.spacing.sm }) {
          Text(this.groupText(source))
            .fontSize(HosType.body3)
            .fontColor(this.colors().subText)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.typeText(source.type))
            .fontSize(HosType.caption)
            .fontColor(this.colors().accent)
            .backgroundColor(KitTheme.scheme(this.kitRevision).secondaryContainer)
            .borderRadius(KitTheme.radius.md)
            .padding({ left: 5, right: 5, top: 1, bottom: 1 })
        }
        .width('100%')
        .margin({ top: 4 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text('编辑')
        .fontSize(HosType.body3)
        .fontColor(this.colors().accent)
        .padding({ left: 8, right: 8, top: 8, bottom: 8 })
        .accessibilityText('编辑订阅源 ' + this.nameText(source))
        .onClick(() => {
          this.onEditSource(source.sourceUrl);
        })
      Toggle({ type: ToggleType.Switch, isOn: source.enabled })
        .selectedColor(this.colors().accent)
        .margin({ left: 6 })
        .accessibilityText((source.enabled ? '停用订阅源 ' : '启用订阅源 ') + this.nameText(source))
        .onChange((isOn: boolean) => {
          this.toggle(source, isOn);
        })
    }
    .width('100%')
    .padding({ left: 14, right: 10, top: 12, bottom: 12 })
    .backgroundColor(this.colors().surface)
    .borderRadius(KitTheme.radius.md)
    .accessibilityText(this.nameText(source) + '，' + this.groupText(source) + '，'
      + (source.enabled ? '已启用' : '未启用'))
    .onClick(() => {
      this.onOpenSource(source.sourceUrl, source.sourceName);
    })
    .gesture(
      LongPressGesture().onAction(() => {
        this.confirmDelete(source);
      })
    )
  }

  @Builder
  deleteSwipe(source: RssSource) {
    Text('删除')
      .width(72)
      .height('100%')
      .fontSize(HosType.body2)
      .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
      .textAlign(TextAlign.Center)
      .backgroundColor(WARN_COLOR)
      .borderRadius(KitTheme.radius.md)
      .accessibilityText('删除订阅源 ' + this.nameText(source))
      .onClick(() => {
        this.confirmDelete(source);
      })
  }

  @Builder
  emptyState() {
    Column() {
      Text(this.errorMessage.length > 0 ? this.errorMessage
        : (this.allCount === 0 ? '还没有订阅源，点右上角「新建」或「导入」' : '没有匹配的订阅源'))
        .fontSize(HosType.body2)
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
      if (this.isSearch) {
        Row({ space: KitTheme.spacing.sm }) {
          TextInput({ placeholder: '搜索名称/地址/分组/注释', text: this.searchKey })
            .layoutWeight(1)
            .constraintSize({ minHeight: 36 })
            .fontSize(HosType.body2)
            .backgroundColor(this.colors().background)
            .onChange((value: string) => {
              const model: RssSourceModel | null = this.model;
              if (model !== null) {
                model.setSearch(value);
              }
            })
          Text('关闭')
            .fontSize(HosType.body2)
            .fontColor(this.colors().accent)
            .onClick(() => {
              this.isSearch = false;
              const model: RssSourceModel | null = this.model;
              if (model !== null) {
                model.setSearch('');
              }
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 6, bottom: 4 })
        .backgroundColor(this.colors().surface)
      } else {
        this.filterBar()
      }

      if (this.loading && this.items.length === 0) {
        Column() {
          LoadingProgress().width(36).height(36).color(this.colors().accent)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.items.length === 0) {
        this.emptyState()
      } else {
        List() {
          ForEach(this.filtered(), (source: RssSource) => {
            ListItem() {
              this.sourceRow(source)
            }
            .margin({ bottom: 8 })
            .swipeAction({ end: this.deleteSwipe(source) })
          }, (source: RssSource) => source.sourceUrl + '|' + source.enabled.toString() + '|'
            + this.reloadTick.toString() + '|' + this.nameText(source) + '|' + this.groupText(source))
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16, top: 4 })
        .scrollBar(BarState.Off)
      }

      Row({ space: KitTheme.spacing.md }) {
        Text('共 ' + this.allCount.toString() + ' 个，启用 ' + this.enabledCount.toString() + ' 个')
          .fontSize(HosType.body3)
          .fontColor(this.colors().subText)
          .layoutWeight(1)
          .accessibilityText('共有 ' + this.allCount.toString() + ' 个订阅源，其中 '
            + this.enabledCount.toString() + ' 个已启用')
        Text(this.isSearch ? '搜索中' : '搜索')
          .fontSize(HosType.body3)
          .fontColor(this.colors().accent)
          .padding(6)
          .accessibilityText(this.isSearch ? '搜索已开启' : '打开搜索')
          .onClick(() => {
            this.isSearch = !this.isSearch;
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 14 })
      .backgroundColor(this.colors().surface)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
  }
}