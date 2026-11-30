/**
 * AiImageGateway —— 上游 domain/gateway/AiImageGateway.kt（9 行，1 个方法）。
 *
 * TODO(依赖缺失)：generate() 的参数/返回是 domain/model/AiImageModels.kt（49 行）里的
 * AiImageRequest / AiImageResult，两者在产品树都还没有对应物。
 * 补齐方式：先翻译 AiImageModels.ets，再把下面这行加回来：
 *   generate(request: AiImageRequest): Promise<AiImageResult>;
 * 上游注释（语义要保留）：恰好一次付费请求——不做协议自动回退、不做生成重试。
 */
export interface AiImageGateway {
}
