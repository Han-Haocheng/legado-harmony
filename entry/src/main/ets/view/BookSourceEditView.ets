/**
 * 书源编辑页（S3）：顶栏 + 6 个 Tab + 69 个字段控件，照搬上游
 * ui/book/source/edit/BookSourceEditScreen.kt（规范：harmony/docs/UI-SPEC-BOOKSOURCE.md §5）。
 *
 * 结构对照：
 *   S3-C01 返回（有改动先弹丢弃确认）/ S3-C02 标题 / S3-C03 调试（占位）/ S3-C04 更多（菜单弹层）/
 *   S3-C15 Tab 行（6 个）/ S3-C16 左右滑动切 Tab / S3-C17 保存 / S3-C20…C25 选项卡片 /
 *   S3-C26 丢弃确认 / S3-C28 保存失败提示。
 *   6 个 Tab 的字段数：基本信息 13 / 搜索 11 / 发现 12 / 详情 12 / 目录 10 / 正文 11 = 69（S3-F01…F69）。
 *   上游**没有**「首页」Tab（homepageModules 折进「发现」），本页同样不新增。
 *   上游编辑页里 exploreScreen（发现筛选）与 ruleReview（段评）不可编辑（ReviewRule 的 TypeConverter
 *   直接写 null），本页也不补：这两个字段随模型原样保存，不出控件。
 *
 * 7 个占位控件（依赖规格 §9 的 G1/G2/G3/G5/G6/G9）：调试（顶栏）、登录、搜索、清除 Cookie、
 * 复制书源、粘贴书源、分享（更多菜单）。全部按上游位置渲染，禁用 + 降透明 + 逐项写明原因，不隐藏。
 *
 * 状态与刷新：
 *   33 个持久化字段直接挂在 form（BookSource）上 —— @State 只观察自己的一层属性，所以一个字段
 *   一次赋值就是一次「一层属性赋值」，不会漏刷新。5 个用户可编辑的规则子实体各自是独立 @State
 *   对象（ruleSearch / ruleExplore / ruleBookInfo / ruleToc / ruleContent），改字段同样是它的一层
 *   属性；保存时整体装回 form。ruleReview 不编辑，随 form 原样带回。这样避免「嵌套对象改了不刷新」。
 *   字段值经自定义组件 SourceFieldRow 的 @Prop 下发，而不是经 @Builder 参数按值传递 —— @Builder
 *   按值参数不保证刷新，@Prop 是单向下发、父组件状态一变就会更新。
 *
 * 读写成对：进入时 getByUrl 取整行（新建则不取），保存时 upsert；主键改名走「先写新 URL 再删旧行」，
 * 与上游 BookSourceEditViewModel.kt:209-244 的 delete + insert 语义等价，但写失败不丢源。
 */
import { BookInfoRule, BookSource, ContentRule, ExploreRule, SearchRule, TocRule } from '../data/entities/BookSource';
import { AppServices } from '../service/AppServices';
import { Logger } from '../utils/AppLog';
import { AppTheme, ThemeColors } from './Theme';

/** 顶栏高度，与书源列表、替换净化页一致 */
const TOP_BAR_HEIGHT: number = 52;
/** Tab 栏高度 */
const TAB_BAR_HEIGHT: number = 44;
/** 单行输入框高度 */
const INPUT_HEIGHT: number = 40;
/** 多行输入框高度（约 3 行） */
const MULTILINE_HEIGHT: number = 76;
/** 占位控件降透明，与规格 §9「禁用态」一致 */
const PLACEHOLDER_OPACITY: number = 0.45;
/** 校验提示与危险操作色 */
const WARN_COLOR: string = '#D33A3A';
/** 上游标 ⚠JS 的字段提示色 */
const JS_HINT_COLOR: string = '#B57A2E';
/** bookSourceType → 文案（上游 arrays.xml 的 book_type） */
const BOOK_TYPE_LABELS: string[] = ['文本', '音频', '图片', '文件', '视频'];
/** 基本信息 Tab 下标：保存校验失败时跳回它 */
const TAB_BASE: number = 0;

/**
 * 空串按 null 收：上游字段编辑弹层写回草稿时「空串 = 删除该键」（BookSourceEditViewModel.kt:422-431），
 * 因此这里把可空字段清空后落成 null，而不是空串 —— 数据库里两者语义不同（NULL = 没有，空串 = 有效值）。
 * 只有 bookSourceUrl / bookSourceName 是非空 String，不走这里（见 save 的必填校验）。
 */
function textOrNull(value: string): string | null {
  return value.length === 0 ? null : value;
}

/**
 * 单个字段控件（S3-F01…F69 的统一形态）：字段名 + 单行/多行输入。
 *
 * 值用 @Prop 接收：父组件状态一变，这里就跟着刷新；回调把新值交回父组件写进 @State。
 * 上游每个字段都是「点卡片弹多行文本编辑」，本端按字段性质直接给单行 / 多行输入，减少一次点击。
 */
