import { ReadBookConfig, ReadHighlightRule } from '../../help/config/ReadBookConfig';
import { DefaultData } from '../../help/DefaultData';
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { PreferKey } from '../../constant/PreferKey';
import { READ_STYLE_PRESET_COUNT, ReadStyleItem, ReadStyleState } from '../../help/config/settings/ReadStyleState';
import { ReadStyleGateway } from '../../domain/gateway/ReadStyleGateway';
import {
  ReadStyleBackground, ReadStyleBooleanKey, ReadStyleBooleanValue, ReadStyleColorKey, ReadStyleColorValue,
  ReadStyleFloatKey, ReadStyleFloatValue, ReadStyleIntKey, ReadStyleIntValue, ReadStyleMutation,
  ReadStyleStringKey, ReadStyleStringValue
} from '../../domain/gateway/ReadStyleMutation';
import { ReadStyleConfigStore } from './ReadStyleConfigStore';
import { ReadStyleRepository } from './ReadStyleRepository';
import { ReadStyleSaveQueue, ReadStyleSaveSnapshot } from './ReadStyleSaveQueue';
import { compatDsInt } from '../../help/config/ConfigPrefs';
import { Logger } from '../../utils/AppLog';

/**
 * 上游 data/repository/ReadBookStyleConfigRepository.kt（535 行）—— ReadStyleGateway 的实现：
 * 列表操作 + 逐字段改写 + 预设应用 + 导入导出 + 状态发布 + 落盘排队。
 *
 * 依赖已就位：ReadStyleRepository（文件层）、ReadStyleConfigStore（列表所有者）、ReadStyleSaveQueue（落盘排队）、
 * ReadBookConfig（durConfig / styleSelect / shareLayout / getExportConfig / withCur* / copyOf）、
 * DefaultData.readConfigs、AppConfigStore、ReadStyleState/Item。
 *
 * 形状差异（逐条）：
 *   1) StateFlow → 订阅者集合 + publishState 立即回放当前值（对应上游 collect 时先拿到 .value）。
 *   2) CoroutineScope + Channel(CONFLATED) → ReadStyleSaveQueue（同目录已落地）。
 *   3) AtomicLong → number 自增（本端单线程事件循环）。
 *   4) suspend/同步混合 → 只有需要落盘/读文件的方法改成 async（refresh / import* / export*），
 *      其余保持同步（与上游一致，save() 本身不阻塞）。
 *   5) AppConfigStore.putAll(mapOf(a,b)) → 两次 AppConfigStore.putInt（产品 putInt 会进 overlay 并由同一轮
 *      debounce 落盘；上游那条「一次 edit」的原子性语义在这里退化成「同轮合并」，见各行注释）。
 *
 * TODO(缺 HighlightRuleRepository)：上游用 load(configName) / removeConfigBinding(name) /
 *   saveForConfig(rules, name) 三处。本端没有该仓储，这里以**端口接口**注入（ReadStyleHighlightRulePort），
 *   实现由高亮规则车道提供；未注入时相关方法 fail-closed 抛错，不静默跳过（跳过会导致规则与样式名脱绑）。
 * TODO(缺 ReadBookConfig.asNewStyle())：上游 addStyle 用 getExportConfig().asNewStyle()（复刻当前排版但不继承背景图）。
 *   product 只有 getExportConfig，没有 asNewStyle，故 addStyle 显式抛错。
 * TODO(缺 Config.getTextColor()/getTextColorNight()/getTextColorEInk())：buildState 里上游把颜色字符串解析成 Int
 *   供 UI 预览。product 缺这三个取值方法，本端先填 0 并在此标注（UI 接入前无渲染影响）。
 */

/** 高亮规则仓储的最小契约（见类注释 TODO；由高亮规则车道实现后替换注入真实仓储） */
export interface ReadStyleHighlightRulePort {
  /** 上游 HighlightRuleRepository.load(configName): List<HighlightRule> */
  load(configName: string): ReadHighlightRule[];

  /** 上游 HighlightRuleRepository.removeConfigBinding(configName) */
  removeConfigBinding(configName: string): void;

  /** 上游 HighlightRuleRepository.saveForConfig(rules, configName: String?) */
  saveForConfig(rules: ReadHighlightRule[], configName: string | null): void;
}

export class ReadBookStyleConfigRepository implements ReadStyleGateway {
  private readonly readStyleRepository: ReadStyleRepository;
  private readonly configStore: ReadStyleConfigStore;
  private readonly highlightRuleRepository: ReadStyleHighlightRulePort | null;
  private readonly saveQueue: ReadStyleSaveQueue;
  private readonly listeners: Set<(state: ReadStyleState) => void> = new Set<(state: ReadStyleState) => void>();
  private readonly stateRevision: number = 0;
  private revision: number = 0;
  private state: ReadStyleState = new ReadStyleState();

