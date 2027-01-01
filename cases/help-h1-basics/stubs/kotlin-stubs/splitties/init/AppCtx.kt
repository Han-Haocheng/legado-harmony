package splitties.init

/** 边界替身：splitties appCtx（仅 ReplaceRule.checkValid 用 getString，本案不调用）。 */
class AppCtx {
    fun getString(id: Int): String = "invalid"
}

val appCtx: AppCtx = AppCtx()
