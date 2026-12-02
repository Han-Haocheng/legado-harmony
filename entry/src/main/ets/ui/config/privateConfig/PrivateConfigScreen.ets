/**
 * 隐私设置（私密内容验证）。上游：ui/config/privateConfig/PrivateConfigScreen.kt（287 行）
 *   + PrivateConfigContract.kt + PrivateConfigViewModel.kt + domain/model/settings/PrivateAccessSettings.kt。
 *
 * 组件映射：
 *   Scaffold + 顶栏（返回 / 隐私）                    → SettingsPage（ui/config/components/SettingItems）
 *   SplicedColumnGroup（私密凭据）                    → SettingsGroup「私密内容」
 *   SwitchSettingItem × 5                            → SwitchSettingItem
 *   DropdownListSettingItem（验证保持时长）            → DropdownSettingItem
 *   SearchableSetting 包装                            → 直接用 SettingItems（设置搜索页按标题检索）
 *
 * 功能点清单：
 *   [x] 1. 隐私总开关（PrivateAccessSettings.enabled）
 *   [x] 2. 切到私密分组时验证（verifyOnEnterGroup）
 *   [x] 3. 打开私密书籍时验证（verifyOnOpenBook）
 *   [x] 4. 启动应用后主动验证一次（verifyOnAppStart）
 *   [x] 5. 验证保持时长（unlockScope：每次 / 本次会话 / 直到后台）
 *   [x] 6. 后台宽限秒数（backgroundGraceSeconds，仅「直到后台」生效时展示）
 *   [x] 7. 立即锁定（PrivateAccessRepository.lock()，清掉本次已解锁状态）
 *   [x] 8. 读取真实设置（PrivateAccessRepository.readSettings / updateSettings 落 AppConfigStore）
 *   [ ] 9. 设置本地密码：不可用 —— 本端 PrivateAccessRepository 只有 verifier/salt 键的读写面
 *          （grep 'password\|setPassword' data/repository/PrivateAccessRepository.ets → 0），
 *          没有「校验+写 verifier」的接口，页面不摆假输入框
 *   [ ] 10. 私密内容生物识别：不可用 —— 端上未接入生物识别能力（无 @ohos.userIAM 调用），
 *          LocalPreferenceKeys.PRIVATE_BIOMETRIC_* 仅存信封，无法采集/校验
 *   [ ] 11. 上游「搜索项包装 SearchableSetting」：本端设置搜索按标题检索（SettingsSearchScreen），
 *          不额外包一层；语义等价
 *
 * 数据：AppModule.privateAccessRepository（真实）；AppConfigStore 初始化由启动装配负责。
 */
import { AppModule } from '../../../di/AppModule';
import { PrivateAccessSettings } from '../../../help/config/settings/PrivateAccessSettings';
import { PrivateUnlockScope } from '../../../help/config/settings/SettingsEnums';
import {
  ClickableSettingItem,
  DropdownSettingItem,
  InputSettingItem,
  SettingsGroup,
  SettingsHintText,
  SettingsPage,
  SwitchSettingItem
} from '../components/SettingItems';
import { Logger } from '../../../utils/AppLog';

const SCOPES: string[] = [PrivateUnlockScope.EveryTime, PrivateUnlockScope.AppSession, PrivateUnlockScope.UntilBackground];
const SCOPE_LABELS: string[] = ['每次都需要', '本次会话', '直到退到后台'];

@Component
export struct PrivateConfigScreen {
  onBack: () => void = () => {};

  @State private settings: PrivateAccessSettings = new PrivateAccessSettings();
  @State private scopeIndex: number = 1;
  @State private loading: boolean = true;
  @State private errorText: string = '';