  constructor(readStyleRepository: ReadStyleRepository, configStore: ReadStyleConfigStore,
    highlightRuleRepository: ReadStyleHighlightRulePort | null = null) {
    this.readStyleRepository = readStyleRepository;
    this.configStore = configStore;
    this.highlightRuleRepository = highlightRuleRepository;
    this.saveQueue = new ReadStyleSaveQueue(
      async (snapshot: ReadStyleSaveSnapshot): Promise<void> => {
        await this.readStyleRepository.save(snapshot.configs, snapshot.shareConfig);
      },
      (error: Error) => {
        Logger.error('保存排版配置文件出错: ' + error.message);
      });
    this.state = this.buildState();
  }

  // ---- 状态 ------------------------------------------------------------------

  /** 上游 override val currentState: ReadStyleState */
  currentState(): ReadStyleState {
    return this.state;
  }

  /** 上游 override val state: StateFlow<ReadStyleState> → 订阅（立即回放当前值，对应 collect 的初始发射） */
  subscribeState(listener: (state: ReadStyleState) => void): () => void {
    this.listeners.add(listener);
    listener(this.state);
    return () => {
      this.listeners.delete(listener);
    };
  }

  /** 上游 override fun refresh()：重读文件层两份配置后发布（上游同步；本端文件层是 Promise，故 async） */
  async refresh(): Promise<void> {
    await this.configStore.initConfigs();
    await this.configStore.initShareConfig();
    this.publishState();
  }

  /** 上游 override fun notifyModeChanged()：排版值没变但解析后的生效值变了，订阅方需重新派生快照 */
  notifyModeChanged(): void {
    this.publishState();
  }

  /** 上游 override fun save()：先发布状态，再把当前快照提交给 CONFLATED 队列（不阻塞） */
  save(): void {
    this.publishState();
    this.saveQueue.submit(new ReadStyleSaveSnapshot(
      this.configStore.configsSnapshot(), this.configStore.shareConfigSnapshot()));
  }

  // ---- 逐字段改写 ------------------------------------------------------------

  /** 上游 override fun updateCurrentStyle(mutation)：按变体分发后发布状态 */
  updateCurrentStyle(mutation: ReadStyleMutation): void {
    if (mutation instanceof ReadStyleIntValue) {
      this.updateInt(mutation.key, mutation.value);
    } else if (mutation instanceof ReadStyleFloatValue) {
      this.updateFloat(mutation.key, mutation.value);
    } else if (mutation instanceof ReadStyleBooleanValue) {
      this.updateBoolean(mutation.key, mutation.value);
    } else if (mutation instanceof ReadStyleStringValue) {
      this.updateString(mutation.key, mutation.value);
    } else if (mutation instanceof ReadStyleColorValue) {
      this.updateColor(mutation.key, mutation.value);
    } else if (mutation instanceof ReadStyleBackground) {
      this.mutateCurrentStyle((config: ReadBookConfig) => config.withCurBg(mutation.type, mutation.value));
    }
    this.publishState();
  }

  /** 上游 override fun clearMissingTextFont()：字体文件不存在时清空设置并落盘 */
  clearMissingTextFont(): void {
    this.updateCurrentStyle(new ReadStyleStringValue(ReadStyleStringKey.TextFont, ''));
    this.save();
  }

  // ---- 列表操作 --------------------------------------------------------------

  /** 上游 override fun applyPreset(index): Boolean —— 取默认预设的深拷贝装进当前样式 */
  applyPreset(index: number): boolean {
    const presets: ReadBookConfig[] = DefaultData.readConfigs();
    if (index < 0 || index >= presets.length) {
      return false;
    }
    const copy: ReadBookConfig = ReadBookConfig.copyOf(presets[index]);
    ReadBookConfig.durConfig = copy;
    this.save();
    return true;
  }

  /** 上游 override fun addStyle(): Int（见类注释 TODO：缺 asNewStyle → fail-closed） */
  addStyle(): number {
    throw new Error('ReadBookStyleConfigRepository.addStyle: 需要 ReadBookConfig.asNewStyle()（复刻当前排版但不继承背景图），本端未移植');
  }

  /** 上游 override fun deleteCurrentStyle(): Boolean —— 删当前样式并修正两个选中下标 + 解绑高亮规则 */
  deleteCurrentStyle(): boolean {
    const deletedConfigName: string = ReadBookConfig.durConfig.name;
    const removedIndex: number | null = this.configStore.deleteConfigAt(ReadBookConfig.styleSelect())
      ? ReadBookConfig.styleSelect() : null;
    if (removedIndex === null) {
      return false;
    }
    const readIndex: number = this.readIntPreference(PreferKey.readStyleSelect, 0);
    const comicIndex: number = this.readIntPreference(PreferKey.comicStyleSelect, readIndex);
    AppConfigStore.putInt(PreferKey.readStyleSelect, removedIndex <= readIndex ? Math.max(readIndex - 1, 0) : readIndex);
    AppConfigStore.putInt(PreferKey.comicStyleSelect, removedIndex <= comicIndex ? Math.max(comicIndex - 1, 0) : comicIndex);
    this.requireHighlightPort().removeConfigBinding(deletedConfigName);
    this.save();
    return true;
  }

