/**
 * 标签管理（二级页重写，2026-12-13 用户令：视图问题直接重写该模块）。
 * 上游：ui/highlightTagRule/HighlightTagRuleScreen.kt（约 330 行）+ HighlightTagRuleEditSheet.kt
 *   + ViewModel/Contract（控制层：逻辑一致；视图层：ArkUI 重设计，不逐字）。
 *
 * 形态（#183 设计账「标签管理重设计为 tags + rules」+ 用户既定批量规格）：
 *   SecondaryPage（ui/common/SecondaryPage.ets，全仓唯一二级页模板：返回 + 左对齐页名「标签管理」）
 *   └ Tabs（BarPosition.Start，官方组件；ux-design 子页签/chipsgroup 同族形态）双分区：
 *     · 标签（tags）= 现有自定义标签（数据真源 = book_groups 表，groupId > 0 才是标签；0 =「全部」、
 *       负 id = 内置虚拟组，不进本页，与 BookshelfScreen.customTagIds 同一口径）——
 *       行 = 名称 + 组内书数 + 删除；行点击 = 重命名；「新建标签」= 首行常驻动作。
 *     · 规则（rules）= 高亮标签规则（HighlightTagRule id/title/pattern/enabled/order，5 列）——
 *       行 = 勾选（批量启停）+ 标题/正则 + 启停开关；行点击 = bindSheet 编辑器（含删除）；
 *       「新建规则」= 首行常驻动作；长按拖拽排序 = 官方 List onItemMove/ForEach onMove（SDK
 *       list.d.ts:1713、common.d.ts:25854 @since 12，上游 ReorderableSelectionItem 的官方组件承载）。
 *
 * 规则类型化口径（任务书②，数据层实测）：HighlightTagRule 实体只有 5 列（data/entities/HighlightTagRule.ets:6-12、
 *   data/AppDatabaseSchema.ets:435 同 DDL），无「已读/未读/类型/网络」类型列——UI 不造列，如实按
 *   「搜索书名正则 → 命中着色」单一语义呈现；类型化差异登记 docs/known-deviations.md。
 *
 * 数值全部取官方推荐值 / 系统令牌映射（HosTokens = sys.float.ohos_id_* / sys.color.* base 分区），
 *   组件几何走 ArkUI 默认值（Tabs/Toggle/Checkbox/Search/List 不自定尺寸）；不自造坐标与间距。
 *
 * 功能点（PORTING.md 同一份清单）：
 *   [x] 1. 规则列表（highlightTagRuleRepository.flowAll，按 order）
 *   [x] 2. 启停开关（update，落 enabled 列）
 *   [x] 3. 新增（标题 + 正则，insert，id = Date.now()，order 追加末尾）
 *   [x] 4. 编辑（bindSheet：改标题/正则，update）
 *   [x] 5. 删除（编辑器内 + 二次确认弹窗，说明影响面）
 *   [x] 6. 批量启用/禁用（enableByIds / disableByIds，按勾选）
 *   [x] 6b. 规则按标题/正则即时过滤（Search，纯视图过滤不改库）
 *   [x] 8. 拖拽排序（官方 List onItemMove 承载，moveOrder 落库——上游功能点首次可用）
 *   [x] 标签区：列表（bookGroupRepository.flowAll + countByGroup 书数）/ 新建 / 重命名 / 删除（确认弹窗），
 *       标签落库即广播 shelfRefreshTick（唯一既有通道），书架 @Watch 立即重载；规则区不广播
 *       （规则只影响阅读页着色，不影响书架数据——一个键一个语义）
 *   [ ] 7. 导入/导出：不可用 —— 上游 HighlightRuleAssetTransfer / 剪贴板；本端 assets 未随包、
 *          剪贴板读无权限兜底，不摆假按钮（数据层 transfer 接口仍在，本页不接）
 *
 * 断言（每动作落库行数/字段，PORTING.md「断言」节同源）：
 *   规则：insert/update/delete 后 flowAll() 行数与字段；enableByIds/disableByIds 后 enabled 计数；
 *         moveOrder 后 order = 0..n-1 连续。标签：insert/update/delete 后 bookGroupRepository.flowAll()
 *         行数与 groupName；删除前 countByGroup() 给出影响面书数；书架经 shelfRefreshTick 重载。
 *
 * 数据：AppModule.highlightTagRuleRepository / bookGroupRepository / bookGroups（data/dao 面只读复用，
 *   不改数据层）；AppStorage 'shelfRefreshTick' = 全仓唯一书架刷新广播键（MainNavigator.ets:17、
 *   BookshelfScreen.ets:110 消费），本页只 bump 该键，不造新广播机制。
 */
