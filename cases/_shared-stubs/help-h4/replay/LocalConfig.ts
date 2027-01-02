// Node 重放边界替身：product BackupAES 只读 LocalConfig.password；真实 LocalConfig 依赖 AppConfigStore。
export class LocalConfig {
  static password = null;
}
