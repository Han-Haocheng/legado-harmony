import { ClickableSettingItem, DropdownSettingItem, InputSettingItem, SettingsGroup, SettingsPage, SwitchSettingItem } from '../components/SettingItems';
import { SettingSpec } from '../search/SettingSpec';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { BackupSettings } from '../../../help/config/settings/BackupSettings';

/**
 * 备份与恢复页 —— 卡②：先落「WebDav 设置」表单段。
 * Kotlin 源: ui/config/backupConfig/BackupConfigScreen.kt（578 行）+ BackupConfigViewModel.kt（414 行）
 *
 * 本段条目与顺序照上游第一个 SplicedColumnGroup(title = R.string.web_dav_set)：
 *   WebDav 服务器地址（Input，webDavUrl）
 *   WebDav 账号（Input，webDavAccount）
 *   WebDav 密码（Input，webDavPassword；上游用同一个账号对话框收账号+密码并做密码掩码）
 *   子文件夹（Input，webDavDir）
 *   设备名称（Input，webDavDeviceName）
 *   测试 WebDav 配置（Clickable，描述"测试 WebDav 服务工作状态"）
 *   同步阅读进度（Switch，syncBookProgress）
 *   同步增强（Switch，syncBookProgressPlus；仅当"同步阅读进度"开启时出现，上游同款 if）
 *   自动检查新备份（Switch，autoCheckNewBackup）
 *   自动备份同步（Dropdown，backupSyncMode；值表 backup_sync_mode = 备份至本地与网络|备份至本地|备份至网络，
 *     backup_sync_mode_value = both|local|webdav）
 *
 * 与上游的差异（ArkUI 适配）：上游把「账号 + 密码」放在同一个弹窗（AppAlertDialog + 两个 AppTextField，
 * 密码带可见性切换）由一行「WebDav 账号」触发；这里拆成两行输入，落库键与掩码行为一致（密码行走 InputType.Password）。
 *
 * 未搬的上游内容（等后续卡 / 等 W4 的 service/backup 调度与 SAF，不要在这里补假数据）：
 *   第二个组「备份与恢复」：备份路径（backupPath，SAF）、备份、恢复、恢复时忽略、备份时忽略、
 *   导入旧版本备份、仅保留最新备份（onlyLatestBackup）；
 *   「测试 WebDav 配置」的真实连通性测试（上游 TestWebDav → WebDav 客户端）；
 *   备份/恢复进度、恢复选项弹层（BackupRestoreOptionSheets 70 行）。
 */
@Component
export struct BackupConfigScreen {
  onBack: () => void = () => {};
  @State private settings: BackupSettings = SettingsGateways.backup.currentSettings;