import { AppModule } from '../../di/AppModule';
import { HighlightTagRule } from '../../data/entities/HighlightTagRule';
import { BookGroup } from '../../data/entities/BookGroup';
import { MainNavigator } from '../../ui/main/MainNavigator';
import { HosColors, HosRadius, HosSizes, HosSpacing, HosType } from '../theme/HosTokens';
import { Logger } from '../../utils/AppLog';
import { SecondaryPage, SettingsHintText, AppToast } from '../common';

/** Tabs 页签下标：0 = 标签（tags）分区 / 1 = 规则（rules）分区 */
const TABS_TAGS: number = 0;
/** 标签命名浮层模式：0 无 / 1 新建 / 2 重命名 */
const TAG_DIALOG_NONE: number = 0;
const TAG_DIALOG_CREATE: number = 1;
const TAG_DIALOG_RENAME: number = 2;

@Component
export struct HighlightTagRuleScreen {
  /** 订阅应用内字号倍数：HosTokens 的 getter 读同一个 AppStorage 键，值变了本组件重绘 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  /** 书架刷新广播（MainNavigator.requestShelfRefresh 递增）：标签区数据与书架同源，收到即重读分组 */
  @StorageProp('shelfRefreshTick') @Watch('onShelfRefreshTick') shelfTick: number = 0;
  onBack: () => void = () => {};
  /** 预览注入（@Preview 环境无 AppModule；null = 正常走数据层，同 TtsCacheScreen.cleanDaysOverride 口径） */
  previewTags: BookGroup[] | null = null;
  previewRules: HighlightTagRule[] | null = null;

  @State private editTab: number = TABS_TAGS;
  // ---- 标签区状态 ----
  @State private tags: BookGroup[] = [];
  /** 组内书数（bookGroupDao.countByGroup，key = groupId；影响面提示与行内计数共用） */
  @State private tagCounts: Map<number, number> = new Map<number, number>();
  @State private tagDialog: number = TAG_DIALOG_NONE;
  @State private tagDraft: string = '';
  @State private tagRenameId: number = 0;
  // ---- 规则区状态 ----
  @State private rules: HighlightTagRule[] = [];
  @State private ruleQuery: string = '';
  @State private selected: number[] = [];
  // ---- 规则编辑器（bindSheet，旧 HighlightTagRuleEditSheet 的唯一承载） ----
  @State private showEditor: boolean = false;
  @State private editId: number = 0;
  @State private editTitle: string = '';
  @State private editPattern: string = '';

  aboutToAppear(): void {
    this.reloadTags();
    this.reloadRules();
  }

  /** 书架刷新广播（标签在书架侧增删后本页数据与书架同源，重读分组） */
  onShelfRefreshTick(propName: string): void {
    this.reloadTags();
  }

  // ------------------------------------------------------------ 数据装载

  private async reloadTags(): Promise<void> {
    if (this.previewTags !== null) {
      this.tags = this.previewTags;
      this.tagCounts = new Map<number, number>();
      return;
    }
    try {
      const groups: BookGroup[] = await AppModule.bookGroupRepository.flowAll();
      const customs: BookGroup[] = [];
      for (const group of groups) {
        if (group.groupId > 0) {
          customs.push(group);
        }
      }
      this.tags = customs;
      this.tagCounts = await AppModule.bookGroups.countByGroup();
    } catch (error) {
      Logger.error('HighlightTagRuleScreen.reloadTags failed: ' + (error as Error).message);
      AppToast.show('读取标签失败：' + (error as Error).message);
    }
  }

  private async reloadRules(): Promise<void> {
    if (this.previewRules !== null) {
      this.rules = this.previewRules;
      return;
    }
    try {
      const list: HighlightTagRule[] = await AppModule.highlightTagRuleRepository.flowAll();
      list.sort((a: HighlightTagRule, b: HighlightTagRule): number => a.order - b.order);
      this.rules = list;
    } catch (error) {
      Logger.error('HighlightTagRuleScreen.reloadRules failed: ' + (error as Error).message);
      AppToast.show('读取规则失败：' + (error as Error).message);
    }
  }

