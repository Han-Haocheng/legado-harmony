import { util } from '@kit.ArkTS';
import { ReadBookConfig } from '../../help/config/ReadBookConfig';
import { READ_STYLE_PRESET_COUNT } from '../../help/config/settings/ReadStyleState';
import { ReadStyleRepository } from './ReadStyleRepository';
import { Logger } from '../../utils/AppLog';

/**
 * 上游 data/repository/ReadStyleConfigStore.kt（192 行）—— 排版配置列表的唯一所有者。
 *
 * 上游把「列表本体 + 保护它的 @Synchronized 锁」收进本类；上游是文件层 ReadStyleRepository，
 * 下游是 gateway 实现（写）与 ReadBookConfig（只读投影）。本类**不知道当前选中哪一份**：
 * styleSelect / shareLayout 是设置项，由 ReadBookConfig 解析成下标后再来取用。
 *
 * 类型映射：上游 `ReadBookConfig.Config` ≡ 本端 help/config/ReadBookConfig.ets 的 ReadBookConfig 类
 * （109 个字段逐个对齐，已用脚本核对：0 缺失）。
 *
 * 形状差异（平台边界，逐条）：
 *   1) synchronized(lock) → 本端同步段不需要锁：这些方法体内没有 await，JS 单线程事件循环下不可能被切走；
 *      会 await 的只有 initConfigs / initShareConfig / save 的落盘，它们通过「先改内存、再异步落盘」保序，
 *      与上游 Coroutine.async 的语义一致。
 *   2) @Synchronized 的可见性保证 → 本端用「快照返回新数组」代替（configsSnapshot 返回 slice()）。
 *   3) UUID.randomUUID() → util.generateRandomUUID(true)。utils.move(from,to) → 本端内联实现（先移除再插入）。
 *
 * TODO(缺 help/DefaultData.readConfigs)：configAt / updateStyleAt 在「列表不足 5 份预设」时上游会
 *   resetAllLocked()（清空后用 DefaultData.readConfigs 补齐 5 份并落盘）。本端没有 DefaultData，
 *   resetAllLocked 显式抛错（不静默塞空列表：那会让「配置丢了」看起来像「没有排版」）。
 */
export class ReadStyleConfigStore {
  private readonly readStyleRepository: ReadStyleRepository;
  private configs: ReadBookConfig[] = [];
  private shareConfigRef: ReadBookConfig | null = null;

  constructor(readStyleRepository: ReadStyleRepository) {
    this.readStyleRepository = readStyleRepository;
  }

  /** 上游 val configFilePath: String */
  get configFilePath(): string {
    return this.readStyleRepository.configFilePath;
  }

  /** 上游 val shareConfigFilePath: String */
  get shareConfigFilePath(): string {
    return this.readStyleRepository.shareConfigFilePath;
  }

  /** 上游 val shareConfig: Config（共享排版那一份；未 initShareConfig 前访问是错误用法，与上游 lateinit 一致） */
  get shareConfig(): ReadBookConfig {
    if (this.shareConfigRef === null) {
      throw new Error('ReadStyleConfigStore.shareConfig: 尚未 initShareConfig()（上游是 lateinit）');
    }
    return this.shareConfigRef;
  }

  /** 上游 fun initConfigs()：读文件层列表，整份替换（失败时沿用 readConfigs 的回落规则） */
  async initConfigs(): Promise<void> {
    const loaded: ReadBookConfig[] = await this.readStyleRepository.readConfigs();
    this.configs = loaded;
  }

  /** 上游 fun initShareConfig()：回落值取「第 READ_STYLE_PRESET_COUNT 份」，没有就用一个默认实例 */
  async initShareConfig(): Promise<void> {
    const presetIndex: number = READ_STYLE_PRESET_COUNT;
    const fallback: ReadBookConfig = presetIndex < this.configs.length
      ? this.configs[presetIndex]
      : new ReadBookConfig();
    this.shareConfigRef = await this.readStyleRepository.readShareConfig(fallback);
  }

