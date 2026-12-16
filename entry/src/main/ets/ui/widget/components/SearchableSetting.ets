import { ReadTheme } from '../../../common/Constants';
import { WidgetColors } from '../WidgetTheme';
import { hasText, a11yText } from '../WidgetText';
import { HosColors, HosRadius, HosType } from '../../theme/HosTokens';
/**
 * 设置项搜索定位。上游：feature/settings/search/
 *   SearchableSettingsList.kt —— SearchableSetting(id, content)（全上游 165 处调用，频次第一）
 *   SettingSearchTarget.kt —— 命中后 bringIntoView + 1200ms 两段闪烁高亮（42 处）
 *   SearchableSettingsList —— 列表容器：按搜索命中的分组索引滚动（14 处）
 *
 * ⚠ 与 W2 索引的分工（Lead 明确要求：看 W2 怎么做，别另造一套）
 *   索引只有一套：W2 的 SettingSpec（ui/config/search/SettingSpec.ets）+ 各屏导出的
 *   XXX_SETTING_SPECS + SettingsSearchCatalog 聚合。**本文件不建任何索引表、不存标题文案**。
 *   本文件只补「跳转后定位」这半边能力：
 *     搜索页在 ConfigNav.push(entry.route) 之前调用 SettingsSearchJump.request(entry.id)，
 *     目标页把每个设置行包进 SearchableSetting({ settingId: spec.id })，命中即闪烁高亮。
 *   W2 目前只做到「跳到页面根」，这一步接上后就与上游行为对齐。
 *
 * ⚠ 与上游的能力差异（不是漏洞，写清楚免得后面有人以为是 bug）
 *   上游用 BringIntoViewRequester 精确滚动到行；ArkUI 的 Scroll 没有按索引定位 API
 *   （List 才有 scrollToIndex，而 W2 的设置页是 Column 分组结构），所以「滚动」这一半留给页面
 *   自己：SettingSearchTarget 在命中时回调 onLocated，页面拿它配合自己的 Scroller 滚动；
 *   组件只负责「高亮 + 已定位语义」这一半。
 *
 * 文本：按 Lead 要求一律留参数（settings_search_located / settings_search_unavailable 等资源
 * 到位后由调用方传 $r('app.string.xxx')）。
 */

/** 跳转请求的 AppStorage 键（装饰器只认字面量，这里集中说明） */
export class SettingsSearchJumpKeys {
  /** 目标设置项 id（与 W2 SettingSpec.id / 上游 SearchableSetting(id) 同一套 id） */
  static readonly ID: string = 'widgetSearchTargetId';
  /** 请求序号：同一 id 连续请求也能触发一次定位 */
  static readonly SEQ: string = 'widgetSearchTargetSeq';
}

/** 设置搜索的「跳到哪一项」请求。只做请求传递，不碰索引 */
export class SettingsSearchJump {
  static request(targetId: string): void {
    AppStorage.setOrCreate<string>(SettingsSearchJumpKeys.ID, targetId);
    const seq: number | undefined = AppStorage.get<number>(SettingsSearchJumpKeys.SEQ);
    AppStorage.setOrCreate<number>(SettingsSearchJumpKeys.SEQ, (seq === undefined ? 0 : seq) + 1);
  }

  static current(): string {
    const id: string | undefined = AppStorage.get<string>(SettingsSearchJumpKeys.ID);
    return id === undefined ? '' : id;
  }

  static clear(): void {
    AppStorage.setOrCreate<string>(SettingsSearchJumpKeys.ID, '');
  }
}

/**
 * 上游 SettingSearchTarget：包住一个设置行，命中时高亮并上报「已定位」。
 *
 * 用法：
 *   SettingSearchTarget({ settingId: 'read_font_size', locatedDescription: '已定位到该设置',
 *     onLocated: () => { this.jumpTo('read_font_size') } }) { ...行内容... }   → 或 content: this.rowBuilder
 */
@Component
export struct SettingSearchTarget {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @StorageLink('widgetSearchTargetSeq') @Watch('onJumpRequested') jumpSeq: number = 0;
  @Prop settingId: string = '';
  /** 高亮时长，上游 keyframes 是 1200ms（两段闪） */
  @Prop highlightMs: number = 1200;
  /** 命中时的无障碍状态描述（上游 R.string.settings_search_located） */
  @Prop locatedDescription: ResourceStr = '';
  @State highlighted: boolean = false;
  /** #54 B 桶：高亮复位的定时器 id（-1 = 无挂起定时器）；aboutToDisappear 里清除 */
  private highlightTimer: number = -1;
  onLocated: () => void = () => {};

