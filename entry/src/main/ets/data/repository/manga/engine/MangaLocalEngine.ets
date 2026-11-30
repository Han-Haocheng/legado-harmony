/**
 * MangaLocalEngine —— 上游 data/repository/manga/engine/MangaLocalEngine.kt（88 行）逐项复刻。
 * 漫画翻译的本地推理边界：实现方持有运行时、权重与租约，调用方只交换领域值。
 * 任何入口在能力缺失时都必须抛 MangaLocalEngineUnavailableException ——
 * 「这页没有文字」与「这个产品没有引擎」绝不能被翻译、缓存或自动队列混淆。
 * [locate] 是唯一的尽力而为入口：长条切分总能退回按中缝检测，所以能力缺失返回 null 而不是失败。
 *
 * 形态差异：
 *  - android.graphics.Bitmap -> image.PixelMap（本仓既定替身口径，见 model/ReadSessionState.ets 文件头）；
 *  - `val available: Boolean get() = true` -> readonly 属性（接口给默认实现用 available 字段 + 实现类覆写）；
 *  - suspend -> Promise；`fun unavailable(): Nothing` -> 抛错方法；
 *  - Throwable? cause -> Error | null（TS 只有 Error 基类，且本仓不引第二套错误体系）。
 */
import { image } from '@kit.ImageKit';
import { MangaBubbleDetection } from '../translation/MangaBubbleDetection';
import { MangaInpaintEngine } from '../../../../domain/model/manga/MangaInpaintEngine';
import { MangaLocalOcrEngine } from '../../../../domain/model/manga/MangaOcrEngine';
import { MangaOcrOptions } from '../../../../domain/model/manga/MangaOcrOptions';
import { MangaTranslatedRegion } from '../../../../domain/model/manga/MangaTranslation';

export interface MangaLocalEngine {
  /** 当前产物是否真的内置本地推理；上层据此把不可达的选项降级，而不是让用户停在必然失败的分支上。 */
  readonly available: boolean;

  detectBubbles(bitmap: image.PixelMap): Promise<MangaBubbleDetection[]>;

  recognize(bitmap: image.PixelMap, language: string, engine: MangaLocalOcrEngine,
    options: MangaOcrOptions): Promise<MangaTranslatedRegion[]>;

  /** 选中的权重或运行时缺失时，必须在任何付费请求之前失败。 */
  requireInpaint(engine: MangaInpaintEngine): Promise<void>;

  erase(bitmap: image.PixelMap, mask: boolean[], engine: MangaInpaintEngine): Promise<void>;

  /** 供条带切分用的辅助文字提示；null 表示「只用中缝切分」。 */
  locate(bitmap: image.PixelMap, language: string): Promise<MangaTranslatedRegion[] | null>;
}

/** 本地能力缺失的稳定失败；message 已是可直接展示给用户的文案。 */
export class MangaLocalEngineUnavailableException extends Error {
  constructor(message: string, cause: Error | null = null) {
    super(message);
    this.name = 'MangaLocalEngineUnavailableException';
    if (cause !== null) {
      (this as MangaLocalEngineErrorWithCause).cause = cause;
    }
  }
}

/**
 * 运行时存在但执行失败（原生加载失败、权重损坏、执行异常）。
 * 调用方绝不能把它与 MangaLocalEngineUnavailableException 混为一谈：
 * 能力缺失可以降级可选的几何提示，真实推理失败必须保持 fail-fast（否则坏检测会静默产出错误排版）。
 */
export class MangaLocalEngineFailureException extends Error {
  constructor(message: string, cause: Error | null = null) {
    super(message);
    this.name = 'MangaLocalEngineFailureException';
    if (cause !== null) {
      (this as MangaLocalEngineErrorWithCause).cause = cause;
    }
  }
}

interface MangaLocalEngineErrorWithCause {
  cause?: Error;
}

/** 真实的「不可用」产品状态：每个推理入口都拒绝运行，没有方法把空结果伪装成识别成功。 */
export class UnavailableMangaLocalEngine implements MangaLocalEngine {
  readonly available: boolean = false;
  private readonly message: string;

  constructor(message: string) {
    this.message = message;
  }

  private unavailable(): void {
    throw new MangaLocalEngineUnavailableException(this.message);
  }

  async detectBubbles(bitmap: image.PixelMap): Promise<MangaBubbleDetection[]> {
    this.unavailable();
    return [];
  }

  async recognize(bitmap: image.PixelMap, language: string, engine: MangaLocalOcrEngine,
    options: MangaOcrOptions): Promise<MangaTranslatedRegion[]> {
    this.unavailable();
    return [];
  }

  async requireInpaint(engine: MangaInpaintEngine): Promise<void> {
    this.unavailable();
  }

  async erase(bitmap: image.PixelMap, mask: boolean[], engine: MangaInpaintEngine): Promise<void> {
    this.unavailable();
  }

  /** 切分降级为按中缝，阅读与纯云端流程仍可用。 */
  async locate(bitmap: image.PixelMap, language: string): Promise<MangaTranslatedRegion[] | null> {
    return null;
  }
}
