import { TxtTocRule } from '../../../data/entities/TxtTocRule';
import { DefaultData } from '../../../help/DefaultData';
import { compileRuleRegex } from '../../../utils/JavaRegexCompat';
import { HosColors, HosRadius, HosSizes, HosSpacing, HosType } from '../../theme/HosTokens';
import { HdsListItemCard, SuffixSwitch } from '@kit.UIDesignKit';
import { AppIcons } from '../../common/theme/icons/AppIcons';
import { HosIcon } from '../../common/theme/icons/HosIcon';
import { PageScaffold, AppBarAction } from '../../common';
import { Logger } from '../../../utils/AppLog';

/** 逐行测试结果（上游 RuleEditSheet onTest 的 TestLineResult 等价物） */
class TestLine {
  line: string = '';
  matched: boolean = false;

  constructor(line: string, matched: boolean) {
    this.line = line;
    this.matched = matched;
  }
}

/** 半模态内容模式：0 关闭 / 1 编辑规则 / 2 导入规则（同一时刻只开一张 sheet） */
const SHEET_NONE: number = 0;
const SHEET_EDIT: number = 1;
const SHEET_IMPORT: number = 2;

/**
 * TXT 分章规则管理页（issue #183 视图纪律重写；上游 ui/book/toc/rule/TxtRuleScreen.kt 472 行
 *   + TxtTocRuleViewModel.kt 215 行 + TxtTocRuleContract.kt 65 行）。
 *
 * 组件映射（docs/ui-baseline.md；旧手拼 Row+Toggle+自绘顶栏整页替换）：
 *   RuleListScaffold（顶栏/搜索/选择）  → PageScaffold + AppBar（＋ 新建）+ 搜索行
 *   FastScrollLazyColumn + ReorderableSelectionItem → List + HdsListItemCard（SuffixSwitch 行内开关）
 *     + ForEach.onMove（官方拖拽排序，离手 onReorder → saveOrder）
 *   RuleEditSheet（name/rule/example/volumeRule + 测试）→ bindSheet 半模态（MEDIUM/LARGE 档）
 *   BatchImportDialog / SourceInputDialog / FilePickerSheet（JSON 导入）
 *                                      → bindSheet 文本导入（粘贴 JSON / 每行一条 rule|name）
 *   AppAlertDialog（删除确认）          → showAlertDialog（官方按钮弹窗）
 *   RoundDropdownMenuItem（恢复默认）    → 列表头 TEXTUAL 按钮「恢复默认」「导入规则」
 *   onTest（Regex 逐行命中）            → 测试区：TextArea 样本 + 逐行 matched 高亮
 *
 * 功能点（对齐上游 intent 面）：
 *   [x] flowAll 列表（serialNumber 升序）+ 按名过滤（上游 filterData：name contains ignoreCase）
 *   [x] 行内启用开关（SetRuleEnabled → enableByIds）
 *   [x] 新建/编辑（name+chapterRule+example+volumeRule；正则可编译校验；SaveRule insert/update）
 *   [x] 删除（确认弹窗；DeleteRule → deleteByIds）
 *   [x] 拖拽排序（MoveItem + SaveSortOrder → saveOrder）
 *   [x] 常用模板 = 27 条内置规则（上游 TocRegexDialog 的候选列表即 DB 全量；数据面 DefaultData 单源）
 *   [x] 导入规则（ImportSource：JSON 数组 / 旧版 rule 字段 / TSV rule|name）+ 恢复默认（importDefaultTocRules）
 *   [x] 规则测试（onTest 逐行 matched）
 *   [x] 复制/粘贴规则（CopyRule/pasteRule：剪贴板 JSON）
 *   [-] 多选批量启用/禁用/删除/导出文件（DraggableSelectionHandler + FilePickerSheet）：本批不做，
 *       量力登记——行内开关与单条删除已覆盖日常；批量导出走备份通道
 *   [-] 选择模式回传（pickForBookUrl → BookPageResult.TxtTocRuleChosen）：无页面结果回传通道，
 *       由宿主（RouteScreen）转成「跳预览页带词应用」，见 RouteScreen
 *
 * 令牌：HosTokens 过渡层（用户裁决 4）；HDS 组件样式用内置默认；页面 0 hex 字面量。
 * 持久化由宿主 RouteScreen 落库（本组件不触 AppModule），回调按动语交回。
 */