  /**
   * 上游 fun configAt(index): Config —— 配置文件缺斤少两时先恢复默认（保证 5 份预设始终在），
   * 越界回落到第 0 份。
   */
  configAt(index: number): ReadBookConfig {
    if (this.configs.length < READ_STYLE_PRESET_COUNT) {
      this.resetAllLocked();
    }
    if (index >= 0 && index < this.configs.length) {
      return this.configs[index];
    }
    return this.configs[0];
  }

  /** 上游 fun replaceConfigAt(index, config, alsoShare)：整份替换；id 沿用被替换那份 */
  replaceConfigAt(index: number, config: ReadBookConfig, alsoShare: boolean): void {
    const replacement: ReadBookConfig = ReadBookConfig.copyOf(config);
    replacement.id = this.configs[index].id;
    this.configs[index] = replacement;
    if (alsoShare) {
      this.shareConfigRef = replacement;
    }
  }

  /**
   * 上游 fun updateStyleAt(index, transform)：改「当前样式」那一份的字段；下标解析与 configAt 一致
   * （缺斤少两先恢复默认、越界回落到 0），否则会出现「读得到、写不进」的静默失效。
   */
  updateStyleAt(index: number, transform: (config: ReadBookConfig) => ReadBookConfig): void {
    if (this.configs.length < READ_STYLE_PRESET_COUNT) {
      this.resetAllLocked();
    }
    const target: number = index >= 0 && index < this.configs.length ? index : 0;
    this.configs[target] = transform(this.configs[target]);
  }

  /** 上游 fun updateEffective(index, useShare, transform)：共享排版开着时改共享那份，否则改当前样式 */
  updateEffective(index: number, useShare: boolean, transform: (config: ReadBookConfig) => ReadBookConfig): void {
    if (useShare) {
      if (this.shareConfigRef === null) {
        throw new Error('ReadStyleConfigStore.updateEffective: 尚未 initShareConfig()');
      }
      this.shareConfigRef = transform(this.shareConfigRef);
      return;
    }
    this.updateStyleAt(index, transform);
  }

  /** 上游 fun configsSnapshot(): List<Config>（List.toList() → 浅拷贝；Config 的值字段不可变，实例可直接共享） */
  configsSnapshot(): ReadBookConfig[] {
    return this.configs.slice();
  }

  /** 上游 fun shareConfigSnapshot(): Config */
  shareConfigSnapshot(): ReadBookConfig {
    return this.shareConfig;
  }

  /** 上游 fun addConfig(config): Int —— 追加一份并返回新下标（新 id） */
  addConfig(config: ReadBookConfig): number {
    const added: ReadBookConfig = ReadBookConfig.copyOf(config);
    added.id = util.generateRandomUUID(true);
    this.configs.push(added);
    return this.configs.length - 1;
  }

  /** 上游 fun importOrReplaceConfig(config): String —— 同名则覆盖（沿用原 id），否则追加；返回配置名 */
  importOrReplaceConfig(config: ReadBookConfig): string {
    let index: number = -1;
    for (let i: number = 0; i < this.configs.length; i++) {
      if (this.configs[i].name === config.name) {
        index = i;
        break;
      }
    }
    if (index >= 0) {
      const replacement: ReadBookConfig = ReadBookConfig.copyOf(config);
      replacement.id = this.configs[index].id;
      this.configs[index] = replacement;
    } else {
      const added: ReadBookConfig = ReadBookConfig.copyOf(config);
      added.id = util.generateRandomUUID(true);
      this.configs.push(added);
    }
    return config.name;
  }

  /** 上游 fun deleteConfigAt(index): Boolean —— 5 份预设不允许删 */
  deleteConfigAt(index: number): boolean {
    if (this.configs.length <= READ_STYLE_PRESET_COUNT) {
      return false;
    }
    this.configs.splice(index, 1);
    return true;
  }

  /**
   * 上游 fun moveStyle(from, to): Boolean —— 只允许在自建样式区（下标 ≥ READ_STYLE_PRESET_COUNT）内移动：
   * 前 5 份是内置预设，既是 applyPreset(index) 的取值依据，也是缺斤少两时的补齐来源，位置不能变。
   */
  moveStyle(from: number, to: number): boolean {
    if (!this.isCustomIndex(from) || !this.isCustomIndex(to) || from === to) {
      return false;
    }
    ReadStyleConfigStore.moveInPlace(this.configs, from, to);
    return true;
  }