  /** 上游 override fun moveStyle(from, to): Boolean —— 移动列表项并同步修正选中下标 */
  moveStyle(from: number, to: number): boolean {
    if (!this.configStore.moveStyle(from, to)) {
      return false;
    }
    const readIndex: number = this.readIntPreference(PreferKey.readStyleSelect, 0);
    const comicIndex: number = this.readIntPreference(PreferKey.comicStyleSelect, readIndex);
    AppConfigStore.putInt(PreferKey.readStyleSelect, this.shiftIndexAfterMove(readIndex, from, to));
    AppConfigStore.putInt(PreferKey.comicStyleSelect, this.shiftIndexAfterMove(comicIndex, from, to));
    this.save();
    return true;
  }

  /** 上游 override fun deleteStylesAt(indices): Boolean —— 名字要在删之前取（删完查不到，而规则按名字解绑） */
  deleteStylesAt(indices: number[]): boolean {
    const snapshot: ReadBookConfig[] = this.configStore.configsSnapshot();
    const targets: number[] = [];
    for (let i: number = 0; i < indices.length; i++) {
      const index: number = indices[i];
      if (index >= READ_STYLE_PRESET_COUNT && index < snapshot.length && targets.indexOf(index) < 0) {
        targets.push(index);
      }
    }
    if (targets.length === 0) {
      return false;
    }
    targets.sort((a: number, b: number): number => a - b);
    const removedNames: string[] = [];
    for (let i: number = 0; i < targets.length; i++) {
      removedNames.push(snapshot[targets[i]].name);
    }
    if (!this.configStore.deleteStylesAt(targets)) {
      return false;
    }
    const readIndex: number = this.readIntPreference(PreferKey.readStyleSelect, 0);
    const comicIndex: number = this.readIntPreference(PreferKey.comicStyleSelect, readIndex);
    AppConfigStore.putInt(PreferKey.readStyleSelect, this.shiftIndexAfterDeleteBatch(readIndex, targets));
    AppConfigStore.putInt(PreferKey.comicStyleSelect, this.shiftIndexAfterDeleteBatch(comicIndex, targets));
    for (let i: number = 0; i < removedNames.length; i++) {
      this.requireHighlightPort().removeConfigBinding(removedNames[i]);
    }
    this.save();
    return true;
  }

  /** 上游 override fun moveStylesToEdge(indices, toTop): Boolean —— 按实例找新位置，同名样式也不会认错 */
  moveStylesToEdge(indices: number[], toTop: boolean): boolean {
    const before: ReadBookConfig[] = this.configStore.configsSnapshot();
    const readIndex: number = this.readIntPreference(PreferKey.readStyleSelect, 0);
    const comicIndex: number = this.readIntPreference(PreferKey.comicStyleSelect, readIndex);
    const selectedRead: ReadBookConfig | null = readIndex < before.length ? before[readIndex] : null;
    const selectedComic: ReadBookConfig | null = comicIndex < before.length ? before[comicIndex] : null;
    if (!this.configStore.moveStylesToEdge(indices, toTop)) {
      return false;
    }
    const after: ReadBookConfig[] = this.configStore.configsSnapshot();
    AppConfigStore.putInt(PreferKey.readStyleSelect, this.newIndexOf(after, selectedRead, readIndex));
    AppConfigStore.putInt(PreferKey.comicStyleSelect, this.newIndexOf(after, selectedComic, comicIndex));
    this.save();
    return true;
  }

  // ---- 导入导出（上游这些方法是同步的；本端文件层是 Promise，故 export/import 为 async） ------

  /** 上游 override fun importCurrentStyle(bytes)：批量包逐份「同名覆盖」，单份装进当前样式 */
  async importCurrentStyle(bytes: Uint8Array): Promise<void> {
    const bundle: ReadBookConfig[] | null = await this.readStyleRepository.importStylesIfBundle(
      bytes, (config: ReadBookConfig) => config);
    if (bundle !== null) {
      for (let i: number = 0; i < bundle.length; i++) {
        this.configStore.importOrReplaceConfig(bundle[i]);
      }
    } else {
      ReadBookConfig.durConfig = await this.readStyleRepository.importConfig(
        bytes, (config: ReadBookConfig) => config);
    }
    this.save();
  }

  /**
   * 上游 override fun importStylesAsNew(bytes): Int?
   * 全部当**新增**：先按现有名字分配不冲突的新名（单份也走同一套），再追加到末尾，不动当前选中。
   * 批量包返回 null（批量必须静默，不切换在用主题）。
   */
  async importStylesAsNew(bytes: Uint8Array): Promise<number | null> {
    const usedNames: Set<string> = new Set<string>();
    const snapshot: ReadBookConfig[] = this.configStore.configsSnapshot();
    for (let i: number = 0; i < snapshot.length; i++) {
      usedNames.add(snapshot[i].name);
    }
    const prepare = (config: ReadBookConfig): ReadBookConfig => this.prepareNewConfigName(config, usedNames);
    const bundle: ReadBookConfig[] | null = await this.readStyleRepository.importStylesIfBundle(bytes, prepare);
    if (bundle !== null) {
      for (let i: number = 0; i < bundle.length; i++) {
        this.configStore.addConfig(bundle[i]);
      }
      this.save();
      return null;
    }
    const index: number = this.configStore.addConfig(
      await this.readStyleRepository.importConfig(bytes, prepare));
    this.save();
    return index;
  }

