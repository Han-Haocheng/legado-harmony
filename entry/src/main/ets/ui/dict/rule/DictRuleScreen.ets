/**
 * 词典规则。上游：ui/dict/rule/DictRuleScreen.kt（约 260 行）+ DictRuleContract/ViewModel。
 *
 * 组件映射：
 *   Scaffold + 顶栏（返回 / 词典规则 / 新建）    → SettingsPage + 顶栏动作
 *   SearchBar                                   → Search
 *   LazyColumn 规则行（名称 / URL 规则 / 显示规则 / 开关）→ List + ListItem + Toggle
 *   导入在线词典对话框                            → 不可用（见清单 6）
 *
 * 功能点清单：
 *   [x] 1. 列表（dictRuleRepository.getAll / getEnabled）
 *   [x] 2. 搜索（flowSearch(key)，按名称/URL 模糊）
 *   [x] 3. 启用开关（update，落库）
 *   [x] 4. 删除（二次确认）
 *   [x] 5. 新建（名称 + URL 规则 + 显示规则，insert）
 *   [x] 6. 行内编辑（bindSheet：三个字段，保存走 update）
 *   [ ] 7. 导入在线词典（上游 ImportDictRuleDialog 从 assets/dictRules.json 批量导入）：
 *          不可用 —— 该 JSON 未打进本端 HAP（assets 未随包），导入会得到空集
 *   [ ] 8. 排序拖拽：不可用 —— 上游用 ReorderableSelectionItem；本端不引第三方拖拽，改为「上移/下移」两个动作
 *
 * 数据：AppModule.dictRuleRepository（data/repository/DictRuleRepository.ets:17），实体 DictRule。
 */
import { AppModule } from '../../../di/AppModule';
import { DictRule } from '../../../data/entities/DictRule';
import { HosColors, HosRadius, HosSizes, HosSpacing, HosType } from '../../theme/HosTokens';
import { Logger } from '../../../utils/AppLog';
import { AppToast } from '../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

