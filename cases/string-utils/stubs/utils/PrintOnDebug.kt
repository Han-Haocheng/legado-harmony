package io.legado.app.utils

/**
 * 最小替身（stub）：上游 LogUtils.kt:144 的 `fun Throwable.printOnDebug()`。
 * 闭包没有收 LogUtils.kt（会拖进 android.util.Log / 平台日志面），故经 --manual-extractions 内联提供；
 * 它只做 debug 日志，不影响 StringUtils.dateConvert 的返回值（失败分支固定返回 ""）。
 */
fun Throwable.printOnDebug() {
}
