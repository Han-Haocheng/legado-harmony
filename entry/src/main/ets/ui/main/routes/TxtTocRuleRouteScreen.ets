import { AppModule } from '../../../di/AppModule';
import { TxtTocRule } from '../../../data/entities/TxtTocRule';
import { Logger } from '../../../utils/AppLog';
import { DefaultData } from '../../../help/DefaultData';
import { TxtTocRuleView } from '../view/TxtTocRuleView';
import { MainNavigator } from '../MainNavigator';
import { ROUTE_TXT_TOC_RULE, ROUTE_TXT_TOC_RULE_PREVIEW, TxtTocRuleParam, TxtTocRulePreviewParam } from '../MainNavKey';
import { AppToast } from '../../common';

/**
 * TXT 目录规则。上游：MainRouteTxtTocRule(initialRule, pickForBookUrl) → ui/book/toc/rule/TxtRuleScreen.kt
 *
 * 「我的 → 规则 → TXT 目录规则」与书架「更多 → TXT 分章规则」都落到这里；
 * 预览页「管理」也在 pick 模式（pickForBookUrl 非空）进入本页。
 *
 * 本类只做装载/落库/导航（视图动作全部在 TxtTocRuleView）；落库读数逐条 toast，
 * 供数据化断言（操作结果一样）。
 *
 * 平台替身（C 类，如实标注）：上游 pick 模式经 BookPageResult.TxtTocRuleChosen 回传目录页
 * （MainNavGraph ConsumeBookPageResult → TocIntent.SaveTocRegex）；本端无页面结果回传通道，
 * 等价动线 = 行菜单「应用到本书」跳 ROUTE_TXT_TOC_RULE_PREVIEW 并把所选规则写进
 * currentTocRegex（预览页高亮 + 一键应用，应用链路复用预览页既有 applyRule）。
 */
@Component
export struct TxtTocRuleRouteScreen {
  @State rules: TxtTocRule[] = [];
  @State pickBookUrl: string = '';
  @State highlightRule: string = '';

  onBack: () => void = () => {};

  aboutToAppear(): void {
    const param: object = MainNavigator.routeParam(ROUTE_TXT_TOC_RULE);
    const typed: TxtTocRuleParam = param as TxtTocRuleParam;
    if (typeof typed.pickForBookUrl === 'string') {
      this.pickBookUrl = typed.pickForBookUrl;
    }
    if (typeof typed.initialRule === 'string') {
      this.highlightRule = typed.initialRule;
    }
    this.loadRules();
  }

