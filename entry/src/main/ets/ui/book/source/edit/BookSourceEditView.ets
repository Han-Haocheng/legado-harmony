/**
 * 书源编辑页 —— 上游 ui/book/source/edit/BookSourceEditScreen.kt（415 行）+ BookSourceEditRoute.kt（83 行）
 * 的 ArkUI 等价物，规格见 harmony/docs/UI-SPEC-BOOKSOURCE.md §5。
 *
 * 结构照搬上游：
 *  - 顶栏：返回 / 标题「编辑书源」/ 调试（占位）/ 更多菜单；
 *  - Tab 行：基本信息、搜索、发现、详情、目录、正文（6 个，没有「首页」）；Swiper 支持左右滑动，
 *    与 Tab 行双向同步（上游 HorizontalPager）；
 *  - 每 Tab 是一列「只读字段卡片」，点击弹出多行编辑弹层；
 *  - 基本信息 Tab 顶部是选项卡片：类型（文本/音频/图片/文件/视频）、启用、发现、自动保存 Cookie、
 *    事件监听、自定义按钮；
 *  - FAB「保存」：URL/名称非空 → 写库；改 URL 时先写新行再删旧行；
 *  - 返回：脏状态先弹「退出且不保存？」。
 *
 * 占位（规格 §5 的 7 项，按上游位置渲染 + 说明文案，不隐藏、不假装成功）：
 *  调试（顶栏）、登录/搜索/清除 Cookie/分享/日志/帮助（更多菜单）、设置源变量（更多菜单，缺 SourceConfig）。
 * 可做且已实现：自动补全开关、复制书源、粘贴书源（剪贴板已接 pasteboard）。
 */
import { pasteboard } from '@kit.BasicServicesKit';
import { ReadTheme } from '../../../../common/Constants';
import { AppModule } from '../../../../di/AppModule';
import { AppTheme, ThemeColors } from '../../../../view/Theme';
import {
  BookSourceFieldGroup,
  BookSourceFieldSpec,
  bookSourceTypeText,
  buildFieldGroups,
  EDIT_TAB_TITLES
} from './BookSourceEditFields';
import { BookSourceEditModel, BookSourceEditState } from './BookSourceEditModel';
import { HosColors, HosType, HosRadius } from '../../../theme/HosTokens';
import { AppToast } from '../../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

const TOP_BAR_HEIGHT: number = 52;
const TAB_BAR_HEIGHT: number = 44;

@Component
export struct BookSourceEditView {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @Prop theme: number = ReadTheme.LIGHT;
  /** 空串 = 新建（上游 MainRouteBookSourceEdit(sourceUrl = null)） */
  @Prop sourceUrl: string = '';
  onBack: () => void = () => {};

  @State loading: boolean = true;
  @State saving: boolean = false;
  @State dirty: boolean = false;
  @State tab: number = 0;
  @State groups: BookSourceFieldGroup[] = [];
  @State tick: number = 0;
  @State autoComplete: boolean = false;
  @State errorMessage: string = '';

  /** 字段编辑弹层 */
  @State fieldDialogVisible: boolean = false;
  @State fieldDialogPath: string = '';
  @State fieldDialogLabel: string = '';
  @State fieldDialogText: string = '';

  private model: BookSourceEditModel | null = null;

  aboutToAppear(): void {
    this.groups = buildFieldGroups();
    try {
      this.model = new BookSourceEditModel(AppModule.bookSources,
        (state: BookSourceEditState): void => {
          this.loading = state.loading;
          this.saving = state.saving;
          this.dirty = state.dirty;
          this.errorMessage = state.error;
        });
      this.load();
    } catch (err) {
      this.loading = false;
      this.errorMessage = '数据层未就绪：' + (err as Error).message;
    }
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }


  private async load(): Promise<void> {
    const model: BookSourceEditModel | null = this.model;
    if (model !== null) {
      await model.load(this.sourceUrl);
      this.tick = this.tick + 1;
    }
  }

  private fieldValue(path: string): string {
    const model: BookSourceEditModel | null = this.model;
    return model === null ? '' : model.field(path);
  }

  private flag(key: string, fallback: boolean): boolean {
    const model: BookSourceEditModel | null = this.model;
    return model === null ? fallback : model.flag(key, fallback);
  }