  /** 上游 override fun importOrReplaceStyle(bytes): String —— 批量包返回「、」连接的名字串 */
  async importOrReplaceStyle(bytes: Uint8Array): Promise<string> {
    const bundle: ReadBookConfig[] | null = await this.readStyleRepository.importStylesIfBundle(
      bytes, (config: ReadBookConfig) => config);
    if (bundle !== null) {
      const names: string[] = [];
      for (let i: number = 0; i < bundle.length; i++) {
        names.push(this.configStore.importOrReplaceConfig(bundle[i]));
      }
      this.save();
      return names.join('、');
    }
    const name: string = this.configStore.importOrReplaceConfig(
      await this.readStyleRepository.importConfig(bytes, (config: ReadBookConfig) => config));
    this.save();
    return name;
  }

  /**
   * 上游 override fun exportCurrentStyle(): ByteArray
   * 导出前把「当前样式」换成 getExportConfig()（并入共享排版的字体项）并带上该样式的高亮规则。
   */
  async exportCurrentStyle(): Promise<Uint8Array> {
    const config: ReadBookConfig = this.withExportRules(ReadBookConfig.getExportConfig());
    return this.readStyleRepository.export(config);
  }

  /** 上游 override fun exportStyles(indices)：按实例取每份样式并各自带上自己的高亮规则 */
  async exportStyles(indices: number[]): Promise<Uint8Array> {
    const snapshot: ReadBookConfig[] = this.configStore.configsSnapshot();
    const selected: ReadBookConfig[] = [];
    const seen: number[] = [];
    for (let i: number = 0; i < indices.length; i++) {
      const index: number = indices[i];
      if (index >= 0 && index < snapshot.length && seen.indexOf(index) < 0) {
        seen.push(index);
        selected.push(this.withExportRules(snapshot[index]));
      }
    }
    return this.readStyleRepository.exportStyles(selected);
  }

  /** 上游 override fun exportStyleAt(index): ByteArray? —— 与批量包里那一个小包走同一条 export */
  async exportStyleAt(index: number): Promise<Uint8Array | null> {
    const snapshot: ReadBookConfig[] = this.configStore.configsSnapshot();
    if (index < 0 || index >= snapshot.length) {
      return null;
    }
    return this.readStyleRepository.export(this.withExportRules(snapshot[index]));
  }

  /** 上游 override fun saveBackgroundImage(inputStream, displayName): String */
  saveBackgroundImage(bytes: Uint8Array, displayName: string | null): string {
    return this.readStyleRepository.saveBackgroundImage(bytes, displayName);
  }

  /** 上游 override fun setCurrentBackgroundImage(path)：按样式独立的项，写当前样式（不碰共享那份） */
  setCurrentBackgroundImage(path: string): void {
    this.mutateCurrentStyle((config: ReadBookConfig) => config.withCurBg(2, path));
    this.save();
  }

  /** 上游 override fun setCurrentBackgroundImageForMode(path, isNight)：只改指定模式那一份背景 */
  setCurrentBackgroundImageForMode(path: string, isNight: boolean): void {
    this.mutateCurrentStyle((config: ReadBookConfig) => {
      if (isNight) {
        config.bgTypeNight = 2;
        config.bgStrNight = path;
      } else {
        config.bgType = 2;
        config.bgStr = path;
      }
      return config;
    });
    this.save();
  }

  /** 上游 override fun exportConfigsJson(): String（GSON → JSON.stringify） */
  exportConfigsJson(): string {
    return JSON.stringify(this.configStore.configsSnapshot());
  }

  /** 上游 override fun exportShareConfigJson(): String */
  exportShareConfigJson(): string {
    return JSON.stringify(this.configStore.shareConfigSnapshot());
  }

  /** 上游 override fun allBackgroundImagePaths(): List<String>（备份要把所有背景图一起带走） */
  allBackgroundImagePaths(): string[] {
    return this.configStore.allPicBgStr();
  }

  /** 上游 override fun clearUnusedBackgrounds() */
  clearUnusedBackgrounds(): void {
    this.configStore.clearBgAndCache().catch((error: Error) => {
      Logger.error('清理排版背景缓存失败: ' + error.message);
    });
  }

  // ---- 内部：改值与发布 ------------------------------------------------------

  private publishState(): void {
    this.state = this.buildState();
    this.listeners.forEach((listener: (state: ReadStyleState) => void) => {
      listener(this.state);
    });
  }

  /** 上游 mutateEffective：改当前**生效**那一份（共享排版开着时是共享那份） */
  private mutateEffective(transform: (config: ReadBookConfig) => ReadBookConfig): void {
    this.configStore.updateEffective(ReadBookConfig.styleSelect(), ReadBookConfig.shareLayout(), transform);
  }

