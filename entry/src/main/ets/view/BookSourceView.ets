import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { BookSource } from '../data/entities/BookSource';
import { AppServices } from '../service/AppServices';
import { BookSourceImport } from '../service/BookSourceImport';
import { Logger } from '../utils/AppLog';
import { AppTheme, ThemeColors } from './Theme';

/** 顶栏高度，与替换净化、分章规则页保持一致 */
const TOP_BAR_HEIGHT: number = 52;
/** 删除按钮危险色，与其它管理页保持一致 */
const WARN_COLOR: string = '#D33A3A';
/** 书源 JSON 最大读取字节数，防呆（整库书源通常几 MB） */
const MAX_IMPORT_BYTES: number = 16 * 1024 * 1024;
/** 分段筛选：全部 */
const FILTER_ALL: number = 0;
/** 分段筛选：已启用 */
const FILTER_ENABLED: number = 1;
/** 分段筛选：未启用 */
const FILTER_DISABLED: number = 2;

/**
 * 书源管理页：顶栏（返回 / 书源 / 导入）+ 全部/已启用/未启用分段 + 书源列表 + 底部统计。
 *
 * 数据经 AppServices.bookSources（BookSourceRepository）读写，与其它页面同一装配方式；列表项只读
 * bookSourceName / bookSourceUrl / bookSourceGroup / enabled / bookSourceType 这几个
 * 普通字段，不调用 BookSource 的实例方法，因此 @Prop 深拷贝丢原型不会影响渲染。
 * 开关与删除都以「仓储写成功 → 重新 queryAll → 整体替换数组」收尾，避免 @State 数组
 * 元素原地变更不触发刷新的问题；行 key 拼 reloadTick，保证换数组后 ForEach 一定重建行。
 */
@Component
export struct BookSourceView {
  /** 跟随应用阅读主题，避免深色阅读下出现浅色页面 */
  @Prop theme: number;
  onBack: () => void = () => {};
  /** 打开编辑页（S3）；传空串表示新建。列表行的「编辑」入口由本页给出 */
  onEditSource: (sourceUrl: string) => void = () => {};

  /** 全量书源，渲染时再按 filter 投影 */
  @State sources: BookSource[] = [];
  @State filter: number = FILTER_ALL;
  @State loading: boolean = false;
  /** 导入进行中：顶栏按钮置灰，防止重复拉起文件选择器 */
  @State importing: boolean = false;
  /** 每次重载递增并拼进 ForEach key，强制行重建（开关状态不残留旧值） */
  @State reloadTick: number = 0;

