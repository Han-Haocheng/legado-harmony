package io.legado.app.model.analyzeRule

// 边界替身：上游 AnalyzeUrl.kt companion 的 paramPattern（CustomUrl.kt:13 消费）。
// 可证范围：正则字面量与上游 AnalyzeUrl.kt:799 一致（\s*,\s*(?=\{)）；失效范围：AnalyzeUrl 其余实现。
object AnalyzeUrl {
    val paramPattern: Regex = Regex("\\s*,\\s*(?=\\{)")
}
