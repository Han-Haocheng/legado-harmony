import { TxtTocRule } from '../data/entities/TxtTocRule';
import { AppTheme, ThemeColors } from './Theme';
import { ThemeTokens } from '../ui/theme/ThemeTokens';

/** 顶栏高度，与替换净化页保持一致 */
const TOP_BAR_HEIGHT: number = 52;
/** 删除按钮危险色，与替换净化规则页保持一致 */
const WARN_COLOR: string = ThemeTokens.tokens().colors.warning;

/**
 * TXT 分章规则管理页：顶栏 + 解析说明 + 规则列表 + 空状态。
 * 规则数组（已按 serialNumber 升序）与持久化都由父组件负责，本组件只渲染、
 * 收集开关与长按删除并回调 onBack / onToggle / onDelete，不接触 data/ 或 service/ 实现。
 */
@Component
export struct TxtTocRuleView {
  @Prop rules: TxtTocRule[];
  /** 跟随应用阅读主题，避免深色阅读下出现浅色页面 */
  @Prop theme: number;
  // 回调给默认值：ArkTS 结构体成员必须初始化，父组件传参会覆盖
  onToggle: (rule: TxtTocRule) => void = () => {};
  onDelete: (rule: TxtTocRule) => void = () => {};
  onBack: () => void = () => {};

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  /** 行标题：name 为空时给占位名，避免出现空行 */
  private displayName(rule: TxtTocRule): string {
    return rule.name.length > 0 ? rule.name : '未命名规则';
  }

  /** 启用条数，顶栏右侧统计用 */
  private enabledCount(): number {
    let count: number = 0;
    for (let i = 0; i < this.rules.length; i++) {
      if (this.rules[i].enable) {
        count++;
      }
    }
    return count;
  }

  private countText(): string {
    return '共 ' + this.rules.length.toString() + ' 条 / 启用 ' + this.enabledCount().toString() + ' 条';
  }

  /** 行无障碍描述：规则名、开关状态与可用动作 */
  private rowA11y(rule: TxtTocRule): string {
    return this.displayName(rule) + (rule.enable ? '，已启用' : '，已停用') + '，长按删除';
  }

  /**
   * 行 key 带上所有参与渲染的字段：父组件换新数组后，ForEach 才会重建该行，
   * 开关和文案才能跟上（否则复用旧行，Toggle 会停在旧状态）。
   */
  private rowKey(rule: TxtTocRule, index: number): string {
    return rule.id.toString() + '|' + index.toString() + '|' + rule.enable.toString() + '|'
      + rule.serialNumber.toString() + '|' + rule.name + '|' + rule.chapterRule;
  }

  /** 删除不可撤销，先二次确认；与替换规则删除保持同一套弹窗写法 */
  private confirmDelete(rule: TxtTocRule): void {
    const params: AlertDialogParamWithButtons = {
      title: '删除分章规则',
      message: '确定删除「' + this.displayName(rule) + '」吗？',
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
          this.onDelete(rule);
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
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ top: 10, bottom: 10 })
        .accessibilityText('返回上一页')
        .onClick(() => {
          this.onBack();
        })

      Text('TXT 分章规则')
        .layoutWeight(1)
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ left: 4 })
        .accessibilityText('TXT 分章规则')

      Text(this.countText())
        .fontSize(11)
        .fontColor(this.colors().subText)
        .maxLines(1)
        .textAlign(TextAlign.End)
        .margin({ left: 8 })
    }
    .width('100%')
    .height(TOP_BAR_HEIGHT)
    .padding({ left: 12, right: 14 })
    .backgroundColor(this.colors().surface)
  }

  /** 列表上方的解析说明：规则按顺序试匹配，命中够 2 行才算有效 */
  @Builder
  hint() {
    Text('解析 TXT 时按顺序试匹配，命中 2 行以上才采用')
      .width('100%')
      .fontSize(11)
      .fontColor(this.colors().subText)
      .padding({ left: 16, right: 16, top: 10 })
  }

  @Builder
  ruleRow(rule: TxtTocRule) {
    Row() {
      Column() {
        Text(this.displayName(rule))
          .width('100%')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(rule.enable ? this.colors().text : this.colors().subText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        // 正则预览只占一行，等宽字体便于对齐括号和转义
        Text(rule.chapterRule)
          .width('100%')
          .fontSize(12)
          .fontFamily('monospace')
          .fontColor(this.colors().subText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 4 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .accessibilityText(this.rowA11y(rule))

      Toggle({ type: ToggleType.Switch, isOn: rule.enable })
        .selectedColor(this.colors().accent)
        .margin({ left: 12 })
        .accessibilityText((rule.enable ? '停用规则' : '启用规则') + this.displayName(rule))
        .onChange((isOn: boolean) => {
          this.onToggle(rule);
        })
    }
    .width('100%')
    .padding({ left: 14, right: 12, top: 12, bottom: 12 })
    .backgroundColor(this.colors().surface)
    .borderRadius(10)
    .gesture(
      LongPressGesture()
        .onAction(() => {
          this.confirmDelete(rule);
        })
    )
  }

  build() {
    Column() {
      this.topBar()
      this.hint()

      if (this.rules.length === 0) {
        Column() {
          Text('还没有分章规则，可从 Android 备份恢复')
            .fontSize(14)
            .fontColor(this.colors().subText)
            .textAlign(TextAlign.Center)
            .padding(24)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.rules, (rule: TxtTocRule, index: number) => {
            ListItem() {
              this.ruleRow(rule)
            }
            .margin({ bottom: 8 })
          }, (rule: TxtTocRule, index: number) => this.rowKey(rule, index))
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16, top: 8 })
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
  }
}