  private type(): number {
    const model: BookSourceEditModel | null = this.model;
    return model === null ? 0 : model.sourceType();
  }

  private setFlag(key: string, value: boolean): void {
    const model: BookSourceEditModel | null = this.model;
    if (model !== null) {
      model.setFlag(key, value);
      this.tick = this.tick + 1;
    }
  }

  private setType(value: number): void {
    const model: BookSourceEditModel | null = this.model;
    if (model !== null) {
      model.setSourceType(value);
      this.tick = this.tick + 1;
    }
  }

  private openFieldField(spec: BookSourceFieldSpec): void {
    this.fieldDialogPath = spec.path;
    this.fieldDialogLabel = spec.label;
    this.fieldDialogText = this.fieldValue(spec.path);
    this.fieldDialogVisible = true;
  }

  private confirmFieldDialog(): void {
    const model: BookSourceEditModel | null = this.model;
    this.fieldDialogVisible = false;
    if (model !== null) {
      model.update(this.fieldDialogPath, this.fieldDialogText);
      this.tick = this.tick + 1;
    }
  }

  private clearFieldDialog(): void {
    this.fieldDialogText = '';
  }

  /** 切换 Tab：Swiper 的 index 绑定 this.tab，改状态即切页（SwiperController 只有 showNext/showPrevious） */
  private switchTab(index: number): void {
    this.tab = index;
    this.tick = this.tick + 1;
  }

  private async save(): Promise<void> {
    const model: BookSourceEditModel | null = this.model;
    if (model === null) {
      return;
    }
    try {
      await model.save(this.autoComplete);
      AppToast.show('已保存');
      this.onBack();
    } catch (err) {
      AppToast.show((err as Error).message);
    }
  }