  /** 上游 mutateCurrentStyle：改当前**样式**那一份（共享排版开着也不动共享那份） */
  private mutateCurrentStyle(transform: (config: ReadBookConfig) => ReadBookConfig): void {
    this.configStore.updateStyleAt(ReadBookConfig.styleSelect(), transform);
  }

  /** 上游 private fun updateInt(key, value)：按上游的 when(key) 分支逐条对位 */
  private updateInt(key: ReadStyleIntKey, value: number): void {
    if (key === ReadStyleIntKey.TextSize) {
      this.mutateEffective((c: ReadBookConfig) => { c.textSize = value; return c; });
    } else if (key === ReadStyleIntKey.LineSpacing) {
      this.mutateEffective((c: ReadBookConfig) => { c.lineSpacingExtra = value; return c; });
    } else if (key === ReadStyleIntKey.ParagraphSpacing) {
      this.mutateEffective((c: ReadBookConfig) => { c.paragraphSpacing = value; return c; });
    } else if (key === ReadStyleIntKey.TextBold) {
      this.mutateEffective((c: ReadBookConfig) => { c.textBold = value; return c; });
    } else if (key === ReadStyleIntKey.TitleMode) {
      this.mutateEffective((c: ReadBookConfig) => { c.titleMode = value; return c; });
    } else if (key === ReadStyleIntKey.TitleBold) {
      this.mutateEffective((c: ReadBookConfig) => { c.titleBold = value; return c; });
    } else if (key === ReadStyleIntKey.TitleLineSpacingExtra) {
      this.mutateEffective((c: ReadBookConfig) => { c.titleLineSpacingExtra = value; return c; });
    } else if (key === ReadStyleIntKey.TitleLineSpacingSub) {
      this.mutateEffective((c: ReadBookConfig) => { c.titleLineSpacingSub = value; return c; });
    } else if (key === ReadStyleIntKey.TitleSize) {
      // 顺带把相对/绝对状态固化为显式值：否则「值 < 8 即相对」的推断会在偏移 ≥ 8 时把模式悄悄翻成绝对
      this.mutateEffective((c: ReadBookConfig) => {
        c.titleSize = value;
        c.titleSizeRelative = c.isTitleSizeRelative();
        return c;
      });
    } else if (key === ReadStyleIntKey.TitleTopSpacing) {
      this.mutateEffective((c: ReadBookConfig) => { c.titleTopSpacing = value; return c; });
    } else if (key === ReadStyleIntKey.TitleBottomSpacing) {
      this.mutateEffective((c: ReadBookConfig) => { c.titleBottomSpacing = value; return c; });
    } else if (key === ReadStyleIntKey.TitleSegType) {
      this.mutateEffective((c: ReadBookConfig) => { c.titleSegType = value; return c; });
    } else if (key === ReadStyleIntKey.TitleSegDistance) {
      this.mutateEffective((c: ReadBookConfig) => { c.titleSegDistance = value; return c; });
    } else if (key === ReadStyleIntKey.HeaderMode) {
      this.mutateEffective((c: ReadBookConfig) => { c.headerMode = value; return c; });
    } else if (key === ReadStyleIntKey.FooterMode) {
      this.mutateEffective((c: ReadBookConfig) => { c.footerMode = value; return c; });
    } else if (key === ReadStyleIntKey.TipHeaderLeft) {
      this.mutateEffective((c: ReadBookConfig) => { c.tipHeaderLeft = value; return c; });
    } else if (key === ReadStyleIntKey.TipHeaderMiddle) {
      this.mutateEffective((c: ReadBookConfig) => { c.tipHeaderMiddle = value; return c; });
    } else if (key === ReadStyleIntKey.TipHeaderRight) {
      this.mutateEffective((c: ReadBookConfig) => { c.tipHeaderRight = value; return c; });
    } else if (key === ReadStyleIntKey.TipFooterLeft) {
      this.mutateEffective((c: ReadBookConfig) => { c.tipFooterLeft = value; return c; });
    } else if (key === ReadStyleIntKey.TipFooterMiddle) {
      this.mutateEffective((c: ReadBookConfig) => { c.tipFooterMiddle = value; return c; });
    } else if (key === ReadStyleIntKey.TipFooterRight) {
      this.mutateEffective((c: ReadBookConfig) => { c.tipFooterRight = value; return c; });
    } else if (key === ReadStyleIntKey.HeaderFontSize) {
      this.mutateEffective((c: ReadBookConfig) => { c.headerFontSize = value; return c; });
    } else if (key === ReadStyleIntKey.FooterFontSize) {
      this.mutateEffective((c: ReadBookConfig) => { c.footerFontSize = value; return c; });
    } else if (key === ReadStyleIntKey.PageAnim) {
      this.mutateEffective((c: ReadBookConfig) => c.withCurPageAnim(value));
    } else if (key === ReadStyleIntKey.PageAnimSpeed) {
      this.mutateEffective((c: ReadBookConfig) => c.withPageAnimSpeed(value));
    } else if (key === ReadStyleIntKey.UnderlineHeight) {
      this.mutateEffective((c: ReadBookConfig) => { c.underlineHeight = value; return c; });
    } else if (key === ReadStyleIntKey.UnderlinePadding) {
      this.mutateEffective((c: ReadBookConfig) => { c.underlinePadding = value; return c; });
    } else if (key === ReadStyleIntKey.PaddingTop) {
      this.mutateEffective((c: ReadBookConfig) => { c.paddingTop = value; return c; });
    } else if (key === ReadStyleIntKey.PaddingBottom) {
      this.mutateEffective((c: ReadBookConfig) => { c.paddingBottom = value; return c; });
    } else if (key === ReadStyleIntKey.PaddingLeft) {
      this.mutateEffective((c: ReadBookConfig) => { c.paddingLeft = value; return c; });
    } else if (key === ReadStyleIntKey.PaddingRight) {
      this.mutateEffective((c: ReadBookConfig) => { c.paddingRight = value; return c; });
    } else if (key === ReadStyleIntKey.HeaderPaddingTop) {
      this.mutateEffective((c: ReadBookConfig) => { c.headerPaddingTop = value; return c; });
    } else if (key === ReadStyleIntKey.HeaderPaddingBottom) {
      this.mutateEffective((c: ReadBookConfig) => { c.headerPaddingBottom = value; return c; });
    } else if (key === ReadStyleIntKey.HeaderPaddingLeft) {
      this.mutateEffective((c: ReadBookConfig) => { c.headerPaddingLeft = value; return c; });
    } else if (key === ReadStyleIntKey.HeaderPaddingRight) {
      this.mutateEffective((c: ReadBookConfig) => { c.headerPaddingRight = value; return c; });
    } else if (key === ReadStyleIntKey.FooterPaddingTop) {
      this.mutateEffective((c: ReadBookConfig) => { c.footerPaddingTop = value; return c; });
    } else if (key === ReadStyleIntKey.FooterPaddingBottom) {
      this.mutateEffective((c: ReadBookConfig) => { c.footerPaddingBottom = value; return c; });
    } else if (key === ReadStyleIntKey.FooterPaddingLeft) {
      this.mutateEffective((c: ReadBookConfig) => { c.footerPaddingLeft = value; return c; });
    } else if (key === ReadStyleIntKey.FooterPaddingRight) {
      this.mutateEffective((c: ReadBookConfig) => { c.footerPaddingRight = value; return c; });
    } else if (key === ReadStyleIntKey.BgAlpha) {
      this.mutateEffective((c: ReadBookConfig) => { c.bgAlpha = value; return c; });
    } else if (key === ReadStyleIntKey.BgType) {
      this.mutateCurrentStyle((c: ReadBookConfig) => { c.bgType = value; return c; });
    } else if (key === ReadStyleIntKey.BgTypeNight) {
      this.mutateCurrentStyle((c: ReadBookConfig) => { c.bgTypeNight = value; return c; });
    } else if (key === ReadStyleIntKey.BgTypeEInk) {
      this.mutateCurrentStyle((c: ReadBookConfig) => { c.bgTypeEInk = value; return c; });
    }
  }

