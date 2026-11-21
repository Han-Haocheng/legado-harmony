import { ClickableSettingItem, DropdownSettingItem, SettingsGroup, SettingsPage, SliderSettingItem } from '../components/SettingItems';
import { SettingSpec } from '../search/SettingSpec';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { TranslationConstants } from '../../../help/config/settings/TranslationConstants';
import { TranslationSettings } from '../../../help/config/settings/TranslationSettings';

/**
 * 翻译设置页。
 * Kotlin 源: ui/config/translation/TranslationConfigScreen.kt + TranslationConfigViewModel.kt
 *
 * 三段，与上游一致：
 *   ① 标题「翻译提供商」：provider 下拉（Google Translate / 应用 AI 接口）
 *   ② 标题「翻译选项」：目标语言下拉 + 每块最大字符数滑杆（1000..10000，steps=17，默认 10000）
 *   ③ 仅当 provider == 应用 AI 接口：标题「AI 设置」→ 使用应用 AI 接口（跳 AI 设置）
 *
 * 上游 ViewModel 只改三个字段（provider / targetLanguage / maxCharsPerChunk），
 * concurrentChunks / retryCount 在此页没有入口，但 toPrefMap 会整组写回，
 * 所以 ConfigBridge.updateTranslationSettings 保持「读整组 → 改 → 写整组」，与上游 atomicUpdate 同构。
 */
@Component
export struct TranslationConfigScreen {
  onBack: () => void = () => {};
  /** 上游 onNavigateToAi；AI 设置页尚未移植，由宿主跳转 */
  onOpenAi: () => void = () => {};
  @State private settings: TranslationSettings = new TranslationSettings();

  aboutToAppear(): void {
    this.settings = SettingsGateways.translation.currentSettings;
  }

  private reload(): void {
    this.settings = SettingsGateways.translation.currentSettings;
  }

  build() {
    SettingsPage({ title: '翻译设置', onBack: () => { this.onBack(); } }) {
      SettingsGroup({ title: '翻译提供商' }) {
        DropdownSettingItem({
          title: '提供商',
          selectedValue: this.settings.provider,
          displayEntries: ['Google Translate', '应用 AI 接口'],
          entryValues: TranslationConstants.providerValues(),
          onValueChange: (value: string) => {
            SettingsGateways.translation.update((current: TranslationSettings): TranslationSettings => {
              const next: TranslationSettings = current.clone();
              next.provider = value;
              return next;
            });
            this.reload();
          }
        })
      }

      SettingsGroup({ title: '翻译选项' }) {
        DropdownSettingItem({
          title: '目标语言',
          selectedValue: this.settings.targetLanguage,
          displayEntries: ['简体中文', 'English', '日本語', '한국어', 'Français', 'Deutsch', 'Español', 'Русский', 'العربية'],
          entryValues: ['zh', 'en', 'ja', 'ko', 'fr', 'de', 'es', 'ru', 'ar'],
          onValueChange: (value: string) => {
            SettingsGateways.translation.update((current: TranslationSettings): TranslationSettings => {
              const next: TranslationSettings = current.clone();
              next.targetLanguage = value;
              return next;
            });
            this.reload();
          }
        })
        SliderSettingItem({
          title: '每块最大字符数',
          value: this.settings.maxCharsPerChunk,
          defaultValue: 10000,
          min: 1000,
          max: 10000,
          step: 500,
          formatValue: (value: number): string => Math.round(value).toString(),
          onValueChange: (value: number) => {
            SettingsGateways.translation.update((current: TranslationSettings): TranslationSettings => {
              const next: TranslationSettings = current.clone();
              next.maxCharsPerChunk = Math.round(value);
              return next;
            });
            this.reload();
          }
        })
      }

      if (this.settings.provider === TranslationConstants.PROVIDER_APP_AI) {
        SettingsGroup({ title: 'AI 设置' }) {
          ClickableSettingItem({
            title: '使用应用 AI 接口',
            description: '模型、API Key 和协议在 AI 设置中配置。',
            onClickAction: () => {
              this.onOpenAi();
            }
          })
        }
      }
    }
  }
}

/** 本页设置项清单（搜索索引的唯一来源：新增/删除设置项必须同步这里，否则搜不到） */
export const TRANSLATION_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('translation.llm_provider', '提供商', '翻译提供商', ''),
  new SettingSpec('translation.llm_target_language', '目标语言', '翻译选项', ''),
  new SettingSpec('translation.llm_max_chars_per_chunk', '每块最大字符数', '翻译选项', ''),
  new SettingSpec('translation.translation_app_ai_provider', '使用应用 AI 接口', 'AI 设置', '模型、API Key 和协议在 AI 设置中配置。'),
];
