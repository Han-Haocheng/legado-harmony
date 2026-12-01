/**
 * UnavailableMangaModelGateways —— 上游 UnavailableMangaModelGateways.kt（62 行）逐项复刻。
 * 无本地运行时的产品的模型管理实现（三个 gateway 的「能力缺失」版）。
 * 语义要点（上游注释，保留）：OCR 的 refresh 静默（翻译页进入时无条件观察它），只有会真正下载/删除权重的动作报缺失；
 * 气泡检测在轻量产品里不存在，状态恒为 MISSING（排版降级为按文字块分组）。
 * 形态差异：MutableStateFlow/StateFlow -> readonly 属性 + subscribe（本类状态不变，subscribe 返回空取消函数）；
 * suspend -> async；`fun unavailable(): Nothing` -> 抛错方法。
 * 异常：MangaLocalEngineUnavailableException 由同期落地的 engine/MangaLocalEngine.ets 提供（上游 engine/MangaLocalEngine.kt L47），
 * 本文件直接 import 并抛出它——不复制第二份定义。
 */
import { MangaOcrModelGateway } from '../../../../domain/gateway/MangaOcrModelGateway';
import { MangaInpaintModelGateway } from '../../../../domain/gateway/MangaInpaintModelGateway';
import { MangaVisionModelGateway } from '../../../../domain/gateway/MangaVisionModelGateway';
import { MangaLocalOcrEngine, MangaOcrModelPhase, MangaOcrModelState } from '../../../../domain/model/manga/MangaOcrEngine';
import { MangaInpaintEngine, MangaInpaintModelState } from '../../../../domain/model/manga/MangaInpaintEngine';
import { MangaVisionModelState } from '../../../../domain/model/manga/MangaVisionModelState';
import { MangaLocalEngineUnavailableException } from './MangaLocalEngine';

export class UnavailableMangaOcrModelGateway implements MangaOcrModelGateway {
  readonly state: Map<string, MangaOcrModelState> = new Map<string, MangaOcrModelState>();
  private readonly message: string;

  constructor(message: string) {
    this.message = message;
  }

  async refresh(): Promise<void> {
  }

  async download(engine: MangaLocalOcrEngine): Promise<void> {
    this.unavailable();
  }

  async delete(engine: MangaLocalOcrEngine): Promise<void> {
    this.unavailable();
  }

  subscribe(listener: () => void): () => void {
    return () => {};
  }

  private unavailable(): void {
    throw new MangaLocalEngineUnavailableException(this.message);
  }
}

export class UnavailableMangaInpaintModelGateway implements MangaInpaintModelGateway {
  readonly state: Map<string, MangaInpaintModelState> = new Map<string, MangaInpaintModelState>();
  private readonly message: string;

  constructor(message: string) {
    this.message = message;
  }

  async refresh(): Promise<void> {
  }

  async download(engine: MangaInpaintEngine): Promise<void> {
    this.unavailable();
  }

  async delete(engine: MangaInpaintEngine): Promise<void> {
    this.unavailable();
  }

  subscribe(listener: () => void): () => void {
    return () => {};
  }

  private unavailable(): void {
    throw new MangaLocalEngineUnavailableException(this.message);
  }
}

export class UnavailableMangaVisionModelGateway implements MangaVisionModelGateway {
  readonly state: MangaVisionModelState = new MangaVisionModelState(MangaOcrModelPhase.MISSING);
  private readonly message: string;

  constructor(message: string) {
    this.message = message;
  }

  async refresh(): Promise<void> {
  }

  async download(): Promise<void> {
    this.unavailable();
  }

  async delete(): Promise<void> {
    this.unavailable();
  }

  subscribe(listener: () => void): () => void {
    return () => {};
  }

  private unavailable(): void {
    throw new MangaLocalEngineUnavailableException(this.message);
  }
}
