import { ReadTheme } from '../common/Constants';
import { ReplaceRule } from '../data/entities/ReplaceRule';
import { AppTheme, ThemeColors } from './Theme';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/** 输入框统一高度 */
const INPUT_HEIGHT: number = 40;
/** 保存按钮禁用态底色 */
const DISABLED_COLOR: string = '#D8D5D0';
/** 校验提示与危险操作色 */
const WARN_COLOR: string = '#D33A3A';

/**
 * 替换净化规则管理页：顶栏 + 规则列表 + 半模态编辑表单。
 * 规则数组与持久化都由父组件负责，本组件只渲染、收集表单输入并回调
 * onBack / onToggle / onDelete / onSave，不接触任何 data/ 或 service/ 实现。
 */
@Component
export struct ReplaceRuleView {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @Prop rules: ReplaceRule[];
  onBack: () => void = () => {};
  onToggle: (rule: ReplaceRule) => void = () => {};
  onDelete: (rule: ReplaceRule) => void = () => {};
  onSave: (rule: ReplaceRule) => void = () => {};

  private colors: ThemeColors = KitTheme.colorsOf(ReadTheme.LIGHT);
  /** 编辑中的原始规则快照，新增时为 null；非状态变量，只用于回填和保留表单外字段 */
  private editingRule: ReplaceRule | null = null;

  @State sheetVisible: boolean = false;
  @State formName: string = '';
  @State formPattern: string = '';
  @State formReplacement: string = '';
  @State formIsRegex: boolean = true;

  /** 行标题：name 为空时退回 pattern，避免出现空行 */
  private displayName(rule: ReplaceRule): string {
    if (rule.name.length > 0) {
      return rule.name;
    }
    if (rule.pattern.length > 0) {
      return rule.pattern;
    }
    return '未命名规则';
  }

  /** 正则 / 字面量标记 */
  private modeText(rule: ReplaceRule): string {
    return rule.isRegex ? '正则' : '字面量';
  }

  /**
   * 行 key 带上所有参与渲染的字段：父组件换新数组后，ForEach 才会重建该行，
   * 开关和文案才能跟上（否则复用旧行，Toggle 会停在旧状态）。
   */
  private rowKey(rule: ReplaceRule, index: number): string {
    return rule.id.toString() + '|' + index.toString() + '|' + rule.isEnabled.toString() + '|'
      + rule.isRegex.toString() + '|' + rule.name + '|' + rule.pattern + '|' + rule.replacement;
  }

  private openCreate(): void {
    this.editingRule = null;
    this.formName = '';
    this.formPattern = '';
    this.formReplacement = '';
    this.formIsRegex = true;
    this.sheetVisible = true;
  }

  private openEdit(rule: ReplaceRule): void {
    this.editingRule = rule;
    this.formName = rule.name;
    this.formPattern = rule.pattern;
    this.formReplacement = rule.replacement;
    this.formIsRegex = rule.isRegex;
    this.sheetVisible = true;
  }

  /** pattern 不能为空（纯空白也算空），为空时禁用保存 */
  private canSave(): boolean {
    return this.formPattern.trim().length > 0;
  }

  /** 新增规则排在 order 末尾：已有最大 order + 1 */
  private nextOrder(): number {
    let max: number = -2147483648;
    for (let i = 0; i < this.rules.length; i++) {
      if (this.rules[i].order > max) {
        max = this.rules[i].order;
      }
    }
    if (max === -2147483648) {
      return 0;
    }
    return max + 1;
  }