  private countOf(groupId: number): number {
    const count: number | undefined = this.tagCounts.get(groupId);
    return count === undefined ? 0 : count;
  }

  /** 规则按查询词过滤（标题/正则包含，忽略大小写；纯视图过滤，不改库） */
  private visibleRules(): HighlightTagRule[] {
    const key: string = this.ruleQuery.trim().toLowerCase();
    if (key.length === 0) {
      return this.rules;
    }
    const out: HighlightTagRule[] = [];
    for (const rule of this.rules) {
      if (rule.title.toLowerCase().indexOf(key) >= 0 || rule.pattern.toLowerCase().indexOf(key) >= 0) {
        out.push(rule);
      }
    }
    return out;
  }

  // ------------------------------------------------------------ 标签区动作（落库即广播 shelfRefreshTick）

  private openCreateTag(): void {
    this.tagDraft = '';
    this.tagRenameId = 0;
    this.tagDialog = TAG_DIALOG_CREATE;
  }

  private openRenameTag(group: BookGroup): void {
    this.tagDraft = group.groupName;
    this.tagRenameId = group.groupId;
    this.tagDialog = TAG_DIALOG_RENAME;
  }

  private closeTagDialog(): void {
    this.tagDialog = TAG_DIALOG_NONE;
    this.tagDraft = '';
    this.tagRenameId = 0;
  }

  /** 新建/重命名标签：新建走 bookGroups.insert（DAO 面建组，位号由 getUnusedId 分配），重命名走 update */
  private async saveTag(): Promise<void> {
    const name: string = this.tagDraft.trim();
    if (name.length === 0) {
      AppToast.show('标签名不能为空');
      return;
    }
    for (const group of this.tags) {
      if (group.groupId !== this.tagRenameId && group.groupName === name) {
        AppToast.show('已有同名标签');
        return;
      }
    }
    const mode: number = this.tagDialog;
    const targetId: number = this.tagRenameId;
    this.closeTagDialog();
    try {
      if (mode === TAG_DIALOG_CREATE) {
        const group: BookGroup = new BookGroup();
        group.groupName = name;
        await AppModule.bookGroups.insert(group);
        AppToast.show('已新建标签');
      } else if (mode === TAG_DIALOG_RENAME && targetId > 0) {
        const target: BookGroup | null = await AppModule.bookGroups.getByID(targetId);
        if (target !== null) {
          const next: BookGroup = BookGroup.copyOf(target);
          next.groupName = name;
          await AppModule.bookGroups.update(next);
          AppToast.show('已重命名');
        }
      }
      // 落库即广播既有 shelfRefreshTick：书架 @Watch 重载；本页 onShelfRefreshTick 同键重读分组（单键单语义，不双读）
      MainNavigator.requestShelfRefresh();
    } catch (error) {
      Logger.error('HighlightTagRuleScreen.saveTag failed: ' + (error as Error).message);
      AppToast.show('保存标签失败：' + (error as Error).message);
    }
  }

