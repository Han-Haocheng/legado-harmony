package io.legado.app.utils

/** 边界替身：Int.hexString / Throwable.printOnDebug（上游 ConvertExtensions / LogUtils） */
val Int.hexString: String get() = Integer.toHexString(this)

fun Throwable.printOnDebug() {
    // 上游只在 BuildConfig.DEBUG 时 printStackTrace；stub 保持静默
}