  aboutToAppear(): void {
    this.reload();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private reload(): void {
    try {
      const current: PrivateAccessSettings = AppModule.privateAccessRepository.readSettings();
      this.settings = current;
      const index: number = SCOPES.indexOf(current.unlockScope);
      this.scopeIndex = index >= 0 ? index : 1;
      this.loading = false;
      this.errorText = '';
    } catch (error) {
      this.loading = false;
      this.errorText = '读取隐私设置失败：' + (error as Error).message;
      Logger.error('PrivateConfigScreen.reload failed: ' + (error as Error).message);
    }
  }

  private async save(transform: (current: PrivateAccessSettings) => PrivateAccessSettings): Promise<void> {
    try {
      await AppModule.privateAccessRepository.updateSettings(transform);
      this.reload();
    } catch (error) {
      this.toast('保存失败：' + (error as Error).message);
    }
  }

  build() {
    SettingsPage({ title: '隐私', onBack: () => { this.onBack(); } }) {
      if (this.loading) {
        SettingsHintText({ text: '正在读取隐私设置…' })
      } else if (this.errorText.length > 0) {
        SettingsHintText({ text: this.errorText })
      }

      SettingsGroup({ title: '私密内容' }) {
        SwitchSettingItem({
          title: '启用隐私保护',
          description: '关掉即整体休眠：不验证、不脱敏、不放守卫；密码与标记全部保留',
          checked: this.settings.enabled,
          onCheckedChange: (value: boolean) => {
            this.save((current: PrivateAccessSettings): PrivateAccessSettings => {
              const next: PrivateAccessSettings = current.clone();
              next.enabled = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '切到私密分组时验证',
          description: '进入私密分组前需要验证',
          checked: this.settings.verifyOnEnterGroup,
          onCheckedChange: (value: boolean) => {
            this.save((current: PrivateAccessSettings): PrivateAccessSettings => {
              const next: PrivateAccessSettings = current.clone();
              next.verifyOnEnterGroup = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '打开私密书籍时验证',
          description: '打开被标记为私密的书前需要验证',
          checked: this.settings.verifyOnOpenBook,
          onCheckedChange: (value: boolean) => {
            this.save((current: PrivateAccessSettings): PrivateAccessSettings => {
              const next: PrivateAccessSettings = current.clone();
              next.verifyOnOpenBook = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '启动应用后主动验证',
          description: '否则等到首次访问私密内容时才验证',
          checked: this.settings.verifyOnAppStart,
          onCheckedChange: (value: boolean) => {
            this.save((current: PrivateAccessSettings): PrivateAccessSettings => {
              const next: PrivateAccessSettings = current.clone();
              next.verifyOnAppStart = value;
              return next;
            });
          }
        })
      }

      SettingsGroup({ title: '验证时机' }) {
        DropdownSettingItem({
          title: '验证通过后保持多久',
          description: '每次都需要 / 本次会话 / 直到退到后台',
          selectedValue: this.settings.unlockScope,
          displayEntries: SCOPE_LABELS,
          entryValues: SCOPES,
          onValueChange: (value: string) => {
            this.save((current: PrivateAccessSettings): PrivateAccessSettings => {
              const next: PrivateAccessSettings = current.clone();
              next.unlockScope = value;
              return next;
            });
          }
        })
        if (this.settings.unlockScope === PrivateUnlockScope.UntilBackground) {
          InputSettingItem({
            title: '后台宽限秒数',
            description: '离开前台后多久才要求重新验证；0 = 立即',
            value: this.settings.backgroundGraceSeconds.toString(),
            numeric: true,
            onConfirm: (value: string) => {
              const seconds: number = parseInt(value, 10);
              if (isNaN(seconds) || seconds < 0) {
                this.toast('请输入非负整数秒');
                return;
              }
              this.save((current: PrivateAccessSettings): PrivateAccessSettings => {
                const next: PrivateAccessSettings = current.clone();
                next.backgroundGraceSeconds = seconds;
                return next;
              });
            }
          })
        }
      }

      SettingsGroup({ title: '凭据与能力' }) {
        SettingsHintText({
          text: '设置本地密码与生物识别：不可用 —— 本端 PrivateAccessRepository 没有密码采集/校验接口，'
            + '也未接入生物识别（userIAM）；因此这两项不摆无效开关。'
        })
        SettingsHintText({
          text: '已解锁状态：' + (AppModule.privateAccessRepository.isUnlockedNow() ? '本次会话已解锁' : '未解锁')
            + '；点下方「立即锁定」可清掉当前解锁状态，下次进入私密内容重新验证。'
        })
      }

      SettingsGroup() {
        ClickableSettingItem({
          title: '立即锁定',
          description: '清掉本次已解锁的书与分组授权，下次进入私密内容重新验证',
          onClickAction: () => {
            try {
              AppModule.privateAccessRepository.lock();
              this.toast('已锁定');
              this.reload();
            } catch (error) {
              this.toast('锁定失败：' + (error as Error).message);
            }
          }
        })
      }
    }
  }
}
