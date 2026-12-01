/**
 * RSS 收藏页 —— 上游 ui/rss/favorites/RssFavoritesScreen.kt（274 行）的 ArkUI 等价物。
 *
 * 与上游一致的交互：返回、搜索切换/输入、分组下拉（全部分组 / 各组 / 删除分组 / 删除全部）、
 * 长按进入多选、多选后全选/反选/清空、批量删除、批量加入/移出分组，单条菜单里改分组/删除，右侧「打开」。
 *
 * 平台映射：
 *  - Compose RuleListScaffold/SelectionItemCard → 本文件的 topBar + 列表行；
 *  - TextListInputDialog → 输入弹窗（分组名）；
 *  - SourceIcon（封面）→ Image（https 直链；失败显示占位色块）。
 * 收藏 DAO 尚未落地时（RssModule.stars === null）页面显示明确提示，不假装成功。
 */
import { ReadTheme } from '../../../common/Constants';
import { RssStar } from '../../../data/entities/RssStar';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import { RssModule } from '../RssModule';
import { RssFavoritesModel, RssFavoritesUiState } from './RssFavoritesModel';
import { HosColors, HosType, HosRadius, HosSpacing } from '../../theme/HosTokens';

const TOP_BAR_HEIGHT: number = 52;
const WARN_COLOR: ResourceColor = HosColors.warning;

@Component
export struct RssFavoritesView {
  @Prop theme: number = ReadTheme.LIGHT;
  onBack: () => void = () => {};
  /** 打开阅读页：上游 onOpenRead(title, origin, link, null) */
  onOpenRead: (title: string, origin: string, link: string) => void = () => {};

  @State items: RssStar[] = [];
  @State selectedIds: string[] = [];
  @State groups: string[] = [];
  @State currentGroup: string = '';
  @State searchKey: string = '';
  @State isSearch: boolean = false;
  @State loading: boolean = false;
  @State starsReady: boolean = false;
  @State dialogTitle: string = '';
  @State dialogHint: string = '';
  @State dialogText: string = '';
  @State dialogMode: number = 0;
  @State dialogTarget: RssStar | null = null;
  @State reloadTick: number = 0;

  private model: RssFavoritesModel | null = null;