  /** 由表单构造规则：编辑时保留 id / order 及表单不涉及的字段 */
  private buildRule(): ReplaceRule {
    const rule: ReplaceRule = new ReplaceRule({});
    const origin: ReplaceRule | null = this.editingRule;
    if (origin === null) {
      rule.id = 0;
      rule.order = this.nextOrder();
      rule.isEnabled = true;
    } else {
      rule.id = origin.id;
      rule.order = origin.order;
      rule.isEnabled = origin.isEnabled;
      rule.group = origin.group;
      rule.scope = origin.scope;
      rule.scopeTitle = origin.scopeTitle;
      rule.scopeContent = origin.scopeContent;
      rule.excludeScope = origin.excludeScope;
      rule.timeoutMillisecond = origin.timeoutMillisecond;
    }
    rule.name = this.formName.trim();
    rule.pattern = this.formPattern;
    rule.replacement = this.formReplacement;
    rule.isRegex = this.formIsRegex;
    return rule;
  }

  private submit(): void {
    if (!this.canSave()) {
      return;
    }
    const rule: ReplaceRule = this.buildRule();
    this.sheetVisible = false;
    this.onSave(rule);
  }

  /** 删除不可撤销，先确认；与书架删除书籍保持同一套弹窗写法 */
  private confirmDelete(rule: ReplaceRule): void {
    const params: AlertDialogParamWithButtons = {
      title: '删除替换规则',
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
        .fontColor(this.colors.accent)
        .padding({ top: 10, bottom: 10 })
        .accessibilityText('返回上一页')
        .onClick(() => {
          this.onBack();
        })

      Text('替换净化')
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors.text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .accessibilityText('替换净化')

      Text('新增')
        .width(56)
        .textAlign(TextAlign.Center)
        .fontSize(15)
        .fontColor(this.colors.accent)
        .padding({ top: 10, bottom: 10 })
        .accessibilityText('新增替换规则')
        .onClick(() => {
          this.openCreate();
        })
    }
    .width('100%')
    .height(52)
    .padding({ left: 12, right: 12 })
    .backgroundColor(this.colors.surface)
  }

