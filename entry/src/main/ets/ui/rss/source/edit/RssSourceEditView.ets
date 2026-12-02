/**
 * RSS 源编辑页 —— 上游 ui/rss/source/edit/RssSourceEditScreen.kt（104 行）+ RssSourceEditViewModel.kt（151 行）。
 *
 * 上游把字段分成「基本信息 / 规则 / 网页」等分组，编辑完由 ViewModel 写库并把新源回传给上一个页面；
 * 本端用 Tabs（基本信息 / 列表与文章规则 / 网页与请求）承载同样的字段，保存时整体 update/insert。
 *
 * 字段与 RssSource 实体一一对应；空串存 null（上游 Gson/Room 对空串与 null 的读写口径在编辑场景等价）。
 * 上游的「从剪贴板导入源」「测试源（调试页）」「导入登录」入口没有搬：前者是宿主剪贴板能力，
 * 后者依赖 ui/rss/source/debug（Rss 调试事件流尚未移植），本页不提供假按钮。
 */
import { ReadTheme } from '../../../../common/Constants';
import { RssSource } from '../../../../data/entities/RssSource';
import { RssSourceDao } from '../../../../data/dao/RssSourceDao';
import { AppTheme, ThemeColors } from '../../../../view/Theme';
import { RssModule } from '../../RssModule';
import { HosColors, HosType, HosSpacing } from '../../../theme/HosTokens';

const TOP_BAR_HEIGHT: number = 52;
const WARN_COLOR: ResourceColor = HosColors.warning;

@Component
export struct RssSourceEditView {
  @Prop theme: number = ReadTheme.LIGHT;
  /** 空串 = 新建 */
  @Prop sourceUrl: string = '';
  onBack: () => void = () => {};
  onSaved: (sourceUrl: string) => void = () => {};

  @State loaded: boolean = false;
  @State activeTab: number = 0;
  @State errorMessage: string = '';

  @State name: string = '';
  @State url: string = '';
  @State group: string = '';
  @State icon: string = '';
  @State comment: string = '';
  @State sourceEnabled: boolean = true;
  @State type: number = 0;
  @State articleStyle: number = 0;
  @State singleUrl: boolean = false;
  @State customOrder: number = 0;
  @State sortUrl: string = '';
  @State searchUrl: string = '';
  @State ruleArticles: string = '';
  @State ruleNextPage: string = '';
  @State ruleTitle: string = '';
  @State rulePubDate: string = '';
  @State ruleDescription: string = '';
  @State ruleImage: string = '';
  @State ruleLink: string = '';
  @State ruleContent: string = '';
  @State header: string = '';
  @State enableJs: boolean = true;
  @State loadWithBaseUrl: boolean = true;
  @State style: string = '';
  @State injectJs: string = '';
  @State preloadJs: string = '';
  @State startHtml: string = '';
  @State startStyle: string = '';
  @State startJs: string = '';
  @State contentWhitelist: string = '';
  @State contentBlacklist: string = '';
  @State redirectPolicy: string = 'ASK_CROSS_ORIGIN';
  @State loginUrl: string = '';
  @State loginUi: string = '';
  @State loginCheckJs: string = '';
  @State jsLib: string = '';
  @State concurrentRate: string = '';
  @State variableComment: string = '';
  @State preload: boolean = false;
  @State cacheFirst: boolean = false;
  @State showWebLog: boolean = false;

  private dao: RssSourceDao | null = null;
  private original: RssSource | null = null;

