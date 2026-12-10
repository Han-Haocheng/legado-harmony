/**
 * 规则订阅。上游：ui/rss/subscription/RuleSubScreen.kt（306 行）+ RuleSubViewModel.kt
 *   + data/repository/RuleSubscriptionRepository.kt + data/entities/RuleSub.kt。
 *
 * 组件映射：
 *   Scaffold + 顶栏（返回 / 搜索 / 排序 / 新增）        → 页内顶栏 Row + bindMenu
 *   LazyColumn 订阅条目（勾选 / 名称 / URL / 类型 / 时间）→ List + ListItem
 *   SelectionItemCard 多选 + 删除                       → 底部操作条
 *   RuleSubEditDialog（名称 / URL / 类型）              → bindSheet 表单
 *   RoundDropdownMenuItem（重置排序）                   → bindMenu
 *
 * 功能点清单：
 *   [x] 1. 列表（名称 / URL / 类型 / 更新时间），数据来自 ruleSubs 表真实读取
 *   [x] 2. 名称/URL 搜索过滤
 *   [x] 3. 多选勾选 + 全选 / 反选 / 清空
 *   [x] 4. 新增订阅（名称 + URL + 类型）
 *   [x] 5. 编辑订阅（同一表单）
 *   [x] 6. 删除单条
 *   [x] 7. 删除选中
 *   [x] 8. 类型切换（书源 / 订阅源 / 替换规则 / 自动识别，值对齐上游 RuleSubType 0/1/2/3）
 *   [x] 9. 重置排序（customOrder 归零后按 id 重排落库）
 *   [x] 10. 返回宿主
 *   [ ] 11. 打开订阅内容（Open）：不可用 —— 按类型分别依赖：书源在线导入、RssSourceImportDialog、
 *          ImportReplaceRuleDialog 均未移植（RssSourceImporter.read 直接抛「依赖尚未移植」）
 *   [ ] 12. 立即更新 / 同步订阅：不可用 —— RuleSubscriptionRepository 只有本地 CRUD，
 *          上游的下载与解析链路（订阅拉取 → 导入对应规则）未移植
 *   [ ] 13. 自动更新开关：数据字段保留（autoUpdate 落库），但无同步链路可执行 —— 记作部分可用
 *
 * 数据：AppModule.ruleSubscriptionRepository（all/insert/update/delete，真实 ruleSubs 表）。
 * 偏差：打开与更新两项如实置灰并说明，不伪造同步结果。
 */
import { AppModule } from '../../../di/AppModule';
import { RuleSub } from '../../../data/entities/RuleSub';
import { HosColors, HosRadius, HosSizes, HosType } from '../../theme/HosTokens';
import { Logger } from '../../../utils/AppLog';
import { AppToast } from '../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

const TYPE_LABELS: string[] = ['书源', '订阅源', '替换规则', '自动识别'];

class RuleSubDraft {
  id: number = 0;
  name: string = '';
  url: string = '';
  type: number = 0;

  constructor(id: number, name: string, url: string, type: number) {
    this.id = id;
    this.name = name;
    this.url = url;
    this.type = type;
  }
}