  aboutToAppear(): void {
    try {
      RssModule.ensure();
    } catch (err) {
      this.toast('数据库未就绪：' + (err as Error).message);
    }
    const store = RssModule.stars;
    this.starsReady = store !== null;
    this.model = new RssFavoritesModel(store, (state: RssFavoritesUiState): void => {
      this.items = state.items;
      this.groups = state.groups;
      this.currentGroup = state.currentGroup;
      this.searchKey = state.searchKey;
      this.isSearch = state.isSearch;
      this.loading = state.isLoading;
      const ids: string[] = [];
      state.selectedIds.forEach((id: string) => {
        ids.push(id);
      });
      this.selectedIds = ids;
      this.reloadTick = this.reloadTick + 1;
    });
    this.refresh();
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private async refresh(): Promise<void> {
    const model: RssFavoritesModel | null = this.model;
    if (model === null) {
      return;
    }
    await model.refresh();
  }

  private has(id: string): boolean {
    return this.selectedIds.indexOf(id) >= 0;
  }

  private selectionMode(): boolean {
    return this.selectedIds.length > 0;
  }

  private toggleSelect(star: RssStar): void {
    const model: RssFavoritesModel | null = this.model;
    if (model !== null) {
      model.toggleSelection(star);
    }
  }

  private showDialog(mode: number, target: RssStar | null): void {
    this.dialogMode = mode;
    this.dialogTarget = target;
    this.dialogText = target === null ? '' : target.group;
    if (mode === 1) {
      this.dialogTitle = '加入分组';
      this.dialogHint = '输入分组名';
    } else if (mode === 2) {
      this.dialogTitle = '移出分组';
      this.dialogHint = '输入分组名';
    } else {
      this.dialogTitle = '修改分组';
      this.dialogHint = '输入分组名';
    }
    this.dialogVisible = true;
  }

  @State dialogVisible: boolean = false;

  private async confirmDialog(): Promise<void> {
    const model: RssFavoritesModel | null = this.model;
    const text: string = this.dialogText.trim();
    this.dialogVisible = false;
    if (model === null || text.length === 0) {
      return;
    }
    if (this.dialogMode === 1) {
      await model.addSelectedToGroup(text);
    } else if (this.dialogMode === 2) {
      await model.removeSelectedFromGroup(text);
    } else {
      const target: RssStar | null = this.dialogTarget;
      if (target !== null) {
        await model.updateGroup(target, text);
      }
    }
  }

  private confirmDeleteStar(star: RssStar): void {
    const params: AlertDialogParamWithButtons = {
      title: '删除收藏',
      message: '确定删除「' + star.title + '」吗？',
      autoCancel: true,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除',
        fontColor: WARN_COLOR,
        action: () => {
          this.deleteStar(star);
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  private async deleteStar(star: RssStar): Promise<void> {
    const model: RssFavoritesModel | null = this.model;
    if (model !== null) {
      await model.deleteStar(star);
    }
  }

  private confirmDeleteAll(): void {
    const params: AlertDialogParamWithButtons = {
      title: '删除全部收藏',
      message: '确定删除全部收藏吗？该操作不可恢复。',
      autoCancel: true,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除',
        fontColor: WARN_COLOR,
        action: () => {
          const model: RssFavoritesModel | null = this.model;
          if (model !== null) {
            model.deleteAll();
          }
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  @Builder
  topBar() {
    Row() {
      Text('返回')
        .width(56)
        .textAlign(TextAlign.Center)
        .fontSize(HosType.subtitle1)
        .fontColor(this.colors().accent)
        .padding({ top: 10, bottom: 10 })
        .accessibilityText('返回')
        .onClick(() => {
          this.onBack();
        })
      Text('收藏')
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .fontSize(HosType.title4)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
        .maxLines(1)
        .accessibilityText('RSS 收藏')
      Row({ space: HosSpacing.xs }) {
        Text(this.isSearch ? '关闭' : '搜索')
          .fontSize(HosType.body2)
          .fontColor(this.colors().accent)
          .padding(8)
          .accessibilityText(this.isSearch ? '关闭搜索' : '搜索收藏')
          .onClick(() => {
            const model: RssFavoritesModel | null = this.model;
            if (model !== null) {
              model.toggleSearch(!this.isSearch);
            }
          })
        Text('分组')
          .fontSize(HosType.body2)
          .fontColor(this.colors().accent)
          .padding(8)
          .accessibilityText('分组菜单')
          .bindMenu(this.groupMenu())
      }
      .width(120)
      .justifyContent(FlexAlign.End)
    }
    .width('100%')
    .height(TOP_BAR_HEIGHT)
    .padding({ left: 12, right: 12 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  groupMenu() {
    Menu() {
      MenuItem({ content: '全部' })
        .onClick(() => {
          const model: RssFavoritesModel | null = this.model;
          if (model !== null) {
            model.changeGroup('');
          }
        })
      ForEach(this.groups, (group: string) => {
        MenuItem({ content: group })
          .onClick(() => {
            const model: RssFavoritesModel | null = this.model;
            if (model !== null) {
              model.changeGroup(group);
            }
          })
      }, (group: string) => group)
      MenuItem({ content: '删除当前分组' })
        .onClick(() => {
          const model: RssFavoritesModel | null = this.model;
          if (model !== null && this.currentGroup.length > 0) {
            model.deleteGroup(this.currentGroup);
          }
        })
      MenuItem({ content: '删除全部收藏' })
        .onClick(() => {
          this.confirmDeleteAll();
        })
    }
  }

  @Builder
  searchBar() {
    Row({ space: HosSpacing.sm }) {
      TextInput({ placeholder: '搜索标题', text: this.searchKey })
        .layoutWeight(1)
        .constraintSize({ minHeight: 36 })
        .fontSize(HosType.body2)
        .backgroundColor(this.colors().background)
        .onChange((value: string) => {
          const model: RssFavoritesModel | null = this.model;
          if (model !== null) {
            model.search(value);
          }
        })
      Text('清空')
        .fontSize(HosType.body2)
        .fontColor(this.colors().accent)
        .onClick(() => {
          const model: RssFavoritesModel | null = this.model;
          if (model !== null) {
            model.search('');
          }
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 4 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  selectionBar() {
    Row({ space: HosSpacing.md }) {
      Text('已选 ' + this.selectedIds.length.toString() + ' 项')
        .fontSize(HosType.body2)
        .fontColor(this.colors().subText)
        .layoutWeight(1)
      Text('全选')
        .fontSize(HosType.body2)
        .fontColor(this.colors().accent)
        .onClick(() => {
          const model: RssFavoritesModel | null = this.model;
          if (model !== null) {
            model.selectAll();
          }
        })
      Text('反选')
        .fontSize(HosType.body2)
        .fontColor(this.colors().accent)
        .onClick(() => {
          const model: RssFavoritesModel | null = this.model;
          if (model !== null) {
            model.invertSelection();
          }
        })
      Text('加入分组')
        .fontSize(HosType.body2)
        .fontColor(this.colors().accent)
        .onClick(() => {
          this.showDialog(1, null);
        })
      Text('移出分组')
        .fontSize(HosType.body2)
        .fontColor(this.colors().accent)
        .onClick(() => {
          this.showDialog(2, null);
        })
      Text('删除')
        .fontSize(HosType.body2)
        .fontColor(WARN_COLOR)
        .onClick(() => {
          const model: RssFavoritesModel | null = this.model;
          if (model !== null) {
            model.deleteSelected();
          }
        })
      Text('取消')
        .fontSize(HosType.body2)
        .fontColor(this.colors().subText)
        .onClick(() => {
          const model: RssFavoritesModel | null = this.model;
          if (model !== null) {
            model.clearSelection();
          }
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 6, bottom: 6 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  starRow(star: RssStar) {
    Row() {
      if (this.selectionMode()) {
        Text(this.has(RssFavoritesModel.itemId(star)) ? '☑' : '☐')
          .fontSize(HosType.title4)
          .fontColor(this.colors().accent)
          .padding({ right: 10 })
      }
      if (star.image !== null && star.image.length > 0) {
        Image(star.image)
          .width(54)
          .height(54)
          .borderRadius(HosRadius.grid)
          .objectFit(ImageFit.Cover)
          .margin({ right: 10 })
      }
      Column() {
        Text(star.title)
          .width('100%')
          .fontSize(HosType.subtitle1)
          .fontColor(this.colors().text)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text((star.group.length > 0 ? star.group + '  ' : '') + (star.pubDate ?? ''))
          .width('100%')
          .fontSize(HosType.body3)
          .fontColor(this.colors().subText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 4 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text('打开')
        .fontSize(HosType.body3)
        .fontColor(this.colors().accent)
        .padding(8)
        .accessibilityText('打开收藏 ' + star.title)
        .onClick(() => {
          this.onOpenRead(star.title, star.origin, star.link);
        })
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.grid)
    .accessibilityText(star.title)
    .gesture(
      LongPressGesture().onAction(() => {
        this.toggleSelect(star);
      })
    )
    .bindContextMenu(this.starContextMenu(star), ResponseType.LongPress)
  }

  @Builder
  starContextMenu(star: RssStar) {
    Menu() {
      MenuItem({ content: '修改分组' })
        .onClick(() => {
          this.showDialog(3, star);
        })
      MenuItem({ content: '删除' })
        .onClick(() => {
          this.confirmDeleteStar(star);
        })
    }
  }

  @Builder
  emptyState() {
    Column() {
      Text(this.starsReady ? '还没有收藏' : '收藏数据层未装配（等待 data/dao/RssStarDao）')
        .fontSize(HosType.body2)
        .fontColor(this.colors().subText)
        .textAlign(TextAlign.Center)
        .padding(24)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  dialog() {
    Column() {
      Text(this.dialogTitle)
        .fontSize(HosType.subtitle1)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
      TextInput({ placeholder: this.dialogHint, text: this.dialogText })
        .width('100%')
        .constraintSize({ minHeight: 38 })
        .fontSize(HosType.body2)
        .margin({ top: 10 })
        .onChange((value: string) => {
          this.dialogText = value;
        })
      Row({ space: 16 }) {
        Text('取消')
          .fontSize(HosType.body2)
          .fontColor(this.colors().subText)
          .onClick(() => {
            this.dialogVisible = false;
          })
        Text('确定')
          .fontSize(HosType.body2)
          .fontColor(this.colors().accent)
          .onClick(() => {
            this.confirmDialog();
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .margin({ top: 12 })
    }
    .width('80%')
    .padding(16)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
  }

  build() {
    Stack() {
      Column() {
        this.topBar()
        if (this.isSearch) {
          this.searchBar()
        }
        if (this.selectionMode()) {
          this.selectionBar()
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
            ForEach(this.items, (star: RssStar) => {
              ListItem() {
                this.starRow(star)
              }
              .margin({ bottom: 8 })
            }, (star: RssStar) => RssFavoritesModel.itemId(star) + '|' + this.reloadTick.toString())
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

      if (this.dialogVisible) {
        Column() {
          this.dialog()
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(HosColors.maskLight)
      }
    }
    .width('100%')
    .height('100%')
  }
}