  /** 上游 private fun updateFloat(key, value) */
  private updateFloat(key: ReadStyleFloatKey, value: number): void {
    if (key === ReadStyleFloatKey.LetterSpacing) {
      this.mutateEffective((c: ReadBookConfig) => { c.letterSpacing = value; return c; });
    } else if (key === ReadStyleFloatKey.TitleSegScaling) {
      this.mutateEffective((c: ReadBookConfig) => { c.titleSegScaling = value; return c; });
    } else if (key === ReadStyleFloatKey.ShadowRadius) {
      this.mutateEffective((c: ReadBookConfig) => { c.shadowRadius = value; return c; });
    } else if (key === ReadStyleFloatKey.ShadowDx) {
      this.mutateEffective((c: ReadBookConfig) => { c.shadowDx = value; return c; });
    } else if (key === ReadStyleFloatKey.ShadowDy) {
      this.mutateEffective((c: ReadBookConfig) => { c.shadowDy = value; return c; });
    } else if (key === ReadStyleFloatKey.DottedBase) {
      this.mutateCurrentStyle((c: ReadBookConfig) => { c.dottedBase = value; return c; });
    } else if (key === ReadStyleFloatKey.DottedRatio) {
      this.mutateCurrentStyle((c: ReadBookConfig) => { c.dottedRatio = value; return c; });
    }
  }