  /**
   * 上游 fun deleteStylesAt(indices): Boolean —— 批量删自建样式（下标按删除前的列表算），
   * 只保留仍落在自建区内的目标，从后往前删避免下标漂移。
   */
  deleteStylesAt(indices: number[]): boolean {
    const targets: number[] = [];
    for (let i: number = 0; i < indices.length; i++) {
      if (this.isCustomIndex(indices[i]) && targets.indexOf(indices[i]) < 0) {
        targets.push(indices[i]);
      }
    }
    if (targets.length === 0) {
      return false;
    }
    targets.sort((a: number, b: number): number => b - a);
    for (let i: number = 0; i < targets.length; i++) {
      this.configs.splice(targets[i], 1);
    }
    return true;
  }

  /**
   * 上游 fun moveStylesToEdge(indices, toTop): Boolean —— 把选中的自建样式整块搬到边缘
   * （toTop = 紧跟预设之后，否则列表末尾），块内保持原来的相对次序。
   */
  moveStylesToEdge(indices: number[], toTop: boolean): boolean {
    const targets: number[] = [];
    for (let i: number = 0; i < indices.length; i++) {
      if (this.isCustomIndex(indices[i]) && targets.indexOf(indices[i]) < 0) {
        targets.push(indices[i]);
      }
    }
    if (targets.length === 0) {
      return false;
    }
    targets.sort((a: number, b: number): number => a - b);
    const moving: ReadBookConfig[] = [];
    for (let i: number = 0; i < targets.length; i++) {
      moving.push(this.configs[targets[i]]);
    }
    const descending: number[] = targets.slice();
    descending.sort((a: number, b: number): number => b - a);
    for (let i: number = 0; i < descending.length; i++) {
      this.configs.splice(descending[i], 1);
    }
    if (toTop) {
      this.configs.splice(READ_STYLE_PRESET_COUNT, 0, ...moving);
    } else {
      for (let i: number = 0; i < moving.length; i++) {
        this.configs.push(moving[i]);
      }
    }
    return true;
  }

  /** 上游 fun allPicBgStr(): List<String>（备份要把排版引用到的背景图一起带走） */
  allPicBgStr(): string[] {
    return this.readStyleRepository.getAllPicBgStr(this.configsSnapshot());
  }

  /** 上游 fun clearBgAndCache()：清掉没有任何排版引用的背景图，以及导入导出留下的缓存 */
  async clearBgAndCache(): Promise<void> {
    await this.readStyleRepository.clearBgAndCache(this.configsSnapshot());
  }

  /**
   * 上游 private fun save()：临界区内取快照后异步落盘（不阻塞调用方）。
   * 本端：同步取快照 → fire-and-forget 写盘，失败只记日志（与上游 onFailure 记 AppLog 一致）。
   */
  save(): void {
    const configs: ReadBookConfig[] = this.configsSnapshot();
    const shareConfig: ReadBookConfig = this.shareConfigSnapshot();
    this.readStyleRepository.save(configs, shareConfig).catch((err: Error) => {
      Logger.error('ReadStyleConfigStore.save failed: ' + err.message);
    });
  }

  /** 自建样式区：预设那 5 份钉死，不可拖、不可删。 */
  private isCustomIndex(index: number): boolean {
    return index >= READ_STYLE_PRESET_COUNT && index < this.configs.length;
  }

  /** 上游 resetAllLocked()：清空后用 DefaultData.readConfigs 补齐 5 份并落盘（本端无 DefaultData，见类注释 TODO） */
  private resetAllLocked(): void {
    throw new Error('ReadStyleConfigStore.resetAllLocked: help/DefaultData.readConfigs 尚未移植（排版列表缺 5 份预设时无法恢复默认）');
  }

  /** 上游 utils.move(from, to)：先移除，再插入到 to（目标下标语义为「插入后的位置」） */
  private static moveInPlace(list: ReadBookConfig[], from: number, to: number): void {
    const item: ReadBookConfig = list[from];
    list.splice(from, 1);
    list.splice(to, 0, item);
  }
}