  @BuilderParam content: () => void = this.emptySlot;

  @Builder
  emptySlot() {
    Column()
  }

  aboutToAppear(): void {
    this.tryLocate();
  }

  /** #54 B 桶：清掉挂起的高亮复位定时器（一次性 setTimeout，原本未存 id） */
  aboutToDisappear(): void {
    if (this.highlightTimer !== -1) {
      clearTimeout(this.highlightTimer);
      this.highlightTimer = -1;
    }
  }

  onJumpRequested(): void {
    this.tryLocate();
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  private tryLocate(): void {
    if (this.settingId.length === 0) {
      return;
    }
    const target: string = SettingsSearchJump.current();
    if (target.length === 0 || target !== this.settingId) {
      return;
    }
    // 只消费一次：清掉 id，避免返回再来时又闪一次
    SettingsSearchJump.clear();
    this.highlighted = true;
    this.onLocated();
    // #54 B 桶：先清旧定时器再挂新的一支；id 存档，aboutToDisappear 清除
    if (this.highlightTimer !== -1) {
      clearTimeout(this.highlightTimer);
    }
    this.highlightTimer = setTimeout(() => {
      this.highlighted = false;
      this.highlightTimer = -1;
    }, this.highlightMs);
  }

  build() {
    Column() {
      this.content()
    }
    .width('100%')
    .borderRadius(HosRadius.grid)
    .backgroundColor(this.highlighted ? HosColors.selectionContainer : HosColors.transparent)
    .border(this.highlighted ? { width: 1, color: this.colors().accent } : { width: 0 })
    .accessibilityText(a11yText(this.getUIContext(), this.highlighted ? this.locatedDescription : ''))
  }
}

/**
 * 上游 SearchableSetting：把一行设置登记为搜索目标。
 *
 * ArkUI 侧没有「给内容挂锚点」的等价物，所以本组件退化成 SettingSearchTarget 的语义包装
 * （等价上游 SearchableSetting → SettingSearchTarget 的委托关系）；id 与 W2 的 SettingSpec.id
 * 一致，不额外维护映射。
 *
 * 用法：
 *   SearchableSetting({ settingId: 'read_font_size', content: this.fontSizeRow })
 *
 * ⚠ 成员名叫 settingId 而不是 id：id 是 CustomComponent 基类属性（ArkUI 的 .id()），
 * 同名会报「Property 'id' in type 'SearchableSetting' is not assignable to ... CustomComponent」。
 */
@Component
export struct SearchableSetting {
  @Prop settingId: string = '';
  @Prop highlightMs: number = 1200;
  @Prop locatedDescription: ResourceStr = '';
  onLocated: () => void = () => {};

  @BuilderParam content: () => void = this.emptySlot;

  @Builder
  emptySlot() {
    Column()
  }

  @Builder
  contentWrapper() {
    this.content()
  }

  build() {
    SettingSearchTarget({
      settingId: this.settingId,
      highlightMs: this.highlightMs,
      locatedDescription: this.locatedDescription,
      onLocated: () => {
        this.onLocated();
      },
      content: () => { this.contentWrapper() }
    })
  }
}

/**
 * 上游 SearchableSettingsList：设置页的列表容器，负责
 *   ① 未命中时在顶部显示「没找到该设置项，可能被条件隐藏」的提示行（14 处调用里都要这一条）
 *   ② 把搜索命中解析到可见的父级分组（上游会在父级链上回溯）
 *
 * ArkUI 侧：容器用 Scroll + Column（与 W2 设置页结构一致），滚动定位由页面用自己传进来的
 * Scroller 完成（见文件头的能力差异说明）。
 *
 * 用法：
 *   SearchableSettingsList({ scroller: this.scroller, statusText: this.statusText,
 *     showStatus: this.showStatus, content: this.pageContent })
 */
@Component
export struct SearchableSettingsList {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  /** 页面自己的滚动控制器；页面用它在 onLocated 里滚动到目标行 */
  scroller: Scroller = new Scroller();
  @Prop statusText: ResourceStr = '';
  @Prop showStatus: boolean = false;
  @BuilderParam content: () => void = this.emptySlot;

  @Builder
  emptySlot() {
    Column()
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Scroll(this.scroller) {
      Column() {
        if (this.showStatus && hasText(this.statusText)) {
          Text(this.statusText)
            .fontSize(HosType.body2)
            .fontColor(this.colors().subText)
            .width('100%')
            .padding(16)
            .textAlign(TextAlign.Start)
        }
        this.content()
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
  }
}
