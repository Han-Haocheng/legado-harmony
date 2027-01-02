package com.script.rhino

/** [case-glue] 边界替身：runScriptWithContext（同步直通块）。 */
fun <T> runScriptWithContext(block: () -> T): T = block()