  private requestClose(): void {
    if (!this.dirty) {
      this.onBack();
      return;
    }
    const params: AlertDialogParamWithButtons = {
      title: '退出且不保存？',
      message: '当前书源有未保存的修改。',
      autoCancel: true,
      primaryButton: {
        value: '否',
        action: () => {}
      },
      secondaryButton: {
        value: '是',
        action: () => {
          this.onBack();
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  private async copySource(): Promise<void> {
    const model: BookSourceEditModel | null = this.model;
    if (model === null) {
      return;
    }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, model.exportJson());
      await pasteboard.getSystemPasteboard().setData(data);
      AppToast.show('已复制书源');
    } catch (err) {
      AppToast.show('复制失败');
    }
  }

  private async pasteSource(): Promise<void> {
    const model: BookSourceEditModel | null = this.model;
    if (model === null) {
      return;
    }
    try {
      const data = await pasteboard.getSystemPasteboard().getData();
      const text: string = data.getPrimaryText();
      if (text.trim().length === 0) {
        AppToast.show('剪贴板为空');
        return;
      }
      model.importText(text);
      this.tick = this.tick + 1;
      AppToast.show('已粘贴书源');
    } catch (err) {
      AppToast.show((err as Error).message);
    }
  }

  // ------------------------------------------------------------ 菜单

  @Builder
  typeMenu() {
    Menu() {
      MenuItem({ content: '文本' })
        .onClick(() => {
          this.setType(0);
        })
      MenuItem({ content: '音频' })
        .onClick(() => {
          this.setType(1);
        })
      MenuItem({ content: '图片' })
        .onClick(() => {
          this.setType(2);
        })
      MenuItem({ content: '文件' })
        .onClick(() => {
          this.setType(3);
        })
      MenuItem({ content: '视频' })
        .onClick(() => {
          this.setType(4);
        })
    }
  }

  @Builder
  moreMenu() {
    Menu() {
      MenuItem({ content: (this.autoComplete ? '✓ ' : '') + '自动补全' })
        .onClick(() => {
          this.autoComplete = !this.autoComplete;
        })
      MenuItem({ content: '复制书源' })
        .onClick(() => {
          this.copySource();
        })
      MenuItem({ content: '粘贴书源' })
        .onClick(() => {
          this.pasteSource();
        })
      MenuItem({ content: '设置源变量（暂不支持：缺 SourceConfig）' })
        .enabled(false)
      MenuItem({ content: '清除 Cookie（暂不支持：缺 Cookie 存储）' })
        .enabled(false)
      MenuItem({ content: '登录（暂不支持：需登录页）' })
        .enabled(false)
      MenuItem({ content: '搜索（暂不支持：需在线检索）' })
        .enabled(false)
      MenuItem({ content: '分享（暂不支持：需系统分享）' })
        .enabled(false)
      MenuItem({ content: '日志（暂不支持：需 AppLog）' })
        .enabled(false)
      MenuItem({ content: '帮助（暂不支持：需 Markdown 资源）' })
        .enabled(false)
    }
  }

  // ------------------------------------------------------------ UI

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
          this.requestClose();
        })
      Text('编辑书源')
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .fontSize(HosType.title4)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
        .maxLines(1)
        .accessibilityText('编辑书源')
      Row({ space: KitTheme.spacing.xs }) {
        Text('调试')
          .fontSize(HosType.body3)
          .fontColor(this.colors().subText)
          .padding(6)
          .accessibilityText('调试（暂不支持：需在线抓取能力）')
          .onClick(() => {
            AppToast.show('调试需在线抓取能力，当前版本未接入');
          })
        Text('⋯')
          .width(30)
          .constraintSize({ minHeight: 34 })
          .textAlign(TextAlign.Center)
          .fontSize(HosType.title4)
          .fontColor(this.colors().text)
          .accessibilityText('更多操作')
          .bindMenu(this.moreMenu())
      }
      .width(80)
      .justifyContent(FlexAlign.End)
    }
    .width('100%')
    .height(TOP_BAR_HEIGHT)
    .padding({ left: 8, right: 8 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  tabBar() {
    Scroll() {
      Row({ space: KitTheme.spacing.sm }) {
        ForEach(EDIT_TAB_TITLES, (title: string, index: number) => {
          Text(title)
            .fontSize(HosType.body2)
            .fontColor(this.tab === index ? KitTheme.scheme(this.kitRevision).onPrimary : this.colors().text)
            .backgroundColor(this.tab === index ? this.colors().accent : this.colors().background)
            .borderRadius(HosRadius.card)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .accessibilityText(title + (this.tab === index ? '，已选中' : '，未选中'))
            .onClick(() => {
              this.switchTab(index);
            })
        }, (title: string) => title)
      }
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .height(TAB_BAR_HEIGHT)
    .backgroundColor(this.colors().surface)
  }

  @Builder
  optionCard() {
    Column() {
      Row() {
        Text('类型')
          .fontSize(HosType.body2)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        Text(bookSourceTypeText(this.type()))
          .fontSize(HosType.body2)
          .fontColor(this.colors().accent)
          .accessibilityText('书源类型 ' + bookSourceTypeText(this.type()))
          .bindMenu(this.typeMenu())
      }
      .width('100%')
      .padding({ top: 6, bottom: 6 })

      Row() {
        Text('启用')
          .fontSize(HosType.body2)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.flag('enabled', true) })
          .selectedColor(this.colors().accent)
          .accessibilityText('启用书源')
          .onChange((isOn: boolean) => {
            this.setFlag('enabled', isOn);
          })
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })

      Row() {
        Text('发现')
          .fontSize(HosType.body2)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.flag('enabledExplore', true) })
          .selectedColor(this.colors().accent)
          .accessibilityText('启用发现')
          .onChange((isOn: boolean) => {
            this.setFlag('enabledExplore', isOn);
          })
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })

      Row() {
        Text('自动保存 Cookie')
          .fontSize(HosType.body2)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.flag('enabledCookieJar', true) })
          .selectedColor(this.colors().accent)
          .accessibilityText('自动保存 Cookie')
          .onChange((isOn: boolean) => {
            this.setFlag('enabledCookieJar', isOn);
          })
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })

      Row() {
        Text('事件监听')
          .fontSize(HosType.body2)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.flag('eventListener', false) })
          .selectedColor(this.colors().accent)
          .accessibilityText('事件监听')
          .onChange((isOn: boolean) => {
            this.setFlag('eventListener', isOn);
          })
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })

      Row() {
        Text('自定义按钮')
          .fontSize(HosType.body2)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.flag('customButton', false) })
          .selectedColor(this.colors().accent)
          .accessibilityText('自定义按钮')
          .onChange((isOn: boolean) => {
            this.setFlag('customButton', isOn);
          })
      }
      .width('100%')
      .padding({ top: 2, bottom: 6 })
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(KitTheme.radius.md)
    .margin({ bottom: 8 })
  }

  @Builder
  fieldCard(spec: BookSourceFieldSpec) {
    Column() {
      Text(spec.label)
        .width('100%')
        .fontSize(HosType.body2)
        .fontColor(this.colors().text)
      Text(this.fieldValue(spec.path).length === 0 ? '未设置' : this.fieldValue(spec.path))
        .width('100%')
        .fontSize(HosType.caption)
        .fontColor(this.fieldValue(spec.path).length === 0 ? this.colors().subText : this.colors().subText)
        .maxLines(4)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 3 })
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(KitTheme.radius.md)
    .margin({ bottom: 8 })
    .accessibilityText(spec.label + '，' + (this.fieldValue(spec.path).length === 0
      ? '未设置' : '当前值 ' + this.fieldValue(spec.path)) + '，点击编辑')
    .onClick(() => {
      this.openFieldField(spec);
    })
  }

  @Builder
  fieldPage(groupIndex: number) {
    List() {
      if (groupIndex === 0) {
        ForEach([0], (item: number) => {
          ListItem() {
            this.optionCard()
          }
        }, (item: number) => 'option|' + this.tick.toString())
      }
      ForEach(this.groups[groupIndex].fields, (spec: BookSourceFieldSpec) => {
        ListItem() {
          this.fieldCard(spec)
        }
      }, (spec: BookSourceFieldSpec) => spec.path + '|' + this.tick.toString())
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 80 })
    .scrollBar(BarState.Off)
  }

  @Builder
  fieldDialog() {
    Column() {
      Text(this.fieldDialogLabel)
        .width('100%')
        .fontSize(HosType.subtitle1)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
      Text('清空后保存 = 删除该规则（与上游一致）')
        .width('100%')
        .fontSize(HosType.caption)
        .fontColor(this.colors().subText)
        .margin({ top: 2, bottom: 8 })
      TextArea({ text: $$this.fieldDialogText })
        .width('100%')
        .height(180)
        .fontSize(HosType.body2)
        .backgroundColor(this.colors().background)
        .onChange((value: string) => {
          this.fieldDialogText = value;
        })
      Row({ space: 18 }) {
        Text('清空')
          .fontSize(HosType.body2)
          .fontColor(this.colors().subText)
          .onClick(() => {
            this.clearFieldDialog();
          })
        Blank()
        Text('取消')
          .fontSize(HosType.body2)
          .fontColor(this.colors().subText)
          .onClick(() => {
            this.fieldDialogVisible = false;
          })
        Text('确定')
          .fontSize(HosType.body2)
          .fontColor(this.colors().accent)
          .onClick(() => {
            this.confirmFieldDialog();
          })
      }
      .width('100%')
      .margin({ top: 12 })
    }
    .width('90%')
    .padding(16)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.topBar()
        this.tabBar()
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
              .fontSize(HosType.body2)
              .fontColor(this.colors().subText)
              .textAlign(TextAlign.Center)
              .padding(24)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          Swiper() {
            ForEach(EDIT_TAB_TITLES, (title: string, index: number) => {
              this.fieldPage(index)
            }, (title: string) => title)
          }
          .index(this.tab)
          .indicator(false)
          .loop(false)
          .layoutWeight(1)
          .width('100%')
          .onChange((index: number) => {
            this.tab = index;
            this.tick = this.tick + 1;
          })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.colors().background)

      Row() {
        Button(this.saving ? '保存中…' : '保存')
          .width(96)
          .constraintSize({ minHeight: 44 })
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
          .backgroundColor(this.saving ? this.colors().subText : this.colors().accent)
          .borderRadius(HosRadius.button)
          .enabled(!this.saving)
          .accessibilityText(this.saving ? '正在保存' : '保存书源')
          .onClick(() => {
            this.save();
          })
      }
      .width('100%')
      .padding({ right: 20, bottom: 24 })
      .justifyContent(FlexAlign.End)

      if (this.fieldDialogVisible) {
        Column() {
          this.fieldDialog()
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