@Component
struct SourceFieldRow {
  /** 跟随应用阅读主题（深色 / 护眼） */
  @Prop theme: number;
  /** 字段文案，取自上游 strings.xml 的中文 */
  label: string = '';
  /** 当前值 */
  @Prop text: string;
  /** 多行文本：规则 / JS / 请求头这类长文本 */
  multiline: boolean = false;
  /** 上游标 ⚠JS 的字段：行内标注「当前版本不生效」（G2） */
  jsHint: boolean = false;
  /** 数字键盘（并发率） */
  numeric: boolean = false;
  placeholder: string = '';
  /** 值变化回调，由父组件写进对应 {@code @State} 字段 */
  onInput: (value: string) => void = () => {};

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  @Builder
  labelRow() {
    Row({ space: 6 }) {
      Text(this.label)
        .fontSize(12)
        .fontColor(this.colors().subText)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)

      if (this.jsHint) {
        Text('JS · 当前版本不生效')
          .fontSize(9)
          .fontColor(JS_HINT_COLOR)
          .backgroundColor('#1FB57A2E')
          .borderRadius(4)
          .padding({ left: 4, right: 4, top: 1, bottom: 1 })
          .accessibilityText('该字段是 JS 规则，当前版本运行时不生效')
      }
    }
    .width('100%')
    .margin({ bottom: 5 })
  }

  build() {
    Column() {
      this.labelRow()

      if (this.multiline) {
        TextArea({ text: this.text, placeholder: this.placeholder })
          .width('100%')
          .height(MULTILINE_HEIGHT)
          .fontSize(13)
          .fontColor(this.colors().text)
          .placeholderColor(this.colors().subText)
          .backgroundColor(this.colors().surface)
          .borderRadius(8)
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .accessibilityText(this.label)
          .onChange((value: string) => {
            this.onInput(value);
          })
      } else {
        TextInput({ text: this.text, placeholder: this.placeholder })
          .type(this.numeric ? InputType.Number : InputType.Normal)
          .width('100%')
          .height(INPUT_HEIGHT)
          .fontSize(13)
          .fontColor(this.colors().text)
          .placeholderColor(this.colors().subText)
          .backgroundColor(this.colors().surface)
          .borderRadius(8)
          .padding({ left: 12, right: 12 })
          .accessibilityText(this.label)
          .onChange((value: string) => {
            this.onInput(value);
          })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .margin({ bottom: 10 })
  }
}

/**
 * 书源编辑页。进出场与持久化都由本组件负责：进入时按 sourceUrl 读库，保存时写库；
 * 关闭通过 onBack 交回宿主（列表页），宿主收到后回到书源列表。
 */
@Component
export struct BookSourceEditView {
  /** 跟随应用阅读主题 */
  @Prop theme: number;
  /** 要编辑的书源 URL；空串 = 新建（上游 MainRouteBookSourceEdit(sourceUrl = null)） */
  sourceUrl: string = '';
  /** 关闭本页（保存成功或丢弃改动后由宿主切回列表） */
  onBack: () => void = () => {};

  /** 33 个持久化字段的编辑草稿；规则列不在这里改，见下面 5 个 @State 规则对象 */
  @State form: BookSource = new BookSource();
  @State ruleSearch: SearchRule = new SearchRule();
  @State ruleExplore: ExploreRule = new ExploreRule();
  @State ruleBookInfo: BookInfoRule = new BookInfoRule();
  @State ruleToc: TocRule = new TocRule();
  @State ruleContent: ContentRule = new ContentRule();

  /** 当前 Tab（与 Tabs 的 index 双向同步，S3-C15/S3-C16） */
  @State activeTab: number = TAB_BASE;
  /** 读库中：读完再渲染表单，避免输入框先建后填 */
  @State loading: boolean = true;
  /** 读库完成（未完成时不做「有改动」判断） */
  @State loaded: boolean = false;
  @State saving: boolean = false;
  /** URL / 名称的必填提示（S3-C28），保存失败时显示在字段下方 */
  @State urlError: string = '';
  @State nameError: string = '';
  /** 更多菜单弹层（S3-C04） */
  @State menuVisible: boolean = false;

  /** 编辑前的书源 URL：主键改名时用它删旧行 */
  private originalUrl: string = '';
  /** 读库完成时的整源 JSON：退出时用它判断「有没有改动」（S3-C01） */
  private baselineJson: string = '';

  aboutToAppear(): void {
    this.loadSource();
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  /** 标题：新建时「新建书源」，编辑时书源名（S3-C02） */
  private titleText(): string {
    if (this.sourceUrl.length === 0) {
      return '新建书源';
    }
    if (this.form.bookSourceName.length > 0) {
      return this.form.bookSourceName;
    }
    // 名称还没填时退回 URL，和列表页同名口径，避免顶上只有一个泛化标题
    if (this.form.bookSourceUrl.length > 0) {
      return this.form.bookSourceUrl;
    }
    return '编辑书源';
  }

  /** bookSourceType 越界时按文本显示（上游只有 0–4） */
  private typeIndex(): number {
    const type: number = this.form.bookSourceType;
    if (type < 0 || type >= BOOK_TYPE_LABELS.length) {
      return 0;
    }
    return type;
  }

  private typeText(): string {
    return BOOK_TYPE_LABELS[this.typeIndex()];
  }

  /** 进入：新建用模型默认值；编辑按主键读整行，读不到就退出（源可能刚被删） */
  private async loadSource(): Promise<void> {
    this.loading = true;
    try {
      if (this.sourceUrl.length === 0) {
        this.form = new BookSource();
        this.originalUrl = '';
        this.fillRules(this.form);
      } else {
        const loaded: BookSource | null = await AppServices.bookSources.getByUrl(this.sourceUrl);
        if (loaded === null) {
          this.toast('书源不存在或已被删除');
          this.onBack();
          return;
        }
        this.form = loaded;
        this.originalUrl = loaded.bookSourceUrl;
        this.fillRules(loaded);
      }
      this.loaded = true;
      this.baselineJson = BookSource.toJson(this.buildSource());
    } catch (err) {
      Logger.error('load book source for edit failed: ' + (err as Error).message);
      this.toast('书源读取失败');
    } finally {
      this.loading = false;
    }
  }

  /** 规则子实体可能为 null（没有该类规则）：统一换成空对象，字段控件才有东西可绑 */
  private fillRules(source: BookSource): void {
    this.ruleSearch = source.ruleSearch !== null ? source.ruleSearch : new SearchRule();
    this.ruleExplore = source.ruleExplore !== null ? source.ruleExplore : new ExploreRule();
    this.ruleBookInfo = source.ruleBookInfo !== null ? source.ruleBookInfo : new BookInfoRule();
    this.ruleToc = source.ruleToc !== null ? source.ruleToc : new TocRule();
    this.ruleContent = source.ruleContent !== null ? source.ruleContent : new ContentRule();
  }

  /**
   * 组装要落库的书源：先整源克隆一份（33 个字段保持原样，含 exploreScreen / ruleReview /
   * customOrder / weight / respondTime 这些本页不出控件的字段），再把 5 个规则子实体整体装回。
   * 返回的是普通实例，isValid() 可以直接调。
   */
  private buildSource(): BookSource {
    const source: BookSource = BookSource.fromJson(BookSource.toJsonObject(this.form));
    // enabledCookieJar 是上游唯一的 Boolean? 字段：JSON 里 null 会被 Gson 口径省略，
    // 来回一趟就从「不保存 Cookie」变成默认的 true。这里按草稿原值回填，保住 null。
    source.enabledCookieJar = this.form.enabledCookieJar;
    source.ruleSearch = this.searchRuleOut();
    source.ruleExplore = this.exploreRuleOut();
    source.ruleBookInfo = this.bookInfoRuleOut();
    source.ruleToc = this.tocRuleOut();
    source.ruleContent = this.contentRuleOut();
    return source;
  }

  /** 全空的规则子实体按 null 收：上游新源保存后规则列是 null，不是空对象 */
  private searchRuleOut(): SearchRule | null {
    const text: string = SearchRule.toJson(this.ruleSearch);
    return text === '{}' ? null : SearchRule.parse(text);
  }

  private exploreRuleOut(): ExploreRule | null {
    const text: string = ExploreRule.toJson(this.ruleExplore);
    return text === '{}' ? null : ExploreRule.parse(text);
  }

  private bookInfoRuleOut(): BookInfoRule | null {
    const text: string = BookInfoRule.toJson(this.ruleBookInfo);
    return text === '{}' ? null : BookInfoRule.parse(text);
  }

  private tocRuleOut(): TocRule | null {
    const text: string = TocRule.toJson(this.ruleToc);
    return text === '{}' ? null : TocRule.parse(text);
  }

  private contentRuleOut(): ContentRule | null {
    const text: string = ContentRule.toJson(this.ruleContent);
    return text === '{}' ? null : ContentRule.parse(text);
  }

  /** 有没有改动：整源 JSON 比对，与上游 BookSourceEditViewModel.kt:171-172 的 isDirty 同口径 */
  private isDirty(): boolean {
    if (!this.loaded) {
      return false;
    }
    return BookSource.toJson(this.buildSource()) !== this.baselineJson;
  }

  /** 返回（S3-C01）：有改动先问，没改动直接回 */
  private requestClose(): void {
    if (!this.isDirty()) {
      this.onBack();
      return;
    }
    const params: AlertDialogParamWithButtons = {
      title: '退出编辑',
      message: '有未保存的改动，退出后这些改动会丢失。',
      autoCancel: true,
      primaryButton: {
        value: '继续编辑',
        action: () => {
        }
      },
      secondaryButton: {
        value: '放弃改动',
        fontColor: WARN_COLOR,
        action: () => {
          this.onBack();
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  /**
   * 保存（S3-C17/S3-C28）：先按上游 BookSource.isValid()（URL 与名称都不能为空）校验，
   * 不通过就跳回基本信息 Tab 并在字段下方给出必填提示；通过则整源写库，
   * 主键改名时「先写新 URL 再删旧行」。
   */
  private async save(): Promise<void> {
    if (this.saving) {
      return;
    }
    const source: BookSource = this.buildSource();
    const urlBlank: boolean = source.bookSourceUrl.trim().length === 0;
    const nameBlank: boolean = source.bookSourceName.trim().length === 0;
    if (urlBlank || nameBlank || !source.isValid()) {
      this.urlError = urlBlank ? '书源 URL 不能为空' : '';
      this.nameError = nameBlank ? '书源名称不能为空' : '';
      this.activeTab = TAB_BASE;
      this.toast('名称和 URL 不能为空');
      return;
    }
    this.urlError = '';
    this.nameError = '';
    if (this.isDirty()) {
      // 上游：内容有变化才刷新 lastUpdateTime（排序 / 校验用），没改就保留原值
      source.lastUpdateTime = Date.now();
    }
    this.saving = true;
    try {
      await AppServices.bookSources.upsert(source);
      const oldUrl: string = this.originalUrl;
      if (oldUrl.length > 0 && oldUrl !== source.bookSourceUrl) {
        await AppServices.bookSources.delete(oldUrl);
      }
      this.originalUrl = source.bookSourceUrl;
      this.baselineJson = BookSource.toJson(source);
      this.toast('已保存');
      this.onBack();
    } catch (err) {
      Logger.error('save book source failed: ' + (err as Error).message);
      this.toast('保存失败：' + (err as Error).message);
    } finally {
      this.saving = false;
    }
  }

  @Builder
  topBar() {
    Row() {
      Text('返回')
        .width(44)
        .textAlign(TextAlign.Center)
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ top: 10, bottom: 10 })
        .accessibilityText('返回书源列表')
        .onClick(() => {
          this.requestClose();
        })

      Text(this.titleText())
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .accessibilityText(this.titleText())

      // S3-C03 占位：调试 = 保存并调试，依赖网络抓取（G1）与 JS 沙箱（G2）
      Text('调试')
        .width(40)
        .textAlign(TextAlign.Center)
        .fontSize(13)
        .fontColor(this.colors().subText)
        .opacity(PLACEHOLDER_OPACITY)
        .enabled(false)
        .padding({ top: 10, bottom: 10 })
        .accessibilityText('调试，暂不支持：保存并调试需要网络抓取与 JS 沙箱')

      Text('更多')
        .width(40)
        .textAlign(TextAlign.Center)
        .fontSize(13)
        .fontColor(this.colors().accent)
        .padding({ top: 10, bottom: 10 })
        .accessibilityText('更多操作，包含登录、搜索、Cookie、复制粘贴、分享等菜单')
        .onClick(() => {
          this.menuVisible = true;
        })

      Text(this.saving ? '保存中' : '保存')
        .width(48)
        .textAlign(TextAlign.Center)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.saving ? this.colors().subText : this.colors().accent)
        .enabled(!this.saving)
        .padding({ top: 10, bottom: 10 })
        .accessibilityText(this.saving ? '正在保存' : '保存书源')
        .onClick(() => {
          this.save();
        })
    }
    .width('100%')
    .height(TOP_BAR_HEIGHT)
    .padding({ left: 8, right: 8 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  tabChip(label: string, index: number) {
    Column() {
      Text(label)
        .fontSize(13)
        .fontWeight(this.activeTab === index ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(this.activeTab === index ? this.colors().accent : this.colors().text)
        .maxLines(1)

      Divider()
        .width(18)
        .strokeWidth(2)
        .color(this.activeTab === index ? this.colors().accent : '#00000000')
        .margin({ top: 4 })
    }
    .height(TAB_BAR_HEIGHT)
    .padding({ left: 10, right: 10 })
    .justifyContent(FlexAlign.Center)
    .accessibilityText(label + (this.activeTab === index ? '，已选中' : '，未选中'))
  }

  /** 选项卡片的标题 + 说明（静态文案，不随状态变） */
  @Builder
  optionLabel(title: string, hint: string) {
    Column({ space: 2 }) {
      Text(title)
        .fontSize(14)
        .fontColor(this.colors().text)
        .width('100%')
      Text(hint)
        .fontSize(11)
        .fontColor(this.colors().subText)
        .width('100%')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  /** 更多菜单里的一条（占位 / 未接入）：一律禁用并写出原因（规格 §9） */
  @Builder
  menuItem(title: string, tag: string, reason: string) {
    Column({ space: 3 }) {
      Text(title + '（' + tag + '）')
        .fontSize(14)
        .fontColor(this.colors().subText)
        .width('100%')
      Text(reason)
        .fontSize(11)
        .fontColor(this.colors().subText)
        .width('100%')
    }
    .width('100%')
    .padding({ top: 9, bottom: 9 })
    .opacity(PLACEHOLDER_OPACITY + 0.15)
    .enabled(false)
    .accessibilityText(title + '，' + tag + '，' + reason)
  }

  @Builder
  menuSheet() {
    Column() {
      Text('更多操作')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
        .width('100%')
        .padding({ top: 4, bottom: 6 })

      Text('下面按上游菜单顺序列出，当前都不可用：分别依赖网络抓取（G1）、JS 沙箱（G2）、'
        + 'ArkWeb 登录页（G3）、剪贴板（G5）、系统分享（G6）、Cookie 存储（G9）等尚未接入的能力。'
        + '顶栏「调试」同样是占位。')
        .fontSize(11)
        .fontColor(this.colors().subText)
        .width('100%')
        .margin({ bottom: 8 })

      Scroll() {
        Column() {
          this.menuItem('登录', '暂不支持', '保存并登录：需要 ArkWeb 登录页与登录态')
          Divider().strokeWidth(0.5).color(this.colors().background)
          this.menuItem('搜索', '暂不支持', '保存并跳搜索：需要网络抓取与在线搜索调度')
          Divider().strokeWidth(0.5).color(this.colors().background)
          this.menuItem('清除 Cookie', '暂不支持', '本源的 Cookie 存储尚未搬（G9）')
          Divider().strokeWidth(0.5).color(this.colors().background)
          this.menuItem('自动补全', '本次未接入', '上游可做：需要移植 help/RuleComplete.autoComplete')
          Divider().strokeWidth(0.5).color(this.colors().background)
          this.menuItem('复制书源', '暂不支持', '整源 JSON 写剪贴板需要剪贴板能力（G5）')
          Divider().strokeWidth(0.5).color(this.colors().background)
          this.menuItem('粘贴书源', '暂不支持', '从剪贴板读文本需要剪贴板能力（G5）')
          Divider().strokeWidth(0.5).color(this.colors().background)
          this.menuItem('设置源变量', '本次未接入', '上游可做：需要源变量 KV 存储')
          Divider().strokeWidth(0.5).color(this.colors().background)
          this.menuItem('分享', '暂不支持', '整源 JSON 走系统分享需要分享能力（G6）')
          Divider().strokeWidth(0.5).color(this.colors().background)
          this.menuItem('日志', '本次未接入', '上游可做：需要应用日志缓存与日志弹层')
          Divider().strokeWidth(0.5).color(this.colors().background)
          this.menuItem('帮助', '本次未接入', '上游可做：需要把 ruleHelp.md 搬到 rawfile/ 并渲染 Markdown')
        }
        .width('100%')
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 12, bottom: 16 })
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(this.colors().surface)
  }

  /** 基本信息（S3-F01…F13）+ 选项卡片区（S3-C20…C25） */
  @Builder
  baseTab() {
    Column() {
      // 选项卡片区：类型（下拉）+ 5 个开关
      Row() {
        this.optionLabel('类型', '文本 / 音频 / 图片 / 文件 / 视频')
        Select([{ value: '文本' }, { value: '音频' }, { value: '图片' }, { value: '文件' }, { value: '视频' }])
          .selected(this.typeIndex())
          .value(this.typeText())
          .font({ size: 13 })
          .fontColor(this.colors().text)
          .backgroundColor(this.colors().background)
          .borderRadius(8)
          .accessibilityText('书源类型，当前 ' + this.typeText())
          .onSelect((index: number) => {
            this.form.bookSourceType = index;
          })
      }
      .width('100%')
      .padding({ top: 8, bottom: 8 })

      Row() {
        this.optionLabel('启用', '关闭后不参与搜索与发现')
        Toggle({ type: ToggleType.Switch, isOn: this.form.enabled })
          .selectedColor(this.colors().accent)
          .accessibilityText('启用书源')
          .onChange((isOn: boolean) => {
            this.form.enabled = isOn;
          })
      }
      .width('100%')
      .padding({ top: 8, bottom: 8 })

      Row() {
        this.optionLabel('发现', '关闭后不出现在发现页')
        Toggle({ type: ToggleType.Switch, isOn: this.form.enabledExplore })
          .selectedColor(this.colors().accent)
          .accessibilityText('启用发现')
          .onChange((isOn: boolean) => {
            this.form.enabledExplore = isOn;
          })
      }
      .width('100%')
      .padding({ top: 8, bottom: 8 })

      Row() {
        this.optionLabel('自动保存 Cookie', '每次请求后保存 Cookie（开关本身不需要 Cookie 存储）')
        Toggle({ type: ToggleType.Switch, isOn: this.form.enabledCookieJar === true })
          .selectedColor(this.colors().accent)
          .accessibilityText('自动保存 Cookie')
          .onChange((isOn: boolean) => {
            this.form.enabledCookieJar = isOn;
          })
      }
      .width('100%')
      .padding({ top: 8, bottom: 8 })

      Row() {
        this.optionLabel('事件监听', '监听页面事件后执行回调规则')
        Toggle({ type: ToggleType.Switch, isOn: this.form.eventListener })
          .selectedColor(this.colors().accent)
          .accessibilityText('事件监听')
          .onChange((isOn: boolean) => {
            this.form.eventListener = isOn;
          })
      }
      .width('100%')
      .padding({ top: 8, bottom: 8 })

      Row() {
        this.optionLabel('自定义按钮', '由书源控制的自定义按钮')
        Toggle({ type: ToggleType.Switch, isOn: this.form.customButton })
          .selectedColor(this.colors().accent)
          .accessibilityText('自定义按钮')
          .onChange((isOn: boolean) => {
            this.form.customButton = isOn;
          })
      }
      .width('100%')
      .padding({ top: 8, bottom: 8 })
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 2, bottom: 6 })
    .backgroundColor(this.colors().surface)
    .borderRadius(10)
    .margin({ bottom: 14 })

    SourceFieldRow({
      theme: this.theme, label: '书源 URL（必填）', text: this.form.bookSourceUrl,
      placeholder: 'https://www.example.com',
      onInput: (value: string) => {
        this.form.bookSourceUrl = value;
        this.urlError = '';
      }
    })
    if (this.urlError.length > 0) {
      Text(this.urlError)
        .fontSize(11)
        .fontColor(WARN_COLOR)
        .margin({ bottom: 8 })
    }

    SourceFieldRow({
      theme: this.theme, label: '书源名称（必填）', text: this.form.bookSourceName,
      placeholder: '书源名',
      onInput: (value: string) => {
        this.form.bookSourceName = value;
        this.nameError = '';
      }
    })
    if (this.nameError.length > 0) {
      Text(this.nameError)
        .fontSize(11)
        .fontColor(WARN_COLOR)
        .margin({ bottom: 8 })
    }

    SourceFieldRow({
      theme: this.theme, label: '分组', text: this.form.bookSourceGroup ?? '',
      placeholder: '多个分组用英文逗号分隔',
      onInput: (value: string) => {
        this.form.bookSourceGroup = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '注释', text: this.form.bookSourceComment ?? '', multiline: true,
      placeholder: '给这个书源写的备注',
      onInput: (value: string) => {
        this.form.bookSourceComment = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '登录地址', text: this.form.loginUrl ?? '', jsHint: true,
      placeholder: '登录页 URL',
      onInput: (value: string) => {
        this.form.loginUrl = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '登录 UI', text: this.form.loginUi ?? '', multiline: true, jsHint: true,
      placeholder: '登录界面规则',
      onInput: (value: string) => {
        this.form.loginUi = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '登录检测 JS', text: this.form.loginCheckJs ?? '', multiline: true,
      jsHint: true, placeholder: '判断是否已登录的 JS',
      onInput: (value: string) => {
        this.form.loginCheckJs = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '封面解密 JS', text: this.form.coverDecodeJs ?? '', multiline: true,
      jsHint: true, placeholder: '解密封面 bytes 的 JS',
      onInput: (value: string) => {
        this.form.coverDecodeJs = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '详情页 URL 正则', text: this.form.bookUrlPattern ?? '',
      placeholder: '用来判断链接是否属于本书源',
      onInput: (value: string) => {
        this.form.bookUrlPattern = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '请求头', text: this.form.header ?? '', multiline: true, jsHint: true,
      placeholder: '每行一个 Key:Value',
      onInput: (value: string) => {
        this.form.header = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '变量说明', text: this.form.variableComment ?? '', multiline: true,
      placeholder: '源变量的说明',
      onInput: (value: string) => {
        this.form.variableComment = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '并发率', text: this.form.concurrentRate ?? '', numeric: true,
      placeholder: '如 10；留空表示不限',
      onInput: (value: string) => {
        this.form.concurrentRate = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: 'jsLib', text: this.form.jsLib ?? '', multiline: true, jsHint: true,
      placeholder: '书源公共 JS 库',
      onInput: (value: string) => {
        this.form.jsLib = textOrNull(value);
      }
    })
  }

  /** 搜索（S3-F14…F24）：搜索 URL + SearchRule 的 10 个字段 */
  @Builder
  searchTab() {
    SourceFieldRow({
      theme: this.theme, label: '搜索 URL', text: this.form.searchUrl ?? '', multiline: true,
      placeholder: '含 {{key}} 与 {{page}} 的搜索地址',
      onInput: (value: string) => {
        this.form.searchUrl = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '校验关键字', text: this.ruleSearch.checkKeyWord ?? '',
      placeholder: '搜索结果里必须出现的关键字',
      onInput: (value: string) => {
        this.ruleSearch.checkKeyWord = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '书籍列表', text: this.ruleSearch.bookList ?? '', multiline: true,
      placeholder: '搜索结果的书籍列表规则',
      onInput: (value: string) => {
        this.ruleSearch.bookList = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '书名', text: this.ruleSearch.name ?? '',
      onInput: (value: string) => {
        this.ruleSearch.name = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '作者', text: this.ruleSearch.author ?? '',
      onInput: (value: string) => {
        this.ruleSearch.author = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '分类', text: this.ruleSearch.kind ?? '',
      onInput: (value: string) => {
        this.ruleSearch.kind = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '字数', text: this.ruleSearch.wordCount ?? '',
      onInput: (value: string) => {
        this.ruleSearch.wordCount = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '最新章节', text: this.ruleSearch.lastChapter ?? '',
      onInput: (value: string) => {
        this.ruleSearch.lastChapter = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '简介', text: this.ruleSearch.intro ?? '',
      onInput: (value: string) => {
        this.ruleSearch.intro = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '封面 URL', text: this.ruleSearch.coverUrl ?? '',
      onInput: (value: string) => {
        this.ruleSearch.coverUrl = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '详情页 URL', text: this.ruleSearch.bookUrl ?? '',
      onInput: (value: string) => {
        this.ruleSearch.bookUrl = textOrNull(value);
      }
    })
  }

  /** 发现（S3-F25…F36，含上游折进本 Tab 的 homepageModules） */
  @Builder
  exploreTab() {
    SourceFieldRow({
      theme: this.theme, label: '发现 URL', text: this.form.exploreUrl ?? '', multiline: true,
      placeholder: '发现页的 JSON 或地址列表',
      onInput: (value: string) => {
        this.form.exploreUrl = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '书籍列表', text: this.ruleExplore.bookList ?? '', multiline: true,
      placeholder: '发现结果的书籍列表规则',
      onInput: (value: string) => {
        this.ruleExplore.bookList = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '书名', text: this.ruleExplore.name ?? '',
      onInput: (value: string) => {
        this.ruleExplore.name = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '作者', text: this.ruleExplore.author ?? '',
      onInput: (value: string) => {
        this.ruleExplore.author = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '分类', text: this.ruleExplore.kind ?? '',
      onInput: (value: string) => {
        this.ruleExplore.kind = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '字数', text: this.ruleExplore.wordCount ?? '',
      onInput: (value: string) => {
        this.ruleExplore.wordCount = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '最新章节', text: this.ruleExplore.lastChapter ?? '',
      onInput: (value: string) => {
        this.ruleExplore.lastChapter = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '简介', text: this.ruleExplore.intro ?? '',
      onInput: (value: string) => {
        this.ruleExplore.intro = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '封面 URL', text: this.ruleExplore.coverUrl ?? '',
      onInput: (value: string) => {
        this.ruleExplore.coverUrl = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '详情页 URL', text: this.ruleExplore.bookUrl ?? '',
      onInput: (value: string) => {
        this.ruleExplore.bookUrl = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '翻页参数名', text: this.ruleExplore.pageParam ?? '',
      placeholder: '留空按 page 处理',
      onInput: (value: string) => {
        this.ruleExplore.pageParam = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '首页模块（JSON）', text: this.form.homepageModules ?? '', multiline: true,
      placeholder: '首页模块定义，JSON 数组',
      onInput: (value: string) => {
        this.form.homepageModules = textOrNull(value);
      }
    })
  }

  /** 详情（S3-F37…F48） */
  @Builder
  infoTab() {
    SourceFieldRow({
      theme: this.theme, label: '详情页初始化', text: this.ruleBookInfo.init ?? '', multiline: true,
      placeholder: '进入详情页后先执行的规则',
      onInput: (value: string) => {
        this.ruleBookInfo.init = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '书名', text: this.ruleBookInfo.name ?? '',
      onInput: (value: string) => {
        this.ruleBookInfo.name = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '作者', text: this.ruleBookInfo.author ?? '',
      onInput: (value: string) => {
        this.ruleBookInfo.author = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '分类', text: this.ruleBookInfo.kind ?? '',
      onInput: (value: string) => {
        this.ruleBookInfo.kind = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '字数', text: this.ruleBookInfo.wordCount ?? '',
      onInput: (value: string) => {
        this.ruleBookInfo.wordCount = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '最新章节', text: this.ruleBookInfo.lastChapter ?? '',
      onInput: (value: string) => {
        this.ruleBookInfo.lastChapter = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '简介', text: this.ruleBookInfo.intro ?? '',
      onInput: (value: string) => {
        this.ruleBookInfo.intro = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '封面 URL', text: this.ruleBookInfo.coverUrl ?? '',
      onInput: (value: string) => {
        this.ruleBookInfo.coverUrl = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '目录页 URL', text: this.ruleBookInfo.tocUrl ?? '',
      onInput: (value: string) => {
        this.ruleBookInfo.tocUrl = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '可重命名', text: this.ruleBookInfo.canReName ?? '',
      onInput: (value: string) => {
        this.ruleBookInfo.canReName = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '下载地址规则', text: this.ruleBookInfo.downloadUrls ?? '', multiline: true,
      onInput: (value: string) => {
        this.ruleBookInfo.downloadUrls = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '相关书籍', text: this.ruleBookInfo.relatedBooks ?? '',
      onInput: (value: string) => {
        this.ruleBookInfo.relatedBooks = textOrNull(value);
      }
    })
  }

  /** 目录（S3-F49…F58） */
  @Builder
  tocTab() {
    SourceFieldRow({
      theme: this.theme, label: '更新前置 JS', text: this.ruleToc.preUpdateJs ?? '', multiline: true,
      jsHint: true, placeholder: '更新目录前执行的 JS',
      onInput: (value: string) => {
        this.ruleToc.preUpdateJs = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '目录列表', text: this.ruleToc.chapterList ?? '', multiline: true,
      placeholder: '章节列表规则',
      onInput: (value: string) => {
        this.ruleToc.chapterList = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '章节名称', text: this.ruleToc.chapterName ?? '',
      onInput: (value: string) => {
        this.ruleToc.chapterName = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '章节 URL', text: this.ruleToc.chapterUrl ?? '',
      onInput: (value: string) => {
        this.ruleToc.chapterUrl = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '格式化 JS', text: this.ruleToc.formatJs ?? '', multiline: true,
      jsHint: true, placeholder: '整理章节名的 JS',
      onInput: (value: string) => {
        this.ruleToc.formatJs = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '是否卷', text: this.ruleToc.isVolume ?? '',
      onInput: (value: string) => {
        this.ruleToc.isVolume = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '章节信息', text: this.ruleToc.updateTime ?? '',
      onInput: (value: string) => {
        this.ruleToc.updateTime = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '是否 VIP', text: this.ruleToc.isVip ?? '',
      onInput: (value: string) => {
        this.ruleToc.isVip = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '是否购买', text: this.ruleToc.isPay ?? '',
      onInput: (value: string) => {
        this.ruleToc.isPay = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '下一页目录 URL', text: this.ruleToc.nextTocUrl ?? '',
      onInput: (value: string) => {
        this.ruleToc.nextTocUrl = textOrNull(value);
      }
    })
  }

  /** 正文（S3-F59…F69） */
  @Builder
  contentTab() {
    SourceFieldRow({
      theme: this.theme, label: '正文', text: this.ruleContent.content ?? '', multiline: true,
      placeholder: '正文内容规则',
      onInput: (value: string) => {
        this.ruleContent.content = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '副文内容', text: this.ruleContent.subContent ?? '', multiline: true,
      placeholder: '拼接在正文后面的内容规则',
      onInput: (value: string) => {
        this.ruleContent.subContent = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '章节名称（正文内取）', text: this.ruleContent.title ?? '',
      placeholder: '有些网站只能在正文里取标题',
      onInput: (value: string) => {
        this.ruleContent.title = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '下一页正文', text: this.ruleContent.nextContentUrl ?? '',
      onInput: (value: string) => {
        this.ruleContent.nextContentUrl = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '网页 JS', text: this.ruleContent.webJs ?? '', multiline: true,
      jsHint: true, placeholder: '在网页环境里执行的 JS',
      onInput: (value: string) => {
        this.ruleContent.webJs = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '源码正则', text: this.ruleContent.sourceRegex ?? '', multiline: true,
      placeholder: '从网页源码里截取正文的正则',
      onInput: (value: string) => {
        this.ruleContent.sourceRegex = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '替换正则', text: this.ruleContent.replaceRegex ?? '', multiline: true,
      placeholder: '正文净化替换规则',
      onInput: (value: string) => {
        this.ruleContent.replaceRegex = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '图片样式', text: this.ruleContent.imageStyle ?? '',
      placeholder: '留空默认居中，FULL 表示最大宽度',
      onInput: (value: string) => {
        this.ruleContent.imageStyle = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '图片解密 JS', text: this.ruleContent.imageDecode ?? '', multiline: true,
      jsHint: true, placeholder: '图片 bytes 二次解密的 JS',
      onInput: (value: string) => {
        this.ruleContent.imageDecode = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: '购买操作', text: this.ruleContent.payAction ?? '', jsHint: true,
      placeholder: 'JS 或含 {{js}} 的 URL',
      onInput: (value: string) => {
        this.ruleContent.payAction = textOrNull(value);
      }
    })

    SourceFieldRow({
      theme: this.theme, label: 'callBackJs', text: this.ruleContent.callBackJs ?? '', multiline: true,
      jsHint: true, placeholder: '监听到事件后执行的回调 JS',
      onInput: (value: string) => {
        this.ruleContent.callBackJs = textOrNull(value);
      }
    })
  }

  /** 单个 Tab 的内容：外层统一滚动，Tab 之间可左右滑（S3-C16，由 Tabs 提供） */
  @Builder
  tabPage(index: number) {
    Scroll() {
      Column() {
        if (index === 0) {
          this.baseTab()
        } else if (index === 1) {
          this.searchTab()
        } else if (index === 2) {
          this.exploreTab()
        } else if (index === 3) {
          this.infoTab()
        } else if (index === 4) {
          this.tocTab()
        } else {
          this.contentTab()
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 16, right: 16, top: 10, bottom: 24 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
  }

  /** 6 个 Tab + 左右滑动（S3-C15/C16）。上游没有「首页」Tab，这里也没有 */
  @Builder
  tabArea() {
    Tabs({ barPosition: BarPosition.Start, index: this.activeTab }) {
      TabContent() {
        this.tabPage(0)
      }.tabBar(this.tabChip('基本信息', 0))

      TabContent() {
        this.tabPage(1)
      }.tabBar(this.tabChip('搜索', 1))

      TabContent() {
        this.tabPage(2)
      }.tabBar(this.tabChip('发现', 2))

      TabContent() {
        this.tabPage(3)
      }.tabBar(this.tabChip('详情', 3))

      TabContent() {
        this.tabPage(4)
      }.tabBar(this.tabChip('目录', 4))

      TabContent() {
        this.tabPage(5)
      }.tabBar(this.tabChip('正文', 5))
    }
    .barMode(BarMode.Scrollable)
    .barWidth('100%')
    .barHeight(TAB_BAR_HEIGHT)
    .barBackgroundColor(this.colors().surface)
    .scrollable(true)
    .animationDuration(200)
    .width('100%')
    .layoutWeight(1)
    .onChange((index: number) => {
      this.activeTab = index;
    })
  }

  build() {
    Column() {
      this.topBar()

      if (this.loading) {
        Column() {
          LoadingProgress()
            .width(36)
            .height(36)
            .color(this.colors().accent)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        this.tabArea()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
    .bindSheet(this.menuVisible, this.menuSheet(), {
      height: 480,
      dragBar: true,
      showClose: false,
      backgroundColor: this.colors().surface,
      onDisappear: () => {
        this.menuVisible = false;
      }
    })
  }
}
