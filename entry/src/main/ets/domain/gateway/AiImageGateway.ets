import { AiImageRequest, AiImageResult } from '../model/AiImageModels';

/**
 * AiImageGateway —— 上游 domain/gateway/AiImageGateway.kt（9 行，1 个方法）逐项复刻。
 *
 * 上游注释（语义要保留）：恰好一次付费请求——不做协议自动回退、不做生成重试。
 */
export interface AiImageGateway {
  /** 上游 suspend fun generate(request: AiImageRequest): AiImageResult */
  generate(request: AiImageRequest): Promise<AiImageResult>;
}