  aboutToAppear(): void {
    this.loadSource();
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private async loadSource(): Promise<void> {
    try {
      this.dao = RssModule.sources;
    } catch (err) {
      this.errorMessage = '数据库未就绪：' + (err as Error).message;
      this.loaded = true;
      return;
    }
    if (this.sourceUrl.length === 0) {
      this.loaded = true;
      return;
    }
    const source: RssSource | null = await this.dao.getByKey(this.sourceUrl);
    if (source === null) {
      this.errorMessage = '订阅源不存在：' + this.sourceUrl;
      this.loaded = true;
      return;
    }
    this.original = source;
    this.name = source.sourceName;
    this.url = source.sourceUrl;
    this.group = source.sourceGroup ?? '';
    this.icon = source.sourceIcon;
    this.comment = source.sourceComment ?? '';
    this.sourceEnabled = source.enabled;
    this.type = source.type;
    this.articleStyle = source.articleStyle;
    this.singleUrl = source.singleUrl;
    this.customOrder = source.customOrder;
    this.sortUrl = source.sortUrl ?? '';
    this.searchUrl = source.searchUrl ?? '';
    this.ruleArticles = source.ruleArticles ?? '';
    this.ruleNextPage = source.ruleNextPage ?? '';
    this.ruleTitle = source.ruleTitle ?? '';
    this.rulePubDate = source.rulePubDate ?? '';
    this.ruleDescription = source.ruleDescription ?? '';
    this.ruleImage = source.ruleImage ?? '';
    this.ruleLink = source.ruleLink ?? '';
    this.ruleContent = source.ruleContent ?? '';
    this.header = source.header ?? '';
    this.enableJs = source.enableJs;
    this.loadWithBaseUrl = source.loadWithBaseUrl;
    this.style = source.style ?? '';
    this.injectJs = source.injectJs ?? '';
    this.preloadJs = source.preloadJs ?? '';
    this.startHtml = source.startHtml ?? '';
    this.startStyle = source.startStyle ?? '';
    this.startJs = source.startJs ?? '';
    this.contentWhitelist = source.contentWhitelist ?? '';
    this.contentBlacklist = source.contentBlacklist ?? '';
    this.redirectPolicy = source.redirectPolicy;
    this.loginUrl = source.loginUrl ?? '';
    this.loginUi = source.loginUi ?? '';
    this.loginCheckJs = source.loginCheckJs ?? '';
    this.jsLib = source.jsLib ?? '';
    this.concurrentRate = source.concurrentRate ?? '';
    this.variableComment = source.variableComment ?? '';
    this.preload = source.preload;
    this.cacheFirst = source.cacheFirst;
    this.showWebLog = source.showWebLog;
    this.loaded = true;
  }

  private nullIfBlank(value: string): string | null {
    return value.trim().length === 0 ? null : value;
  }

  private async save(): Promise<void> {
    const dao: RssSourceDao | null = this.dao;
    if (dao === null) {
      return;
    }
    if (this.name.trim().length === 0) {
      this.toast('名称不能为空');
      this.activeTab = 0;
      return;
    }
    if (this.url.trim().length === 0 || !/^https?:\/\//i.test(this.url.trim())) {
      this.toast('地址必须以 http:// 或 https:// 开头');
      this.activeTab = 0;
      return;
    }
    const source: RssSource = this.original === null ? new RssSource() : this.original;
    source.sourceUrl = this.url.trim();
    source.sourceName = this.name.trim();
    source.sourceGroup = this.nullIfBlank(this.group);
    source.sourceIcon = this.icon;
    source.sourceComment = this.nullIfBlank(this.comment);
    source.enabled = this.sourceEnabled;
    source.type = this.type;
    source.articleStyle = this.articleStyle;
    source.singleUrl = this.singleUrl;
    source.customOrder = this.customOrder;
    source.sortUrl = this.nullIfBlank(this.sortUrl);
    source.searchUrl = this.nullIfBlank(this.searchUrl);
    source.ruleArticles = this.nullIfBlank(this.ruleArticles);
    source.ruleNextPage = this.nullIfBlank(this.ruleNextPage);
    source.ruleTitle = this.nullIfBlank(this.ruleTitle);
    source.rulePubDate = this.nullIfBlank(this.rulePubDate);
    source.ruleDescription = this.nullIfBlank(this.ruleDescription);
    source.ruleImage = this.nullIfBlank(this.ruleImage);
    source.ruleLink = this.nullIfBlank(this.ruleLink);
    source.ruleContent = this.nullIfBlank(this.ruleContent);
    source.header = this.nullIfBlank(this.header);
    source.enableJs = this.enableJs;
    source.loadWithBaseUrl = this.loadWithBaseUrl;
    source.style = this.nullIfBlank(this.style);
    source.injectJs = this.nullIfBlank(this.injectJs);
    source.preloadJs = this.nullIfBlank(this.preloadJs);
    source.startHtml = this.nullIfBlank(this.startHtml);
    source.startStyle = this.nullIfBlank(this.startStyle);
    source.startJs = this.nullIfBlank(this.startJs);
    source.contentWhitelist = this.nullIfBlank(this.contentWhitelist);
    source.contentBlacklist = this.nullIfBlank(this.contentBlacklist);
    source.redirectPolicy = this.redirectPolicy.trim().length === 0 ? 'ASK_CROSS_ORIGIN' : this.redirectPolicy.trim();
    source.loginUrl = this.nullIfBlank(this.loginUrl);
    source.loginUi = this.nullIfBlank(this.loginUi);
    source.loginCheckJs = this.nullIfBlank(this.loginCheckJs);
    source.jsLib = this.nullIfBlank(this.jsLib);
    source.concurrentRate = this.nullIfBlank(this.concurrentRate);
    source.variableComment = this.nullIfBlank(this.variableComment);
    source.preload = this.preload;
    source.cacheFirst = this.cacheFirst;
    source.showWebLog = this.showWebLog;
    try {
      const old: RssSource | null = await dao.getByKey(source.sourceUrl);
      if (old === null) {
        await dao.insert(source);
      } else {
        await dao.update(source);
      }
      this.toast('已保存');
      this.onSaved(source.sourceUrl);
    } catch (err) {
      this.toast('保存失败：' + (err as Error).message);
    }
  }

  private confirmDelete(): void {
    const params: AlertDialogParamWithButtons = {
      title: '删除订阅源',
      message: '确定删除「' + this.name + '」吗？删除后无法恢复。',
      autoCancel: true,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除',
        fontColor: WARN_COLOR,
        action: () => {
          this.deleteSource();
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  private async deleteSource(): Promise<void> {
    const dao: RssSourceDao | null = this.dao;
    if (dao === null) {
      return;
    }
    try {
      await dao.deleteByUrl(this.url);
      this.toast('已删除');
      this.onBack();
    } catch (err) {
      this.toast('删除失败：' + (err as Error).message);
    }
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
      Text(this.sourceUrl.length === 0 ? '新建订阅源' : '编辑订阅源')
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .fontSize(HosType.title4)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
        .maxLines(1)
      Row({ space: HosSpacing.sm }) {
        if (this.sourceUrl.length > 0) {
          Text('删除')
            .fontSize(HosType.body2)
            .fontColor(WARN_COLOR)
            .padding(6)
            .accessibilityText('删除订阅源')
            .onClick(() => {
              this.confirmDelete();
            })
        }
        Text('保存')
          .fontSize(HosType.body2)
          .fontColor(this.colors().accent)
          .padding(6)
          .accessibilityText('保存订阅源')
          .onClick(() => {
            this.save();
          })
      }
      .width(110)
      .justifyContent(FlexAlign.End)
    }
    .width('100%')
    .height(TOP_BAR_HEIGHT)
    .padding({ left: 10, right: 10 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  labelText(label: string, hint: string) {
    Column() {
      Text(label)
        .fontSize(HosType.body3)
        .fontColor(this.colors().subText)
        .width('100%')
      Text(hint)
        .fontSize(HosType.caption)
        .fontColor(this.colors().subText)
        .width('100%')
        .margin({ top: 1 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .margin({ top: 10 })
  }

  @Builder
  basicTab() {
    Scroll() {
      Column() {
        this.labelText('名称', '显示在订阅源列表与分类页标题')
        TextInput({ text: $$this.name })
          .width('100%')
          .constraintSize({ minHeight: 38 })
          .fontSize(HosType.body2)
          .backgroundColor(this.colors().background)
          .onChange((value: string) => {
            this.name = value;
          })
        this.labelText('地址', 'http(s):// 开头，单 URL 源就是订阅源地址')
        TextInput({ text: $$this.url })
          .width('100%')
          .constraintSize({ minHeight: 38 })
          .fontSize(HosType.body2)
          .backgroundColor(this.colors().background)
          .onChange((value: string) => {
            this.url = value;
          })
        this.labelText('分组', '逗号分隔；为空 = 未分组')
        TextInput({ text: $$this.group })
          .width('100%')
          .constraintSize({ minHeight: 38 })
          .fontSize(HosType.body2)
          .backgroundColor(this.colors().background)
          .onChange((value: string) => {
            this.group = value;
          })
        this.labelText('图标', '图片直链')
        TextInput({ text: $$this.icon })
          .width('100%')
          .constraintSize({ minHeight: 38 })
          .fontSize(HosType.body2)
          .backgroundColor(this.colors().background)
          .onChange((value: string) => {
            this.icon = value;
          })
        this.labelText('注释', '仅本页与导入导出使用')
        TextInput({ text: $$this.comment })
          .width('100%')
          .constraintSize({ minHeight: 38 })
          .fontSize(HosType.body2)
          .backgroundColor(this.colors().background)
          .onChange((value: string) => {
            this.comment = value;
          })
        this.labelText('分类地址 sortUrl', '普通串按 && 或换行切「名称::地址」；也可以是 JSON 对象或 @js:')
        TextInput({ text: $$this.sortUrl })
          .width('100%')
          .constraintSize({ minHeight: 38 })
          .fontSize(HosType.body2)
          .backgroundColor(this.colors().background)
          .onChange((value: string) => {
            this.sortUrl = value;
          })
        this.labelText('搜索地址 searchUrl', '留空 = 不支持搜索')
        TextInput({ text: $$this.searchUrl })
          .width('100%')
          .constraintSize({ minHeight: 38 })
          .fontSize(HosType.body2)
          .backgroundColor(this.colors().background)
          .onChange((value: string) => {
            this.searchUrl = value;
          })
        Row({ space: HosSpacing.md }) {
          Column() {
            Text('启用').fontSize(HosType.body2).fontColor(this.colors().text)
            Toggle({ type: ToggleType.Switch, isOn: this.sourceEnabled })
              .selectedColor(this.colors().accent)
              .onChange((isOn: boolean) => {
                this.sourceEnabled = isOn;
              })
          }
          .alignItems(HorizontalAlign.Start)
          Column() {
            Text('单 URL 源').fontSize(HosType.body2).fontColor(this.colors().text)
            Toggle({ type: ToggleType.Switch, isOn: this.singleUrl })
              .selectedColor(this.colors().accent)
              .onChange((isOn: boolean) => {
                this.singleUrl = isOn;
              })
          }
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .margin({ top: 14 })

        this.labelText('列表样式 articleStyle', '0 列表 / 1 大卡片 / 2 网格 / 3 瀑布流（阅读页切换会写回）')
        TextInput({ text: this.articleStyle.toString() })
          .width('100%')
          .constraintSize({ minHeight: 38 })
          .fontSize(HosType.body2)
          .type(InputType.Number)
          .backgroundColor(this.colors().background)
          .onChange((value: string) => {
            const parsed: number = Number(value);
            this.articleStyle = Number.isFinite(parsed) ? parsed : 0;
          })
        this.labelText('类型 type', '0 网页 / 1 图片 / 2 视频')
        TextInput({ text: this.type.toString() })
          .width('100%')
          .constraintSize({ minHeight: 38 })
          .fontSize(HosType.body2)
          .type(InputType.Number)
          .backgroundColor(this.colors().background)
          .onChange((value: string) => {
            const parsed: number = Number(value);
            this.type = Number.isFinite(parsed) ? parsed : 0;
          })
        this.labelText('排序号 customOrder', '越小越靠前')
        TextInput({ text: this.customOrder.toString() })
          .width('100%')
          .constraintSize({ minHeight: 38 })
          .fontSize(HosType.body2)
          .type(InputType.Number)
          .backgroundColor(this.colors().background)
          .onChange((value: string) => {
            const parsed: number = Number(value);
            this.customOrder = Number.isFinite(parsed) ? parsed : 0;
          })
        Blank().height(24)
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  ruleField(label: string, value: string, onChange: (value: string) => void) {
    Column() {
      Text(label)
        .fontSize(HosType.body3)
        .fontColor(this.colors().subText)
        .width('100%')
      TextInput({ text: value })
        .width('100%')
        .constraintSize({ minHeight: 38 })
        .fontSize(HosType.body2)
        .backgroundColor(this.colors().background)
        .onChange(onChange)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .margin({ top: 10 })
  }

  @Builder
  ruleTab() {
    Scroll() {
      Column() {
        this.ruleField('列表规则 ruleArticles', this.ruleArticles, (value: string): void => {
          this.ruleArticles = value;
        })
        this.ruleField('下一页规则 ruleNextPage', this.ruleNextPage, (value: string): void => {
          this.ruleNextPage = value;
        })
        this.ruleField('标题规则 ruleTitle', this.ruleTitle, (value: string): void => {
          this.ruleTitle = value;
        })
        this.ruleField('日期规则 rulePubDate', this.rulePubDate, (value: string): void => {
          this.rulePubDate = value;
        })
        this.ruleField('描述规则 ruleDescription', this.ruleDescription, (value: string): void => {
          this.ruleDescription = value;
        })
        this.ruleField('图片规则 ruleImage', this.ruleImage, (value: string): void => {
          this.ruleImage = value;
        })
        this.ruleField('链接规则 ruleLink', this.ruleLink, (value: string): void => {
          this.ruleLink = value;
        })
        this.ruleField('正文规则 ruleContent', this.ruleContent, (value: string): void => {
          this.ruleContent = value;
        })
        this.labelText('规则语法', '与书源同源：CSS/@text/@href、@Json:$..、@js:、@put/@get、## 正则；空列表规则走 RSS 默认解析器')
        Blank().height(24)
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  webTab() {
    Scroll() {
      Column() {
        this.ruleField('请求头 header', this.header, (value: string): void => {
          this.header = value;
        })
        this.ruleField('正文白名单 contentWhitelist', this.contentWhitelist, (value: string): void => {
          this.contentWhitelist = value;
        })
        this.ruleField('正文黑名单 contentBlacklist', this.contentBlacklist, (value: string): void => {
          this.contentBlacklist = value;
        })
        this.ruleField('网页样式 style', this.style, (value: string): void => {
          this.style = value;
        })
        this.ruleField('预注入 preloadJs', this.preloadJs, (value: string): void => {
          this.preloadJs = value;
        })
        this.ruleField('注入 injectJs', this.injectJs, (value: string): void => {
          this.injectJs = value;
        })
        this.ruleField('起始页 startHtml', this.startHtml, (value: string): void => {
          this.startHtml = value;
        })
        this.ruleField('起始页样式 startStyle', this.startStyle, (value: string): void => {
          this.startStyle = value;
        })
        this.ruleField('起始页 js startJs', this.startJs, (value: string): void => {
          this.startJs = value;
        })
        this.ruleField('登录地址 loginUrl', this.loginUrl, (value: string): void => {
          this.loginUrl = value;
        })
        this.ruleField('登录检测 loginCheckJs', this.loginCheckJs, (value: string): void => {
          this.loginCheckJs = value;
        })
        this.ruleField('js 库 jsLib', this.jsLib, (value: string): void => {
          this.jsLib = value;
        })
        this.ruleField('并发率 concurrentRate', this.concurrentRate, (value: string): void => {
          this.concurrentRate = value;
        })
        this.ruleField('变量说明 variableComment', this.variableComment, (value: string): void => {
          this.variableComment = value;
        })
        this.ruleField('重定向策略 redirectPolicy', this.redirectPolicy, (value: string): void => {
          this.redirectPolicy = value;
        })
        Row({ space: HosSpacing.md }) {
          Column() {
            Text('启用 JS').fontSize(HosType.body2).fontColor(this.colors().text)
            Toggle({ type: ToggleType.Switch, isOn: this.enableJs })
              .selectedColor(this.colors().accent)
              .onChange((isOn: boolean) => {
                this.enableJs = isOn;
              })
          }
          .alignItems(HorizontalAlign.Start)
          Column() {
            Text('带 baseUrl 加载').fontSize(HosType.body2).fontColor(this.colors().text)
            Toggle({ type: ToggleType.Switch, isOn: this.loadWithBaseUrl })
              .selectedColor(this.colors().accent)
              .onChange((isOn: boolean) => {
                this.loadWithBaseUrl = isOn;
              })
          }
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .margin({ top: 14 })
        Row({ space: HosSpacing.md }) {
          Column() {
            Text('预加载').fontSize(HosType.body2).fontColor(this.colors().text)
            Toggle({ type: ToggleType.Switch, isOn: this.preload })
              .selectedColor(this.colors().accent)
              .onChange((isOn: boolean) => {
                this.preload = isOn;
              })
          }
          .alignItems(HorizontalAlign.Start)
          Column() {
            Text('优先缓存').fontSize(HosType.body2).fontColor(this.colors().text)
            Toggle({ type: ToggleType.Switch, isOn: this.cacheFirst })
              .selectedColor(this.colors().accent)
              .onChange((isOn: boolean) => {
                this.cacheFirst = isOn;
              })
          }
          .alignItems(HorizontalAlign.Start)
          Column() {
            Text('网页日志').fontSize(HosType.body2).fontColor(this.colors().text)
            Toggle({ type: ToggleType.Switch, isOn: this.showWebLog })
              .selectedColor(this.colors().accent)
              .onChange((isOn: boolean) => {
                this.showWebLog = isOn;
              })
          }
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .margin({ top: 14 })
        Blank().height(24)
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .layoutWeight(1)
  }

  build() {
    Column() {
      this.topBar()
      if (!this.loaded) {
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
        Tabs({ index: this.activeTab }) {
          TabContent() {
            this.basicTab()
          }
          .tabBar('基本信息')

          TabContent() {
            this.ruleTab()
          }
          .tabBar('列表与文章规则')

          TabContent() {
            this.webTab()
          }
          .tabBar('网页与请求')
        }
        .onChange((index: number) => {
          this.activeTab = index;
        })
        .layoutWeight(1)
        .backgroundColor(this.colors().background)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
  }
}
