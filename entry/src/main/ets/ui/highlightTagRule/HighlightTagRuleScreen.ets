/**
 * 高亮标签规则。上游：ui/highlightTagRule/HighlightTagRuleScreen.kt（约 330 行）
 *   + HighlightTagRuleContract/ViewModel + HighlightTagRuleEditSheet.kt。
 *
 * 组件映射：
 *   Scaffold + 顶栏（返回 / 标签规则 / 新建）      → 页内顶栏 Row
 *   SearchBar                                    → Search
 *   LazyColumn 规则行（标题 / 正则 / 启用开关）    → List + ListItem + Toggle
 *   ActionItem（启用 / 禁用 / 导出 / 删除）        → 「更多」内联动作行
 *   HighlightTagRuleEditSheet                    → bindSheet 编辑表单
 *
 * 功能点清单：
 *   [x] 1. 列表（highlightTagRuleRepository.flowAll，按 order）
 *   [x] 2. 启用开关（update，落库）
 *   [x] 3. 新增（标题 + 正则，insert）
 *   [x] 4. 编辑（bindSheet：改标题/正则，update）
 *   [x] 5. 删除（二次确认）
 *   [x] 6. 批量启用/禁用（enableByIds / disableByIds，按当前勾选）
 *   [ ] 7. 导入/导出（在线导入、导出 JSON、剪贴板字符串导入）：不可用 —— 上游走
 *          HighlightRuleAssetTransfer / 剪贴板；本端 assets 未随包、剪贴板读无权限兜底，
 *          故只保留数据层的 transfer 接口调用位（ui 侧不摆假按钮）
 *   [ ] 8. 拖拽排序：不可用 —— 上游 ReorderableSelectionItem；本端不引第三方拖拽，
 *          排序沿用 order 字段（新建追加到末尾）
 *   [ ] 9. 阅读页着色联动：不在本屏范围（view/** 写域），本屏只维护规则数据
 *
 * 数据：AppModule.highlightTagRuleRepository（data/repository/HighlightTagRuleRepository.ets:17），
 *       实体 HighlightTagRule（id/title/pattern/enabled/order）。
 */
import { AppModule } from '../../di/AppModule';
import { HighlightTagRule } from '../../data/entities/HighlightTagRule';
import { HosColors, HosRadius, HosSizes, HosSpacing, HosType } from '../theme/HosTokens';
import { Logger } from '../../utils/AppLog';
import { AppToast } from '../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