  /** 删除前确认：影响面 = 组内书数（countByGroup 读数），删后书回到「全部」（组位清零） */
  private confirmDeleteTag(group: BookGroup): void {
    const affected: number = this.countOf(group.groupId);
    this.getUIContext().showAlertDialog({
      title: '删除标签',
      message: '确定删除标签「' + group.groupName + '」吗？组内 ' + affected.toString()
        + ' 本书的该标签位会被移除（书本身不受影响，回到「全部」）。同名标签分组规则不受本页管理。',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: HosColors.warning,
        action: () => {
          this.deleteTag(group);
        }
      }
    });
  }

  private async deleteTag(group: BookGroup): Promise<void> {
    try {
      await AppModule.bookGroups.delete(group.groupId);
      MainNavigator.requestShelfRefresh();
      AppToast.show('已删除标签');
    } catch (error) {
      Logger.error('HighlightTagRuleScreen.deleteTag failed: ' + (error as Error).message);
      AppToast.show('删除标签失败：' + (error as Error).message);
    }
  }

  // ------------------------------------------------------------ 规则区动作（功能点 1–6、6b、8）

  private async toggleRule(rule: HighlightTagRule, enabled: boolean): Promise<void> {
    try {
      const next: HighlightTagRule = new HighlightTagRule();
      next.id = rule.id;
      next.title = rule.title;
      next.pattern = rule.pattern;
      next.enabled = enabled;
      next.order = rule.order;
      await AppModule.highlightTagRuleRepository.update([next]);
      await this.reloadRules();
    } catch (error) {
      AppToast.show('保存失败：' + (error as Error).message);
    }
  }

  private toggleSelect(ruleId: number, checked: boolean): void {
    this.selected = checked
      ? this.selected.concat([ruleId])
      : this.selected.filter((id: number): boolean => id !== ruleId);
  }

  private selectAll(visible: boolean): void {
    const rules: HighlightTagRule[] = this.visibleRules();
    const ids: number[] = [];
    for (const rule of rules) {
      ids.push(rule.id);
    }
    this.selected = visible ? ids : [];
  }

  private async batchEnable(enabled: boolean): Promise<void> {
    if (this.selected.length === 0) {
      AppToast.show('先勾选规则');
      return;
    }
    const ids: Set<number> = new Set<number>(this.selected);
    try {
      if (enabled) {
        await AppModule.highlightTagRuleRepository.enableByIds(ids);
      } else {
        await AppModule.highlightTagRuleRepository.disableByIds(ids);
      }
      const count: number = this.selected.length;
      this.selected = [];
      await this.reloadRules();
      AppToast.show((enabled ? '已启用 ' : '已禁用 ') + count.toString() + ' 条规则');
    } catch (error) {
      AppToast.show('批量操作失败：' + (error as Error).message);
    }
  }

  private openEditor(rule: HighlightTagRule | null): void {
    if (rule === null) {
      this.editId = 0;
      this.editTitle = '';
      this.editPattern = '';
    } else {
      this.editId = rule.id;
      this.editTitle = rule.title;
      this.editPattern = rule.pattern;
    }
    this.showEditor = true;
  }

  /** 编辑器保存：新建 insert（order 追加末尾）/编辑 update（保留原 enabled/order；规则不影响书架，不广播） */
  private async saveEditor(): Promise<void> {
    if (this.editTitle.trim().length === 0 || this.editPattern.trim().length === 0) {
      AppToast.show('标题与正则都不能为空');
      return;
    }
    try {
      const rule: HighlightTagRule = new HighlightTagRule();
      rule.title = this.editTitle.trim();
      rule.pattern = this.editPattern.trim();
      if (this.editId > 0) {
        const existing: HighlightTagRule | null = await AppModule.highlightTagRuleRepository.findById(this.editId);
        if (existing === null) {
          AppToast.show('规则已不存在');
          this.showEditor = false;
          return;
        }
        rule.id = existing.id;
        rule.enabled = existing.enabled;
        rule.order = existing.order;
        await AppModule.highlightTagRuleRepository.update([rule]);
      } else {
        rule.id = Date.now();
        rule.enabled = true;
        rule.order = this.rules.length;
        await AppModule.highlightTagRuleRepository.insert([rule]);
      }
      this.showEditor = false;
      await this.reloadRules();
      AppToast.show('已保存');
    } catch (error) {
      AppToast.show('保存失败：' + (error as Error).message);
    }
  }

  /** 删除确认：说明影响面 = 该正则命中的阅读页着色立即停止（仅删规则行，不动书与标签） */
  private confirmDeleteRule(rule: HighlightTagRule): void {
    this.getUIContext().showAlertDialog({
      title: '删除标签规则',
      message: '确定删除规则「' + rule.title + '」（' + rule.pattern + '）吗？删除后阅读页不再按该正则着色，不影响书籍与标签数据。',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: HosColors.warning,
        action: () => {
          this.deleteRule(rule);
        }
      }
    });
  }

  private async deleteRule(rule: HighlightTagRule): Promise<void> {
    try {
      await AppModule.highlightTagRuleRepository.delete([rule]);
      this.selected = this.selected.filter((id: number): boolean => id !== rule.id);
      this.showEditor = false;
      await this.reloadRules();
      AppToast.show('已删除');
    } catch (error) {
      AppToast.show('删除失败：' + (error as Error).message);
    }
  }

  /** 官方 List onItemMove（SDK list.d.ts:1713）：拖拽完成即 moveOrder 落库（order = 0..n-1） */
  private onRuleMove(from: number, to: number): void {
    if (from === to || from < 0 || to < 0 || from >= this.rules.length || to >= this.rules.length) {
      return;
    }
    const next: HighlightTagRule[] = this.rules.slice();
    const moved: HighlightTagRule = next[from];
    next.splice(from, 1);
    next.splice(to, 0, moved);
    this.rules = next;
    this.persistRuleOrder(next);
  }

  private async persistRuleOrder(list: HighlightTagRule[]): Promise<void> {
    try {
      await AppModule.highlightTagRuleRepository.moveOrder(list);
    } catch (error) {
      Logger.error('HighlightTagRuleScreen.persistRuleOrder failed: ' + (error as Error).message);
      AppToast.show('排序保存失败');
    }
  }

  // ------------------------------------------------------------ 视图

  /** 标签行：名称 + 书数；行点击 = 重命名；行尾 = 删除（确认弹窗） */
  @Builder
  tagRow(group: BookGroup) {
    Row({ space: HosSpacing.sm }) {
      Column({ space: HosSpacing.xs }) {
        Text(group.groupName)
          .fontSize(HosType.body1)
          .fontColor(HosColors.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.countOf(group.groupId).toString() + ' 本书')
          .fontSize(HosType.caption)
          .fontColor(HosColors.textSecondary)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text('删除')
        .fontSize(HosType.body2)
        .fontColor(HosColors.warning)
        .padding({ left: HosSpacing.md, right: HosSpacing.xs, top: HosSpacing.sm, bottom: HosSpacing.sm })
        .onClick(() => {
          this.confirmDeleteTag(group);
        })
    }
    .width('100%')
    .constraintSize({ minHeight: HosSizes.rowMinHeight })
    .padding({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.xs, bottom: HosSpacing.xs })
    .onClick(() => {
      this.openRenameTag(group);
    })
  }

  /** 规则行：勾选 + 标题/正则 + 启停开关；行点击 = 编辑（bindSheet）；长按拖拽 = 排序（List onItemMove） */
  @Builder
  ruleRow(rule: HighlightTagRule) {
    Row({ space: HosSpacing.sm }) {
      Checkbox({ name: 'rule-' + rule.id.toString() })
        .select(this.selected.indexOf(rule.id) >= 0)
        .onChange((value: boolean) => {
          this.toggleSelect(rule.id, value);
        })
      Column({ space: HosSpacing.xs }) {
        Text(rule.title)
          .fontSize(HosType.body1)
          .fontColor(HosColors.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(rule.pattern)
          .fontSize(HosType.caption)
          .fontColor(HosColors.textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick(() => {
        this.openEditor(rule);
      })
      Toggle({ type: ToggleType.Switch, isOn: rule.enabled })
        .onChange((isOn: boolean) => {
          this.toggleRule(rule, isOn);
        })
    }
    .width('100%')
    .constraintSize({ minHeight: HosSizes.rowMinHeight })
    .padding({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.xs, bottom: HosSpacing.xs })
  }

  /** 批量动作行（用户既定批量规格：启停按勾选；全选只作用于当前过滤结果） */
  @Builder
  batchRow() {
    Row({ space: HosSpacing.sm }) {
      Text(this.selected.length > 0 ? '取消全选' : '全选')
        .fontSize(HosType.body2)
        .fontColor(HosColors.emphasize)
        .onClick(() => {
          this.selectAll(this.selected.length === 0);
        })
      Text('启用所选')
        .fontSize(HosType.body2)
        .fontColor(HosColors.emphasize)
        .onClick(() => {
          this.batchEnable(true);
        })
      Text('禁用所选')
        .fontSize(HosType.body2)
        .fontColor(HosColors.textSecondary)
        .onClick(() => {
          this.batchEnable(false);
        })
      Blank()
      Text('共 ' + this.rules.length.toString() + ' 条')
        .fontSize(HosType.caption)
        .fontColor(HosColors.textTertiary)
    }
    .width('100%')
    .padding({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.xs, bottom: HosSpacing.xs })
  }

  /** 规则列表：Search 过滤 + List（onItemMove 官方拖拽）+ 批量行 */
  @Builder
  rulesSection() {
    Column({ space: HosSpacing.sm }) {
      Row() {
        Text('新建规则')
          .fontSize(HosType.body2)
          .fontColor(HosColors.emphasize)
          .padding({ top: HosSpacing.xs, bottom: HosSpacing.xs })
          .onClick(() => {
            this.openEditor(null);
          })
        Blank()
      }
      .width('100%')
      .padding({ left: HosSpacing.md, right: HosSpacing.md })
      Search({ value: this.ruleQuery, placeholder: '按标题或正则过滤' })
        .width('100%')
        .padding({ left: HosSpacing.md, right: HosSpacing.md })
        .onChange((value: string) => {
          this.ruleQuery = value;
        })
      if (this.rules.length === 0) {
        SettingsHintText({
          text: '还没有标签规则。「新建规则」加一条：标题 + 正则，阅读页按正则给书名着色。'
            + '导入/导出本端不可用（不摆假按钮）。'
        })
      } else if (this.visibleRules().length === 0) {
        SettingsHintText({ text: '没有匹配「' + this.ruleQuery + '」的规则。' })
      } else {
        this.batchRow()
        List({ space: HosSpacing.xs }) {
          ForEach(this.visibleRules(), (rule: HighlightTagRule) => {
            ListItem() {
              this.ruleRow(rule)
            }
          }, (rule: HighlightTagRule) => 'rule_' + rule.id.toString()).onMove(this.ruleQuery.trim().length === 0
            ? (from: number, to: number): void => {
                this.onRuleMove(from, to);
              }
            : undefined)
        }
        .width('100%')
        .divider({ strokeWidth: 1, color: HosColors.separator, startMargin: HosSpacing.md, endMargin: HosSpacing.md })
      }
      SettingsHintText({
        text: '长按规则行拖拽可排序（官方 List 拖拽，落库 order）。'
      })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 标签列表：新建 + 全部自定义标签（groupId > 0）行 */
  @Builder
  tagsSection() {
    Column({ space: HosSpacing.sm }) {
      Row() {
        Text('新建标签')
          .fontSize(HosType.body2)
          .fontColor(HosColors.emphasize)
          .padding({ top: HosSpacing.xs, bottom: HosSpacing.xs })
          .onClick(() => {
            this.openCreateTag();
          })
        Blank()
      }
      .width('100%')
      .padding({ left: HosSpacing.md, right: HosSpacing.md })
      if (this.tags.length === 0) {
        SettingsHintText({
          text: '还没有自定义标签。「新建标签」建一个，再到书架选中书籍用「标签处理」批量归类。'
        })
      } else {
        List({ space: HosSpacing.xs }) {
          ForEach(this.tags, (group: BookGroup) => {
            ListItem() {
              this.tagRow(group)
            }
          }, (group: BookGroup) => 'tag_' + group.groupId.toString())
        }
        .width('100%')
        .divider({ strokeWidth: 1, color: HosColors.separator, startMargin: HosSpacing.md, endMargin: HosSpacing.md })
      }
      SettingsHintText({
        text: '标签与书架标签条同源（book_groups）。「全部」与内置分组不在此列；这里增删改后书架立即刷新。'
      })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 标签命名浮层（新建/重命名；与 CoverAlbumManageScreen.nameOverlay 同一形态，零生产依赖） */
  @Builder
  tagOverlay() {
    Column() {
      Column() {
        Text(this.tagDialog === TAG_DIALOG_CREATE ? '新建标签' : '重命名标签')
          .fontSize(HosType.title4)
          .fontWeight(FontWeight.Medium)
          .fontColor(HosColors.textPrimary)
          .width('100%')
        TextInput({ placeholder: '标签名称', text: this.tagDraft })
          .width('100%')
          .margin({ top: HosSpacing.md })
          .onChange((value: string) => {
            this.tagDraft = value;
          })
        Row() {
          Text('取消')
            .fontSize(HosType.body2)
            .fontColor(HosColors.textSecondary)
            .padding(HosSpacing.sm)
            .onClick(() => {
              this.closeTagDialog();
            })
          Text('保存')
            .fontSize(HosType.body2)
            .fontColor(HosColors.emphasize)
            .padding(HosSpacing.sm)
            .onClick(() => {
              this.saveTag();
            })
        }
        .width('100%')
        .justifyContent(FlexAlign.End)
        .margin({ top: HosSpacing.sm })
      }
      .width('86%')
      .padding(HosSpacing.lg)
      .borderRadius(HosRadius.dialog)
      .backgroundColor(HosColors.dialogBackground)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(HosColors.maskLight)
  }

  /** 规则编辑器（bindSheet；上游 HighlightTagRuleEditSheet 的对应物；编辑态含删除） */
  @Builder
  editorSheet() {
    Column({ space: HosSpacing.md }) {
      Text(this.editId > 0 ? '编辑标签规则' : '新建标签规则')
        .fontSize(HosType.title4)
        .fontWeight(FontWeight.Medium)
        .fontColor(HosColors.textPrimary)
        .width('100%')
      TextInput({ text: this.editTitle, placeholder: '标题（阅读页标签名）' })
        .height(HosSizes.mediumButton)
        .fontSize(HosType.body2)
        .backgroundColor(HosColors.textFieldBackground)
        .borderRadius(HosRadius.textField)
        .padding({ left: HosSpacing.md, right: HosSpacing.md })
        .onChange((value: string) => {
          this.editTitle = value;
        })
      TextInput({ text: this.editPattern, placeholder: '正则（命中书名后按该标签着色）' })
        .height(HosSizes.mediumButton)
        .fontSize(HosType.body2)
        .backgroundColor(HosColors.textFieldBackground)
        .borderRadius(HosRadius.textField)
        .padding({ left: HosSpacing.md, right: HosSpacing.md })
        .onChange((value: string) => {
          this.editPattern = value;
        })
      Row() {
        if (this.editId > 0) {
          Text('删除')
            .fontSize(HosType.body2)
            .fontColor(HosColors.warning)
            .padding(HosSpacing.sm)
            .onClick(() => {
              const target: HighlightTagRule | null = this.ruleById(this.editId);
              if (target !== null) {
                this.confirmDeleteRule(target);
              }
            })
        }
        Blank()
        Text('取消')
          .fontSize(HosType.body2)
          .fontColor(HosColors.textSecondary)
          .padding(HosSpacing.sm)
          .onClick(() => {
            this.showEditor = false;
          })
        Text('保存')
          .fontSize(HosType.body2)
          .fontColor(HosColors.emphasize)
          .padding(HosSpacing.sm)
          .onClick(() => {
            this.saveEditor();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.md, bottom: HosSpacing.xl })
  }

  private ruleById(ruleId: number): HighlightTagRule | null {
    for (const rule of this.rules) {
      if (rule.id === ruleId) {
        return rule;
      }
    }
    return null;
  }

  build() {
    Stack() {
      SecondaryPage({ title: '标签管理', pageKey: 'highlightTagRule', backLabel: '返回', onBack: () => {
        this.onBack();
      } }) {
        Tabs({ barPosition: BarPosition.Start, index: this.editTab }) {
          TabContent() {
            this.tagsSection()
          }.tabBar('标签')

          TabContent() {
            this.rulesSection()
          }.tabBar('规则')
        }
        .barMode(BarMode.Fixed)
        .width('100%')
        .layoutWeight(1)
      }
      if (this.tagDialog !== TAG_DIALOG_NONE) {
        this.tagOverlay()
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.showEditor, this.editorSheet(), {
      height: SheetSize.MEDIUM,
      onDisappear: () => {
        this.showEditor = false;
      }
    })
  }
}

// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------
// previewTags / previewRules 注入 mock，不触数据层（预览环境无 RDB；同 TtsCacheScreen.cleanDaysOverride 口径）。

function previewTagList(): BookGroup[] {
  const first: BookGroup = new BookGroup();
  first.groupId = 4;
  first.groupName = '追更';
  first.order = 0;
  const second: BookGroup = new BookGroup();
  second.groupId = 8;
  second.groupName = '完本';
  second.order = 1;
  const third: BookGroup = new BookGroup();
  third.groupId = 16;
  third.groupName = '科幻';
  third.order = 2;
  return [first, second, third];
}

function previewRuleList(): HighlightTagRule[] {
  const first: HighlightTagRule = new HighlightTagRule();
  first.id = 1000;
  first.title = '科幻';
  first.pattern = '科幻|星际';
  first.enabled = true;
  first.order = 0;
  const second: HighlightTagRule = new HighlightTagRule();
  second.id = 1001;
  second.title = '完结';
  second.pattern = '完本|完结';
  second.enabled = false;
  second.order = 1;
  return [first, second];
}

@Preview({ title: 'HighlightTagRuleScreen', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct HighlightTagRuleScreenPreview {
  build() {
    Column() {
      HighlightTagRuleScreen({
        previewTags: previewTagList(),
        previewRules: previewRuleList()
      })
    }
    .backgroundColor(HosColors.background)
  }
}
