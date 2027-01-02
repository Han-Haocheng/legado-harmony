/**
 * 上游：app/src/main/java/io/legado/app/help/config/SourceConfig.kt（44 行）
 *
 * 书源评分配置：每个 (origin, name, author) 记 book 分数，每个 origin 记累计源分数。
 * setBookScore 是差量更新：source 分 += (新分 - 旧分)（旧分为 0 时直接加新分），book 分写新值。
 * removeSource 删除所有以 origin 为前缀的键（上游 SharedPreferences.all.keys.filter { startsWith(origin) }）。
 *
 * 平台替换（平台替身，档 4；登记见 docs/known-deviations.md「help 批 H3」）：
 *  - `appCtx.getSharedPreferences("SourceConfig", MODE_PRIVATE)` → 全仓统一 AppConfigStore。
 *    产品只有一个 preferences 键空间，没有按名字分文件；为复现"独立 SP 文件"的隔离语义，
 *    本类所有键统一加 `SourceConfig:` 前缀（上游裸键 origin / origin_name_author 在产品内不可见），
 *    removeSource 只删前缀后仍以 origin 开头的键——否则 removeSource("") 会在统一键空间里清空全部设置。
 *    失效范围 = 备份/迁移按上游裸键名读写 SourceConfig SP 的路径不存在（产品备份尚未覆盖该 SP）。
 *  - `androidx.core.content.edit { ... }` → AppConfigStore.putInt / remove（写后立即可读，overlay 语义）。
 */
import { AppConfigStore } from './AppConfigStore';
import { compatDsInt } from './ConfigPrefs';

export class SourceConfig {
  private static readonly KEY_PREFIX: string = 'SourceConfig:';

  private static keyOf(rawKey: string): string {
    return SourceConfig.KEY_PREFIX + rawKey;
  }

  static setBookScore(origin: string, name: string, author: string, score: number): void {
    const preScore: number = SourceConfig.getBookScore(origin, name, author);
    let newScore: number = score;
    if (preScore !== 0) {
      newScore = score - preScore;
    }
    AppConfigStore.putInt(SourceConfig.keyOf(origin), SourceConfig.getSourceScore(origin) + newScore);
    AppConfigStore.putInt(SourceConfig.keyOf(origin + '_' + name + '_' + author), score);
  }

  /** 上游 fun getBookScore(origin, name, author): Int（键 origin_name_author，缺省 0） */
  static getBookScore(origin: string, name: string, author: string): number {
    return compatDsInt(AppConfigStore.preferences,
      SourceConfig.keyOf(origin + '_' + name + '_' + author), 0);
  }

  /** 上游 fun getSourceScore(origin): Int（键 origin，缺省 0） */
  static getSourceScore(origin: string): number {
    return compatDsInt(AppConfigStore.preferences, SourceConfig.keyOf(origin), 0);
  }

  /** 上游 fun removeSource(origin)：删除所有以 origin 开头的键（仅限 SourceConfig 命名空间） */
  static removeSource(origin: string): void {
    const prefix: string = SourceConfig.keyOf(origin);
    const keys: string[] = AppConfigStore.preferences.keys();
    const matched: string[] = [];
    for (let i: number = 0; i < keys.length; i++) {
      if (keys[i].startsWith(prefix)) {
        matched.push(keys[i]);
      }
    }
    for (let i: number = 0; i < matched.length; i++) {
      AppConfigStore.remove(matched[i]);
    }
  }
}