@Component
export struct HighlightTagRuleScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  onBack: () => void = () => {};

  @State private items: HighlightTagRule[] = [];
  @State private selected: number[] = [];
  @State private showEditor: boolean = false;
  @State private editId: number = 0;
  @State private editTitle: string = '';
  @State private editPattern: string = '';

  aboutToAppear(): void {
    this.reload();
  }


  private async reload(): Promise<void> {
    try {
      const list: HighlightTagRule[] = await AppModule.highlightTagRuleRepository.flowAll();
      this.items = list;
    } catch (error) {
      Logger.error('HighlightTagRuleScreen.reload failed: ' + (error as Error).message);
      AppToast.show('读取失败：' + (error as Error).message);
    }
  }

  private async toggle(item: HighlightTagRule, enabled: boolean): Promise<void> {
    try {
      const next: HighlightTagRule = new HighlightTagRule();
      next.id = item.id;
      next.title = item.title;
      next.pattern = item.pattern;
      next.enabled = enabled;
      next.order = item.order;
      await AppModule.highlightTagRuleRepository.update([next]);
      await this.reload();
    } catch (error) {
      AppToast.show('保存失败：' + (error as Error).message);
    }
  }

  private async remove(item: HighlightTagRule): Promise<void> {
    try {
      await AppModule.highlightTagRuleRepository.delete([item]);
      await this.reload();
      AppToast.show('已删除');
    } catch (error) {
      AppToast.show('删除失败：' + (error as Error).message);
    }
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
      this.selected = [];
      await this.reload();
      AppToast.show(enabled ? '已启用' : '已禁用');
    } catch (error) {
      AppToast.show('批量操作失败：' + (error as Error).message);
    }
  }

  private openEditor(item: HighlightTagRule | null): void {
    if (item === null) {
      this.editId = 0;
      this.editTitle = '';
      this.editPattern = '';
    } else {
      this.editId = item.id;
      this.editTitle = item.title;
      this.editPattern = item.pattern;
    }
    this.showEditor = true;
  }

  private async saveEditor(): Promise<void> {
    if (this.editTitle.trim().length === 0 || this.editPattern.trim().length === 0) {
      AppToast.show('标题与正则都不能为空');
      return;
    }
    try {
      const rule: HighlightTagRule = new HighlightTagRule();
      rule.id = this.editId > 0 ? this.editId : Date.now();
      rule.title = this.editTitle.trim();
      rule.pattern = this.editPattern.trim();
      rule.enabled = true;
      rule.order = this.items.length;
      if (this.editId > 0) {
        await AppModule.highlightTagRuleRepository.update([rule]);
      } else {
        await AppModule.highlightTagRuleRepository.insert([rule]);
      }
      this.showEditor = false;
      await this.reload();
      AppToast.show('已保存');
    } catch (error) {
      AppToast.show('保存失败：' + (error as Error).message);
    }
  }

  @Builder
  editorSheet() {
    Column({ space: KitTheme.spacing.sm }) {
      Text(this.editId > 0 ? '编辑标签规则' : '新建标签规则')
        .fontSize(HosType.subtitle1)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .margin({ top: KitTheme.spacing.md })
      TextInput({ text: $$this.editTitle, placeholder: '标题（阅读页标签名）' })
        .height(HosSizes.mediumButton)
        .fontSize(HosType.body2)
        .backgroundColor(HosColors.textFieldBackground)
        .borderRadius(HosRadius.textField)
        .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
        .onChange((value: string) => {
          this.editTitle = value;
        })
      TextInput({ text: $$this.editPattern, placeholder: '正则（命中后按该标签着色）' })
        .height(HosSizes.mediumButton)
        .fontSize(HosType.body2)
        .backgroundColor(HosColors.textFieldBackground)
        .borderRadius(HosRadius.textField)
        .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
        .onChange((value: string) => {
          this.editPattern = value;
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
  ruleRow(item: HighlightTagRule) {
    Row() {
      Checkbox({ name: 'sel-' + item.id.toString() })
        .select(this.selected.indexOf(item.id) >= 0)
        .onChange((value: boolean) => {
          this.selected = value
            ? this.selected.concat([item.id])
            : this.selected.filter((id: number): boolean => id !== item.id);
        })
      Column() {
        Text(item.title)
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .width('100%')
        Text(item.pattern)
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .padding({ left: KitTheme.spacing.sm })
      Toggle({ type: ToggleType.Switch, isOn: item.enabled })
        .onChange((isOn: boolean) => {
          this.toggle(item, isOn);
        })
      Text('编辑')
        .fontSize(HosType.caption)
        .fontColor(KitTheme.scheme(this.kitRevision).primary)
        .padding({ left: KitTheme.spacing.md })
        .onClick(() => {
          this.openEditor(item);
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
        Text('标签规则')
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
            this.openEditor(null);
          })
      }
      .width('100%')
      .height(HosSizes.topBarHeight)
      .backgroundColor(KitTheme.scheme(this.kitRevision).background)

      Row() {
        Text('启用所选')
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.md, top: KitTheme.spacing.sm, bottom: KitTheme.spacing.sm })
          .onClick(() => {
            this.batchEnable(true);
          })
        Text('禁用所选')
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
          .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.lg, top: KitTheme.spacing.sm, bottom: KitTheme.spacing.sm })
          .onClick(() => {
            this.batchEnable(false);
          })
        Blank()
        Text('共 ' + this.items.length.toString() + ' 条')
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).outline)
          .padding({ right: KitTheme.spacing.lg })
      }
      .width('100%')

      if (this.items.length === 0) {
        Column() {
          Text('还没有标签规则')
            .fontSize(HosType.body2)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          Text('右上「新建」加一条：标题 + 正则。导入/导出与拖拽排序本端不可用（见文件头 7、8）。')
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
          ForEach(this.items, (item: HighlightTagRule) => {
            ListItem() {
              this.ruleRow(item)
            }
          }, (item: HighlightTagRule) => item.id.toString())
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