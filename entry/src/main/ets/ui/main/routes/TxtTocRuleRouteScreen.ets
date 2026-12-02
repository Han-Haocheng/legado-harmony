import { ReadTheme } from '../../../common/Constants';
import { AppModule } from '../../../di/AppModule';
import { TxtTocRule } from '../../../data/entities/TxtTocRule';
import { Logger } from '../../../utils/AppLog';
import { TxtTocRuleView } from '../../../view/TxtTocRuleView';

/**
 * TXT 目录规则。上游：MainRouteTxtTocRule → ui/book/txt/TxtTocRuleActivity
 *
 * 「我的 → 规则 → TXT 目录规则」与书架「更多 → TXT 分章规则」都落到这里。
 */
@Component
export struct TxtTocRuleRouteScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State rules: TxtTocRule[] = [];

  onBack: () => void = () => {};

  aboutToAppear(): void {
    this.loadRules();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 1800 });
  }

  private async loadRules(): Promise<void> {
    try {
      this.rules = await AppModule.txtTocRuleRepository.all();
    } catch (err) {
      Logger.error('loadTocRules failed: ' + (err as Error).message);
      this.toast('分章规则加载失败');
    }
  }

  private async toggleRule(rule: TxtTocRule): Promise<void> {
    try {
      await AppModule.txtTocRuleRepository.enableByIds([rule.id], !rule.enable);
      await this.loadRules();
    } catch (err) {
      Logger.error('toggleTocRule failed: ' + (err as Error).message);
      this.toast('操作失败');
    }
  }

  private async deleteRule(rule: TxtTocRule): Promise<void> {
    try {
      await AppModule.txtTocRuleRepository.deleteByIds([rule.id]);
      await this.loadRules();
      this.toast('已删除');
    } catch (err) {
      Logger.error('deleteTocRule failed: ' + (err as Error).message);
      this.toast('删除失败');
    }
  }

  build() {
    TxtTocRuleView({
      rules: this.rules,
      theme: this.theme,
      onToggle: (rule: TxtTocRule) => {
        this.toggleRule(rule);
      },
      onDelete: (rule: TxtTocRule) => {
        this.deleteRule(rule);
      },
      onBack: () => {
        this.onBack();
      }
    })
  }
}