  /** 上游 private fun updateBoolean(key, value) */
  private updateBoolean(key: ReadStyleBooleanKey, value: boolean): void {
    if (key === ReadStyleBooleanKey.TextItalic) {
      this.mutateEffective((c: ReadBookConfig) => { c.textItalic = value; return c; });
    } else if (key === ReadStyleBooleanKey.TextShadow) {
      this.mutateEffective((c: ReadBookConfig) => { c.textShadow = value; return c; });
    } else if (key === ReadStyleBooleanKey.TitleSizeRelative) {
      // 只改解释方式，不动数值：同一数值在相对/绝对下含义不同
      this.mutateEffective((c: ReadBookConfig) => { c.titleSizeRelative = value; return c; });
    } else if (key === ReadStyleBooleanKey.Underline) {
      this.mutateEffective((c: ReadBookConfig) => { c.underline = value; return c; });
    } else if (key === ReadStyleBooleanKey.DottedLine) {
      this.mutateEffective((c: ReadBookConfig) => { c.dottedLine = value; return c; });
    } else if (key === ReadStyleBooleanKey.UnderlineExtend) {
      this.mutateEffective((c: ReadBookConfig) => { c.underlineExtend = value; return c; });
    } else if (key === ReadStyleBooleanKey.ShowHeaderLine) {
      this.mutateEffective((c: ReadBookConfig) => { c.showHeaderLine = value; return c; });
    } else if (key === ReadStyleBooleanKey.ShowFooterLine) {
      this.mutateEffective((c: ReadBookConfig) => { c.showFooterLine = value; return c; });
    } else if (key === ReadStyleBooleanKey.ApplyHeaderStyle) {
      this.mutateEffective((c: ReadBookConfig) => { c.applyHeaderStyle = value; return c; });
    } else if (key === ReadStyleBooleanKey.StatusIconDark) {
      this.mutateCurrentStyle((c: ReadBookConfig) => c.withCurStatusIconDark(value));
    }
  }

  /** 上游 private fun updateString(key, value) */
  private updateString(key: ReadStyleStringKey, value: string): void {
    if (key === ReadStyleStringKey.TextFont) {
      this.mutateEffective((c: ReadBookConfig) => { c.textFont = value; return c; });
    } else if (key === ReadStyleStringKey.ParagraphIndent) {
      this.mutateEffective((c: ReadBookConfig) => { c.paragraphIndent = value; return c; });
    } else if (key === ReadStyleStringKey.TitleFont) {
      this.mutateEffective((c: ReadBookConfig) => { c.titleFont = value; return c; });
    } else if (key === ReadStyleStringKey.TitleSegFlag) {
      this.mutateEffective((c: ReadBookConfig) => { c.titleSegFlag = value; return c; });
    } else if (key === ReadStyleStringKey.HeaderFont) {
      this.mutateEffective((c: ReadBookConfig) => { c.headerFont = value; return c; });
    } else if (key === ReadStyleStringKey.FooterFont) {
      this.mutateEffective((c: ReadBookConfig) => { c.footerFont = value; return c; });
    } else if (key === ReadStyleStringKey.CustomTipHeaderLeft) {
      this.mutateEffective((c: ReadBookConfig) => { c.customTipHeaderLeft = value; return c; });
    } else if (key === ReadStyleStringKey.CustomTipHeaderMiddle) {
      this.mutateEffective((c: ReadBookConfig) => { c.customTipHeaderMiddle = value; return c; });
    } else if (key === ReadStyleStringKey.CustomTipHeaderRight) {
      this.mutateEffective((c: ReadBookConfig) => { c.customTipHeaderRight = value; return c; });
    } else if (key === ReadStyleStringKey.CustomTipFooterLeft) {
      this.mutateEffective((c: ReadBookConfig) => { c.customTipFooterLeft = value; return c; });
    } else if (key === ReadStyleStringKey.CustomTipFooterMiddle) {
      this.mutateEffective((c: ReadBookConfig) => { c.customTipFooterMiddle = value; return c; });
    } else if (key === ReadStyleStringKey.CustomTipFooterRight) {
      this.mutateEffective((c: ReadBookConfig) => { c.customTipFooterRight = value; return c; });
    } else if (key === ReadStyleStringKey.BgStr) {
      this.mutateCurrentStyle((c: ReadBookConfig) => { c.bgStr = value; return c; });
    } else if (key === ReadStyleStringKey.BgStrNight) {
      this.mutateCurrentStyle((c: ReadBookConfig) => { c.bgStrNight = value; return c; });
    } else if (key === ReadStyleStringKey.BgStrEInk) {
      this.mutateCurrentStyle((c: ReadBookConfig) => { c.bgStrEInk = value; return c; });
    } else if (key === ReadStyleStringKey.StyleName) {
      this.mutateCurrentStyle((c: ReadBookConfig) => { c.name = value; return c; });
    }
  }

  /** 上游 private fun updateColor(key, value) */
  private updateColor(key: ReadStyleColorKey, value: number): void {
    if (key === ReadStyleColorKey.Text) {
      this.mutateCurrentStyle((c: ReadBookConfig) => c.withCurTextColor(value));
    } else if (key === ReadStyleColorKey.TextAccent) {
      this.mutateCurrentStyle((c: ReadBookConfig) => c.withCurTextAccentColor(value));
    } else if (key === ReadStyleColorKey.Title) {
      this.mutateEffective((c: ReadBookConfig) => { c.titleColor = value; return c; });
    } else if (key === ReadStyleColorKey.TitleNight) {
      this.mutateEffective((c: ReadBookConfig) => { c.titleColorNight = value; return c; });
    } else if (key === ReadStyleColorKey.TipHeader) {
      this.mutateEffective((c: ReadBookConfig) => { c.tipHeaderColor = value; return c; });
    } else if (key === ReadStyleColorKey.TipHeaderNight) {
      this.mutateEffective((c: ReadBookConfig) => { c.tipHeaderColorNight = value; return c; });
    } else if (key === ReadStyleColorKey.TipFooter) {
      this.mutateEffective((c: ReadBookConfig) => { c.tipFooterColor = value; return c; });
    } else if (key === ReadStyleColorKey.TipFooterNight) {
      this.mutateEffective((c: ReadBookConfig) => { c.tipFooterColorNight = value; return c; });
    } else if (key === ReadStyleColorKey.TipDivider) {
      this.mutateEffective((c: ReadBookConfig) => { c.tipDividerColor = value; return c; });
    } else if (key === ReadStyleColorKey.Shadow) {
      this.mutateCurrentStyle((c: ReadBookConfig) => c.withCurShadowColor(value));
    } else if (key === ReadStyleColorKey.Underline) {
      this.mutateCurrentStyle((c: ReadBookConfig) => c.withCurUnderlineColor(value));
    }
  }

