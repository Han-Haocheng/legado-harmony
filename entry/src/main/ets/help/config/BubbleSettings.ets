import { SettingsGateways } from './settings/SettingsGateways';
import { ConfigGateway } from './AppConfigStore';
import { ReadSettings } from './settings/ReadSettings';
import { BubblePackageManager } from './BubblePackageManager';

/**
 * 上游：app/src/main/java/io/legado/app/help/config/BubbleSettings.kt（41 行，object）
 *
 * 1:1：activeDirName / forceSoftwareParagraphBubble 的取值与回退链（blank → BUILTIN_DIR_NAME；网关未就绪 →
 * 内置包 / false）、setActiveDirName / setForceSoftwareParagraphBubble 的 message 文本。
 *
 * C 类（平台替身）：
 *  - Koin `GlobalContext.get().get<ReadSettingsGateway>()` + `runCatching{}.getOrNull()` 懒加载 →
 *    本端设置网关的同步门面 `SettingsGateways.read`（组合根绑定，见 help/config/settings/SettingsGateways.ets 头注释）；
 *    未就绪时取值退化为内置包 / false，与上游 `gateway?.… ?: 默认` 同构。
 *  - 上游 `currentSettings` 是同步属性、`update` 是 suspend；本端 `currentSettings` 同步、`update` 同步落内存快照，
 *    故 setter 用 async 包一层保持上游调用点 `await` 的形态（不改调用方语义）。
 *  - `it.copy(...)` → ReadSettings.copy()（settings/ReadSettings.ets:522 逐字段浅拷贝，与上游 data class copy 一致）。
 */
export class BubbleSettings {
  private static gateway(): ConfigGateway<ReadSettings> | null {
    try {
      return SettingsGateways.read;
    } catch (error) {
      return null;
    }
  }

  /** 当前生效的气泡包目录名。 */
  static get activeDirName(): string {
    const gateway: ConfigGateway<ReadSettings> | null = BubbleSettings.gateway();
    if (gateway === null) return BubblePackageManager.BUILTIN_DIR_NAME;
    const name: string = gateway.currentSettings.paragraphBubblePackage.trim();
    return name.length > 0 ? name : BubblePackageManager.BUILTIN_DIR_NAME;
  }

  /** 正文里图片形式的段评入口是否强制改用软件气泡渲染。 */
  static get forceSoftwareParagraphBubble(): boolean {
    const gateway: ConfigGateway<ReadSettings> | null = BubbleSettings.gateway();
    if (gateway === null) return false;
    return gateway.currentSettings.forceSoftwareParagraphBubble;
  }

  static async setActiveDirName(dirName: string): Promise<void> {
    const gateway: ConfigGateway<ReadSettings> | null = BubbleSettings.gateway();
    if (gateway === null) {
      throw new Error('settings gateway is not ready');
    }
    gateway.update((current: ReadSettings): ReadSettings => {
      const next: ReadSettings = current.clone();
      next.paragraphBubblePackage = dirName;
      return next;
    });
  }

  static async setForceSoftwareParagraphBubble(enabled: boolean): Promise<void> {
    const gateway: ConfigGateway<ReadSettings> | null = BubbleSettings.gateway();
    if (gateway === null) {
      throw new Error('settings gateway is not ready');
    }
    gateway.update((current: ReadSettings): ReadSettings => {
      const next: ReadSettings = current.clone();
      next.forceSoftwareParagraphBubble = enabled;
      return next;
    });
  }
}