  private reload(): void {
    this.settings = SettingsGateways.backup.currentSettings;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private save(transform: (settings: BackupSettings) => BackupSettings): void {
    SettingsGateways.backup.update(transform);
    this.reload();
  }

  build() {
    SettingsPage({ title: '备份与恢复', onBack: () => { this.onBack(); } }) {
      SettingsGroup({ title: 'WebDav 设置' }) {
        InputSettingItem({
          title: 'WebDav 服务器地址',
          value: this.settings.webDavUrl,
          onConfirm: (value: string) => {
            this.save((current: BackupSettings): BackupSettings => {
              const next: BackupSettings = current.clone();
              next.webDavUrl = value;
              return next;
            });
          }
        })
        InputSettingItem({
          title: 'WebDav 账号',
          value: this.settings.webDavAccount,
          onConfirm: (value: string) => {
            this.save((current: BackupSettings): BackupSettings => {
              const next: BackupSettings = current.clone();
              next.webDavAccount = value;
              return next;
            });
          }
        })
        InputSettingItem({
          title: 'WebDav 密码',
          value: this.settings.webDavPassword,
          password: true,
          onConfirm: (value: string) => {
            this.save((current: BackupSettings): BackupSettings => {
              const next: BackupSettings = current.clone();
              next.webDavPassword = value;
              return next;
            });
          }
        })
        InputSettingItem({
          title: '子文件夹',
          value: this.settings.webDavDir,
          onConfirm: (value: string) => {
            this.save((current: BackupSettings): BackupSettings => {
              const next: BackupSettings = current.clone();
              next.webDavDir = value;
              return next;
            });
          }
        })
        InputSettingItem({
          title: '设备名称',
          value: this.settings.webDavDeviceName,
          onConfirm: (value: string) => {
            this.save((current: BackupSettings): BackupSettings => {
              const next: BackupSettings = current.clone();
              next.webDavDeviceName = value;
              return next;
            });
          }
        })
        ClickableSettingItem({
          title: '测试 WebDav 配置',
          description: '测试 WebDav 服务工作状态',
          onClickAction: () => {
            // TODO(WebDav 客户端)：上游 BackupConfigIntent.TestWebDav 走 WebDav 客户端探测目录可写。
            this.toast('WebDav 连通性测试尚未移植');
          }
        })
        SwitchSettingItem({
          title: '同步阅读进度',
          description: '进入退出阅读界面时同步阅读进度',
          checked: this.settings.syncBookProgress,
          onCheckedChange: (value: boolean) => {
            this.save((current: BackupSettings): BackupSettings => {
              const next: BackupSettings = current.clone();
              next.syncBookProgress = value;
              return next;
            });
          }
        })
        if (this.settings.syncBookProgress) {
          SwitchSettingItem({
            title: '同步增强',
            description: '重新进入页面（息屏、后台返回等）或者网络变为可用时同步云端进度',
            checked: this.settings.syncBookProgressPlus,
            onCheckedChange: (value: boolean) => {
              this.save((current: BackupSettings): BackupSettings => {
                const next: BackupSettings = current.clone();
                next.syncBookProgressPlus = value;
                return next;
              });
            }
          })
        }
        SwitchSettingItem({
          title: '自动检查新备份',
          description: '打开软件时检查是否有新备份，有新备份时提示是否更新',
          checked: this.settings.autoCheckNewBackup,
          onCheckedChange: (value: boolean) => {
            this.save((current: BackupSettings): BackupSettings => {
              const next: BackupSettings = current.clone();
              next.autoCheckNewBackup = value;
              return next;
            });
          }
        })
        DropdownSettingItem({
          title: '自动备份同步',
          description: '选择自动备份时的同步行为',
          selectedValue: this.settings.backupSyncMode,
          displayEntries: ['备份至本地与网络', '备份至本地', '备份至网络'],
          entryValues: ['both', 'local', 'webdav'],
          onValueChange: (value: string) => {
            this.save((current: BackupSettings): BackupSettings => {
              const next: BackupSettings = current.clone();
              next.backupSyncMode = value;
              return next;
            });
          }
        })
      }
    }
  }
}

/** 本页设置项清单（搜索索引的唯一来源：新增/删除设置项必须同步这里，否则搜不到） */
export const BACKUP_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('backup.web_dav_url', 'WebDav 服务器地址', 'WebDav 设置', '输入你的WebDav服务器地址'),
  new SettingSpec('backup.web_dav_account', 'WebDav 账号', 'WebDav 设置', '输入你的 WebDav 账号'),
  new SettingSpec('backup.sub_dir', '子文件夹', 'WebDav 设置', ''),
  new SettingSpec('backup.webdav_device_name', '设备名称', 'WebDav 设置', ''),
  new SettingSpec('backup.test_sync_t', '测试 WebDav 配置', 'WebDav 设置', '测试 WebDav 服务工作状态'),
  new SettingSpec('backup.sync_book_progress_t', '同步阅读进度', 'WebDav 设置', '进入退出阅读界面时同步阅读进度'),
  new SettingSpec('backup.sync_book_progress_plus_t', '同步增强', 'WebDav 设置', '重新进入页面（息屏、后台返回等）或者网络变为可用时同步云端进度'),
  new SettingSpec('backup.auto_check_new_backup_t', '自动检查新备份', 'WebDav 设置', '打开软件时检查是否有新备份，有新备份时提示是否更新'),
  new SettingSpec('backup.backup_sync_mode', '自动备份同步', 'WebDav 设置', '选择自动备份时的同步行为'),
];