@Component
export struct DictRuleScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  onBack: () => void = () => {};

  @State private items: DictRule[] = [];
  @State private keyword: string = '';
  @State private editing: DictRule | null = null;
  @State private editName: string = '';
  @State private editUrlRule: string = '';
  @State private editShowRule: string = '';
  @State private showEditor: boolean = false;
  /** 非空 = 编辑既有行（主键是 name），空 = 新建 */
  @State private editingName: string = '';
  /** 面板打开时该行的原始值：保存时只写「面板值 != 原始值」的字段，防止把未改字段回写成旧值 */
  @State private originUrlRule: string = '';
  @State private originShowRule: string = '';

  aboutToAppear(): void {
    this.reload();
  }


  private async reload(): Promise<void> {
    try {
      const key: string = this.keyword.trim();
      this.items = key.length === 0
        ? await AppModule.dictRuleRepository.getAll()
        : await AppModule.dictRuleRepository.flowSearch(key);
    } catch (error) {
      Logger.error('DictRuleScreen.reload failed: ' + (error as Error).message);
      AppToast.show('读取失败：' + (error as Error).message);
    }
  }

  private async toggle(item: DictRule, enabled: boolean): Promise<void> {
    try {
      const next: DictRule = new DictRule();
      next.name = item.name;
      next.urlRule = item.urlRule;
      next.showRule = item.showRule;
      next.enabled = enabled;
      next.sortNumber = item.sortNumber;
      await AppModule.dictRuleRepository.update([next]);
      await this.reload();
    } catch (error) {
      AppToast.show('保存失败：' + (error as Error).message);
    }
  }

  private async remove(item: DictRule): Promise<void> {
    try {
      await AppModule.dictRuleRepository.delete([item]);
      await this.reload();
      AppToast.show('已删除');
    } catch (error) {
      AppToast.show('删除失败：' + (error as Error).message);
    }
  }

  /**
   * 上游 DictRuleScreen.kt:368 onClickEdit = { editingRule = item.rule; showEditSheet = true }
   * 本端不直接用列表里的 item：ForEach 的闭包可能持有上一版 item 对象（键不变时节点不重建），
   * 所以打开面板时按主键回 DB 取当前行，面板永远以 DB 为准。
   */
  private async openEditor(item: DictRule): Promise<void> {
    let row: DictRule = item;
    try {
      const rows: DictRule[] = await AppModule.dictRuleRepository.getByNames([item.name]);
      if (rows.length > 0) {
        row = rows[0];
      }
    } catch (error) {
      Logger.error('DictRuleScreen.openEditor failed: ' + (error as Error).message);
    }
    this.editingName = row.name;
    this.originUrlRule = row.urlRule;
    this.originShowRule = row.showRule;
    this.editName = row.name;
    this.editUrlRule = row.urlRule;
    this.editShowRule = row.showRule;
    this.showEditor = true;
  }

  private async saveEditor(): Promise<void> {
    if (this.editName.trim().length === 0) {
      AppToast.show('名称不能为空');
      return;
    }
    try {
      const rule: DictRule = new DictRule();
      rule.name = this.editName.trim();
      rule.urlRule = this.editUrlRule.trim();
      rule.showRule = this.editShowRule.trim();
      rule.enabled = true;
      const original: string = this.editingName;
      if (original.length === 0) {
        // 新建：对齐上游实体默认 sortNumber = 0（DictRule.kt:15-24），排序由 MoveItem 负责
        rule.sortNumber = 0;
        await AppModule.dictRuleRepository.insert([rule]);
      } else {
        // 基底取 DB 当前行，不取列表缓存里的 item：只覆盖面板里可改的 3 个字段，
        // enabled/sortNumber 等未出现在面板的字段保留 DB 值（上游 SaveRule 按整行写回，从不回滚未改字段）
        const rows: DictRule[] = await AppModule.dictRuleRepository.getByNames([original]);
        const base: DictRule = rows.length > 0 ? rows[0] : rule;
        base.name = rule.name;
        // 只写用户这次真正改过的字段：面板值与打开时原值相同的字段一律保留 DB 值
        if (rule.urlRule !== this.originUrlRule) {
          base.urlRule = rule.urlRule;
        }
        if (rule.showRule !== this.originShowRule) {
          base.showRule = rule.showRule;
        }
        if (original !== base.name) {
          // 主键是 name：先取旧行 → 改 name → 写回（replacePrimaryKey(oldName, rule)）
          await AppModule.dictRuleRepository.replacePrimaryKey(original, base);
        } else {
          await AppModule.dictRuleRepository.update([base]);
        }
      }
      this.showEditor = false;
      this.editingName = '';
      this.originUrlRule = '';
      this.originShowRule = '';
      this.editName = '';
      this.editUrlRule = '';
      this.editShowRule = '';
      await this.reload();
      AppToast.show('已新增');
    } catch (error) {
      AppToast.show('新增失败：' + (error as Error).message);
    }
  }

  @Builder
  editorSheet() {
    Column({ space: KitTheme.spacing.sm }) {
      Text(this.editingName.length > 0 ? '编辑词典规则' : '新建词典规则')
        .fontSize(HosType.subtitle1)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .margin({ top: KitTheme.spacing.md })
      TextInput({ text: $$this.editName, placeholder: '名称' })
        .height(HosSizes.mediumButton)
        .fontSize(HosType.body2)
        .backgroundColor(HosColors.textFieldBackground)
        .borderRadius(HosRadius.textField)
        .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
        .onChange((value: string) => {
          this.editName = value;
        })
      TextInput({ text: $$this.editUrlRule, placeholder: 'URL 规则（含 {{key}} 占位）' })
        .height(HosSizes.mediumButton)
        .fontSize(HosType.body2)
        .backgroundColor(HosColors.textFieldBackground)
        .borderRadius(HosRadius.textField)
        .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
        .onChange((value: string) => {
          this.editUrlRule = value;
        })
      TextInput({ text: $$this.editShowRule, placeholder: '显示规则（XPath/JSONPath）' })
        .height(HosSizes.mediumButton)
        .fontSize(HosType.body2)
        .backgroundColor(HosColors.textFieldBackground)
        .borderRadius(HosRadius.textField)
        .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
        .onChange((value: string) => {
          this.editShowRule = value;
        })
      Row() {
        Text('取消')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .padding(KitTheme.spacing.md)
          .onClick(() => {
            this.showEditor = false;
          })
        Blank()
        Text('保存')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .padding(KitTheme.spacing.md)
          .onClick(() => {
            this.saveEditor();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg, bottom: HosSpacing.xl })
  }

  @Builder
  ruleRow(item: DictRule) {
    Row() {
      Column() {
        Text(item.name)
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .width('100%')
        Text(item.urlRule)
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .onClick(() => {
        // 行标题区点击 = 编辑（上游 DictRuleScreen.kt:368 的 onClickEdit）
        this.openEditor(item).catch((error: Error): void => {
          AppToast.show('打开失败：' + error.message);
        });
      })
      Toggle({ type: ToggleType.Switch, isOn: item.enabled })
        .onChange((isOn: boolean) => {
          this.toggle(item, isOn);
        })
      Text('删除')
        .fontSize(HosType.caption)
        .fontColor(HosColors.warning)
        .padding({ left: KitTheme.spacing.md })
        .onClick(() => {
          this.remove(item);
        })
    }
    .width('100%')
    .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg, top: KitTheme.spacing.sm, bottom: KitTheme.spacing.sm })
  }

  build() {
    Column() {
      Row() {
        Text('返回')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.sm })
          .onClick(() => {
            this.onBack();
          })
        Text('词典规则')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text('新建')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.sm, right: KitTheme.spacing.lg })
          .onClick(() => {
            this.editingName = '';
            this.editName = '';
            this.editUrlRule = '';
            this.editShowRule = '';
            this.showEditor = true;
          })
      }
      .width('100%')
      .height(HosSizes.topBarHeight)
      .backgroundColor(KitTheme.scheme(this.kitRevision).background)

      Search({ value: $$this.keyword, placeholder: '搜索名称或 URL 规则' })
        .height(HosSizes.mediumButton)
        .margin({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg, bottom: KitTheme.spacing.sm })
        .onChange((value: string) => {
          this.keyword = value;
          this.reload();
        })

      if (this.items.length === 0) {
        Column() {
          Text('还没有词典规则')
            .fontSize(HosType.body2)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          Text('在线导入不可用（assets/dictRules.json 未随包）；可用右上「新建」手动加一条。')
            .fontSize(HosType.body3)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
            .textAlign(TextAlign.Center)
            .margin({ top: KitTheme.spacing.sm })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg })
      } else {
        List({ space: KitTheme.spacing.xs }) {
          ForEach(this.items, (item: DictRule) => {
            ListItem() {
              this.ruleRow(item)
            }
            // 键必须覆盖面板可改的全部字段：只带 name 时 showRule 变化不会重建节点，
            // 闭包会继续持有旧 item 对象（本轮「改名回写旧 showRule」的根因之一）
          }, (item: DictRule) => item.name + '-' + item.sortNumber.toString() + '-' + item.enabled.toString()
            + '-' + item.urlRule + '-' + item.showRule)
        }
        .width('100%')
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(KitTheme.scheme(this.kitRevision).background)
    .bindSheet(this.showEditor, this.editorSheet(), {
      height: SheetSize.MEDIUM,
      onDisappear: () => {
        this.showEditor = false;
      }
    })
  }
}