  @Builder
  ruleRow(rule: ReplaceRule) {
    Row() {
      Column() {
        Row() {
          Text(this.displayName(rule))
            .layoutWeight(1)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(rule.isEnabled ? this.colors.text : this.colors.subText)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(this.modeText(rule))
            .fontSize(10)
            .fontColor(rule.isRegex ? this.colors.accent : this.colors.subText)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(KitTheme.radius.xs)
            .backgroundColor(rule.isRegex ? '#1AC0633F' : '#14000000')
            .margin({ left: 8 })
        }
        .width('100%')

        Text(rule.pattern)
          .width('100%')
          .fontSize(12)
          .fontColor(this.colors.subText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 4 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .accessibilityText(this.displayName(rule) + '，匹配 ' + rule.pattern + '，' + this.modeText(rule)
        + '，' + (rule.isEnabled ? '已启用' : '已停用') + '，点击编辑，长按删除')
      .onClick(() => {
        this.openEdit(rule);
      })

      Toggle({ type: ToggleType.Switch, isOn: rule.isEnabled })
        .selectedColor(this.colors.accent)
        .margin({ left: 12 })
        .accessibilityText((rule.isEnabled ? '停用规则' : '启用规则') + this.displayName(rule))
        .onChange((isOn: boolean) => {
          this.onToggle(rule);
        })
    }
    .width('100%')
    .padding({ left: 14, right: 12, top: 12, bottom: 12 })
    .backgroundColor(this.colors.surface)
    .borderRadius(10)
    .gesture(
      LongPressGesture()
        .onAction(() => {
          this.confirmDelete(rule);
        })
    )
  }

  @Builder
  fieldLabel(text: string) {
    Text(text)
      .fontSize(12)
      .fontColor(this.colors.subText)
      .margin({ top: 16, bottom: 6 })
  }

  @Builder
  formSheet() {
    Column() {
      Row() {
        Text(this.editingRule === null ? '新增替换规则' : '编辑替换规则')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.colors.text)
        Blank()
        Text('取消')
          .fontSize(14)
          .fontColor(this.colors.accent)
          .padding({ left: 12, right: 4, top: 6, bottom: 6 })
          .accessibilityText('取消编辑')
          .onClick(() => {
            this.sheetVisible = false;
          })
      }
      .width('100%')
      .height(48)
      .padding({ left: 16, right: 16 })

      Scroll() {
        Column() {
          this.fieldLabel('名称')
          TextInput({ text: this.formName, placeholder: '给规则起个名字，可留空' })
            .width('100%')
            .height(INPUT_HEIGHT)
            .fontSize(14)
            .fontColor(this.colors.text)
            .placeholderColor(this.colors.subText)
            .backgroundColor(this.colors.background)
            .borderRadius(KitTheme.radius.sm)
            .padding({ left: 12, right: 12 })
            .accessibilityText('规则名称')
            .onChange((value: string) => {
              this.formName = value;
            })

          this.fieldLabel('匹配内容')
          TextInput({ text: this.formPattern, placeholder: '要匹配的文字或正则表达式' })
            .width('100%')
            .height(INPUT_HEIGHT)
            .fontSize(14)
            .fontColor(this.colors.text)
            .placeholderColor(this.colors.subText)
            .backgroundColor(this.colors.background)
            .borderRadius(KitTheme.radius.sm)
            .padding({ left: 12, right: 12 })
            .accessibilityText('匹配内容')
            .onChange((value: string) => {
              this.formPattern = value;
            })
          if (!this.canSave()) {
            Text('匹配内容不能为空，保存已禁用')
              .fontSize(11)
              .fontColor(WARN_COLOR)
              .margin({ top: 6 })
          }

          this.fieldLabel('替换为')
          TextInput({ text: this.formReplacement, placeholder: '留空表示直接删除匹配内容' })
            .width('100%')
            .height(INPUT_HEIGHT)
            .fontSize(14)
            .fontColor(this.colors.text)
            .placeholderColor(this.colors.subText)
            .backgroundColor(this.colors.background)
            .borderRadius(KitTheme.radius.sm)
            .padding({ left: 12, right: 12 })
            .accessibilityText('替换为')
            .onChange((value: string) => {
              this.formReplacement = value;
            })

          Row() {
            Column() {
              Text('作为正则表达式')
                .fontSize(14)
                .fontColor(this.colors.text)
              Text(this.formIsRegex ? '按正则匹配，支持分组替换' : '按纯文本匹配，不解析正则')
                .fontSize(11)
                .fontColor(this.colors.subText)
                .margin({ top: 2 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Toggle({ type: ToggleType.Switch, isOn: this.formIsRegex })
              .selectedColor(this.colors.accent)
              .margin({ left: 12 })
              .accessibilityText('作为正则表达式')
              .onChange((isOn: boolean) => {
                this.formIsRegex = isOn;
              })
          }
          .width('100%')
          .margin({ top: 16 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 16, right: 16, top: 4, bottom: 16 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)

      Row() {
        Button('保存')
          .width('100%')
          .height(44)
          .fontSize(15)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
          .backgroundColor(this.canSave() ? this.colors.accent : DISABLED_COLOR)
          .enabled(this.canSave())
          .accessibilityText(this.editingRule === null ? '保存新规则' : '保存修改')
          .onClick(() => {
            this.submit();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 16 })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(this.colors.surface)
  }

  build() {
    Column() {
      this.topBar()

      if (this.rules.length === 0) {
        Column() {
          Text('还没有替换规则，点右上角新增')
            .fontSize(14)
            .fontColor(this.colors.subText)
            .textAlign(TextAlign.Center)
            .padding(KitTheme.spacing.xl)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.rules, (rule: ReplaceRule, index: number) => {
            ListItem() {
              this.ruleRow(rule)
            }
            .margin({ bottom: 8 })
          }, (rule: ReplaceRule, index: number) => this.rowKey(rule, index))
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16, top: 12 })
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors.background)
    .bindSheet(this.sheetVisible, this.formSheet(), {
      height: SheetSize.LARGE,
      dragBar: true,
      showClose: false,
      backgroundColor: this.colors.surface,
      onDisappear: () => {
        this.sheetVisible = false;
      }
    })
  }
}
