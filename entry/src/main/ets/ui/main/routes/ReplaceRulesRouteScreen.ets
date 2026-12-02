import { ReadTheme } from '../../../common/Constants';
import { AppModule } from '../../../di/AppModule';
import { ReplaceRule } from '../../../data/entities/ReplaceRule';
import { Logger } from '../../../utils/AppLog';
import { ReplaceRuleView } from '../../../view/ReplaceRuleView';

/**
 * 替换净化。上游：MainRouteReplaceRules → ui/replace/ReplaceRuleActivity
 *
 * 「我的 → 规则 → 替换净化」与书架「更多 → 替换净化」都落到这里。
 * 规则列表的装载/开关/删除/保存原本在 pages/Index.ets 里，随页面一起搬过来。
 */
@Component
export struct ReplaceRulesRouteScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State rules: ReplaceRule[] = [];

  onBack: () => void = () => {};

  aboutToAppear(): void {
    this.loadRules();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 1800 });
  }

  private async loadRules(): Promise<void> {
    try {
      this.rules = await AppModule.replaceRuleRepository.flowAll();
    } catch (err) {
      Logger.error('loadReplaceRules failed: ' + (err as Error).message);
      this.toast('规则加载失败');
    }
  }

  private async toggleRule(rule: ReplaceRule): Promise<void> {
    try {
      await AppModule.replaceRuleRepository.setEnabled(rule.id, !rule.isEnabled);
      await this.loadRules();
    } catch (err) {
      Logger.error('toggleRule failed: ' + (err as Error).message);
      this.toast('操作失败');
    }
  }

  private async deleteRule(rule: ReplaceRule): Promise<void> {
    try {
      await AppModule.replaceRuleRepository.delete(rule);
      await this.loadRules();
      this.toast('已删除');
    } catch (err) {
      Logger.error('deleteRule failed: ' + (err as Error).message);
      this.toast('删除失败');
    }
  }

  private async saveRule(rule: ReplaceRule): Promise<void> {
    try {
      if (rule.id === 0) {
        await AppModule.replaceRuleRepository.insert([rule]);
      } else {
        await AppModule.replaceRuleRepository.update([rule]);
      }
      await this.loadRules();
      this.toast('已保存');
    } catch (err) {
      Logger.error('saveRule failed: ' + (err as Error).message);
      this.toast('保存失败');
    }
  }

  build() {
    ReplaceRuleView({
      rules: this.rules,
      onBack: () => {
        this.onBack();
      },
      onToggle: (rule: ReplaceRule) => {
        this.toggleRule(rule);
      },
      onDelete: (rule: ReplaceRule) => {
        this.deleteRule(rule);
      },
      onSave: (rule: ReplaceRule) => {
        this.saveRule(rule);
      }
    })
  }
}
