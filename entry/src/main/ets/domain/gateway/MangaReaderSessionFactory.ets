/**
 * MangaReaderSessionFactory —— 上游 domain/gateway/MangaReaderSessionFactory.kt（5 行，1 个方法）。
 *
 * TODO(依赖缺失)：上游是 `fun interface`，create() 返回 domain/gateway/MangaReaderSession.kt（14 行）
 * 里的 MangaReaderSession 类型；该类型在产品树还没有对应物，所以本接口暂不声明 create()。
 * 补齐方式：先翻译 MangaReaderSession.ets（连同它引用的 MangaPage 等漫画模型），再把下面这行加回来：
 *   create(): MangaReaderSession;
 * 另：ArkTS 没有 SAM 自动转换（Kotlin 的 fun interface 可直接传 lambda），实现侧需要用对象/类显式满足接口。
 */
export interface MangaReaderSessionFactory {
}
