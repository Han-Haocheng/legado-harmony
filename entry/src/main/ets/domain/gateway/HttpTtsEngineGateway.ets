/**
 * HttpTtsEngineGateway —— 上游 domain/gateway/HttpTtsEngineGateway.kt（8 行，1 个方法）。
 *
 * TODO(依赖缺失)：observeAll() 返回 Flow<List<TtsEngineDescriptor>>，TtsEngineDescriptor 定义在
 * domain/model/readaloud/TtsCatalogModels.kt（34 行），该模型在产品树还没有对应物。
 * 补齐方式：先翻译 TtsCatalogModels.ets，再把下面这行加回来（Flow -> Promise 快照，沿用本仓约定）：
 *   observeAll(): Promise<TtsEngineDescriptor[]>;
 */
export interface HttpTtsEngineGateway {
}