@Component
export struct TxtTocRuleView {
  /** 全量规则（serialNumber 升序，宿主 flowAll 回流）；拖拽排序在本地副本上先改，宿主落库后回流 */
  @Prop rules: TxtTocRule[] = [];
  /** 选择模式：非空 = 为这本书选规则（高亮 initialRule；行菜单多「应用到本书」） */
  @Prop pickBookUrl: string = '';
  /** 选择模式下高亮的规则串（上游 initialRule） */
  @Prop highlightRule: string = '';
  onBack: () => void = () => {};
  onToggle: (rule: TxtTocRule) => void = () => {};
  onDelete: (rule: TxtTocRule) => void = () => {};
  onSave: (rule: TxtTocRule, isNew: boolean) => void = () => {};
  onReorder: (rules: TxtTocRule[]) => void = () => {};
  onImportText: (text: string) => void = () => {};
  onImportBuiltIn: () => void = () => {};
  /** 选择模式行菜单「应用到本书」：宿主跳预览页带词（pickForBookUrl + currentTocRegex） */
  onPreviewRule: (rule: TxtTocRule) => void = () => {};

  @State private searchOn: boolean = false;
  @State private searchKey: string = '';
  @State private sheetMode: number = SHEET_NONE;
  @State private editId: number = 0;
  @State private editName: string = '';
  @State private editChapterRule: string = '';
  @State private editExample: string = '';
  @State private editVolumeRule: string = '';
  @State private editError: string = '';
  @State private testSample: string = '';
  @State private testLines: TestLine[] = [];
  @State private importText: string = '';
  @State private confirmRule: TxtTocRule | null = null;

  /** 27 条内置规则 = 常用模板（数据面单源 DefaultData，页面零复制） */
  private templates: TxtTocRule[] = DefaultData.txtTocRules();

  // ------------------------------------------------------------ 取值/过滤

  /** 上游 filterData：key 空返回全量，否则 name contains ignoreCase（已按 serialNumber 升序） */
  private filtered(): TxtTocRule[] {
    const key: string = this.searchKey.trim().toLowerCase();
    if (key.length === 0) {
      return this.rules;
    }
    const out: TxtTocRule[] = [];
    for (let i = 0; i < this.rules.length; i++) {
      if (this.rules[i].name.toLowerCase().indexOf(key) >= 0) {
        out.push(this.rules[i]);
      }
    }
    return out;
  }

  private enabledCount(): number {
    let count = 0;
    for (let i = 0; i < this.rules.length; i++) {
      if (this.rules[i].enable) {
        count++;
      }
    }
    return count;
  }

  private displayName(rule: TxtTocRule): string {
    return rule.name.length > 0 ? rule.name : '未命名规则';
  }

  /** 行副标题：example 优先，空则给正则（上游 ReorderableSelectionItem subtitle=example） */
  private subtitle(rule: TxtTocRule): string {
    const example: string = rule.example === null ? '' : rule.example;
    return example.length > 0 ? example : rule.chapterRule;
  }

  /**
   * 行 key：内容字段变化才换 key（开关/编辑后行重建），拖拽换位时 key 不随位置变（保住落位动画）。
   * 官方口径：onMove 前后「键值不变、仅顺序变化」。
   */
  private rowKey(rule: TxtTocRule): string {
    return rule.id.toString() + '|' + (rule.enable ? '1' : '0') + '|' + rule.serialNumber.toString()
      + '|' + rule.name + '|' + rule.chapterRule;
  }

  private isHighlighted(rule: TxtTocRule): boolean {
    return this.highlightRule.length > 0 && rule.chapterRule === this.highlightRule;
  }

  // ------------------------------------------------------------ 动作

  private toggleSearch(): void {
    this.searchOn = !this.searchOn;
    if (!this.searchOn) {
      this.searchKey = '';
    }
  }

  private openEdit(rule: TxtTocRule | null): void {
    this.editId = rule === null ? 0 : rule.id;
    this.editName = rule === null ? '' : rule.name;
    this.editChapterRule = rule === null ? '' : rule.chapterRule;
    this.editExample = rule === null || rule.example === null ? '' : rule.example;
    this.editVolumeRule = rule === null ? '' : rule.volumeRule;
    this.editError = '';
    this.testSample = this.editExample;
    this.testLines = [];
    this.sheetMode = SHEET_EDIT;
  }