  // ---- 内部：状态与下标 ------------------------------------------------------

  /** 上游 private fun buildState()：revision 每次递增（防相等性去重），items 逐份投影 */
  private buildState(): ReadStyleState {
    this.revision = this.revision + 1;
    const state: ReadStyleState = new ReadStyleState();
    state.revision = this.revision;
    const snapshot: ReadBookConfig[] = this.configStore.configsSnapshot();
    const items: ReadStyleItem[] = [];
    for (let i: number = 0; i < snapshot.length; i++) {
      const config: ReadBookConfig = snapshot[i];
      const item: ReadStyleItem = new ReadStyleItem();
      item.id = config.id;
      item.name = config.name;
      item.bgType = config.bgType;
      item.bgValue = config.bgStr;
      item.bgTypeNight = config.bgTypeNight;
      item.bgValueNight = config.bgStrNight;
      item.bgTypeEInk = config.bgTypeEInk;
      item.bgValueEInk = config.bgStrEInk;
      // TODO(缺 Config.getTextColor() 等三个取值方法)：UI 接入前先填 0，见类注释
      item.textColor = 0;
      item.textColorNight = 0;
      item.textColorEInk = 0;
      items.push(item);
    }
    state.items = items;
    state.selectedIndex = ReadBookConfig.styleSelect();
    state.shareLayout = ReadBookConfig.shareLayout();
    return state;
  }

  /** 上游 List<Config>.newIndexOf(instance, fallback)：按实例找新位置，找不到就保持原下标 */
  private newIndexOf(list: ReadBookConfig[], instance: ReadBookConfig | null, fallback: number): number {
    if (instance === null) {
      return fallback;
    }
    for (let i: number = 0; i < list.length; i++) {
      if (list[i] === instance) {
        return i;
      }
    }
    return fallback;
  }

  /** 上游 private fun shiftIndexAfterMove(index, from, to)：先移除再插入的下标换算 */
  private shiftIndexAfterMove(index: number, from: number, to: number): number {
    if (index === from) {
      return to;
    }
    if (from < index && index <= to) {
      return index - 1;
    }
    if (to <= index && index < from) {
      return index + 1;
    }
    return index;
  }

  /** 上游 deleteStylesAt 里的 shift(index) = (index - targets.count { it <= index }).coerceAtLeast(0) */
  private shiftIndexAfterDeleteBatch(index: number, targets: number[]): number {
    let removed: number = 0;
    for (let i: number = 0; i < targets.length; i++) {
      if (targets[i] <= index) {
        removed += 1;
      }
    }
    return Math.max(index - removed, 0);
  }

  /** 上游 importStylesAsNew 里的 prepareNewConfig：名字重复就追加 " (2)"、" (3)"…（批量共用一组名字） */
  private prepareNewConfigName(config: ReadBookConfig, usedNames: Set<string>): ReadBookConfig {
    const baseName: string = config.name.length > 0 ? config.name : '背景样式';
    let name: string = baseName;
    let suffix: number = 2;
    while (usedNames.has(name)) {
      name = baseName + ' (' + suffix + ')';
      suffix += 1;
    }
    usedNames.add(name);
    config.name = name;
    return config;
  }

  /** 上游 Config.withExportRules()：导出前把该样式名下的高亮规则装进去（缺仓储时 fail-closed） */
  private withExportRules(config: ReadBookConfig): ReadBookConfig {
    config.highlightRules = this.requireHighlightPort().load(config.name);
    return config;
  }

  /** 取值：缺高亮规则仓储时显式抛错，不静默跳过（跳过会让规则与样式名脱绑） */
  private requireHighlightPort(): ReadStyleHighlightRulePort {
    if (this.highlightRuleRepository === null) {
      throw new Error('ReadBookStyleConfigRepository: 需要 HighlightRuleRepository（load/removeConfigBinding/saveForConfig），本端未注入');
    }
    return this.highlightRuleRepository;
  }

  /** 上游 AppConfigStore.getInt(key) ?: default —— 本端取法走 compatDsInt(AppConfigStore.preferences, key, default) */
  private readIntPreference(key: string, fallback: number): number {
    return compatDsInt(AppConfigStore.preferences, key, fallback);
  }
}