  private async loadRules(): Promise<void> {
    try {
      this.rules = await AppModule.txtTocRuleRepository.flowAll();
    } catch (err) {
      Logger.error('loadTocRules failed: ' + (err as Error).message);
      AppToast.show('分章规则加载失败');
    }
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

  /** 上游 SetRuleEnabled：enableByIds 单条 */
  private async toggleRule(rule: TxtTocRule): Promise<void> {
    try {
      await AppModule.txtTocRuleRepository.enableByIds([rule.id], !rule.enable);
      await this.loadRules();
      AppToast.show('共 ' + this.rules.length.toString() + ' 条 / 启用 ' + this.enabledCount().toString() + ' 条');
    } catch (err) {
      Logger.error('toggleTocRule failed: ' + (err as Error).message);
      AppToast.show('操作失败');
    }
  }

  /** 上游 DeleteRule */
  private async deleteRule(rule: TxtTocRule): Promise<void> {
    try {
      await AppModule.txtTocRuleRepository.deleteByIds([rule.id]);
      await this.loadRules();
      AppToast.show('已删除，剩 ' + this.rules.length.toString() + ' 条');
    } catch (err) {
      Logger.error('deleteTocRule failed: ' + (err as Error).message);
      AppToast.show('删除失败');
    }
  }

  /** 上游 SaveRule：isNew → insert，否则 update（id 0 由 DAO 补时间戳主键） */
  private async saveRule(rule: TxtTocRule, isNew: boolean): Promise<void> {
    try {
      if (isNew) {
        await AppModule.txtTocRuleRepository.insert([rule]);
      } else {
        await AppModule.txtTocRuleRepository.update([rule]);
      }
      await this.loadRules();
      AppToast.show((isNew ? '已新建：' : '已保存：') + rule.name);
    } catch (err) {
      Logger.error('saveTocRule failed: ' + (err as Error).message);
      AppToast.show('保存失败');
    }
  }

  /** 上游 MoveItem + SaveSortOrder：saveOrder 按 下标+1 重写 serialNumber */
  private async saveOrder(rules: TxtTocRule[]): Promise<void> {
    try {
      await AppModule.txtTocRuleRepository.saveOrder(rules);
      await this.loadRules();
    } catch (err) {
      Logger.error('saveTocRuleOrder failed: ' + (err as Error).message);
      AppToast.show('排序保存失败');
    }
  }

  /** 上游 ImportBuiltInRules → DefaultData.importDefaultTocRules（deleteDefault + insert；本端 INSERT OR REPLACE 等价） */
  private async importBuiltIn(): Promise<void> {
    try {
      const defaults: TxtTocRule[] = DefaultData.txtTocRules();
      for (let i = 0; i < defaults.length; i++) {
        await AppModule.txtTocRuleRepository.insert([defaults[i]]);
      }
      await this.loadRules();
      AppToast.show('已恢复 ' + defaults.length.toString() + ' 条内置规则');
    } catch (err) {
      Logger.error('importBuiltInTocRules failed: ' + (err as Error).message);
      AppToast.show('恢复默认失败');
    }
  }

  /** 上游 ImportSource：JSON 数组 / 旧版 rule 字段（上游实体列名 rule，本端 chapterRule）/ TSV rule|name */
  private async importText(text: string): Promise<void> {
    const parsed: TxtTocRule[] = TxtTocRuleRouteScreen.parseImportText(text);
    if (parsed.length === 0) {
      AppToast.show('没有可识别的规则');
      return;
    }
    try {
      await AppModule.txtTocRuleRepository.insert(parsed);
      await this.loadRules();
      AppToast.show('已导入 ' + parsed.length.toString() + ' 条规则');
    } catch (err) {
      Logger.error('importTocRules failed: ' + (err as Error).message);
      AppToast.show('导入失败：' + (err as Error).message);
    }
  }

  private static parseImportText(text: string): TxtTocRule[] {
    const out: TxtTocRule[] = [];
    const trimmed: string = text.trim();
    if (trimmed.indexOf('[') === 0 || trimmed.indexOf('{') === 0) {
      try {
        const value: object = JSON.parse(trimmed) as object;
        const arr: object[] = Array.isArray(value) ? value as object[] : [value];
        for (let i = 0; i < arr.length; i++) {
          const row: Record<string, object> = arr[i] as Record<string, object>;
          const chapterRule: string = TxtTocRuleRouteScreen.strOf(row, 'chapterRule').length > 0
            ? TxtTocRuleRouteScreen.strOf(row, 'chapterRule')
            : TxtTocRuleRouteScreen.strOf(row, 'rule');
          const name: string = TxtTocRuleRouteScreen.strOf(row, 'name');
          if (chapterRule.length === 0 && name.length === 0) {
            continue;
          }
          const enableRaw: string = TxtTocRuleRouteScreen.strOf(row, 'enable');
          out.push(new TxtTocRule(
            TxtTocRuleRouteScreen.numOf(row, 'id'),
            name,
            chapterRule,
            TxtTocRuleRouteScreen.strOf(row, 'volumeRule'),
            TxtTocRuleRouteScreen.strOf(row, 'example').length > 0 ? TxtTocRuleRouteScreen.strOf(row, 'example') : null,
            TxtTocRuleRouteScreen.numOf(row, 'serialNumber'),
            enableRaw.length === 0 ? true : (enableRaw !== 'false' && enableRaw !== '0')
          ));
        }
        return out;
      } catch (err) {
        Logger.warn('parseImportText json failed: ' + (err as Error).message);
        return [];
      }
    }
    const lines: string[] = trimmed.split('\n');
    for (let i = 0; i < lines.length; i++) {
      const line: string = lines[i].trim();
      if (line.length === 0) {
        continue;
      }
      const sep: number = line.lastIndexOf('|');
      if (sep > 0) {
        out.push(new TxtTocRule(0, line.substring(sep + 1).trim(), line.substring(0, sep).trim(), '', null, -1, true));
      } else {
        out.push(new TxtTocRule(0, '', line, '', null, -1, true));
      }
    }
    return out;
  }

  private static strOf(row: Record<string, object>, key: string): string {
    const value: object = row[key];
    return value === undefined || value === null ? '' : String(value);
  }

  private static numOf(row: Record<string, object>, key: string): number {
    const value: object = row[key];
    if (value === undefined || value === null) {
      return 0;
    }
    const parsed: number = Number(value);
    return Number.isFinite(parsed) ? parsed : 0;
  }

  /** 选择模式「应用到本书」→ 跳预览页带词（替身动线见文件头） */
  private previewRule(rule: TxtTocRule): void {
    if (this.pickBookUrl.length === 0) {
      return;
    }
    const param: TxtTocRulePreviewParam = new TxtTocRulePreviewParam();
    param.bookUrl = this.pickBookUrl;
    param.currentTocRegex = rule.chapterRule;
    MainNavigator.navigateToRoute(ROUTE_TXT_TOC_RULE_PREVIEW, param);
  }

  build() {
    TxtTocRuleView({
      rules: this.rules,
      pickBookUrl: this.pickBookUrl,
      highlightRule: this.highlightRule,
      onBack: (): void => {
        this.onBack();
      },
      onToggle: (rule: TxtTocRule): void => {
        this.toggleRule(rule);
      },
      onDelete: (rule: TxtTocRule): void => {
        this.deleteRule(rule);
      },
      onSave: (rule: TxtTocRule, isNew: boolean): void => {
        this.saveRule(rule, isNew);
      },
      onReorder: (rules: TxtTocRule[]): void => {
        this.saveOrder(rules);
      },
      onImportText: (text: string): void => {
        this.importText(text);
      },
      onImportBuiltIn: (): void => {
        this.importBuiltIn();
      },
      onPreviewRule: (rule: TxtTocRule): void => {
        this.previewRule(rule);
      }
    })
  }
}