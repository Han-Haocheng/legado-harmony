import { HomepageSettingsGateway } from '../../domain/gateway/HomepageSettingsGateway';
import { HomepageSettings } from '../../help/config/settings/HomepageSettings';
import { AppConfigStore } from '../../help/config/AppConfigStore';

/**
 * 首页设置仓储。上游：`app/src/main/java/io/legado/app/data/repository/HomepageSettingsRepository.kt`（29 行）。
 *
 * 1:1：唯一持久化键 `homepageSourceHidden`（隐藏书源 URL 的 JSON 串），默认空串。
 * 差异：Flow → getter/快照 + subscribe 回调（与产品 HomepageSettingsGateway 的签名一致）。
 */
const KEY_HOMEPAGE_SOURCE_HIDDEN: string = 'homepageSourceHidden';

export class HomepageSettingsRepository implements HomepageSettingsGateway {
  /** 上游 override val currentSettings: HomepageSettings（产品网关用同步 getter 之外的无参方法时按网关签名调整） */
  get currentSettings(): HomepageSettings {
    return HomepageSettings.read(AppConfigStore.preferences);
  }

  /** 上游 override val settings: Flow<HomepageSettings>（本端 getter 现算，与 currentSettings 同值） */
  get settings(): HomepageSettings {
    return this.currentSettings;
  }

  /** 上游 override suspend fun setHiddenSourceUrlsJson(value) */
  async setHiddenSourceUrlsJson(value: string): Promise<void> {
    AppConfigStore.putString(KEY_HOMEPAGE_SOURCE_HIDDEN, value);
  }

  /** Flow 的订阅替代：配置变化通知；返回退订函数 */
  subscribe(listener: () => void): () => void {
    return AppConfigStore.subscribe(listener);
  }
}
