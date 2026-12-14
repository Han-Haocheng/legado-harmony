import { HosColors, HosRadius, HosSizes, HosSpacing, HosType } from '../../theme/HosTokens';

/**
 * 多选模式顶栏动作行（issue #303 统一版式，书架/发现页共用唯一实现）。
 *
 * 版式（官方选择态规范 hmi-scenes-selection-0000001957005521）：
 *   | ✕ 关闭（最左） | 已选择N项（紧随） | 弹性空白（Blank） | 功能按钮组（最右） |
 *
 * 动作以「编号 + 着色规则」数据传入（不把回调塞进 @Prop）：
 *   - 点击经 onAction(id) 回传页面分派，动作集合由页面自持（各域动作不变）；
 *   - 着色由组件按 needsSelection（0 选置灰）与 tone（accent/danger）统一裁决，
 *     基色经 palette 注入（书架随 ReadTheme 传 WidgetColors 映射，发现页用 HosColors 默认）。
 *
 * 图标 = 官方符号 $r('sys.symbol.*')；热区 40vp = HosSizes.touchTarget（HDS §2.3 最小可点面积）；
 * 符号字号 24vp = HosSizes.icon（官方顶栏动作图标尺寸，书架原 20fp 一并统一）。
 */

/** 功能按钮着色档位：NONE=常态文字色；ACCENT=强调色；DANGER=警示色 */
export enum SelectionTopBarActionTone {
  NONE = 0,
  ACCENT = 1,
  DANGER = 2
}

/** 功能按钮组单项：编号 + 官方符号 + 无障碍文案 + 着色规则 */
export class SelectionTopBarAction {
  readonly id: number;
  readonly symbol: Resource;
  readonly label: string;
  /** true = 0 选时置灰（仍可点击；0 选兜底语义由页面自持） */
  readonly needsSelection: boolean;
  readonly tone: SelectionTopBarActionTone;

  constructor(id: number, symbol: Resource, label: string, needsSelection: boolean,
    tone: SelectionTopBarActionTone) {
    this.id = id;
    this.symbol = symbol;
    this.label = label;
    this.needsSelection = needsSelection;
    this.tone = tone;
  }
}

/** 基色注入：默认 = HosColors 标准令牌（发现页）；书架按 ReadTheme 传 WidgetColors 映射 */
export class SelectionTopBarPalette {
  readonly text: ResourceColor;
  readonly sub: ResourceColor;
  readonly accent: ResourceColor;
  readonly danger: ResourceColor;

  constructor(text: ResourceColor = HosColors.textPrimary, sub: ResourceColor = HosColors.textSecondary,
    accent: ResourceColor = HosColors.emphasize, danger: ResourceColor = HosColors.warning) {
    this.text = text;
    this.sub = sub;
    this.accent = accent;
    this.danger = danger;
  }
}

@Component
export struct SelectionTopBar {
  /** 已选条数（计数文案「已选择N项」随选择即时刷新） */
  @Prop selectedCount: number = 0;
  /** 关闭（退出多选模式） */
  onClose: () => void = (): void => {};
  /** 功能按钮点击：回传动作编号，由页面分派 */
  onAction: (id: number) => void = (id: number): void => {};
  /** 基色（创建时注入；多选态内不变） */
  palette: SelectionTopBarPalette = new SelectionTopBarPalette();
  /** 功能按钮组（页面静态集合，按序渲染在最右） */
  actions: SelectionTopBarAction[] = [];

  private actionColor(item: SelectionTopBarAction): ResourceColor {
    if (item.needsSelection && this.selectedCount === 0) {
      return this.palette.sub;
    }
    if (item.tone === SelectionTopBarActionTone.ACCENT) {
      return this.palette.accent;
    }
    if (item.tone === SelectionTopBarActionTone.DANGER) {
      return this.palette.danger;
    }
    return this.palette.text;
  }

  build() {
    Row({ space: HosSpacing.xs }) {
      // 关闭（最左）
      Button({ type: ButtonType.Normal, stateEffect: true }) {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(HosSizes.icon)
          .fontColor([this.palette.sub])
      }
      .width(HosSizes.touchTarget)
      .height(HosSizes.touchTarget)
      .padding(HosSpacing.none)
      .backgroundColor(Color.Transparent)
      .borderRadius(HosRadius.smallButton)
      .accessibilityText('退出选择模式')
      .onClick(() => {
        this.onClose();
      })
      // 计数（紧随关闭）：文案自壳层标题迁入（issue #303）
      Text('已选择' + this.selectedCount.toString() + '项')
        .fontSize(HosType.body3)
        .fontColor(this.palette.text)
      // 弹性空白：把功能按钮组推到行最右
      Blank()
      // 功能按钮组（最右，按页面传入顺序渲染）
      ForEach(this.actions, (item: SelectionTopBarAction) => {
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          SymbolGlyph(item.symbol)
            .fontSize(HosSizes.icon)
            .fontColor([this.actionColor(item)])
        }
        .width(HosSizes.touchTarget)
        .height(HosSizes.touchTarget)
        .padding(HosSpacing.none)
        .backgroundColor(Color.Transparent)
        .borderRadius(HosRadius.smallButton)
        .accessibilityText(item.label)
        .onClick(() => {
          this.onAction(item.id);
        })
      }, (item: SelectionTopBarAction) => item.label)
    }
    .width('100%')
    .padding({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.xs, bottom: HosSpacing.xs })
    .alignItems(VerticalAlign.Center)
  }
}
