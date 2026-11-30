/**
 * MangaVisionModelState —— 上游 domain/model/manga/MangaVisionModelState.kt（12 行）逐项复刻。
 *
 * 气泡检测权重的安装状态；阶段语义与 MangaOcrModelPhase 一致（复用同目录 MangaOcrEngine.ets 的枚举，
 * 不另立一套 phase，否则两个模型管理面板的阶段文案会漂）。
 * 形态差异：@Stable data class -> class（readonly 字段 + 构造器默认值）；Long -> number。
 */
import { MangaOcrModelPhase } from './MangaOcrEngine';

export class MangaVisionModelState {
  readonly phase: MangaOcrModelPhase;
  readonly downloadedBytes: number;
  readonly totalBytes: number;
  readonly error: string | null;

  constructor(phase: MangaOcrModelPhase = MangaOcrModelPhase.CHECKING, downloadedBytes: number = 0,
    totalBytes: number = 0, error: string | null = null) {
    this.phase = phase;
    this.downloadedBytes = downloadedBytes;
    this.totalBytes = totalBytes;
    this.error = error;
  }
}
