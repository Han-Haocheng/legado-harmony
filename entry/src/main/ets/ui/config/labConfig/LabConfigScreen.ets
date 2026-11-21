import { ClickableSettingItem, SettingsGroup, SettingsHintText, SettingsPage, SwitchSettingItem } from '../components/SettingItems';
import { SettingSpec } from '../search/SettingSpec';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { LabSettings } from '../../../help/config/settings/LabSettings';

/**
 * 实验室设置页。
 * Kotlin 源: ui/config/labConfig/LabConfigScreen.kt + LabConfigContract.kt + LabConfigViewModel.kt
 *
 * 逐项对齐上游三段：
 *   ① 无标题组：启用实验室（labEnabled）
 *   ② 启用后才出现：标题「显示」→ 墨水屏显示（labEInkDisplay）；打开后附一行提示文案
 *   ③ 标题「诊断」：导出全文页码诊断（右值 = 诊断条数）
 *
 * 上游 effect 是把诊断文本丢给系统分享（LocalPageEstimateMetrics.export() + ACTION_SEND）。
 * 那个指标收集器（ui/book/read/pageestimate/LocalPageEstimateMetrics）还没移植，
 * 所以这里只保留入口与计数 0，导出动作打 TODO 提示，不伪造数据。
 */
@Component
export struct LabConfigScreen {
  onBack: () => void = () => {};
  @State private settings: LabSettings = new LabSettings();
  /** 上游 LocalPageEstimateMetrics.size()；指标收集器未移植前恒为 0 */
  @State private diagnosticCount: number = 0;

  aboutToAppear(): void {
    this.settings = SettingsGateways.lab.currentSettings;
  }

  private reload(): void {
    this.settings = SettingsGateways.lab.currentSettings;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  build() {
    SettingsPage({ title: '实验室', onBack: () => { this.onBack(); } }) {
      SettingsGroup() {
        SwitchSettingItem({
          title: '启用实验室',
          description: '开启后显示实验性功能，可能不稳定',
          checked: this.settings.enabled,
          onCheckedChange: (value: boolean) => {
            SettingsGateways.lab.update((current: LabSettings): LabSettings => {
              const next: LabSettings = current.clone();
              next.enabled = value;
              return next;
            });
            this.reload();
          }
        })
      }

      if (this.settings.enabled) {
        SettingsGroup({ title: '显示' }) {
          SwitchSettingItem({
            title: '墨水屏显示',
            description: '在平板界面显示墨水屏选项',
            checked: this.settings.eInkDisplay,
            onCheckedChange: (value: boolean) => {
              SettingsGateways.lab.update((current: LabSettings): LabSettings => {
                const next: LabSettings = current.clone();
                next.eInkDisplay = value;
                return next;
              });
              this.reload();
            }
          })
          if (this.settings.eInkDisplay) {
            SettingsHintText({ text: '可在 主题 → 显示 中调整墨水屏设置' })
          }
        }
      }

      SettingsGroup({ title: '诊断' }) {
        ClickableSettingItem({
          title: '导出全文页码诊断',
          description: '分享本机最近的估算与校正记录，不会自动上传。',
          option: this.diagnosticCount.toString() + ' 条',
          onClickAction: () => {
            // TODO(页码指标)：上游 LocalPageEstimateMetrics.export() + ACTION_SEND 分享文本。
            // 该指标收集器（ui/book/read/pageestimate）未移植，先在界面上明确告知，不伪造数据。
            this.toast('页码诊断收集器尚未移植，暂无可导出数据');
          }
        })
      }
    }
  }
}

/** 本页设置项清单（搜索索引的唯一来源：新增/删除设置项必须同步这里，否则搜不到） */
export const LAB_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('lab.lab_enabled_title', '启用实验室', '', '开启后显示实验性功能，可能不稳定'),
  new SettingSpec('lab.lab_eink_display_title', '墨水屏显示', '显示', '在平板界面显示墨水屏选项'),
  new SettingSpec('lab.lab_page_estimate_diagnostics_title', '导出全文页码诊断', '诊断', ''),
];
