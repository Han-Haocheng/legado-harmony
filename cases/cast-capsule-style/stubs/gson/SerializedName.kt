package com.google.gson.annotations

// 语义替身：Gson 的 @SerializedName 只是「字段 → JSON 键名」的声明，没有行为。
// 保留 RUNTIME 保留策略，使 golden 侧能用 java 反射读出上游声明序；
// 本工具 kotlinc 与运行期 classpath 都不含 gson.jar（gen-golden.js 纯 Kotlin 只传 -d <classes>），
// 所以 GSON 序列化/反序列化的实际输出**不在**本 golden 的取证范围内（见 README 证据边界）。
@Retention(AnnotationRetention.RUNTIME)
@Target(AnnotationTarget.FIELD)
annotation class SerializedName(val value: String)
