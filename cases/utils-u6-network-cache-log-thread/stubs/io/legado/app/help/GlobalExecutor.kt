package io.legado.app.help

/** 最小替身（stub）：globalExecutor.execute 同步执行（等价 replay 侧 registerGlobalExecutor 立即运行）。 */
val globalExecutor: java.util.concurrent.Executor = java.util.concurrent.Executor { r -> r.run() }