  aboutToAppear(): void {
    this.loadSources();
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private async loadSources(): Promise<void> {
    this.loading = true;
    try {
      const all: BookSource[] = await AppServices.bookSources.queryAll();
      this.reloadTick = this.reloadTick + 1;
      this.sources = all;
    } catch (err) {
      Logger.error('load book sources failed: ' + (err as Error).message);
      this.toast('书源加载失败');
    } finally {
      this.loading = false;
    }
  }

  private enabledCount(): number {
    let count: number = 0;
    for (let i = 0; i < this.sources.length; i++) {
      if (this.sources[i].enabled) {
        count++;
      }
    }
    return count;
  }

  /** 当前分段下的书源；全部时直接返回原数组，避免每帧多拷贝一份 */
  private filteredSources(): BookSource[] {
    if (this.filter === FILTER_ALL) {
      return this.sources;
    }
    const wanted: boolean = this.filter === FILTER_ENABLED;
    const result: BookSource[] = [];
    for (let i = 0; i < this.sources.length; i++) {
      if (this.sources[i].enabled === wanted) {
        result.push(this.sources[i]);
      }
    }
    return result;
  }

  /** 源名：为空时退回 URL，避免出现空行 */
  private nameText(source: BookSource): string {
    if (source.bookSourceName.length > 0) {
      return source.bookSourceName;
    }
    if (source.bookSourceUrl.length > 0) {
      return source.bookSourceUrl;
    }
    return '未命名书源';
  }

  /** 分组：上游是 nullable，鸿蒙模型可能为 null，统一归一成「未分组」 */
  private groupText(source: BookSource): string {
    const group: string = source.bookSourceGroup ?? '';
    if (group.trim().length > 0) {
      return group;
    }
    return '未分组';
  }

  /** bookSourceType：0=文本 1=音频 2=图片 3=文件 4=视频 */
  private typeText(type: number): string {
    if (type === 1) {
      return '音频';
    }
    if (type === 2) {
      return '图片';
    }
    if (type === 3) {
      return '文件';
    }
    if (type === 4) {
      return '视频';
    }
    return '文本';
  }

  /** 行无障碍描述：源名、分组、类型、启用状态与可用动作 */
  private rowA11y(source: BookSource): string {
    return this.nameText(source) + '，' + this.groupText(source) + '，'
      + this.typeText(source.bookSourceType) + '，' + (source.enabled ? '已启用' : '未启用')
      + '，点击编辑，左滑或长按删除';
  }

  /** 行 key 带上参与渲染的字段与重载计数：换新数组后 ForEach 才会重建该行 */
  private rowKey(source: BookSource, index: number): string {
    const group: string = source.bookSourceGroup ?? '';
    return source.bookSourceUrl + '|' + index.toString() + '|' + source.enabled.toString() + '|'
      + source.bookSourceType.toString() + '|' + this.reloadTick.toString() + '|' + group + '|'
      + this.nameText(source);
  }

  private async toggleEnabled(source: BookSource, isOn: boolean): Promise<void> {
    try {
      await AppServices.bookSources.setEnabled(source.bookSourceUrl, isOn);
      await this.loadSources();
    } catch (err) {
      Logger.error('toggle book source failed: ' + (err as Error).message);
      this.toast('操作失败');
      // 写失败时库里的值没变：换一份数组并抬 key，让 Toggle 回到真实状态
      this.reloadTick = this.reloadTick + 1;
      this.sources = this.sources.slice(0);
    }
  }

  /** 删除不可撤销，先二次确认；与书架删书、规则删除保持同一套弹窗写法 */
  private confirmDelete(source: BookSource): void {
    const params: AlertDialogParamWithButtons = {
      title: '删除书源',
      message: '确定删除「' + this.nameText(source) + '」吗？删除后无法恢复。',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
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

  private async deleteSource(source: BookSource): Promise<void> {
    try {
      await AppServices.bookSources.delete(source.bookSourceUrl);
      await this.loadSources();
      this.toast('已删除');
    } catch (err) {
      Logger.error('delete book source failed: ' + (err as Error).message);
      this.toast('删除失败');
    }
  }

  /** 选 .json → 读文本 → 交给 BookSourceImport，结果按四项计数提示 */
  private async importFromJson(): Promise<void> {
    if (this.importing) {
      return;
    }
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      this.toast('未获取到应用上下文');
      return;
    }
    const context = host as common.UIAbilityContext;
    this.importing = true;
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['书源文件 (.json)|.json'];
      const uris: string[] = await new picker.DocumentViewPicker(context).select(options);
      if (uris.length === 0) {
        return;
      }
      const text: string = await this.readText(uris[0]);
      if (text.trim().length === 0) {
        this.toast('文件内容为空');
        return;
      }
      const result = await BookSourceImport.importText(text, AppServices.bookSources);
      this.toast('新增 ' + result.inserted.toString() + ' / 更新 ' + result.updated.toString()
        + ' / 跳过 ' + result.skipped.toString() + ' / 失败 ' + result.failed.toString());
      await this.loadSources();
    } catch (err) {
      Logger.error('import book sources failed: ' + (err as Error).message);
      this.toast('导入失败，请确认 bookSource.json 格式');
    } finally {
      this.importing = false;
    }
  }

  /** 读 picker 返回的文档 URI；大小上限用于挡住误选的超大文件 */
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
        .width(56)
        .textAlign(TextAlign.Center)
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ top: 10, bottom: 10 })
        .accessibilityText('返回上一页')
        .onClick(() => {
          this.onBack();
        })

      Text('书源')
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .accessibilityText('书源')

      Text(this.importing ? '导入中…' : '导入')
        .width(56)
        .textAlign(TextAlign.Center)
        .fontSize(15)
        .fontColor(this.importing ? this.colors().subText : this.colors().accent)
        .padding({ top: 10, bottom: 10 })
        .accessibilityText(this.importing ? '正在导入书源' : '导入书源 JSON 文件')
        .onClick(() => {
          this.importFromJson();
        })
    }
    .width('100%')
    .height(TOP_BAR_HEIGHT)
    .padding({ left: 12, right: 12 })
    .backgroundColor(this.colors().surface)
  }

  /**
   * 分段徽标里的数量：**必须在 @Builder 内部读状态**，不能当参数传进 @Builder。
   *
   * ArkUI 的 @Builder 按值传参时，参数是调用那一刻的快照，状态变化不会触发 builder 内
   * 依赖该参数的 UI 刷新（官方 @Builder 文档「按值传递参数」一节）。这里的 sources 是
   * @State 且首帧为空（aboutToAppear 里才异步 loadSources），于是三个徽标一旦把数量当参数
   * 传进来，就一直停在首帧的 0；底部统计是在无参 @Builder 内部直接读 this.sources，
   * 所以它对得上。改动时别再把数量挪回参数位上。
   */
  private chipCount(value: number): number {
    if (value === FILTER_ENABLED) {
      return this.enabledCount();
    }
    if (value === FILTER_DISABLED) {
      return this.sources.length - this.enabledCount();
    }
    return this.sources.length;
  }

  @Builder
  filterChip(value: number, label: string) {
    Row({ space: 6 }) {
      Text(label)
        .fontSize(13)
        .fontColor(this.filter === value ? '#FFFFFF' : this.colors().text)

      Text(this.chipCount(value).toString())
        .fontSize(10)
        .fontColor(this.filter === value ? '#FFFFFF' : this.colors().subText)
        .backgroundColor(this.filter === value ? '#33FFFFFF' : '#14000000')
        .borderRadius(8)
        .padding({ left: 5, right: 5, top: 1, bottom: 1 })
    }
    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
    .borderRadius(14)
    .backgroundColor(this.filter === value ? this.colors().accent : this.colors().background)
    .accessibilityText(label + '，' + this.chipCount(value).toString() + ' 个'
      + (this.filter === value ? '，已选中' : '，未选中'))
    .onClick(() => {
      this.filter = value;
    })
  }

  @Builder
  filterBar() {
    Row({ space: 8 }) {
      this.filterChip(FILTER_ALL, '全部')
      this.filterChip(FILTER_ENABLED, '已启用')
      this.filterChip(FILTER_DISABLED, '未启用')
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 6 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  sourceRow(source: BookSource) {
    Row() {
      Column() {
        Text(this.nameText(source))
          .width('100%')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(source.enabled ? this.colors().text : this.colors().subText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Row({ space: 6 }) {
          Text(this.groupText(source))
            .fontSize(12)
            .fontColor(this.colors().subText)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(this.typeText(source.bookSourceType))
            .fontSize(10)
            .fontColor(this.colors().accent)
            .backgroundColor('#1AC0633F')
            .borderRadius(4)
            .padding({ left: 5, right: 5, top: 1, bottom: 1 })
        }
        .width('100%')
        .margin({ top: 4 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .accessibilityText(this.rowA11y(source))

      // 编辑入口（S3）：点它按当前行 URL 打开编辑页；新建入口由列表页顶栏负责
      Text('编辑')
        .fontSize(12)
        .fontColor(this.colors().accent)
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .accessibilityText('编辑书源 ' + this.nameText(source))
        .onClick(() => {
          this.onEditSource(source.bookSourceUrl);
        })

      Toggle({ type: ToggleType.Switch, isOn: source.enabled })
        .selectedColor(this.colors().accent)
        .margin({ left: 12 })
        .accessibilityText((source.enabled ? '停用书源' : '启用书源') + this.nameText(source))
        .onChange((isOn: boolean) => {
          this.toggleEnabled(source, isOn);
        })
    }
    .width('100%')
    .padding({ left: 14, right: 12, top: 12, bottom: 12 })
    .backgroundColor(this.colors().surface)
    .borderRadius(10)
    .gesture(
      LongPressGesture()
        .onAction(() => {
          this.confirmDelete(source);
        })
    )
  }

  /** 左滑露出的删除按钮；点它同样走二次确认 */
  @Builder
  deleteSwipe(source: BookSource) {
    Row() {
      Text('删除')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
    }
    .width(72)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(WARN_COLOR)
    .borderRadius(10)
    .accessibilityText('删除书源 ' + this.nameText(source))
    .onClick(() => {
      this.confirmDelete(source);
    })
  }

  @Builder
  emptyState() {
    Column() {
      Text(this.sources.length === 0
        ? '还没有书源，点右上角导入 bookSource.json'
        : (this.filter === FILTER_ENABLED ? '没有已启用的书源' : '没有未启用的书源'))
        .fontSize(14)
        .fontColor(this.colors().subText)
        .textAlign(TextAlign.Center)
        .padding(24)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  bottomStats() {
    Column() {
      Divider()
        .strokeWidth(0.5)
        .color(this.colors().background)
      Text('共 ' + this.sources.length.toString() + ' 个，启用 ' + this.enabledCount().toString() + ' 个')
        .width('100%')
        .fontSize(12)
        .fontColor(this.colors().subText)
        .textAlign(TextAlign.Center)
        .padding({ top: 10, bottom: 14 })
        .accessibilityText('共有 ' + this.sources.length.toString() + ' 个书源，其中 '
          + this.enabledCount().toString() + ' 个已启用')
    }
    .width('100%')
    .backgroundColor(this.colors().surface)
  }

  build() {
    Column() {
      this.topBar()
      this.filterBar()

      if (this.loading && this.sources.length === 0) {
        Column() {
          LoadingProgress()
            .width(36)
            .height(36)
            .color(this.colors().accent)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.filteredSources().length === 0) {
        this.emptyState()
      } else {
        List() {
          ForEach(this.filteredSources(), (source: BookSource, index: number) => {
            ListItem() {
              this.sourceRow(source)
            }
            .margin({ bottom: 8 })
            .swipeAction({ end: this.deleteSwipe(source) })
          }, (source: BookSource, index: number) => this.rowKey(source, index))
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16, top: 4 })
        .scrollBar(BarState.Off)
      }

      this.bottomStats()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
  }
}