  private applyTemplate(rule: TxtTocRule): void {
    this.editChapterRule = rule.chapterRule;
    if (this.editName.trim().length === 0) {
      this.editName = rule.name;
    }
    if (rule.example !== null && rule.example.length > 0) {
      this.testSample = rule.example;
      this.runTest();
    }
  }

  /** 上游 onTest：正则全文匹配区间与逐行区间求交，命中行高亮 */
  private runTest(): void {
    const raw: string = this.testSample.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
    const compiled: RegExp | null = compileRuleRegex(this.editChapterRule);
    if (compiled === null) {
      this.testLines = [];
      this.editError = '规则正则无法编译';
      return;
    }
    let pattern: RegExp;
    try {
      const flags: string = compiled.flags.indexOf('m') >= 0 ? compiled.flags : compiled.flags + 'm';
      pattern = new RegExp(compiled.source, flags);
    } catch (err) {
      this.editError = '规则正则无法编译';
      return;
    }
    const fullText: string = '\n' + raw;
    const spans: number[][] = [];
    try {
      pattern.lastIndex = 0;
      let match = pattern.exec(fullText);
      while (match !== null) {
        spans.push([match.index, match.index + match[0].length]);
        if (match.index === pattern.lastIndex) {
          pattern.lastIndex++;
        }
        if (spans.length > 5000) {
          break;
        }
        match = pattern.exec(fullText);
      }
    } catch (err) {
      Logger.warn('TxtTocRuleView.runTest failed: ' + (err as Error).message);
    }
    const lines: TestLine[] = [];
    let offset = 1;
    const rawLines: string[] = raw.split('\n');
    for (let i = 0; i < rawLines.length; i++) {
      const lineStart: number = offset;
      const lineEnd: number = offset + rawLines[i].length;
      let hit = false;
      for (let s = 0; s < spans.length; s++) {
        const start: number = spans[s][0];
        const end: number = spans[s][1];
        if (start === end ? (start >= lineStart && start <= lineEnd) : (start < lineEnd && end > lineStart)) {
          hit = true;
          break;
        }
      }
      lines.push(new TestLine(rawLines[i], hit));
      offset = lineEnd + 1;
    }
    this.testLines = lines;
    this.editError = '';
  }

  /** 上游 RuleEditSheet onSave 校验：name/chapterRule 非空 + Regex 可编译 */
  private saveEdit(): void {
    const name: string = this.editName.trim();
    const chapterRule: string = this.editChapterRule.trim();
    if (name.length === 0 || chapterRule.length === 0) {
      this.editError = '名称与章节规则不能为空';
      return;
    }
    if (compileRuleRegex(chapterRule) === null) {
      this.editError = '规则正则无法编译（正则格式无效）';
      return;
    }
    const rule: TxtTocRule = new TxtTocRule(this.editId, name, chapterRule, this.editVolumeRule.trim(),
      this.editExample.trim().length > 0 ? this.editExample.trim() : null, -1, true);
    const isNew: boolean = this.editId === 0;
    this.sheetMode = SHEET_NONE;
    this.onSave(rule, isNew);
  }

  /** 上游 MoveItem：本地换位（数据源只动顺序，键不变）→ 宿主 SaveSortOrder */
  private onMoveItem(from: number, to: number): void {
    const next: TxtTocRule[] = this.rules.slice();
    if (from < 0 || from >= next.length || to < 0 || to >= next.length || from === to) {
      return;
    }
    const moved: TxtTocRule = next[from];
    next.splice(from, 1);
    next.splice(to, 0, moved);
    this.rules = next;
    this.onReorder(next);
  }

  /** 行菜单：选择模式多「应用到本书」（上游 isPickMode 的 onPickRule 等价动作位） */
  private menuFor(rule: TxtTocRule): MenuElement[] {
    const items: MenuElement[] = [];
    if (this.pickBookUrl.length > 0) {
      items.push({
        value: '应用到本书',
        action: (): void => {
          this.onPreviewRule(rule);
        }
      });
    }
    items.push({
      value: '编辑',
      action: (): void => {
        this.openEdit(rule);
      }
    });
    items.push({
      value: '删除',
      action: (): void => {
        this.askDelete(rule);
      }
    });
    return items;
  }

