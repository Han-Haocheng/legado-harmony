import { ReadStyleState } from '../../help/config/settings/ReadStyleState';
import { ReadStyleMutation } from './ReadStyleMutation';

/**
 * 上游 domain/gateway/ReadStyleGateway.kt（73 行，25 个成员）逐项复刻。
 *
 * 形态差异（平台边界，逐条写清）：
 *   1) `val currentState: ReadStyleState` → currentState(): ReadStyleState（快照读）。
 *   2) `val state: StateFlow<ReadStyleState>` → subscribeState(listener) 返回取消函数：
 *      本端没有 StateFlow；接入时由实现类用「发布即回调 + revision 递增」模拟（上游靠 revision
 *      防止相等性去重，这条语义必须保留，否则只改字号时订阅方收不到通知）。
 *   3) ByteArray → Uint8Array（zip 包体）；InputStream → Uint8Array（本端没有流，调用方先读成字节）。
 *   4) 涉及文件 IO / zip 的方法 → Promise（A 类裁定，Lead 2026-11-30）：
 *      鸿蒙文件层（fileIo/zip）只有异步形态，实现类整族已是 Promise；上游的同步签名是 Android 阻塞 IO 的产物。
 *      受影响 7 个：refresh / importCurrentStyle / importOrReplaceStyle / importStylesAsNew /
 *      exportCurrentStyle / exportStyles / exportStyleAt。其余方法（纯内存操作）保持同步签名。
 *   5) displayName: String? → string | null。
 */
export interface ReadStyleGateway {
  /** 上游 val currentState: ReadStyleState */
  currentState(): ReadStyleState;

  /**
   * 上游 val state: StateFlow<ReadStyleState>
   * 返回取消订阅函数（与上游 collect 的 job.cancel() 对应）。
   */
  subscribeState(listener: (state: ReadStyleState) => void): () => void;

  /** 上游 fun refresh()：重载配置需要读文件，故 Promise（见文件头 §4） */
  refresh(): Promise<void>;

  /** 上游 fun save() */
  save(): void;

  /**
   * 上游 fun notifyModeChanged()
   * 日夜 / 墨水屏切换后调用：排版值没变但解析后的生效值变了，订阅方必须重新派生快照。
   */
  notifyModeChanged(): void;

  /** 上游 fun updateCurrentStyle(mutation: ReadStyleMutation) */
  updateCurrentStyle(mutation: ReadStyleMutation): void;

  /** 上游 fun clearMissingTextFont()：字体文件已不存在时清空字体设置并落盘 */
  clearMissingTextFont(): void;

  /** 上游 fun applyPreset(index: Int): Boolean */
  applyPreset(index: number): boolean;

  /** 上游 fun addStyle(): Int（返回新样式下标） */
  addStyle(): number;

  /** 上游 fun deleteCurrentStyle(): Boolean */
  deleteCurrentStyle(): boolean;

  /** 上游 fun moveStyle(from: Int, to: Int): Boolean（只在自建样式区内重排） */
  moveStyle(from: number, to: number): boolean;

  /** 上游 fun deleteStylesAt(indices: List<Int>): Boolean（下标按删除前算） */
  deleteStylesAt(indices: number[]): boolean;

  /** 上游 fun moveStylesToEdge(indices: List<Int>, toTop: Boolean): Boolean */
  moveStylesToEdge(indices: number[], toTop: boolean): boolean;

  /** 上游 fun importCurrentStyle(bytes: ByteArray)：解包要走 zip，故 Promise（见文件头 §4） */
  importCurrentStyle(bytes: Uint8Array): Promise<void>;

  /** 上游 fun importOrReplaceStyle(bytes: ByteArray): String（返回样式名） */
  importOrReplaceStyle(bytes: Uint8Array): Promise<string>;

  /**
   * 上游 fun importStylesAsNew(bytes: ByteArray): Int?
   * 单份导入返回新样式下标；批量包返回 null（批量必须静默，不切换在用主题）。
   */
  importStylesAsNew(bytes: Uint8Array): Promise<number | null>;

  /** 上游 fun exportCurrentStyle(): ByteArray */
  exportCurrentStyle(): Promise<Uint8Array>;

  /** 上游 fun exportStyles(indices: List<Int>): ByteArray（外层 zip 套若干单样式包） */
  exportStyles(indices: number[]): Promise<Uint8Array>;

  /** 上游 fun exportStyleAt(index: Int): ByteArray?（下标无效返回 null） */
  exportStyleAt(index: number): Promise<Uint8Array | null>;

  /** 上游 fun saveBackgroundImage(inputStream: InputStream, displayName: String?): String */
  saveBackgroundImage(bytes: Uint8Array, displayName: string | null): string;

  /** 上游 fun setCurrentBackgroundImage(path: String) */
  setCurrentBackgroundImage(path: string): void;

  /** 上游 fun setCurrentBackgroundImageForMode(path: String, isNight: Boolean) */
  setCurrentBackgroundImageForMode(path: string, isNight: boolean): void;

  /** 上游 fun exportConfigsJson(): String */
  exportConfigsJson(): string;

  /** 上游 fun exportShareConfigJson(): String */
  exportShareConfigJson(): string;

  /** 上游 fun allBackgroundImagePaths(): List<String>（备份要把所有背景图一起带走） */
  allBackgroundImagePaths(): string[];

  /** 上游 fun clearUnusedBackgrounds() */
  clearUnusedBackgrounds(): void;
}