@Component
export struct RuleSubScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  onBack: () => void = () => {};

  @State private rules: RuleSub[] = [];
  @State private selected: string[] = [];
  @State private query: string = '';
  @State private showSearch: boolean = false;
  @State private editing: boolean = false;
  @State private draftName: string = '';
  @State private draftUrl: string = '';
  @State private draftType: number = 0;
  @State private draftId: number = 0;
  @State private loading: boolean = true;
  @State private errorText: string = '';


  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    this.loading = true;
    this.errorText = '';
    try {
      const rules: RuleSub[] = await AppModule.ruleSubscriptionRepository.all();
      rules.sort((a: RuleSub, b: RuleSub) => {
        if (a.customOrder !== b.customOrder) {
          return a.customOrder - b.customOrder;
        }
        return a.id - b.id;
      });
      this.rules = rules;
      this.selected = [];
      this.loading = false;
    } catch (error) {
      this.loading = false;
      this.errorText = '读取订阅失败：' + (error as Error).message;
      Logger.error('RuleSubScreen.load failed: ' + (error as Error).message);
    }
  }

  private visible(): RuleSub[] {
    const keyword: string = this.query.trim().toLowerCase();
    if (keyword.length === 0) {
      return this.rules;
    }
    return this.rules.filter((rule: RuleSub) => {
      return rule.name.toLowerCase().indexOf(keyword) >= 0
        || rule.url.toLowerCase().indexOf(keyword) >= 0;
    });
  }

  private isSelected(rule: RuleSub): boolean {
    return this.selected.indexOf(rule.id.toString()) >= 0;
  }

  private toggle(rule: RuleSub): void {
    const key: string = rule.id.toString();
    const index: number = this.selected.indexOf(key);
    if (index >= 0) {
      const next: string[] = this.selected.slice();
      next.splice(index, 1);
      this.selected = next;
    } else {
      this.selected = this.selected.concat([key]);
    }
  }

  private selectAll(): void {
    this.selected = this.visible().map((rule: RuleSub) => rule.id.toString());
  }

  private invertSelection(): void {
    const next: string[] = [];
    for (const rule of this.visible()) {
      if (!this.isSelected(rule)) {
        next.push(rule.id.toString());
      }
    }
    this.selected = next;
  }

  private openEdit(rule: RuleSub | null): void {
    if (rule === null) {
      this.draftId = 0;
      this.draftName = '';
      this.draftUrl = '';
      this.draftType = 0;
    } else {
      this.draftId = rule.id;
      this.draftName = rule.name;
      this.draftUrl = rule.url;
      this.draftType = rule.type;
    }
    this.editing = true;
  }

  private async saveDraft(): Promise<void> {
    if (this.draftUrl.trim().length === 0) {
      AppToast.show('订阅 URL 不能为空');
      return;
    }
    const rule: RuleSub = new RuleSub();
    rule.id = this.draftId > 0 ? this.draftId : Date.now();
    rule.name = this.draftName.trim().length > 0 ? this.draftName.trim() : this.draftUrl.trim();
    rule.url = this.draftUrl.trim();
    rule.type = this.draftType;
    rule.autoUpdate = false;
    rule.update = Date.now();
    try {
      if (this.draftId > 0) {
        rule.autoUpdate = this.findRule(this.draftId).autoUpdate;
        await AppModule.ruleSubscriptionRepository.update([rule]);
      } else {
        await AppModule.ruleSubscriptionRepository.insert(rule);
      }
      this.editing = false;
      AppToast.show('已保存');
      await this.load();
    } catch (error) {
      AppToast.show('保存失败：' + (error as Error).message);
    }
  }

  private findRule(id: number): RuleSub {
    for (const rule of this.rules) {
      if (rule.id === id) {
        return rule;
      }
    }
    return new RuleSub();
  }

  private async removeRule(rule: RuleSub): Promise<void> {
    try {
      await AppModule.ruleSubscriptionRepository.delete(rule);
      await this.load();
      AppToast.show('已删除');
    } catch (error) {
      AppToast.show('删除失败：' + (error as Error).message);
    }
  }

  private async removeSelected(): Promise<void> {
    if (this.selected.length === 0) {
      AppToast.show('先勾选要删除的订阅');
      return;
    }
    try {
      for (const rule of this.rules) {
        if (this.isSelected(rule)) {
          await AppModule.ruleSubscriptionRepository.delete(rule);
        }
      }
      this.selected = [];
      await this.load();
      AppToast.show('已删除');
    } catch (error) {
      AppToast.show('删除失败：' + (error as Error).message);
    }
  }

  private async toggleAutoUpdate(rule: RuleSub): Promise<void> {
    const next: RuleSub = new RuleSub();
    next.id = rule.id;
    next.name = rule.name;
    next.url = rule.url;
    next.type = rule.type;
    next.customOrder = rule.customOrder;
    next.update = rule.update;
    next.autoUpdate = !rule.autoUpdate;
    try {
      await AppModule.ruleSubscriptionRepository.update([next]);
      await this.load();
    } catch (error) {
      AppToast.show('保存自动更新失败：' + (error as Error).message);
    }
  }

  private async resetOrder(): Promise<void> {
    try {
      const ordered: RuleSub[] = this.rules.slice();
      const next: RuleSub[] = [];
      for (let i = 0; i < ordered.length; i++) {
        const rule: RuleSub = new RuleSub();
        rule.id = ordered[i].id;
        rule.name = ordered[i].name;
        rule.url = ordered[i].url;
        rule.type = ordered[i].type;
        rule.autoUpdate = ordered[i].autoUpdate;
        rule.update = ordered[i].update;
        rule.customOrder = i;
        next.push(rule);
      }
      await AppModule.ruleSubscriptionRepository.update(next);
      await this.load();
      AppToast.show('排序已重置');
    } catch (error) {
      AppToast.show('重置失败：' + (error as Error).message);
    }
  }

  private typeLabel(type: number): string {
    return type >= 0 && type < TYPE_LABELS.length ? TYPE_LABELS[type] : '未知(' + type.toString() + ')';
  }

  private timeLabel(millis: number): string {
    const date: Date = new Date(millis);
    const pad = (value: number): string => value < 10 ? '0' + value.toString() : value.toString();
    return date.getFullYear().toString() + '-' + pad(date.getMonth() + 1) + '-' + pad(date.getDate());
  }

  @Builder
  menu() {
    Menu() {
      MenuItem({ content: '全选' })
        .onChange(() => {
          this.selectAll();
        })
      MenuItem({ content: '反选' })
        .onChange(() => {
          this.invertSelection();
        })
      MenuItem({ content: '清空勾选' })
        .onChange(() => {
          this.selected = [];
        })
      MenuItem({ content: '重置排序' })
        .onChange(() => {
          this.resetOrder();
        })
      MenuItem({ content: '删除选中' })
        .onChange(() => {
          this.removeSelected();
        })
    }
  }

  @Builder
  editSheet() {
    Column() {
      Text(this.draftId > 0 ? '编辑订阅' : '新增订阅')
        .fontSize(HosType.subtitle1)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .width('100%')
      TextInput({ text: $$this.draftName, placeholder: '名称（留空取 URL）' })
        .height(HosSizes.mediumButton)
        .fontSize(HosType.body2)
        .margin({ top: KitTheme.spacing.md })
        .backgroundColor(HosColors.textFieldBackground)
        .borderRadius(HosRadius.textField)
        .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
        .onChange((value: string) => {
          this.draftName = value;
        })
      TextInput({ text: $$this.draftUrl, placeholder: '订阅 URL' })
        .height(HosSizes.mediumButton)
        .fontSize(HosType.body2)
        .margin({ top: KitTheme.spacing.sm })
        .backgroundColor(HosColors.textFieldBackground)
        .borderRadius(HosRadius.textField)
        .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
        .onChange((value: string) => {
          this.draftUrl = value;
        })
      Row() {
        ForEach(TYPE_LABELS, (label: string, index: number) => {
          Text(label)
            .fontSize(HosType.body3)
            .fontColor(index === this.draftType ? KitTheme.scheme(this.kitRevision).onPrimary : KitTheme.scheme(this.kitRevision).onSurface)
            .backgroundColor(index === this.draftType ? KitTheme.scheme(this.kitRevision).primary : HosColors.componentNormal)
            .borderRadius(HosRadius.smallButton)
            .constraintSize({ minHeight: HosSizes.smallButton })
            .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
            .margin({ right: KitTheme.spacing.sm })
            .textAlign(TextAlign.Center)
            .onClick(() => {
              this.draftType = index;
            })
        }, (label: string) => 'type-' + label)
      }
      .width('100%')
      .margin({ top: KitTheme.spacing.md })
      Row() {
        Text('取消')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .padding(KitTheme.spacing.md)
          .onClick(() => {
            this.editing = false;
          })
        Text('保存')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .padding(KitTheme.spacing.md)
          .onClick(() => {
            this.saveDraft();
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
    }
    .width('100%')
    .padding(KitTheme.spacing.lg)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ruleRow(rule: RuleSub) {
    Row() {
      Checkbox({ name: rule.id.toString() })
        .select(this.isSelected(rule))
        .onChange(() => {
          this.toggle(rule);
        })
      Column() {
        Text(rule.name)
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(rule.url)
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: KitTheme.spacing.xs })
        Text(this.typeLabel(rule.type) + ' · ' + this.timeLabel(rule.update)
          + (rule.autoUpdate ? ' · 自动更新' : ''))
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).outline)
          .width('100%')
          .margin({ top: KitTheme.spacing.xs })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: KitTheme.spacing.sm })
      Text('编辑')
        .fontSize(HosType.body3)
        .fontColor(KitTheme.scheme(this.kitRevision).primary)
        .padding(KitTheme.spacing.sm)
        .onClick(() => {
          this.openEdit(rule);
        })
      Text('删除')
        .fontSize(HosType.body3)
        .fontColor(HosColors.warning)
        .padding(KitTheme.spacing.sm)
        .onClick(() => {
          this.removeRule(rule);
        })
    }
    .width('100%')
    .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.sm, top: KitTheme.spacing.sm, bottom: KitTheme.spacing.sm })
    .onClick(() => {
      this.toggle(rule);
    })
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
        Text('规则订阅')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text(this.showSearch ? '收起' : '搜索')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.sm })
          .onClick(() => {
            this.showSearch = !this.showSearch;
            if (!this.showSearch) {
              this.query = '';
            }
          })
        Text('更多')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.sm })
          .bindMenu(this.menu())
        Text('新增')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.sm, right: KitTheme.spacing.lg })
          .onClick(() => {
            this.openEdit(null);
          })
      }
      .width('100%')
      .height(HosSizes.topBarHeight)
      .backgroundColor(KitTheme.scheme(this.kitRevision).background)

      if (this.showSearch) {
        TextInput({ text: $$this.query, placeholder: '搜索名称 / URL' })
          .height(HosSizes.mediumButton)
          .fontSize(HosType.body2)
          .margin({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg, bottom: KitTheme.spacing.sm })
          .backgroundColor(HosColors.textFieldBackground)
          .borderRadius(HosRadius.textField)
          .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
          .onChange((value: string) => {
            this.query = value;
          })
      }

      if (this.loading) {
        Text('正在读取订阅…')
          .fontSize(HosType.body3)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .padding(KitTheme.spacing.lg)
      } else if (this.errorText.length > 0) {
        Text(this.errorText)
          .fontSize(HosType.body3)
          .fontColor(HosColors.warning)
          .padding(KitTheme.spacing.lg)
      } else if (this.rules.length === 0) {
        Column() {
          Text('还没有规则订阅')
            .fontSize(HosType.body1)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          Text('点右上「新增」填名称与订阅 URL；类型决定这条订阅导入后落到哪类规则。')
            .fontSize(HosType.body3)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
            .textAlign(TextAlign.Center)
            .margin({ top: KitTheme.spacing.sm })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: KitTheme.spacing.xs }) {
          ForEach(this.visible(), (rule: RuleSub) => {
            ListItem() {
              this.ruleRow(rule)
            }
          }, (rule: RuleSub) => rule.id.toString())
        }
        .width('100%')
        .layoutWeight(1)
        .divider({ strokeWidth: 1, color: KitTheme.scheme(this.kitRevision).outlineVariant })
      }

      Text('打开订阅内容与立即更新：不可用 —— 订阅下载/解析链路与三类导入对话框（书源在线导入 / '
        + 'RssSourceImportDialog / ImportReplaceRuleDialog）未移植；本页只做本地增删改与排序。')
        .fontSize(HosType.caption)
        .fontColor(KitTheme.scheme(this.kitRevision).outline)
        .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg, bottom: KitTheme.spacing.sm })
        .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(KitTheme.scheme(this.kitRevision).background)
    .bindSheet(this.editing, this.editSheet(), {
      height: 360,
      dragBar: true,
      showClose: true,
      onDisappear: () => {
        this.editing = false;
      }
    })
  }
}