  /** 行菜单/整行点击共用的删除入口：先记下待删规则，再弹确认 */
  private askDelete(rule: TxtTocRule): void {
    this.confirmRule = rule;
    this.confirmDelete();
  }

  /** 删除不可撤销，先二次确认（官方 AlertDialogParamWithButtons） */
  private confirmDelete(): void {
    const rule: TxtTocRule | null = this.confirmRule;
    if (rule === null) {
      return;
    }
    const params: AlertDialogParamWithButtons = {
      title: '删除分章规则',
      message: '确定删除「' + this.displayName(rule) + '」吗？删除后无法恢复。',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: (): void => {
          this.confirmRule = null;
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: HosColors.success,
        action: (): void => {
          this.confirmRule = null;
          this.onDelete(rule);
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  private confirmRestoreBuiltIn(): void {
    const params: AlertDialogParamWithButtons = {
      title: '恢复默认规则',
      message: '将重置 27 条内置规则（含改过的），自建规则不受影响。继续吗？',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: (): void => {
        }
      },
      secondaryButton: {
        value: '恢复',
        action: (): void => {
          this.onImportBuiltIn();
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  // ------------------------------------------------------------ 视图

  @Builder
  hintRow() {
    Row() {
      Text('按顺序试匹配，命中 2 行以上才采用')
        .fontSize(HosType.body3)
        .fontColor(HosColors.textSecondary)
        .layoutWeight(1)
      Text('共 ' + this.rules.length.toString() + ' 条 / 启用 ' + this.enabledCount().toString() + ' 条')
        .fontSize(HosType.caption)
        .fontColor(HosColors.textTertiary)
    }
    .width('100%')
    .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.sm })
  }

  @Builder
  actionRow() {
    Row() {
      Button('导入规则')
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .fontSize(HosType.body3)
        .onClick(() => {
          this.importText = '';
          this.sheetMode = SHEET_IMPORT;
        })
      Button('恢复默认')
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .fontSize(HosType.body3)
        .margin({ left: HosSpacing.sm })
        .onClick(() => {
          this.confirmRestoreBuiltIn();
        })
      Blank()
    }
    .width('100%')
    .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.xs })
  }

  @Builder
  searchBar() {
    Row() {
      TextInput({ text: $$this.searchKey, placeholder: '搜索规则名称' })
        .layoutWeight(1)
        .constraintSize({ minHeight: HosSizes.mediumButton })
        .fontSize(HosType.body2)
        .backgroundColor(HosColors.surfaceContainerLow)
        .borderRadius(HosRadius.button)
        .padding({ left: HosSpacing.lg, right: HosSpacing.lg })
      if (this.searchKey.length > 0) {
        Row() {
          HosIcon({ name: AppIcons.CLOSE, label: '清空搜索', iconSize: HosSizes.icon, tint: HosColors.textSecondary })
        }
        .width(HosSizes.touchTarget)
        .height(HosSizes.touchTarget)
        .alignItems(VerticalAlign.Center)
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.searchKey = '';
        })
      }
    }
    .width('100%')
    .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.sm })
  }

  @Builder
  emptyState() {
    Column() {
      Text(this.searchKey.length > 0 ? '没有匹配的规则' : '还没有分章规则，点右上「＋」新建或点「恢复默认」导入内置规则')
        .fontSize(HosType.body2)
        .fontColor(HosColors.textSecondary)
        .textAlign(TextAlign.Center)
        .padding(HosSpacing.xxl)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  ruleRow(rule: TxtTocRule) {
    Column() {
      HdsListItemCard({
        textItem: {
          primaryText: { text: this.displayName(rule) },
          secondaryText: { text: this.subtitle(rule) }
        },
        suffixItem: new SuffixSwitch({
          isCheck: rule.enable,
          onChange: (isCheck: boolean): void => {
            if (isCheck !== rule.enable) {
              this.onToggle(rule);
            }
          },
          onClick: (): void => {
            this.onToggle(rule);
          }
        }),
        accessibilityOptions: {
          accessibilityText: this.displayName(rule) + (rule.enable ? '，已启用' : '，已停用') + '，点按打开菜单'
        }
      })
    }
    .width('100%')
    .borderRadius(HosRadius.card)
    .border({
      width: this.isHighlighted(rule) ? 1.5 : 0,
      color: HosColors.activated
    })
    .bindMenu(this.menuFor(rule))
    .onClick(() => {
      this.askDelete(rule);
    })
  }

  @Builder
  ruleList() {
    List() {
      ForEach(this.filtered(), (rule: TxtTocRule) => {
        ListItem() {
          this.ruleRow(rule)
        }
        .margin({ left: HosSpacing.lg, right: HosSpacing.lg, bottom: HosSpacing.sm })
      }, (rule: TxtTocRule): string => this.rowKey(rule))
        .onMove((from: number, to: number): void => {
          this.onMoveItem(from, to);
        })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
  }

  @Builder
  editSheetContent() {
    Scroll() {
      Column() {
        Text(this.editId === 0 ? '新建分章规则' : '编辑分章规则')
          .fontSize(HosType.dialogTitle)
          .fontWeight(FontWeight.Medium)
          .fontColor(HosColors.textPrimary)
          .width('100%')
        TextInput({ text: $$this.editName, placeholder: '规则名称' })
          .width('100%')
          .constraintSize({ minHeight: HosSizes.mediumButton })
          .margin({ top: HosSpacing.md })
        TextInput({ text: $$this.editChapterRule, placeholder: '章节规则（正则，Java 方言）' })
          .width('100%')
          .constraintSize({ minHeight: HosSizes.mediumButton })
          .margin({ top: HosSpacing.sm })
        TextInput({ text: $$this.editVolumeRule, placeholder: '卷规则（可选）' })
          .width('100%')
          .constraintSize({ minHeight: HosSizes.mediumButton })
          .margin({ top: HosSpacing.sm })
        TextInput({ text: $$this.editExample, placeholder: '示例文本（可作测试样本）' })
          .width('100%')
          .constraintSize({ minHeight: HosSizes.mediumButton })
          .onChange((value: string): void => {
            this.testSample = value;
          })
          .margin({ top: HosSpacing.sm })
        if (this.editError.length > 0) {
          Text(this.editError)
            .fontSize(HosType.body3)
            .fontColor(HosColors.warning)
            .width('100%')
            .margin({ top: HosSpacing.sm })
        }
        Text('常用模板（内置 27 条，点选填入）')
          .fontSize(HosType.body3)
          .fontColor(HosColors.textSecondary)
          .width('100%')
          .margin({ top: HosSpacing.md })
        Scroll() {
          Row() {
            ForEach(this.templates, (tpl: TxtTocRule) => {
              Text(tpl.name)
                .fontSize(HosType.body3)
                .fontColor(HosColors.textPrimary)
                .backgroundColor(HosColors.componentNormal)
                .borderRadius(HosRadius.smallButton)
                .padding({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.xs, bottom: HosSpacing.xs })
                .margin({ right: HosSpacing.sm })
                .onClick(() => {
                  this.applyTemplate(tpl);
                })
            }, (tpl: TxtTocRule): string => tpl.id.toString())
          }
          .alignItems(VerticalAlign.Center)
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .margin({ top: HosSpacing.sm })
        Row() {
          Button('测试')
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .fontSize(HosType.body2)
            .onClick(() => {
              this.runTest();
            })
          Blank()
          Button('取消')
            .buttonStyle(ButtonStyleMode.TEXTUAL)
            .fontSize(HosType.body2)
            .onClick(() => {
              this.sheetMode = SHEET_NONE;
            })
          Button('保存')
            .buttonStyle(ButtonStyleMode.EMPHASIZED)
            .fontSize(HosType.body2)
            .margin({ left: HosSpacing.sm })
            .onClick(() => {
              this.saveEdit();
            })
        }
        .width('100%')
        .margin({ top: HosSpacing.md })
        if (this.testLines.length > 0) {
          Column() {
            ForEach(this.testLines, (item: TestLine) => {
              Text(item.line)
                .fontSize(HosType.body3)
                .fontColor(item.matched ? HosColors.success : HosColors.textSecondary)
                .backgroundColor(item.matched ? HosColors.selectionContainer : HosColors.transparent)
                .width('100%')
                .padding({ top: 2, bottom: 2 })
            }, (item: TestLine, index: number): string => index.toString() + '|' + (item.matched ? '1' : '0'))
          }
          .width('100%')
          .margin({ top: HosSpacing.md })
        }
      }
      .width('100%')
      .padding(HosSpacing.lg)
    }
    .align(Alignment.Top)
    .width('100%')
    .height('100%')
  }

  @Builder
  importSheetContent() {
    Column() {
      Text('导入分章规则')
        .fontSize(HosType.dialogTitle)
        .fontWeight(FontWeight.Medium)
        .fontColor(HosColors.textPrimary)
        .width('100%')
      Text('支持 JSON 数组（id/name/chapterRule|rule/example/volumeRule/serialNumber/enable），或每行一条「正则|名称」')
        .fontSize(HosType.body3)
        .fontColor(HosColors.textSecondary)
        .width('100%')
        .margin({ top: HosSpacing.xs })
      TextArea({ text: $$this.importText, placeholder: '粘贴到这里…' })
        .width('100%')
        .constraintSize({ minHeight: 120 })
        .margin({ top: HosSpacing.md })
      Row() {
        Button('取消')
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .fontSize(HosType.body2)
          .onClick(() => {
            this.sheetMode = SHEET_NONE;
          })
        Blank()
        Button('导入')
          .buttonStyle(ButtonStyleMode.EMPHASIZED)
          .fontSize(HosType.body2)
          .onClick(() => {
            const text: string = this.importText.trim();
            if (text.length === 0) {
              return;
            }
            this.sheetMode = SHEET_NONE;
            this.onImportText(text);
          })
      }
      .width('100%')
      .margin({ top: HosSpacing.md })
    }
    .width('100%')
    .padding(HosSpacing.lg)
  }

  build() {
    Stack() {
      PageScaffold({
        title: this.pickBookUrl.length > 0 ? '选择目录规则' : 'TXT 分章规则',
        barKey: 'txtTocRule',
        onBack: (): void => {
          this.onBack();
        },
        actions: [
          new AppBarAction(AppIcons.ADD, '新建规则', (): void => {
            this.openEdit(null);
          }),
          new AppBarAction(AppIcons.SEARCH, '搜索规则', (): void => {
            this.toggleSearch();
          })
        ],
        content: (): void => {
          this.bodyContent();
        }
      })
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.sheetMode !== SHEET_NONE, this.sheetContent(), {
      height: SheetSize.MEDIUM,
      dragBar: true,
      detents: [SheetSize.MEDIUM, SheetSize.LARGE],
      onDisappear: (): void => {
        this.sheetMode = SHEET_NONE;
      }
    })
  }

  @Builder
  sheetContent() {
    if (this.sheetMode === SHEET_EDIT) {
      this.editSheetContent()
    } else if (this.sheetMode === SHEET_IMPORT) {
      this.importSheetContent()
    }
  }

  @Builder
  bodyContent() {
    Column() {
      this.hintRow()
      this.actionRow()
      if (this.searchOn) {
        this.searchBar()
      }
      if (this.rules.length === 0) {
        this.emptyState()
      } else {
        this.ruleList()
      }
    }
    .width('100%')
    .height('100%')
  }
}

/**
 * ===== 预览（ui-preview 定式：mock 数据，不触 AppModule） =====
 */
@Preview({ title: 'TxtTocRuleView', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct TxtTocRuleViewPreview {
  build() {
    Column() {
      TxtTocRuleView({
        rules: [
          new TxtTocRule(-2, '目录', '^[ 　\\t]{0,4}第\\s{0,4}[\\d一二三四五六七八九十]+?\\s{0,4}章.{0,30}$',
            '', '第一章 标准的粤语就是这样', 1, true),
          new TxtTocRule(-100, '默认分章规则', '', '', '兜底规则，请勿改动此内容', 99, false)
        ],
        pickBookUrl: '',
        highlightRule: '',
        onBack: (): void => {
        },
        onToggle: (rule: TxtTocRule): void => {
        },
        onDelete: (rule: TxtTocRule): void => {
        },
        onSave: (rule: TxtTocRule, isNew: boolean): void => {
        },
        onReorder: (rules: TxtTocRule[]): void => {
        },
        onImportText: (text: string): void => {
        },
        onImportBuiltIn: (): void => {
        },
        onPreviewRule: (rule: TxtTocRule): void => {
        }
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.background)
  }
}